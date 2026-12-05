//
//  PhotoIO.swift
//  PhotoAIStudio
//
//  Carga, orientación, miniaturas y exportación de fotografías.
//  Todas las operaciones ocurren dentro del contenedor privado de la app.
//

import UIKit
import CoreImage
import ImageIO

enum PhotoIO {
    static let sharedContext = CIContext(options: [.useSoftwareRenderer: false])

    static func decode(_ data: Data) -> UIImage? {
        guard let image = UIImage(data: data) else { return nil }
        return normalized(image)
    }

    /// Redibuja la imagen para fijar la orientación EXIF: el motor trabaja siempre en vertical.
    static func normalized(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }

    static func downscale(_ image: UIImage, maxSide: CGFloat) -> UIImage {
        let longest = max(image.size.width, image.size.height)
        guard longest > maxSide, longest > 0 else { return image }
        let scale = maxSide / longest
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    static func rotated(_ image: UIImage, degrees: Int) -> UIImage {
        let radians = CGFloat(degrees % 360) * .pi / 180
        let swap = degrees % 180 != 0
        let size = CGSize(width: swap ? image.size.height : image.size.width,
                          height: swap ? image.size.width : image.size.height)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            cg.translateBy(x: size.width / 2, y: size.height / 2)
            cg.rotate(by: radians)
            image.draw(in: CGRect(x: -image.size.width / 2,
                                  y: -image.size.height / 2,
                                  width: image.size.width,
                                  height: image.size.height))
        }
    }

    static func jpeg(_ image: UIImage, quality: CGFloat = 0.94) -> Data? {
        image.jpegData(compressionQuality: quality)
    }

    static func thumbnailJPEG(from image: UIImage, maxSide: CGFloat) -> Data? {
        jpeg(downscale(image, maxSide: maxSide), quality: 0.82)
    }

    static func cgImage(_ image: UIImage) -> CGImage? {
        image.cgImage
    }

    static func render(_ image: CIImage) -> UIImage? {
        guard let cgImage = sharedContext.createCGImage(image, from: image.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }

    static func pixelSize(of data: Data) -> CGSize? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Double,
              let height = properties[kCGImagePropertyPixelHeight] as? Double else {
            return nil
        }
        return CGSize(width: width, height: height)
    }
}
