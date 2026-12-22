import CoreGraphics
import Foundation

enum WorkingColorSpace {
    /// Normalizes decoded rasters to sRGB for a consistent adjustment working space.
    /// `orientation` is the EXIF value (1...8); the result is always upright.
    static func sRGBCGImage(from image: CGImage, orientation: Int = 1) -> CGImage {
        let needsRotation = (2...8).contains(orientation)
        guard let imageSpace = image.colorSpace else {
            return image
        }

        let sRGBVariants: Set<CFString> = [
            CGColorSpace.sRGB,
            CGColorSpace.linearSRGB,
            CGColorSpace.extendedSRGB,
            CGColorSpace.extendedLinearSRGB,
        ]
        if !needsRotation, let name = imageSpace.name, sRGBVariants.contains(name) {
            return image
        }

        let swapsAxes = orientation >= 5 && needsRotation
        guard
            let sRGB = CGColorSpace(name: CGColorSpace.sRGB),
            let context = CGContext(
                data: nil,
                width: swapsAxes ? image.height : image.width,
                height: swapsAxes ? image.width : image.height,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: sRGB,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
        else {
            return image
        }

        context.interpolationQuality = .high
        if needsRotation {
            context.concatenate(uprightTransform(orientation, width: CGFloat(image.width), height: CGFloat(image.height)))
        }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context.makeImage() ?? image
    }

    /// Maps stored pixels to upright ones in Core Graphics' bottom-left coordinate space.
    private static func uprightTransform(_ orientation: Int, width: CGFloat, height: CGFloat) -> CGAffineTransform {
        switch orientation {
        case 2: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: width, ty: 0)
        case 3: CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: width, ty: height)
        case 4: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: height)
        case 5: CGAffineTransform(a: 0, b: -1, c: -1, d: 0, tx: height, ty: width)
        case 6: CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: width)
        case 7: CGAffineTransform(a: 0, b: 1, c: 1, d: 0, tx: 0, ty: 0)
        case 8: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: height, ty: 0)
        default: .identity
        }
    }
}
