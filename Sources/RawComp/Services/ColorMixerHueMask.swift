import CoreImage
import Foundation

enum ColorMixerHueMask {
    static func maskImage(for source: CIImage, band: ColorBandID) -> CIImage? {
        HueMaskGenerator.maskImage(for: source, centerHue: band.centerHueDegrees, hueWidth: band.hueWidthDegrees)
    }

    static func blend(original: CIImage, adjusted: CIImage, mask: CIImage) -> CIImage {
        guard let filter = CIFilter(name: "CIBlendWithMask") else {
            return adjusted
        }

        filter.setValue(adjusted, forKey: kCIInputImageKey)
        filter.setValue(original, forKey: kCIInputBackgroundImageKey)
        filter.setValue(mask, forKey: kCIInputMaskImageKey)
        return filter.outputImage ?? adjusted
    }
}
