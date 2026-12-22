import CoreGraphics
import Foundation

struct ImageHistogram: Equatable, Sendable {
    var red: [Int] = Array(repeating: 0, count: 256)
    var green: [Int] = Array(repeating: 0, count: 256)
    var blue: [Int] = Array(repeating: 0, count: 256)
    var luma: [Int] = Array(repeating: 0, count: 256)
    var highlightClipCount: Int = 0
    var shadowClipCount: Int = 0
    var totalSamples: Int = 0

    var hasHighlightClipping: Bool {
        highlightClipCount > 0
    }

    var hasShadowClipping: Bool {
        shadowClipCount > 0
    }
}

enum HistogramComputer {
    /// 8-bit levels at which a pixel counts as clipped; the clipping overlay uses the same ones.
    static let highlightClipLevel = 252
    static let shadowClipLevel = 3

    static func compute(from cgImage: CGImage, maxSampleDimension: Int = 512) -> ImageHistogram {
        let width = cgImage.width
        let height = cgImage.height
        guard width > 0, height > 0 else {
            return ImageHistogram()
        }

        let scale = min(1, Double(maxSampleDimension) / Double(max(width, height)))
        let sampleWidth = max(1, Int(Double(width) * scale))
        let sampleHeight = max(1, Int(Double(height) * scale))

        let bytesPerPixel = 4
        guard let data = RasterBytes.rgbx(from: cgImage, width: sampleWidth, height: sampleHeight) else {
            return ImageHistogram()
        }

        var histogram = ImageHistogram()
        let pixelCount = sampleWidth * sampleHeight
        histogram.totalSamples = pixelCount

        for index in 0..<pixelCount {
            let offset = index * bytesPerPixel
            let red = Int(data[offset])
            let green = Int(data[offset + 1])
            let blue = Int(data[offset + 2])
            let luma = Int(
                0.2126 * Double(red) + 0.7152 * Double(green) + 0.0722 * Double(blue)
            )

            histogram.red[red] += 1
            histogram.green[green] += 1
            histogram.blue[blue] += 1
            histogram.luma[luma] += 1

            if max(red, green, blue) >= highlightClipLevel {
                histogram.highlightClipCount += 1
            }
            if max(red, green, blue) <= shadowClipLevel {
                histogram.shadowClipCount += 1
            }
        }

        return histogram
    }
}
