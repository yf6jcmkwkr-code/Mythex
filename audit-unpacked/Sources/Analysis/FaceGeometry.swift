//
//  FaceGeometry.swift
//  PhotoAIStudio
//
//  Malla facial obtenida con Vision en el propio iPhone.
//  Equivale al MediaPipe Face Landmarker de la versión web, sin descargar nada.
//

import CoreGraphics
import Vision

struct FaceGeometry {
    /// Rectángulo de Vision: normalizado y con origen en la esquina inferior izquierda.
    var boundingBox: CGRect
    var leftEye: [CGPoint]
    var rightEye: [CGPoint]
    var leftEyebrow: [CGPoint]
    var rightEyebrow: [CGPoint]
    var nose: [CGPoint]
    var outerLips: [CGPoint]
    var innerLips: [CGPoint]
    var faceContour: [CGPoint]
    var imageSize: CGSize

    /// Convierte un punto normalizado del rostro a píxeles con origen arriba-izquierda.
    func imagePoint(_ point: CGPoint) -> CGPoint {
        let x = (boundingBox.minX + point.x * boundingBox.width) * imageSize.width
        let yVision = (boundingBox.minY + point.y * boundingBox.height) * imageSize.height
        return CGPoint(x: x, y: imageSize.height - yVision)
    }

    func imagePoints(_ points: [CGPoint]) -> [CGPoint] {
        points.map(imagePoint)
    }

    var centerTopLeft: CGPoint {
        CGPoint(
            x: (boundingBox.midX) * imageSize.width,
            y: (1 - boundingBox.midY) * imageSize.height
        )
    }

    var faceRectTopLeft: CGRect {
        CGRect(
            x: boundingBox.minX * imageSize.width,
            y: (1 - boundingBox.maxY) * imageSize.height,
            width: boundingBox.width * imageSize.width,
            height: boundingBox.height * imageSize.height
        )
    }

    var eyeCenters: (left: CGPoint, right: CGPoint) {
        (average(leftEye), average(rightEye))
    }

    private func average(_ points: [CGPoint]) -> CGPoint {
        guard !points.isEmpty else { return .zero }
        let mapped = imagePoints(points)
        let sumX = mapped.reduce(0) { $0 + $1.x }
        let sumY = mapped.reduce(0) { $0 + $1.y }
        return CGPoint(x: sumX / CGFloat(mapped.count), y: sumY / CGFloat(mapped.count))
    }

    init?(observation: VNFaceObservation, imageSize: CGSize) {
        guard let landmarks = observation.landmarks else { return nil }
        self.boundingBox = observation.boundingBox
        self.imageSize = imageSize
        self.leftEye = landmarks.leftEye?.normalizedPoints ?? []
        self.rightEye = landmarks.rightEye?.normalizedPoints ?? []
        self.leftEyebrow = landmarks.leftEyebrow?.normalizedPoints ?? []
        self.rightEyebrow = landmarks.rightEyebrow?.normalizedPoints ?? []
        self.nose = landmarks.nose?.normalizedPoints ?? []
        self.outerLips = landmarks.outerLips?.normalizedPoints ?? []
        self.innerLips = landmarks.innerLips?.normalizedPoints ?? []
        self.faceContour = landmarks.faceContour?.normalizedPoints ?? []
        if leftEye.isEmpty || rightEye.isEmpty { return nil }
    }
}

enum FaceAnalyzer {
    /// Detección de rostro con Vision. Devuelve la malla normalizada o nil si no hay cara clara.
    static func detect(in cgImage: CGImage, orientation: CGImagePropertyOrientation = .up) -> FaceGeometry? {
        let request = VNDetectFaceLandmarksRequest()
        request.revision = VNDetectFaceLandmarksRequestRevision3
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        guard let observation = (request.results as? [VNFaceObservation])?.first else { return nil }
        return FaceGeometry(
            observation: observation,
            imageSize: CGSize(width: cgImage.width, height: cgImage.height)
        )
    }

    /// Energía de detalle local (varianza del laplaciano) en una versión reducida a gris.
    static func detailScore(_ cgImage: CGImage) -> Double {
        let size = 96
        var pixels = [UInt8](repeating: 0, count: size * size * 4)
        guard let context = CGContext(
            data: &pixels,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return 0 }

        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))

        func luma(_ x: Int, _ y: Int) -> Double {
            let index = (y * size + x) * 4
            return 0.299 * Double(pixels[index]) + 0.587 * Double(pixels[index + 1]) + 0.114 * Double(pixels[index + 2])
        }

        var sum = 0.0
        var sumSquares = 0.0
        var count = 0.0
        for y in 1..<(size - 1) {
            for x in 1..<(size - 1) {
                let laplacian = luma(x, y) * 4 - luma(x - 1, y) - luma(x + 1, y) - luma(x, y - 1) - luma(x, y + 1)
                sum += laplacian
                sumSquares += laplacian * laplacian
                count += 1
            }
        }
        guard count > 0 else { return 0 }
        let mean = sum / count
        let variance = max(0, sumSquares / count - mean * mean)
        return min(1, sqrt(variance) / 26)
    }
}
