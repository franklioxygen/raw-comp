import CoreGraphics
@preconcurrency import CoreImage
import Foundation

actor ImageAdjustmentRenderer {
    static let shared = ImageAdjustmentRenderer()

    private let context = CIContext()
    private let fallbackColorSpace = CGColorSpace(name: CGColorSpace.sRGB)

    func render(
        _ loadedImage: LoadedImage,
        adjustments: ComparisonAdjustments,
        forceBypass: Bool = false,
        maxPreviewDimension: Int? = nil
    ) async -> CGImage? {
        let sourceCGImage = await ImageDecodeRenderer.shared.baseCGImage(
            for: loadedImage,
            maxPreviewDimension: maxPreviewDimension
        )

        if forceBypass || adjustments.inspector.bypassAllAdjustments {
            return sourceCGImage
        }

        let inspector = adjustments.inspector
        let monochrome = adjustments.blackAndWhite.monochromeCompare
            && inspector.enabledSections.contains(.blackAndWhite)

        let appliesLight = inspector.enabledSections.contains(.light) && !adjustments.light.isNeutral
        let appliesTone = inspector.enabledSections.contains(.toneCurve) && !adjustments.toneCurve.isNeutral
        let appliesColor = inspector.enabledSections.contains(.color) && !monochrome && !adjustments.color.isNeutral
        let appliesPresence = inspector.enabledSections.contains(.presence) && !adjustments.presence.isNeutral
        let appliesNoise = inspector.enabledSections.contains(.noise) && !adjustments.noise.isNeutral
        let appliesOptics = inspector.enabledSections.contains(.optics) && !adjustments.optics.isNeutral
        let appliesGeometry = inspector.enabledSections.contains(.geometry) && !adjustments.geometry.isNeutral
        let appliesBWWeights = monochrome && !adjustments.blackAndWhite.mixerIsNeutral

        guard
            appliesLight || appliesTone || appliesColor || monochrome || appliesPresence
            || appliesNoise || appliesOptics || appliesGeometry || appliesBWWeights
        else {
            return sourceCGImage
        }

        var image = CIImage(cgImage: sourceCGImage)
        let sourceExtent = image.extent
        // Pixel radii are defined at full resolution; shrink them for downscaled previews.
        let radiusScale = Double(sourceCGImage.width) / Double(max(loadedImage.cgImage.width, 1))

        if appliesLight {
            image = applyLight(image, light: adjustments.light)
        }

        if appliesTone {
            image = applyToneCurve(image, toneCurve: adjustments.toneCurve)
        }

        if appliesColor {
            image = applyColor(image, color: adjustments.color)
        }

        if monochrome {
            image = applyMonochrome(image, blackAndWhite: adjustments.blackAndWhite)
        }

        if appliesPresence {
            image = applyPresence(image, presence: adjustments.presence, radiusScale: radiusScale)
        }

        if appliesNoise {
            image = applyNoise(image, noise: adjustments.noise, radiusScale: radiusScale)
        }

        if appliesOptics {
            image = applyOptics(
                image,
                optics: adjustments.optics,
                usesRawPipeline: loadedImage.metadata.usesRawPipeline
            )
        }

        // Only geometry may change the frame; filters that grow or shrink it would misalign panes.
        image = image.cropped(to: sourceExtent)

        if appliesGeometry {
            image = applyGeometry(image, geometry: adjustments.geometry)
        }

        let extent = image.extent.integral
        let colorSpace = sourceCGImage.colorSpace ?? fallbackColorSpace
        return context.createCGImage(image, from: extent, format: .RGBA8, colorSpace: colorSpace)
    }

    private func applyLight(_ image: CIImage, light: LightAdjustments) -> CIImage {
        var result = image

        if light.exposureEV != 0, let filter = CIFilter(name: "CIExposureAdjust") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(light.exposureEV, forKey: kCIInputEVKey)
            if let output = filter.outputImage {
                result = output
            }
        }

        if light.highlights < 0 || light.shadows != 0, let filter = CIFilter(name: "CIHighlightShadowAdjust") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(light.shadows / 100, forKey: "inputShadowAmount")
            // 1 is the filter's neutral value; lower values recover highlights.
            filter.setValue(1 + min(light.highlights, 0) / 100, forKey: "inputHighlightAmount")
            if let output = filter.outputImage {
                result = output
            }
        }

        if light.highlights > 0 {
            // CIHighlightShadowAdjust cannot brighten highlights, so lift the upper quarter instead.
            let points = ToneCurvePoints(
                point1: CGPoint(x: 0.25, y: 0.25),
                point2: CGPoint(x: 0.5, y: 0.5),
                point3: CGPoint(x: 0.75, y: 0.75 + (light.highlights / 100) * 0.15)
            )
            result = applyMasterToneCurve(result, points: points) ?? result
        }

        if light.whites != 0 || light.blacks != 0 {
            result = applyLevels(result, whites: light.whites, blacks: light.blacks)
        }

        if light.gamma != 1, let filter = CIFilter(name: "CIGammaAdjust") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(light.gamma, forKey: "inputPower")
            if let output = filter.outputImage {
                result = output
            }
        }

        if light.brightness != 0 || light.contrast != 1, let filter = CIFilter(name: "CIColorControls") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(light.brightness, forKey: kCIInputBrightnessKey)
            filter.setValue(light.contrast, forKey: kCIInputContrastKey)
            filter.setValue(1.0, forKey: kCIInputSaturationKey)
            if let output = filter.outputImage {
                result = output
            }
        }

        return result
    }

    /// Moves the white and black points by up to 15% in display (gamma-encoded) space.
    private func applyLevels(_ image: CIImage, whites: Double, blacks: Double) -> CIImage {
        let whitePoint = 1 + (whites / 100) * 0.15
        let blackPoint = (blacks / 100) * 0.15
        return image
            .applyingFilter("CILinearToSRGBToneCurve")
            .scaledRGB(by: whitePoint - blackPoint, bias: blackPoint)
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1),
            ])
            .applyingFilter("CISRGBToneCurveToLinear")
            .cropped(to: image.extent)
    }

    private func applyToneCurve(_ image: CIImage, toneCurve: ToneCurveAdjustments) -> CIImage {
        var result = image
        for channel in ToneCurveChannel.allCases {
            let points = toneCurve.resolvedPoints(for: channel)
            guard !points.isLinear else {
                continue
            }
            result = applyToneCurveChannel(
                result,
                points: points,
                channel: channel
            )
        }
        return result
    }

    private func applyToneCurveChannel(
        _ image: CIImage,
        points: ToneCurvePoints,
        channel: ToneCurveChannel
    ) -> CIImage {
        guard let curved = applyMasterToneCurve(image, points: points) else {
            return image
        }

        guard channel != .master else {
            return curved
        }

        // Take the curved values for this channel only and keep the other two as they were.
        let curvedChannel = curved.keepingChannels(
            red: channel == .red, green: channel == .green, blue: channel == .blue
        )
        let otherChannels = image.keepingChannels(
            red: channel != .red, green: channel != .green, blue: channel != .blue
        )
        return curvedChannel.applyingFilter("CIMaximumCompositing", parameters: [
            kCIInputBackgroundImageKey: otherChannels,
        ])
    }

    private func applyMasterToneCurve(_ image: CIImage, points: ToneCurvePoints) -> CIImage? {
        guard let filter = CIFilter(name: "CIToneCurve") else {
            return nil
        }

        let controlPoints = ToneCurveLUT.ciPoints(from: points)
        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(CIVector(x: controlPoints.0.x, y: controlPoints.0.y), forKey: "inputPoint0")
        filter.setValue(CIVector(x: controlPoints.1.x, y: controlPoints.1.y), forKey: "inputPoint1")
        filter.setValue(CIVector(x: controlPoints.2.x, y: controlPoints.2.y), forKey: "inputPoint2")
        filter.setValue(CIVector(x: controlPoints.3.x, y: controlPoints.3.y), forKey: "inputPoint3")
        filter.setValue(CIVector(x: controlPoints.4.x, y: controlPoints.4.y), forKey: "inputPoint4")
        return filter.outputImage
    }

    private func applyColor(_ image: CIImage, color: ColorAdjustments) -> CIImage {
        var result = image

        if color.temperature != 0 || color.tint != 0, let filter = CIFilter(name: "CITemperatureAndTint") {
            let neutral = CIVector(x: 6500, y: 0)
            let target = CIVector(
                x: 6500 + (color.temperature * 35),
                y: color.tint * 0.5
            )
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(neutral, forKey: "inputNeutral")
            filter.setValue(target, forKey: "inputTargetNeutral")
            if let output = filter.outputImage {
                result = output
            }
        }

        if color.vibrance != 0, let filter = CIFilter(name: "CIVibrance") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(color.vibrance / 100, forKey: "inputAmount")
            if let output = filter.outputImage {
                result = output
            }
        }

        if color.hueShiftDegrees != 0, let filter = CIFilter(name: "CIHueAdjust") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(color.hueShiftDegrees * .pi / 180, forKey: kCIInputAngleKey)
            if let output = filter.outputImage {
                result = output
            }
        }

        let saturation = color.saturationFactor
        if saturation != 1, let filter = CIFilter(name: "CIColorControls") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(0, forKey: kCIInputBrightnessKey)
            filter.setValue(1, forKey: kCIInputContrastKey)
            filter.setValue(saturation, forKey: kCIInputSaturationKey)
            if let output = filter.outputImage {
                result = output
            }
        }

        if !color.mixer.isNeutral {
            result = applyColorMixer(result, mixer: color.mixer)
        }

        return result
    }

    private func applyColorMixer(_ image: CIImage, mixer: ColorMixerAdjustments) -> CIImage {
        var result = image
        for band in ColorBandID.allCases {
            let bandMixer = mixer.mixer(for: band)
            guard !bandMixer.isNeutral else {
                continue
            }

            let adjusted = applyColorBand(result, mixer: bandMixer)
            guard let mask = ColorMixerHueMask.maskImage(for: result, band: band) else {
                result = adjusted
                continue
            }

            result = ColorMixerHueMask.blend(original: result, adjusted: adjusted, mask: mask)
        }

        return result
    }

    private func applyColorBand(_ image: CIImage, mixer: ColorBandMixer) -> CIImage {
        var result = image

        if mixer.hue != 0, let filter = CIFilter(name: "CIHueAdjust") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(mixer.hue * .pi / 180, forKey: kCIInputAngleKey)
            if let output = filter.outputImage {
                result = output
            }
        }

        if mixer.saturation != 0, let filter = CIFilter(name: "CIColorControls") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(1 + (mixer.saturation / 100), forKey: kCIInputSaturationKey)
            if let output = filter.outputImage {
                result = output
            }
        }

        if mixer.luminance != 0, let filter = CIFilter(name: "CIColorControls") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(mixer.luminance / 200, forKey: kCIInputBrightnessKey)
            if let output = filter.outputImage {
                result = output
            }
        }

        return result
    }

    private func applyMonochrome(_ image: CIImage, blackAndWhite: BlackAndWhiteAdjustments) -> CIImage {
        let weights = monochromeWeights(from: blackAndWhite)
        return image.weightedGray(red: weights.x, green: weights.y, blue: weights.z)
    }

    private func monochromeWeights(from blackAndWhite: BlackAndWhiteAdjustments) -> (x: CGFloat, y: CGFloat, z: CGFloat) {
        let red = blackAndWhite.redLuminance / 100
        let orange = blackAndWhite.orangeLuminance / 100
        let yellow = blackAndWhite.yellowLuminance / 100
        let green = blackAndWhite.greenLuminance / 100
        let aqua = blackAndWhite.aquaLuminance / 100
        let blue = blackAndWhite.blueLuminance / 100
        let purple = blackAndWhite.purpleLuminance / 100
        let magenta = blackAndWhite.magentaLuminance / 100

        let rx = 0.2126 * red + 0.04 * orange
        let gy = 0.7152 * green + 0.05 * yellow + 0.04 * aqua
        let bz = 0.0722 * blue + 0.04 * purple + 0.04 * magenta
        let sum = max(rx + gy + bz, 0.001)
        return (rx / sum, gy / sum, bz / sum)
    }

    private func applyNoise(_ image: CIImage, noise: NoiseAdjustments, radiusScale: Double) -> CIImage {
        // Work on an edge-extended copy so blurs don't pull transparency in from the border.
        var result = image.clampedToExtent()

        if noise.luminanceNR > 0, let filter = CIFilter(name: "CINoiseReduction") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(noise.luminanceNR / 100, forKey: "inputNoiseLevel")
            filter.setValue(noise.luminanceDetail / 100, forKey: "inputSharpness")
            if let output = filter.outputImage {
                result = output
            }

            if noise.luminanceContrast > 0 {
                // Restore some of the local contrast that smoothing removed.
                result = result.applyingFilter("CIUnsharpMask", parameters: [
                    kCIInputRadiusKey: 6 * radiusScale,
                    kCIInputIntensityKey: noise.luminanceContrast / 100,
                ])
            }
        }

        if noise.colorNR > 0 {
            // Smoothness widens the chroma blur, detail narrows it; both are neutral at 50.
            let smoothness = 0.5 + noise.colorSmoothness / 100
            let detail = 1.5 - noise.colorDetail / 100
            let sigma = (noise.colorNR / 35) * smoothness * detail * radiusScale
            let blurred = result.applyingGaussianBlur(sigma: sigma)
            // Take hue/saturation from the blurred copy and luminosity from the unblurred source.
            if let blend = CIFilter(name: "CIColorBlendMode") {
                blend.setValue(blurred, forKey: kCIInputImageKey)
                blend.setValue(result, forKey: kCIInputBackgroundImageKey)
                if let output = blend.outputImage {
                    let strength = 1 - (noise.colorNR / 200)
                    result = output.applyingFilter("CIColorControls", parameters: [
                        kCIInputSaturationKey: max(0, strength)
                    ])
                }
            }
        }

        if noise.defringePurple > 0 {
            result = defringe(result, amount: noise.defringePurple / 100, centerHue: 280, hueWidth: 45)
        }

        if noise.defringeGreen > 0 {
            result = defringe(result, amount: noise.defringeGreen / 100, centerHue: 120, hueWidth: 45)
        }

        return result.cropped(to: image.extent)
    }

    private func defringe(_ image: CIImage, amount: Double, centerHue: Double, hueWidth: Double) -> CIImage {
        guard let mask = HueMaskGenerator.maskImage(for: image, centerHue: centerHue, hueWidth: hueWidth) else {
            return image
        }

        let desaturated = image.applyingFilter("CIColorControls", parameters: [
            kCIInputSaturationKey: max(0, 1 - amount)
        ])
        return ColorMixerHueMask.blend(original: image, adjusted: desaturated, mask: mask)
    }

    private func applyOptics(
        _ image: CIImage,
        optics: OpticsAdjustments,
        usesRawPipeline: Bool
    ) -> CIImage {
        var result = image

        if optics.flatFieldCorrection {
            result = applyFlatFieldCorrection(result, usesRawPipeline: usesRawPipeline)
        }

        var distortionAmount = optics.distortionAmount
        var vignettingAmount = optics.vignettingAmount
        var chromaticRemoval = optics.chromaticAberrationRemoval
        if optics.lensProfileCorrection {
            distortionAmount += -14
            vignettingAmount += -22
            chromaticRemoval = true
        }

        if vignettingAmount != 0, let filter = CIFilter(name: "CIVignette") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(vignettingAmount / 50, forKey: kCIInputIntensityKey)
            filter.setValue(1.2, forKey: kCIInputRadiusKey)
            if let output = filter.outputImage {
                result = output
            }
        }

        // CIPinchDistortion produces a creative barrel/pincushion effect, not a physical lens model.
        if distortionAmount != 0, let filter = CIFilter(name: "CIPinchDistortion") {
            let extent = image.extent
            filter.setValue(result.clampedToExtent(), forKey: kCIInputImageKey)
            filter.setValue(distortionAmount / 400, forKey: kCIInputScaleKey)
            filter.setValue(CIVector(x: extent.midX, y: extent.midY), forKey: kCIInputCenterKey)
            filter.setValue(min(extent.width, extent.height) * 0.45, forKey: kCIInputRadiusKey)
            if let output = filter.outputImage {
                result = output.cropped(to: extent)
            }
        }

        if chromaticRemoval, let filter = CIFilter(name: "CIColorControls") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(0.98, forKey: kCIInputSaturationKey)
            if let output = filter.outputImage {
                result = output
            }
        }

        return result
    }

    /// Divides the image by a heavily blurred copy of itself, then restores its average level.
    private func applyFlatFieldCorrection(_ image: CIImage, usesRawPipeline: Bool) -> CIImage {
        let extent = image.extent
        // Relative to the frame, so previews and full renders match.
        let sigma = max(extent.width, extent.height) * (usesRawPipeline ? 0.06 : 0.04)
        let illumination = image
            .clampedToExtent()
            .applyingGaussianBlur(sigma: sigma)
            .weightedGray(red: 0.2126, green: 0.7152, blue: 0.0722)
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0.01, y: 0.01, z: 0.01, w: 0),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1),
            ])
            .cropped(to: extent)
        let averageLevel = illumination
            .applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: extent)])
            .clampedToExtent()
            .cropped(to: extent)

        // Scaling before the division keeps the blend mode from clipping at 1.
        let scaled = image.applyingFilter("CIMultiplyCompositing", parameters: [
            kCIInputBackgroundImageKey: averageLevel,
        ])
        // CIDivideBlendMode computes background / input.
        return illumination
            .applyingFilter("CIDivideBlendMode", parameters: [kCIInputBackgroundImageKey: scaled])
            .cropped(to: extent)
    }

    private func applyPresence(_ image: CIImage, presence: PresenceAdjustments, radiusScale: Double) -> CIImage {
        var result = image.clampedToExtent()

        if presence.clarity != 0, let filter = CIFilter(name: "CIUnsharpMask") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(12 * radiusScale, forKey: kCIInputRadiusKey)
            filter.setValue(presence.clarity / 80, forKey: kCIInputIntensityKey)
            if let output = filter.outputImage {
                result = output
            }
        }

        if presence.texture != 0, let filter = CIFilter(name: "CIUnsharpMask") {
            filter.setValue(result, forKey: kCIInputImageKey)
            filter.setValue(2.5 * radiusScale, forKey: kCIInputRadiusKey)
            filter.setValue(presence.texture / 120, forKey: kCIInputIntensityKey)
            if let output = filter.outputImage {
                result = output
            }
        }

        if presence.sharpenAmount > 0 {
            let detailScale = 0.5 + (presence.sharpenDetail / 100)
            let sharpened: CIImage
            if let filter = CIFilter(name: "CISharpenLuminance") {
                filter.setValue(result, forKey: kCIInputImageKey)
                filter.setValue((presence.sharpenAmount / 100) * detailScale, forKey: kCIInputSharpnessKey)
                filter.setValue(presence.sharpenRadius * radiusScale, forKey: kCIInputRadiusKey)
                sharpened = filter.outputImage ?? result
            } else {
                sharpened = result
            }

            if presence.sharpenMasking > 0, let mask = edgeSharpenMask(for: result, amount: presence.sharpenMasking / 100) {
                result = blendWithMask(original: result, adjusted: sharpened, mask: mask)
            } else {
                result = sharpened
            }
        }

        return result.cropped(to: image.extent)
    }

    private func edgeSharpenMask(for image: CIImage, amount: Double) -> CIImage? {
        guard amount > 0, let filter = CIFilter(name: "CIEdges") else {
            return nil
        }

        filter.setValue(image, forKey: kCIInputImageKey)
        filter.setValue(1.5, forKey: kCIInputIntensityKey)
        guard let edges = filter.outputImage else {
            return nil
        }

        return edges.applyingFilter("CIColorControls", parameters: [
            kCIInputContrastKey: 1 + amount,
            kCIInputBrightnessKey: -0.05 * amount
        ])
    }

    private func blendWithMask(original: CIImage, adjusted: CIImage, mask: CIImage) -> CIImage {
        guard let filter = CIFilter(name: "CIBlendWithMask") else {
            return adjusted
        }

        filter.setValue(adjusted, forKey: kCIInputImageKey)
        filter.setValue(original, forKey: kCIInputBackgroundImageKey)
        filter.setValue(mask, forKey: kCIInputMaskImageKey)
        return filter.outputImage ?? adjusted
    }

    private func applyGeometry(_ image: CIImage, geometry: GeometryAdjustments) -> CIImage {
        var transform = CGAffineTransform.identity

        if geometry.flipHorizontal {
            transform = transform
                .translatedBy(x: image.extent.width, y: 0)
                .scaledBy(x: -1, y: 1)
        }

        if geometry.flipVertical {
            transform = transform
                .translatedBy(x: 0, y: image.extent.height)
                .scaledBy(x: 1, y: -1)
        }

        if geometry.fineRotateDegrees != 0 {
            let radians = geometry.fineRotateDegrees * .pi / 180
            let centerX = image.extent.midX
            let centerY = image.extent.midY
            transform = transform
                .translatedBy(x: centerX, y: centerY)
                .rotated(by: radians)
                .translatedBy(x: -centerX, y: -centerY)
        }

        var result = transform == .identity ? image : image.transformed(by: transform)

        // While the overlay is up the full frame stays visible so the crop can be edited against it.
        if !geometry.showCropOverlay, geometry.cropRectNormalized != GeometryAdjustments.defaultCropRect {
            let rect = geometry.cropRectNormalized.clampedUnit()
            let extent = result.extent
            let crop = CGRect(
                x: extent.minX + (rect.minX * extent.width),
                y: extent.minY + (rect.minY * extent.height),
                width: rect.width * extent.width,
                height: rect.height * extent.height
            ).integral
            result = result.cropped(to: crop)
        }

        return result
    }
}
