import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import RawComp

// MARK: - Helpers

struct RGB: Equatable {
    var red: Int
    var green: Int
    var blue: Int

    init(_ red: Int, _ green: Int, _ blue: Int) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    func isClose(to other: RGB, tolerance: Int = 3) -> Bool {
        abs(red - other.red) <= tolerance
            && abs(green - other.green) <= tolerance
            && abs(blue - other.blue) <= tolerance
    }
}

/// Builds an sRGB image; `yFromTop == 0` is the visually topmost row.
func makeTestImage(width: Int, height: Int, color: (_ x: Int, _ yFromTop: Int) -> RGB) -> CGImage {
    var bytes: [UInt8] = []
    bytes.reserveCapacity(width * height * 4)
    for y in 0..<height {
        for x in 0..<width {
            let rgb = color(x, y)
            bytes.append(contentsOf: [UInt8(rgb.red), UInt8(rgb.green), UInt8(rgb.blue), 255])
        }
    }
    return CGImage(
        width: width,
        height: height,
        bitsPerComponent: 8,
        bitsPerPixel: 32,
        bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: CGDataProvider(data: Data(bytes) as CFData)!,
        decode: nil,
        shouldInterpolate: false,
        intent: .defaultIntent
    )!
}

/// `CGImage.cropping(to:)` uses a top-left origin, so this reads the pixel a viewer sees at (x, yFromTop).
func pixel(_ image: CGImage, x: Int, yFromTop: Int) -> RGB {
    let tile = image.cropping(to: CGRect(x: x, y: yFromTop, width: 1, height: 1))!
    var bytes = [UInt8](repeating: 0, count: 4)
    bytes.withUnsafeMutableBytes { buffer in
        let context = CGContext(
            data: buffer.baseAddress,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: tile.colorSpace?.model == .rgb ? tile.colorSpace! : CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.draw(tile, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    }
    return RGB(Int(bytes[0]), Int(bytes[1]), Int(bytes[2]))
}

func makeLoadedImage(_ image: CGImage, url: URL? = nil, raw: Bool = false) -> LoadedImage {
    LoadedImage(
        url: url ?? URL(fileURLWithPath: "/tmp/rawcomp-test-\(UUID().uuidString).png"),
        cgImage: image,
        metadata: ImageMetadata(
            fileName: "test.png",
            fileType: "public.png",
            pixelWidth: image.width,
            pixelHeight: image.height,
            fileSizeBytes: nil,
            colorModel: "RGB",
            profileName: nil,
            usesRawPipeline: raw,
            exifFields: []
        ),
        isPreview: false
    )
}

private func render(_ image: CGImage, _ mutate: (inout ComparisonAdjustments) -> Void) async -> CGImage {
    var adjustments = ComparisonAdjustments()
    adjustments.inspector.enabledSections = Set(AdjustmentSectionID.allCases)
    mutate(&adjustments)
    guard let output = await ImageAdjustmentRenderer.shared.render(makeLoadedImage(image), adjustments: adjustments) else {
        Issue.record("Adjustment render returned nil")
        return image
    }
    return output
}

private func analyze(_ image: CGImage, _ mutate: (inout ComparisonAdjustments) -> Void) async -> CGImage {
    var adjustments = ComparisonAdjustments()
    mutate(&adjustments)
    guard let output = await ImageAnalysisRenderer.shared.render(baseCGImage: image, adjustments: adjustments) else {
        Issue.record("Analysis render returned nil")
        return image
    }
    return output
}

private func solid(_ rgb: RGB, width: Int = 64, height: Int = 48) -> CGImage {
    makeTestImage(width: width, height: height) { _, _ in rgb }
}

// MARK: - Monochrome

@Test func monochromeCompareProducesNeutralGray() async throws {
    let output = await render(solid(RGB(200, 90, 40))) { $0.blackAndWhite.monochromeCompare = true }
    let result = pixel(output, x: 30, yFromTop: 20)
    #expect(abs(result.red - result.green) <= 1 && abs(result.green - result.blue) <= 1, "\(result)")
}

@Test func lumaOnlyModeProducesNeutralGrayAndKeepsWhite() async throws {
    let output = await analyze(solid(RGB(200, 90, 40))) { $0.compareMode.mode = .lumaOnly }
    let result = pixel(output, x: 30, yFromTop: 20)
    #expect(abs(result.red - result.green) <= 1 && abs(result.green - result.blue) <= 1, "\(result)")

    let white = await analyze(solid(RGB(255, 255, 255))) { $0.compareMode.mode = .lumaOnly }
    #expect(pixel(white, x: 30, yFromTop: 20).isClose(to: RGB(255, 255, 255), tolerance: 1))
}

// MARK: - Light

@Test func shadowsSliderLeavesHighlightsAlone() async throws {
    let output = await render(solid(RGB(235, 235, 235))) { $0.light.shadows = 40 }
    let result = pixel(output, x: 30, yFromTop: 20)
    #expect(result.isClose(to: RGB(235, 235, 235), tolerance: 6), "\(result)")
}

@Test func highlightsSliderWorksInBothDirections() async throws {
    let source = solid(RGB(215, 215, 215))
    let down = pixel(await render(source) { $0.light.highlights = -80 }, x: 30, yFromTop: 20)
    let up = pixel(await render(source) { $0.light.highlights = 80 }, x: 30, yFromTop: 20)
    #expect(down.red < 212, "\(down)")
    #expect(up.red > 218, "\(up)")
}

@Test func whitesAndBlacksWorkInBothDirections() async throws {
    let bright = solid(RGB(225, 225, 225))
    let whitesUp = pixel(await render(bright) { $0.light.whites = 60 }, x: 30, yFromTop: 20)
    let whitesDown = pixel(await render(bright) { $0.light.whites = -60 }, x: 30, yFromTop: 20)
    #expect(whitesUp.red > 228, "\(whitesUp)")
    #expect(whitesDown.red < 222, "\(whitesDown)")

    let dark = solid(RGB(30, 30, 30))
    let blacksUp = pixel(await render(dark) { $0.light.blacks = 60 }, x: 30, yFromTop: 20)
    let blacksDown = pixel(await render(dark) { $0.light.blacks = -60 }, x: 30, yFromTop: 20)
    #expect(blacksUp.red > 33, "\(blacksUp)")
    #expect(blacksDown.red < 27, "\(blacksDown)")
}

// MARK: - Color

@Test func colorMixerOnlyTouchesItsBandOnNonSquareImages() async throws {
    let source = makeTestImage(width: 240, height: 100) { x, _ in x < 120 ? RGB(200, 40, 40) : RGB(40, 60, 200) }
    let output = await render(source) { $0.color.mixer.red.saturation = -100 }
    let red = pixel(output, x: 40, yFromTop: 50)
    let blue = pixel(output, x: 200, yFromTop: 50)
    #expect(red.red - red.green < 60, "red band should desaturate, got \(red)")
    #expect(blue.isClose(to: RGB(40, 60, 200)), "blue must be untouched, got \(blue)")
}

@Test func redToneCurveOnlyChangesRedChannel() async throws {
    let output = await render(solid(RGB(64, 64, 64))) { $0.toneCurve.redPreset = .strongContrast }
    let result = pixel(output, x: 30, yFromTop: 20)
    #expect(result.red < 55, "\(result)")
    #expect(abs(result.green - 64) <= 2 && abs(result.blue - 64) <= 2, "\(result)")
}

@Test func autoBalanceReducesColorCast() async throws {
    for cast in [RGB(170, 128, 90), RGB(90, 128, 170), RGB(120, 150, 120), RGB(150, 120, 150)] {
        let source = solid(cast)
        let estimate = try #require(ColorBalanceEstimator.estimate(from: source))
        let output = await render(source) {
            $0.color.temperature = estimate.temperature
            $0.color.tint = estimate.tint
        }
        let result = pixel(output, x: 30, yFromTop: 20)
        let before = max(cast.red, cast.green, cast.blue) - min(cast.red, cast.green, cast.blue)
        let after = max(result.red, result.green, result.blue) - min(result.red, result.green, result.blue)
        #expect(after < before, "cast \(cast) -> \(result) with \(estimate)")
    }
}

@Test func autoLightGammaCountersClipping() async throws {
    let blown = makeTestImage(width: 64, height: 64) { x, _ in x < 8 ? RGB(255, 255, 255) : RGB(128, 128, 128) }
    let crushed = makeTestImage(width: 64, height: 64) { x, _ in x < 8 ? RGB(0, 0, 0) : RGB(128, 128, 128) }
    // CIGammaAdjust raises to `gamma`: > 1 darkens, < 1 brightens.
    #expect(try #require(LightToneEstimator.estimate(from: blown)).gamma > 1)
    #expect(try #require(LightToneEstimator.estimate(from: crushed)).gamma < 1)
}

@Test func flatFieldEvensOutIlluminationAndKeepsUniformImages() async throws {
    let uniform = await render(solid(RGB(140, 120, 100))) { $0.optics.flatFieldCorrection = true }
    let uniformPixel = pixel(uniform, x: 30, yFromTop: 20)
    #expect(uniformPixel.isClose(to: RGB(140, 120, 100), tolerance: 4), "\(uniformPixel)")

    let falloff = makeTestImage(width: 400, height: 200) { x, _ in RGB(80 + x / 4, 80 + x / 4, 80 + x / 4) }
    let corrected = await render(falloff) { $0.optics.flatFieldCorrection = true }
    let spread = abs(pixel(corrected, x: 380, yFromTop: 100).red - pixel(corrected, x: 20, yFromTop: 100).red)
    #expect(spread < 40, "spread \(spread), was 90")
}

@Test func cropIsSuspendedWhileItsOverlayIsShown() async throws {
    let crop = CGRect(x: 0, y: 0, width: 0.5, height: 0.5)
    let source = makeTestImage(width: 80, height: 40) { _, y in y < 20 ? RGB(200, 0, 0) : RGB(0, 0, 200) }
    let editing = await render(source) { $0.geometry.cropRectNormalized = crop; $0.geometry.showCropOverlay = true }
    #expect(editing.width == 80 && editing.height == 40)

    let applied = await render(source) { $0.geometry.cropRectNormalized = crop }
    #expect(applied.width == 40 && applied.height == 20)
    // Crop rects measure y from the bottom.
    #expect(pixel(applied, x: 10, yFromTop: 10).blue > 150)
}

// MARK: - Extent

@Test func adjustmentsPreserveImageDimensions() async throws {
    let source = makeTestImage(width: 120, height: 80) { x, y in RGB((x * 2) % 256, (y * 3) % 256, 120) }
    let cases: [(String, (inout ComparisonAdjustments) -> Void)] = [
        ("clarity", { $0.presence.clarity = 60 }),
        ("texture", { $0.presence.texture = 60 }),
        ("sharpen", { $0.presence.sharpenAmount = 100; $0.presence.sharpenMasking = 50 }),
        ("luminanceNR", { $0.noise.luminanceNR = 60 }),
        ("colorNR", { $0.noise.colorNR = 100 }),
        ("distortion+", { $0.optics.distortionAmount = 80 }),
        ("distortion-", { $0.optics.distortionAmount = -80 }),
        ("vignette", { $0.optics.vignettingAmount = 50 }),
        ("flatField", { $0.optics.flatFieldCorrection = true }),
        ("lensProfile", { $0.optics.lensProfileCorrection = true }),
        ("mixer", { $0.color.mixer.red.hue = 30 }),
        ("flip", { $0.geometry.flipHorizontal = true; $0.geometry.flipVertical = true }),
    ]
    for (name, mutate) in cases {
        let output = await render(source, mutate)
        #expect(output.width == 120 && output.height == 80, "\(name): \(output.width)x\(output.height)")
    }
    for mode in [CompareMode.edgeMap, .clippingOverlay, .falseColor, .noiseEmphasis] {
        let output = await analyze(source) { $0.compareMode.mode = mode }
        #expect(output.width == 120 && output.height == 80, "\(mode): \(output.width)x\(output.height)")
    }
}

// MARK: - Noise sliders

@Test func everyNoiseSliderAffectsTheRender() async throws {
    let source = makeTestImage(width: 96, height: 96) { x, y in
        (x + y).isMultiple(of: 2) ? RGB(150, 110, 90) : RGB(100, 130, 160)
    }
    func bytes(_ mutate: (inout ComparisonAdjustments) -> Void) async -> Data {
        await render(source, mutate).dataProvider!.data! as Data
    }
    let luma = await bytes { $0.noise.luminanceNR = 50 }
    let lumaContrast = await bytes { $0.noise.luminanceNR = 50; $0.noise.luminanceContrast = 100 }
    #expect(luma != lumaContrast)

    let color = await bytes { $0.noise.colorNR = 50 }
    let colorDetail = await bytes { $0.noise.colorNR = 50; $0.noise.colorDetail = 100 }
    let colorSmoothness = await bytes { $0.noise.colorNR = 50; $0.noise.colorSmoothness = 100 }
    #expect(color != colorDetail)
    #expect(color != colorSmoothness)
}

@Test func defringeSlidersTargetTheirOwnHue() async throws {
    let source = makeTestImage(width: 120, height: 60) { x, _ in x < 60 ? RGB(150, 50, 220) : RGB(40, 190, 40) }
    let output = await render(source) { $0.noise.defringePurple = 100 }
    #expect(pixel(output, x: 90, yFromTop: 30).isClose(to: RGB(40, 190, 40), tolerance: 4))
    let purple = pixel(output, x: 30, yFromTop: 30)
    #expect(purple.blue - purple.green < 130, "\(purple)")
}

// MARK: - Analysis modes

@Test func clippingOverlayOnlyMarksClippedPixels() async throws {
    for level in [20, 60, 128, 200, 240] {
        let source = solid(RGB(level, level, level))
        let output = await analyze(source) { $0.compareMode.mode = .clippingOverlay }
        let result = pixel(output, x: 30, yFromTop: 20)
        #expect(result.isClose(to: RGB(level, level, level)), "gray \(level) -> \(result)")
    }
    let white = pixel(await analyze(solid(RGB(255, 255, 255))) { $0.compareMode.mode = .clippingOverlay }, x: 30, yFromTop: 20)
    #expect(white.red > white.blue + 30, "\(white)")
    let singleChannel = pixel(await analyze(solid(RGB(120, 120, 255))) { $0.compareMode.mode = .clippingOverlay }, x: 30, yFromTop: 20)
    #expect(singleChannel.red > 150, "single clipped channel should be flagged: \(singleChannel)")
    let black = pixel(await analyze(solid(RGB(0, 0, 0))) { $0.compareMode.mode = .clippingOverlay }, x: 30, yFromTop: 20)
    #expect(black.blue > black.red + 30, "\(black)")
}

private func twoPane(_ left: RGB, _ right: RGB, _ settings: CompareModeSettings) async -> RGB {
    let output = await TwoPaneAnalysisRenderer.shared.render(
        leftImage: solid(left), rightImage: solid(right), mode: settings.mode, settings: settings
    )!
    return pixel(output, x: 30, yFromTop: 20)
}

@Test func analysisGainAmplifiesDifferences() async throws {
    for mode in [CompareMode.absoluteDifference, .deltaE] {
        let base = RGB(120, 120, 120)
        let near = RGB(128, 124, 120)
        let identical = await twoPane(base, base, CompareModeSettings(mode: mode, analysisGain: 2))
        let normal = await twoPane(base, near, CompareModeSettings(mode: mode, analysisGain: 1))
        let amplified = await twoPane(base, near, CompareModeSettings(mode: mode, analysisGain: 2))
        #expect(identical.isClose(to: RGB(0, 0, 0), tolerance: 1), "\(mode) \(identical)")
        #expect(normal.red > 0 && normal.red < 250, "\(mode) \(normal)")
        #expect(amplified.red > normal.red, "\(mode) \(normal) -> \(amplified)")
    }
}

@Test func deltaEModeKeepsLargeAndSmallDifferencesDistinct() async throws {
    let settings = CompareModeSettings(mode: .deltaE)
    let small = await twoPane(RGB(120, 120, 120), RGB(126, 120, 120), settings)
    let large = await twoPane(RGB(120, 120, 120), RGB(150, 120, 120), settings)
    #expect(large.red > small.red + 20, "small \(small) large \(large)")
}

@Test func wipeShowsLeftPaneOnTheLeft() async throws {
    let output = await TwoPaneAnalysisRenderer.shared.render(
        leftImage: solid(RGB(200, 0, 0)),
        rightImage: solid(RGB(0, 0, 200)),
        mode: .wipe,
        settings: CompareModeSettings(mode: .wipe, wipePosition: 0.5)
    )!
    #expect(pixel(output, x: 4, yFromTop: 20).red > 150)
    #expect(pixel(output, x: 60, yFromTop: 20).blue > 150)
}

// MARK: - Decode

private func writeImage(_ image: CGImage, properties: [CFString: Any], type: UTType = .jpeg) throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("rawcomp-\(UUID().uuidString).\(type.preferredFilenameExtension!)")
    let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
    CGImageDestinationAddImage(destination, image, properties as CFDictionary)
    #expect(CGImageDestinationFinalize(destination))
    return url
}

@Test func decodeHonorsExifOrientation() async throws {
    // Stored landscape with a red left half. Each case lists where red lands once upright.
    let stored = makeTestImage(width: 80, height: 40) { x, _ in x < 40 ? RGB(220, 20, 20) : RGB(20, 20, 220) }
    let cases: [(orientation: Int, size: (Int, Int), red: (Int, Int), blue: (Int, Int))] = [
        (1, (80, 40), (10, 20), (70, 20)),
        (2, (80, 40), (70, 20), (10, 20)),
        (3, (80, 40), (70, 20), (10, 20)),
        (5, (40, 80), (20, 10), (20, 70)),
        (6, (40, 80), (20, 10), (20, 70)),
        (7, (40, 80), (20, 70), (20, 10)),
        (8, (40, 80), (20, 70), (20, 10)),
    ]
    for entry in cases {
        let url = try writeImage(stored, properties: [kCGImagePropertyOrientation: entry.orientation])
        defer { try? FileManager.default.removeItem(at: url) }
        let loaded = try await ImageLoader.shared.loadImage(from: url)
        #expect(loaded.cgImage.width == entry.size.0 && loaded.cgImage.height == entry.size.1, "orientation \(entry.orientation)")
        #expect(loaded.metadata.pixelWidth == entry.size.0 && loaded.metadata.pixelHeight == entry.size.1)
        guard loaded.cgImage.width == entry.size.0 else { continue }
        #expect(pixel(loaded.cgImage, x: entry.red.0, yFromTop: entry.red.1).red > 150, "orientation \(entry.orientation)")
        #expect(pixel(loaded.cgImage, x: entry.blue.0, yFromTop: entry.blue.1).blue > 150, "orientation \(entry.orientation)")
    }
}

@Test func gpsCoordinatesKeepTheirHemisphere() async throws {
    let url = try writeImage(solid(RGB(100, 100, 100)), properties: [
        kCGImagePropertyGPSDictionary: [
            kCGImagePropertyGPSLatitude: 33.5,
            kCGImagePropertyGPSLatitudeRef: "S",
            kCGImagePropertyGPSLongitude: 70.25,
            kCGImagePropertyGPSLongitudeRef: "W",
        ] as [CFString: Any],
    ])
    defer { try? FileManager.default.removeItem(at: url) }
    let fields = try await ImageLoader.shared.loadImage(from: url).metadata.exifFields
    #expect(fields.first { $0.id == "gps_latitude" }?.overlayValue == "-33.5 deg")
    #expect(fields.first { $0.id == "gps_longitude" }?.overlayValue == "-70.25 deg")
}

@Test func exposureTimesNearOneSecondAreNotRoundedToFractions() async throws {
    func text(_ seconds: Double) -> String? {
        ExifMetadataFormatter.formatValue(NSNumber(value: seconds), id: "exposure_time", style: .english)
    }
    #expect(text(0.004) == "1/250 s")
    #expect(text(0.5) == "1/2 s")
    #expect(text(0.8) == "0.8 s")
    #expect(text(0.6) == "0.6 s")
    #expect(text(2) == "2 s")
    #expect(ExifMetadataFormatter.formatValue(NSNumber(value: Double.infinity), id: "iso") != nil)
}

// MARK: - Export

@Test func exportGridKeepsPaneReadingOrder() async throws {
    let colors = [RGB(200, 0, 0), RGB(0, 200, 0), RGB(0, 0, 200), RGB(200, 200, 0)]
    let panes = colors.map {
        ComparisonExportRenderer.Pane(title: "", topInfoLines: [], image: solid($0, width: 40, height: 40), exifSummary: nil)
    }
    for canvas in [CGSize(width: 200, height: 200), nil] {
        let output = try #require(ComparisonExportRenderer.renderGrid(
            panes: panes, columns: 2, canvasSize: canvas, spacing: 0, includeLabels: false
        ))
        let q = output.width / 4
        let points = [(q, q), (3 * q, q), (q, 3 * q), (3 * q, 3 * q)]
        for (color, point) in zip(colors, points) {
            #expect(pixel(output, x: point.0, yFromTop: point.1).isClose(to: color, tolerance: 12), "\(point)")
        }
    }
}

@Test func exportCropsTheRegionVisibleOnScreen() async throws {
    // visibleRectNormalized comes from a flipped document view: y == 0 is the top.
    let source = makeTestImage(width: 40, height: 40) { _, y in y < 20 ? RGB(200, 0, 0) : RGB(0, 0, 200) }
    var viewport = ViewportState()
    viewport.visibleRectNormalized = CGRect(x: 0, y: 0, width: 1, height: 0.5)
    let output = try #require(ComparisonExportViewportRenderer.renderVisibleImage(source, viewport: viewport))
    #expect(output.height == 20)
    #expect(pixel(output, x: 10, yFromTop: 10).red > 150)
}

@Test func exportRotatesClockwiseLikeTheCanvas() async throws {
    let source = makeTestImage(width: 40, height: 20) { x, _ in x < 20 ? RGB(200, 0, 0) : RGB(0, 0, 200) }
    var viewport = ViewportState()
    viewport.rotationQuarterTurns = 1
    let output = try #require(ComparisonExportViewportRenderer.renderVisibleImage(source, viewport: viewport))
    #expect(output.width == 20 && output.height == 40)
    #expect(pixel(output, x: 10, yFromTop: 5).red > 150, "left edge must end up on top after a clockwise turn")
}
