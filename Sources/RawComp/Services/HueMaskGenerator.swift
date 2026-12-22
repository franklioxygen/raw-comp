import CoreGraphics
import CoreImage
import Foundation

/// Builds full-resolution hue masks with a color cube, so the mask follows every pixel
/// of the source regardless of its size or aspect ratio.
enum HueMaskGenerator {
    private struct CacheKey: Hashable {
        let center: Double
        let width: Double
    }

    private static let cubeDimension = 64
    private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var cubeCache: [CacheKey: Data] = [:]

    static func maskImage(for source: CIImage, centerHue: Double, hueWidth: Double) -> CIImage? {
        guard
            let filter = CIFilter(name: "CIColorCubeWithColorSpace"),
            let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)
        else {
            return nil
        }

        filter.setValue(source, forKey: kCIInputImageKey)
        filter.setValue(cubeDimension, forKey: "inputCubeDimension")
        filter.setValue(cubeData(center: centerHue, width: hueWidth), forKey: "inputCubeData")
        filter.setValue(colorSpace, forKey: "inputColorSpace")
        return filter.outputImage
    }

    private static func cubeData(center: Double, width: Double) -> Data {
        let key = CacheKey(center: center, width: width)
        cacheLock.lock()
        defer { cacheLock.unlock() }

        if let cached = cubeCache[key] {
            return cached
        }

        let size = cubeDimension
        let scale = 1 / Double(size - 1)
        var values = [Float](repeating: 1, count: size * size * size * 4)
        var offset = 0
        for blue in 0..<size {
            for green in 0..<size {
                for red in 0..<size {
                    let weight = hueBandWeight(
                        red: Double(red) * scale,
                        green: Double(green) * scale,
                        blue: Double(blue) * scale,
                        center: center,
                        width: width
                    )
                    // The cube outputs sRGB while the mask is consumed in Core Image's linear
                    // working space, so encode the weight to have it arrive there unchanged.
                    let encoded = Float(sRGBEncoded(weight))
                    values[offset] = encoded
                    values[offset + 1] = encoded
                    values[offset + 2] = encoded
                    offset += 4
                }
            }
        }

        let data = values.withUnsafeBytes { Data($0) }
        cubeCache[key] = data
        return data
    }

    private static func sRGBEncoded(_ value: Double) -> Double {
        value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055
    }

    private static func hueBandWeight(
        red: Double,
        green: Double,
        blue: Double,
        center: Double,
        width: Double
    ) -> Double {
        let maxC = max(red, green, blue)
        let minC = min(red, green, blue)
        let delta = maxC - minC
        guard delta > 0.01, maxC > 0.01 else {
            return 0
        }

        var hue: Double
        if maxC == red {
            hue = (green - blue) / delta
        } else if maxC == green {
            hue = 2 + ((blue - red) / delta)
        } else {
            hue = 4 + ((red - green) / delta)
        }
        hue = (hue * 60).truncatingRemainder(dividingBy: 360)
        if hue < 0 {
            hue += 360
        }

        var deltaHue = abs(hue - center)
        deltaHue = min(deltaHue, 360 - deltaHue)
        let softness = max(width * 0.35, 4)
        let ramp = max(0, min(1, (width - deltaHue) / max(width - softness, 0.001)))
        return ramp * min(1, delta / maxC)
    }
}
