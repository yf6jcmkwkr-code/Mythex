//
//  MaskBuilder.swift
//  PhotoAIStudio
//
//  Máscaras de región (piel, ojos, ojeras) generadas a partir de la malla de Vision.
//  Se dibujan en gris sobre negro: el valor es la intensidad de la operación.
//

import UIKit
import CoreImage

enum MaskBuilder {
    /// Máscara de piel: el rostro sin ojos, cejas ni labios.
    static func skinMask(for face: FaceGeometry, intensity: Double) -> CIImage? {
        let rect = face.faceRectTopLeft
        let eyeWidth = max(8, width(face.imagePoints(face.leftEye)) ?? rect.width * 0.2)
        return renderMask(size: face.imageSize) { context in
            let expanded = rect.insetBy(dx: -rect.width * 0.03, dy: -rect.height * 0.03)
            fillEllipse(context, in: expanded, gray: intensity)

            // Restamos ojos, cejas y boca para no destruir el detalle fino.
            for center in [face.eyeCenters.left, face.eyeCenters.right] {
                let eyeRect = CGRect(
                    x: center.x - eyeWidth * 0.62,
                    y: center.y - eyeWidth * 0.34,
                    width: eyeWidth * 1.24,
                    height: eyeWidth * 0.68
                )
                fillEllipse(context, in: eyeRect, gray: 0)
            }

            let lipPoints = face.imagePoints(face.outerLips)
            if let lipRect = boundingRect(lipPoints) {
                fillEllipse(context, in: lipRect.insetBy(dx: -lipRect.width * 0.06, dy: -lipRect.height * 0.12), gray: 0)
            }
        }
    }

    static func eyeMask(for face: FaceGeometry, intensity: Double) -> CIImage? {
        let eyeWidth = max(8, width(face.imagePoints(face.leftEye)) ?? face.faceRectTopLeft.width * 0.2)
        return renderMask(size: face.imageSize) { context in
            for center in [face.eyeCenters.left, face.eyeCenters.right] {
                let rect = CGRect(
                    x: center.x - eyeWidth * 0.58,
                    y: center.y - eyeWidth * 0.3,
                    width: eyeWidth * 1.16,
                    height: eyeWidth * 0.6
                )
                fillEllipse(context, in: rect, gray: intensity)
            }
        }
    }

    static func underEyeMask(for face: FaceGeometry, intensity: Double) -> CIImage? {
        let eyeWidth = max(8, width(face.imagePoints(face.leftEye)) ?? face.faceRectTopLeft.width * 0.2)
        let eyeHeight = max(6, height(face.imagePoints(face.leftEye)) ?? eyeWidth * 0.3)
        return renderMask(size: face.imageSize) { context in
            for center in [face.eyeCenters.left, face.eyeCenters.right] {
                let rect = CGRect(
                    x: center.x - eyeWidth * 0.8,
                    y: center.y + eyeHeight * 0.25,
                    width: eyeWidth * 1.6,
                    height: eyeHeight * 1.1
                )
                fillEllipse(context, in: rect, gray: intensity)
            }
        }
    }

    // MARK: - Dibujo

    private static func renderMask(size: CGSize, draw: (CGContext) -> Void) -> CIImage? {
        let width = max(16, Int(size.width))
        let height = max(16, Int(size.height))
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue
        ) else { return nil }

        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        draw(context)

        guard let cgImage = context.makeImage() else { return nil }
        let mask = CIImage(cgImage: cgImage)
        let feather = max(2, Double(min(width, height)) * 0.012)
        return mask
            .applyingGaussianBlur(radius: feather)
            .cropped(to: mask.extent)
    }

    /// Rellena una elipse indicada en coordenadas de imagen (origen arriba-izquierda).
    private static func fillEllipse(_ context: CGContext, in rect: CGRect, gray: Double) {
        let flipped = CGRect(
            x: rect.origin.x,
            y: CGFloat(context.height) - rect.origin.y - rect.height,
            width: rect.width,
            height: rect.height
        )
        context.setFillColor(gray: CGFloat(max(0, min(1, gray))), alpha: 1)
        context.fillEllipse(in: flipped)
    }

    private static func boundingRect(_ points: [CGPoint]) -> CGRect? {
        guard let first = points.first else { return nil }
        var minX = first.x, maxX = first.x, minY = first.y, maxY = first.y
        for point in points {
            minX = min(minX, point.x); maxX = max(maxX, point.x)
            minY = min(minY, point.y); maxY = max(maxY, point.y)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    private static func width(_ points: [CGPoint]) -> CGFloat? {
        guard let first = points.first else { return nil }
        var minX = first.x, maxX = first.x
        for point in points {
            minX = min(minX, point.x); maxX = max(maxX, point.x)
        }
        return maxX - minX
    }

    private static func height(_ points: [CGPoint]) -> CGFloat? {
        guard let first = points.first else { return nil }
        var minY = first.y, maxY = first.y
        for point in points {
            minY = min(minY, point.y); maxY = max(maxY, point.y)
        }
        return maxY - minY
    }
}
