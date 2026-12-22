import CoreGraphics

enum RasterBytes {
    /// Draws `image` at the given size and returns tightly packed 8-bit RGBX rows, top row first.
    static func rgbx(from image: CGImage, width: Int, height: Int) -> [UInt8]? {
        guard width > 0, height > 0 else {
            return nil
        }

        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let didDraw = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress,
                    width: width,
                    height: height,
                    bitsPerComponent: 8,
                    bytesPerRow: width * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
                )
            else {
                return false
            }

            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        return didDraw ? bytes : nil
    }
}
