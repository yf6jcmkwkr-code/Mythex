//
//  EditPipeline.swift
//  PhotoAIStudio
//
//  Motor fotográfico sobre Core Image: trabaja directamente sobre los píxeles
//  de la copia de trabajo. Los parámetros replican el motor de la versión web.
//

import UIKit
import CoreImage

enum EditPipeline {
    static func render(_ image: UIImage, ops: EditOps, face: FaceGeometry?, maxSide: CGFloat? = nil) -> UIImage? {
        guard let cgImage = PhotoIO.cgImage(image) else { return nil }
        var working = CIImage(cgImage: cgImage)
        let sourceSize = working.extent.size
        guard sourceSize.width > 0, sourceSize.height > 0 else { return nil }

        var workingScale: CGFloat = 1
        if let maxSide, max(sourceSize.width, sourceSize.height) > maxSide {
            workingScale = maxSide / max(sourceSize.width, sourceSize.height)
            working = working.transformed(by: CGAffineTransform(scaleX: workingScale, y: workingScale))
        }
        let extent = working.extent
        var output = working

        // Luz
        if abs(ops.exposure) > 0.5 {
            output = apply("CIExposureAdjust", output, ["inputEV": ops.exposure / 100 * 1.2])
        }
        if abs(ops.contrast) > 0.5 {
            output = apply("CIColorControls", output, ["inputContrast": 1 + ops.contrast / 100 * 0.85])
        }
        if abs(ops.shadows) > 0.5 || abs(ops.highlights) > 0.5 {
            let highlightAmount = max(0.25, 1 - ops.highlights / 100 * 0.5)
            let shadowAmount = ops.shadows / 100 * 0.65
            output = apply("CIHighlightShadowAdjust", output, [
                "inputHighlightAmount": highlightAmount,
                "inputShadowAmount": shadowAmount,
                "inputRadius": 2.5
            ])
        }
        if abs(ops.temperature) > 0.5 || abs(ops.tint) > 0.5 {
            output = apply("CITemperatureAndTint", output, [
                "inputNeutral": CIVector(x: 6500, y: 0),
                "inputTargetNeutral": CIVector(
                    x: 6500 - ops.temperature * 18,
                    y: ops.tint * 18
                )
            ])
        }
        if abs(ops.saturation) > 0.5 {
            let factor = ops.saturation <= -99 ? 0.0 : 1 + ops.saturation / 100
            output = apply("CIColorControls", output, ["inputSaturation": factor])
        }
        if ops.denoise > 0.5 {
            output = apply("CINoiseReduction", output, [
                "inputNoiseLevel": ops.denoise / 100 * 0.06,
                "inputSharpness": 0.4
            ])
        }

        // Piel, ojos y ojeras: solo dentro de la máscara facial.
        if let face {
            if ops.skinSmooth > 0.5, let mask = MaskBuilder.skinMask(
                for: face,
                intensity: ops.skinSmooth / 100 * (1 - Double(min(100, max(0, ops.skinTexture))) / 100 * 0.55)
            ) {
                let radius = max(1.2, Double(min(extent.width, extent.height)) * 0.006)
                let softened = output.applyingGaussianBlur(radius: radius).cropped(to: extent)
                output = blend(base: output, overlay: softened, mask: scaled(mask, by: workingScale), extent: extent)
            }
            if ops.underEye > 0.5, let mask = MaskBuilder.underEyeMask(for: face, intensity: ops.underEye / 100 * 0.85) {
                var lifted = apply("CIHighlightShadowAdjust", output, [
                    "inputHighlightAmount": 1.0,
                    "inputShadowAmount": 0.55
                ])
                lifted = apply("CIColorControls", lifted, ["inputBrightness": 0.04])
                output = blend(base: output, overlay: lifted, mask: scaled(mask, by: workingScale), extent: extent)
            }
            if ops.eyeBright > 0.5, let mask = MaskBuilder.eyeMask(for: face, intensity: ops.eyeBright / 100 * 0.9) {
                var bright = apply("CIExposureAdjust", output, ["inputEV": 0.22])
                bright = apply("CIColorControls", bright, ["inputContrast": 1.06, "inputSaturation": 1.05])
                output = blend(base: output, overlay: bright, mask: scaled(mask, by: workingScale), extent: extent)
            }
        }

        // Detalle
        if ops.sharpness > 0.5 {
            output = apply("CISharpenLuminance", output, ["inputSharpness": ops.sharpness / 100 * 1.2])
        }
        if ops.clarity > 0.5 {
            output = apply("CIUnsharpMask", output, [
                "inputRadius": 10.0,
                "inputIntensity": ops.clarity / 100 * 0.7
            ])
        }
        if ops.vignette > 0.5 {
            output = apply("CIVignette", output, [
                "inputIntensity": ops.vignette / 100 * 0.9,
                "inputRadius": 1.4
            ])
        }
        if ops.grain > 0.5, let noise = grainLayer(intensity: ops.grain / 100 * 0.25, extent: extent) {
            output = apply("CISoftLightBlendMode", noise, ["inputBackgroundImage": output])
        }

        // Encuadre
        if let crop = ops.crop, crop.width > 0.02, crop.height > 0.02 {
            let rect = CGRect(
                x: extent.minX + CGFloat(crop.x) * extent.width,
                y: extent.maxY - CGFloat(crop.y + crop.height) * extent.height,
                width: CGFloat(crop.width) * extent.width,
                height: CGFloat(crop.height) * extent.height
            ).integral
            if rect.width > 8, rect.height > 8 {
                output = output.cropped(to: rect)
                    .transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
            }
        }

        // Ampliación
        if ops.upscale > 1.01 {
            output = apply("CILanczosScaleTransform", output, [
                kCIInputScaleKey: ops.upscale,
                kCIInputAspectRatioKey: 1.0
            ])
        }

        return PhotoIO.render(output)
    }

    // MARK: - Piezas

    private static func apply(_ name: String, _ image: CIImage, _ parameters: [String: Any]) -> CIImage {
        guard let filter = CIFilter(name: name) else { return image }
        filter.setValue(image, forKey: kCIInputImageKey)
        for (key, value) in parameters {
            filter.setValue(value, forKey: key)
        }
        return filter.outputImage ?? image
    }

    private static func blend(base: CIImage, overlay: CIImage, mask: CIImage, extent: CGRect) -> CIImage {
        let filter = CIFilter(name: "CIBlendWithMask")
        filter?.setValue(overlay, forKey: kCIInputImageKey)
        filter?.setValue(base, forKey: kCIInputBackgroundImageKey)
        filter?.setValue(mask.cropped(to: extent), forKey: "inputMaskImage")
        return filter?.outputImage?.cropped(to: extent) ?? base
    }

    private static func scaled(_ mask: CIImage, by scale: CGFloat) -> CIImage {
        guard scale < 0.999 else { return mask }
        return mask.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
    }

    private static func grainLayer(intensity: Double, extent: CGRect) -> CIImage? {
        guard intensity > 0.001 else { return nil }
        guard let noise = CIFilter(name: "CIRandomGenerator")?.outputImage else { return nil }
        var layer = apply("CIColorControls", noise, ["inputSaturation": 0, "inputContrast": 1.4])
        layer = layer.cropped(to: extent)

        guard let matrix = CIFilter(name: "CIColorMatrix") else { return layer }
        matrix.setValue(layer, forKey: kCIInputImageKey)
        let alpha = CGFloat(min(0.35, intensity))
        matrix.setValue(CIVector(x: 0, y: 0, z: 0, w: alpha), forKey: "inputAVector")
        return matrix.outputImage?.cropped(to: extent)
    }
}
