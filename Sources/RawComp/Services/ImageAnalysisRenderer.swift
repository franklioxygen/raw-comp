import CoreGraphics
@preconcurrency import CoreImage
import Foundation

actor ImageAnalysisRenderer {
    static let shared = ImageAnalysisRenderer()

    private let context = CIContext()
    private let fallbackColorSpace = CGColorSpace(name: CGColorSpace.sRGB)

    func render(
        baseCGImage: CGImage,
        adjustments: ComparisonAdjustments,
        forceClippingOverlay: Bool = false
    ) -> CGImage? {
        var image = CIImage(cgImage: baseCGImage)

        if forceClippingOverlay {
            image = applyClippingOverlay(image)
            return export(image, colorSpace: baseCGImage.colorSpace)
        }

        if adjustments.inspector.enabledSections.contains(.presence),
           adjustments.presence.edgeMapPreview {
            image = applyEdgeMap(image, gain: adjustments.compareMode.analysisGain)
            return export(image, colorSpace: baseCGImage.colorSpace)
        }

        if adjustments.inspector.enabledSections.contains(.noise),
           adjustments.noise.noiseEmphasisPreview {
            image = applyNoiseEmphasis(image, gain: adjustments.compareMode.analysisGain)
            return export(image, colorSpace: baseCGImage.colorSpace)
        }

        guard adjustments.inspector.enabledSections.contains(.compareMode) else {
            return baseCGImage
        }

        if adjustments.blackAndWhite.monochromeCompare,
           adjustments.compareMode.mode == .lumaOnly {
            return baseCGImage
        }

        let gain = adjustments.compareMode.analysisGain

        switch adjustments.compareMode.mode {
        case .normal, .absoluteDifference, .deltaE, .blink, .wipe:
            return baseCGImage
        case .lumaOnly:
            image = applyLumaOnly(image)
        case .clippingOverlay:
            image = applyClippingOverlay(image)
        case .falseColor:
            image = applyFalseColor(image, gain: gain)
        case .edgeMap:
            image = applyEdgeMap(image, gain: gain)
        case .noiseEmphasis:
            image = applyNoiseEmphasis(image, gain: gain)
        }

        return export(image, colorSpace: baseCGImage.colorSpace)
    }

    private func export(_ image: CIImage, colorSpace: CGColorSpace?) -> CGImage? {
        let extent = image.extent.integral
        return context.createCGImage(
            image,
            from: extent,
            format: .RGBA8,
            colorSpace: colorSpace ?? fallbackColorSpace
        )
    }

    private func applyLumaOnly(_ image: CIImage) -> CIImage {
        image.weightedGray(red: 0.2126, green: 0.7152, blue: 0.0722)
    }

    private func applyFalseColor(_ image: CIImage, gain: Double) -> CIImage {
        if
            let gradient = FalseColorLUT.gradientImage(),
            let filter = CIFilter(name: "CIColorMap")
        {
            filter.setValue(image, forKey: kCIInputImageKey)
            filter.setValue(gradient, forKey: "inputGradientImage")
            if let mapped = filter.outputImage {
                return applyAnalysisGain(mapped, gain: gain)
            }
        }

        guard let filter = CIFilter(name: "CIFalseColor") else {
            return image
        }

        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(CIColor(red: 0.05, green: 0.05, blue: 0.45), forKey: "inputColor0")
        filter.setValue(CIColor(red: 1, green: 0.85, blue: 0.1), forKey: "inputColor1")
        return applyAnalysisGain(filter.outputImage ?? image, gain: gain)
    }

    private func applyEdgeMap(_ image: CIImage, gain: Double) -> CIImage {
        guard let filter = CIFilter(name: "CIEdges") else {
            return image
        }

        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(2.5 * gain, forKey: kCIInputIntensityKey)
        return filter.outputImage ?? image
    }

    private func applyNoiseEmphasis(_ image: CIImage, gain: Double) -> CIImage {
        var result = image

        if let filter = CIFilter(name: "CIColorControls") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(0, forKey: kCIInputSaturationKey)
            filter.setValue(0.08 * gain, forKey: kCIInputBrightnessKey)
            filter.setValue(1 + (0.15 * gain), forKey: kCIInputContrastKey)
            if let output = filter.outputImage {
                result = output
            }
        }

        if let filter = CIFilter(name: "CIHighlightShadowAdjust") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(0.35 * gain, forKey: "inputShadowAmount")
            filter.setValue(1, forKey: "inputHighlightAmount")
            if let output = filter.outputImage {
                result = output
            }
        }

        return result
    }

    private func applyAnalysisGain(_ image: CIImage, gain: Double) -> CIImage {
        guard abs(gain - 1) > 0.001, let filter = CIFilter(name: "CIColorControls") else {
            return image
        }

        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue((gain - 1) * 0.12, forKey: kCIInputBrightnessKey)
        filter.setValue(gain, forKey: kCIInputContrastKey)
        return filter.outputImage ?? image
    }

    /// Tints clipped highlights red and crushed shadows blue, using the histogram's thresholds.
    private func applyClippingOverlay(_ image: CIImage) -> CIImage {
        let brightestChannel = image
            .applyingFilter("CILinearToSRGBToneCurve")
            .applyingFilter("CIMaximumComponent")
        let highlightMask = brightestChannel.applyingFilter("CIColorThreshold", parameters: [
            "inputThreshold": (Double(HistogramComputer.highlightClipLevel) - 0.5) / 255,
        ])
        let shadowMask = brightestChannel
            .applyingFilter("CIColorInvert")
            .applyingFilter("CIColorThreshold", parameters: [
                "inputThreshold": 1 - (Double(HistogramComputer.shadowClipLevel) + 0.5) / 255,
            ])

        let withHighlights = tint(image, color: CIColor(red: 1, green: 0, blue: 0, alpha: 0.55), mask: highlightMask)
        return tint(withHighlights, color: CIColor(red: 0.2, green: 0.45, blue: 1, alpha: 0.55), mask: shadowMask)
    }

    private func tint(_ image: CIImage, color: CIColor, mask: CIImage) -> CIImage {
        let tinted = CIImage(color: color).cropped(to: image.extent).composited(over: image)
        return ColorMixerHueMask.blend(original: image, adjusted: tinted, mask: mask)
    }
}
