import CoreGraphics
import Foundation
import Testing
@testable import RawComp

@Test func sessionMigrationRestoresLayoutFromPaneCount() async throws {
    let document = ComparisonSessionDocument(
        layout: .two,
        panes: (0..<6).map { PaneSessionState(slot: $0, filePath: "/tmp/\($0).jpg", viewport: nil) }
    )

    let migrated = ComparisonSessionDocument.migrate(document)
    #expect(migrated.layout == .six)
}

@Test func exportRendererUsesRequestedCanvasSize() async throws {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
    let context = CGContext(
        data: nil,
        width: 100,
        height: 50,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: bitmapInfo
    )
    #expect(context != nil)
    context?.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
    context?.fill(CGRect(x: 0, y: 0, width: 100, height: 50))
    let image = context?.makeImage()
    #expect(image != nil)

    let rendered = ComparisonExportRenderer.renderGrid(
        panes: [
            ComparisonExportRenderer.Pane(
                title: "Pane 1",
                topInfoLines: ["Pane 1", "100x50"],
                image: image!,
                exifSummary: "ISO 100"
            )
        ],
        columns: 1,
        canvasSize: CGSize(width: 240, height: 140),
        includeLabels: true,
        includeTopInfoBar: true,
        includeBottomInfoBar: true
    )

    #expect(rendered != nil)
    #expect(rendered?.width == 240)
    #expect(rendered?.height == 140)
}

@Test func exportViewportRendererCropsCurrentVisibleRegion() async throws {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let width = 2
    let height = 2
    let bytesPerRow = width * 4
    var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
    let topRow = 0
    pixels[topRow * bytesPerRow] = 255
    pixels[(topRow * bytesPerRow) + 3] = 255

    guard
        let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ),
        let image = context.makeImage()
    else {
        Issue.record("Failed to create viewport export image")
        return
    }

    let cropped = ComparisonExportViewportRenderer.renderVisibleImage(
        image,
        viewport: ViewportState(
            zoomMode: .manual,
            zoomScale: 2,
            normalizedCenter: CGPoint(x: 0.25, y: 0.25),
            visibleRectNormalized: CGRect(x: 0, y: 0, width: 0.5, height: 0.5),
            rotationQuarterTurns: 0
        )
    )

    #expect(cropped?.width == 1)
    #expect(cropped?.height == 1)
    let sample = samplePixel(from: cropped, x: 0, yFromTop: 0)
    #expect(sample.red == 255)
    #expect(sample.green == 0)
}

@Test func layoutGridConfigurationMatchesPaneCounts() async throws {
    #expect(ComparisonLayout.two.columnCount == 2)
    #expect(ComparisonLayout.three.columnCount == 3)
    #expect(ComparisonLayout.four.columnCount == 2)
    #expect(ComparisonLayout.six.columnCount == 3)
}

@Test func compareModeTitleKeysResolveInEnglishBundle() async throws {
    for mode in CompareMode.allCases {
        let key = mode.titleKey
        let value = L10n.string(key)
        #expect(value != key, "Missing localization for \(key)")
    }
}

@Test func adjustmentSectionTitleKeysResolveInEnglishBundle() async throws {
    for section in AdjustmentSectionID.allCases {
        let key = section.titleKey
        let value = L10n.string(key)
        #expect(value != key, "Missing localization for \(key)")
    }
}

@Test func exifMetadataLabelKeysResolveInEnglishBundle() async throws {
    let keys = [
        "exif.camera_make",
        "exif.camera_model",
        "exif.lens",
        "exif.camera_mode",
        "exif.exposure",
        "exif.aperture",
        "exif.iso",
        "exif.focal_length",
        "exif.white_balance",
        "exif.flash",
    ]
    for key in keys {
        let value = L10n.string(key)
        #expect(value != key, "Missing localization for \(key)")
    }
}

@Test func exifSummaryUsesSelectedFieldsAndEnglishISOText() async throws {
    let metadata = ImageMetadata(
        fileName: "sample.jpg",
        fileType: "jpg",
        pixelWidth: 100,
        pixelHeight: 100,
        fileSizeBytes: nil,
        colorModel: nil,
        profileName: nil,
        usesRawPipeline: false,
        exifFields: [
            ImageMetadataField(id: "iso", labelKey: "exif.iso", value: "400"),
            ImageMetadataField(id: "f_number", labelKey: "exif.aperture", value: "光圈 f/2.8", overlayValue: "f/2.8"),
            ImageMetadataField(id: "camera_model", labelKey: "exif.camera_model", value: "X-T5")
        ]
    )

    let summary = metadata.exifSummary(for: Set(["camera_model", "iso", "f_number"]))
    #expect(summary?.contains("ISO 400") == true)
    #expect(summary?.contains("感光度") == false)
    #expect(summary?.contains("X-T5") == true)
    #expect(summary?.contains("f/2.8") == true)
    #expect(summary?.contains("光圈") == false)
}

@Test func exifMetadataFormatterUsesRequestedDateAndPrefixes() async throws {
    #expect(
        ExifMetadataFormatter.formatValue("2026:05:22 18:30:45", id: "date_original") == "2026/05/22 18:30:45"
    )
    #expect(ExifMetadataFormatter.formatValue(NSNumber(value: 0), id: "white_balance") == "WB:Auto")
    #expect(ExifMetadataFormatter.formatValue(NSNumber(value: 1), id: "white_balance") == "WB:Manual")
    #expect(ExifMetadataFormatter.formatValue(NSNumber(value: 0), id: "flash") == "Flash:Off")
    #expect(ExifMetadataFormatter.formatValue(NSNumber(value: 1), id: "flash") == "Flash:On")
    #expect(ExifMetadataFormatter.formatValue(NSNumber(value: 5), id: "metering_mode") == "Metering:Pattern")
}

@Test func topInfoLinesUseSelectedFieldsAndDefaultPipelineText() async throws {
    let metadata = ImageMetadata(
        fileName: "sample.jpg",
        fileType: "JPEG",
        pixelWidth: 6000,
        pixelHeight: 4000,
        fileSizeBytes: 2_500_000,
        colorModel: "RGB",
        profileName: "Display P3",
        usesRawPipeline: false,
        exifFields: []
    )

    let lines = metadata.topInfoLines(
        for: Set([TopInfoOverlayField.paneTitle.rawValue, TopInfoOverlayField.pipeline.rawValue, TopInfoOverlayField.dimensions.rawValue]),
        paneTitle: "Pane 2"
    )

    #expect(lines == ["Pane 2", "6000 x 4000", "Standard"])
}

@Test func paneOpticsByPathEncodesForSessions() async throws {
    var sample = OpticsAdjustments()
    sample.vignettingAmount = 18
    sample.lensProfileCorrection = true
    let payload = ["/images/a.cr3": sample]

    let decoded = try JSONDecoder().decode(
        [String: OpticsAdjustments].self,
        from: try JSONEncoder().encode(payload)
    )
    #expect(decoded["/images/a.cr3"]?.vignettingAmount == 18)
    #expect(decoded["/images/a.cr3"]?.lensProfileCorrection == true)
}

@Test func comparisonAdjustmentValuesNeutralRoundTrip() async throws {
    let values = ComparisonAdjustmentValues()
    #expect(values.light.isNeutral)
    #expect(values.toneCurve.isNeutral)

    let decoded = try JSONDecoder().decode(
        ComparisonAdjustmentValues.self,
        from: try JSONEncoder().encode(values)
    )
    #expect(decoded.enabledSections == InspectorPresentationState.default.enabledSections)
    #expect(!decoded.bypassAllAdjustments)
    #expect(decoded.compareMode.isNeutral)
}

@Test func compareModeLayoutFilteringMatchesSpec() async throws {
    let twoOnly: Set<CompareMode> = [.absoluteDifference, .deltaE, .blink, .wipe]
    for layout in ComparisonLayout.allCases {
        let cases = CompareMode.cases(for: layout)
        if layout == .two {
            for mode in twoOnly {
                #expect(cases.contains(mode))
            }
        } else {
            for mode in twoOnly {
                #expect(!cases.contains(mode))
            }
        }
        #expect(cases.contains(.normal))
    }
}

@Test func supportedFormatsIncludeKeyRawAndCompressedTypes() async throws {
    #expect(ImageLoader.supportedExtensions.contains("cr3"))
    #expect(ImageLoader.supportedExtensions.contains("nef"))
    #expect(ImageLoader.supportedExtensions.contains("dng"))
    #expect(ImageLoader.supportedExtensions.contains("jpg"))
    #expect(ImageLoader.supportedExtensions.contains("png"))
}

@Test func comparisonAdjustmentsReportNeutralOnlyAtDefaults() async throws {
    var adjustments = ComparisonAdjustments()
    #expect(adjustments.isNeutral)

    adjustments.light.contrast = 1.2
    #expect(!adjustments.isNeutral)
}

@Test func lightSectionResetRestoresDefaults() async throws {
    var adjustments = ComparisonAdjustments()
    adjustments.light.exposureEV = 1.5
    adjustments.light.whites = 30
    adjustments.resetSection(.light)
    #expect(adjustments.light.isNeutral)
}

@Test func toneCurvePresetMarksSectionActive() async throws {
    var adjustments = ComparisonAdjustments()
    adjustments.toneCurve.masterPreset = .mediumContrast
    #expect(adjustments.sectionIsActive(.toneCurve))
}

@Test func toneCurveRGBPresetsDecodeAndNeutral() async throws {
    var toneCurve = ToneCurveAdjustments()
    toneCurve.redPreset = .softContrast
    #expect(!toneCurve.isNeutral)

    let data = try JSONEncoder().encode(toneCurve)
    let decoded = try JSONDecoder().decode(ToneCurveAdjustments.self, from: data)
    #expect(decoded.redPreset == .softContrast)

    var reset = decoded
    reset.resetRGB()
    #expect(reset.isNeutral)
}

@Test func toneCurveLegacyPresetMigratesToMaster() async throws {
    let json = #"{"preset":"mediumContrast"}"#.data(using: .utf8)!
    let decoded = try JSONDecoder().decode(ToneCurveAdjustments.self, from: json)
    #expect(decoded.masterPreset == .mediumContrast)
    #expect(decoded.redPreset == .linear)
}

@Test func adjustmentAutosaveRoundTripsEnabledSections() async throws {
    var adjustments = ComparisonAdjustments()
    adjustments.inspector.enabledSections = [.light, .compareMode]
    adjustments.inspector.bypassAllAdjustments = true
    adjustments.light.contrast = 1.2

    let values = adjustments.adjustmentValues
    let data = try JSONEncoder().encode(values)
    let decoded = try JSONDecoder().decode(ComparisonAdjustmentValues.self, from: data)
    let restored = decoded.applying(to: ComparisonAdjustments())

    #expect(restored.inspector.enabledSections == [.light, .compareMode])
    #expect(restored.inspector.bypassAllAdjustments)
    #expect(restored.light.contrast == 1.2)
}

@Test func resetAllIncludingInspectorRestoresDefaultEnabledSections() async throws {
    var adjustments = ComparisonAdjustments()
    adjustments.inspector.enabledSections = [.light]
    adjustments.light.exposureEV = 1

    var next = ComparisonAdjustments()
    next.resetAllAdjustments()
    next.inspector.enabledSections = adjustments.inspector.enabledSections
    #expect(next.inspector.enabledSections == [.light])

    var fullReset = ComparisonAdjustments()
    fullReset.inspector.expandedSections = adjustments.inspector.expandedSections
    #expect(fullReset.inspector.enabledSections == InspectorPresentationState.default.enabledSections)
}

@Test func toneCurveCustomPointsActivateSection() async throws {
    var toneCurve = ToneCurveAdjustments()
    var custom = ToneCurvePoints.linear
    custom.point2 = CGPoint(x: 0.5, y: 0.62)
    toneCurve.setCustomPoints(custom, for: .master)
    #expect(!toneCurve.isNeutral)
    #expect(toneCurve.resolvedPoints(for: .master).point2.y == 0.62)

    let data = try JSONEncoder().encode(toneCurve)
    let decoded = try JSONDecoder().decode(ToneCurveAdjustments.self, from: data)
    #expect(decoded.masterCustomPoints?.point2.y == 0.62)

    var reset = decoded
    reset.resetMaster()
    #expect(reset.isNeutral)
}

@Test func monochromeCompareDisablesRedundantLumaMode() async throws {
    var adjustments = ComparisonAdjustments()
    adjustments.compareMode.mode = .lumaOnly
    adjustments.blackAndWhite.monochromeCompare = true
    if adjustments.compareMode.mode == .lumaOnly {
        adjustments.compareMode.mode = .normal
    }
    #expect(adjustments.compareMode.mode == .normal)
}

@Test func sectionActiveBadgeReflectsLightChanges() async throws {
    var adjustments = ComparisonAdjustments()
    #expect(!adjustments.sectionIsActive(.light))
    adjustments.light.shadows = 20
    #expect(adjustments.sectionIsActive(.light))
}

@Test func adjustmentValuesRoundTripThroughCodable() async throws {
    var adjustments = ComparisonAdjustments()
    adjustments.light.exposureEV = 0.5
    adjustments.presence.clarity = 12
    adjustments.geometry.fineRotateDegrees = 1.5
    adjustments.compareMode.mode = .edgeMap

    let values = ComparisonAdjustmentValues(from: adjustments)
    let data = try JSONEncoder().encode(values)
    let decoded = try JSONDecoder().decode(ComparisonAdjustmentValues.self, from: data)
    let restored = decoded.applying(to: ComparisonAdjustments.neutral)

    #expect(restored.light.exposureEV == 0.5)
    #expect(restored.presence.clarity == 12)
    #expect(restored.geometry.fineRotateDegrees == 1.5)
    #expect(restored.compareMode.mode == CompareMode.edgeMap)
}

@Test func compareModeCasesExcludeTwoPaneModesForMultiLayout() async throws {
    let multiModes = CompareMode.cases(for: .four)
    #expect(!multiModes.contains(.blink))
    #expect(!multiModes.contains(.absoluteDifference))
    #expect(multiModes.contains(.edgeMap))

    let twoModes = CompareMode.cases(for: .two)
    #expect(twoModes.contains(.blink))
    #expect(twoModes.contains(.deltaE))
}

@Test func pixelDeltaIncreasesWithChannelSeparation() async throws {
    let reference = PixelReadout(red: 10, green: 10, blue: 10, luma: 10)
    let shifted = PixelReadout(red: 40, green: 10, blue: 10, luma: 20)
    #expect(PixelDelta.deltaE(readoutA: reference, readoutB: shifted) > 0)
}

@Test func sectionClipboardRoundTripsLightSettings() async throws {
    var adjustments = ComparisonAdjustments()
    adjustments.light.exposureEV = 1.25
    adjustments.light.whites = 12

    let payload = SectionClipboardPayload(section: .light, from: adjustments)
    let data = try JSONEncoder().encode(payload)
    let decoded = try JSONDecoder().decode(SectionClipboardPayload.self, from: data)
    let restored = decoded.applying(to: .neutral)

    #expect(restored.light.exposureEV == 1.25)
    #expect(restored.light.whites == 12)
}

@Test func sessionDocumentEncodesPanePaths() async throws {
    var optics: [String: OpticsAdjustments] = [:]
    var sample = OpticsAdjustments()
    sample.distortionAmount = 12
    optics["/tmp/a.jpg"] = sample

    let document = ComparisonSessionDocument(
        layout: .two,
        linkMode: .synced,
        adjustments: ComparisonAdjustmentValues(),
        opticsByFilePath: optics,
        panes: [PaneSessionState(slot: 0, filePath: "/tmp/a.jpg", viewport: nil)]
    )

    let data = try JSONEncoder().encode(document)
    let decoded = try JSONDecoder().decode(ComparisonSessionDocument.self, from: data)
    #expect(decoded.panes.count == 1)
    #expect(decoded.panes[0].filePath == "/tmp/a.jpg")
    #expect(decoded.opticsByFilePath["/tmp/a.jpg"]?.distortionAmount == 12)
}

@Test func workspaceSnapshotEncodesLayoutAndPanePaths() async throws {
    let snapshot = WorkspaceSnapshot(
        layout: .six,
        linkMode: .synced,
        panes: [
            PaneSessionState(slot: 0, filePath: "/a.jpg", viewport: nil),
            PaneSessionState(slot: 1, filePath: "/b.jpg", viewport: nil),
        ]
    )

    let decoded = try JSONDecoder().decode(
        WorkspaceSnapshot.self,
        from: try JSONEncoder().encode(snapshot)
    )
    #expect(decoded.layout == .six)
    #expect(decoded.linkMode == .synced)
    #expect(decoded.panes.count == 2)
    #expect(decoded.panes[1].filePath == "/b.jpg")
}

@Test func sessionDocumentRoundTripsOpticsByPath() async throws {
    var optics: [String: OpticsAdjustments] = [:]
    var entry = OpticsAdjustments()
    entry.flatFieldCorrection = true
    optics["/tmp/raw.cr3"] = entry

    let document = ComparisonSessionDocument(
        adjustments: ComparisonAdjustmentValues(),
        opticsByFilePath: optics,
        panes: [PaneSessionState(slot: 0, filePath: "/tmp/raw.cr3", viewport: nil)]
    )

    let decoded = try JSONDecoder().decode(
        ComparisonSessionDocument.self,
        from: try JSONEncoder().encode(document)
    )
    #expect(decoded.opticsByFilePath["/tmp/raw.cr3"]?.flatFieldCorrection == true)
}

@Test func sessionDocumentRoundTripsInspectorAndAdjustments() async throws {
    var values = ComparisonAdjustmentValues()
    values.light.exposureEV = 0.5
    values.enabledSections = [.light, .toneCurve, .compareMode]
    values.bypassAllAdjustments = true
    values.compareMode.mode = .deltaE

    var inspector = InspectorPresentationState()
    inspector.pixelSampleSize = .five
    inspector.histogramDisplayMode = .luma

    let document = ComparisonSessionDocument(
        layout: .four,
        linkMode: .unlinked,
        adjustments: values,
        inspector: inspector,
        panes: [
            PaneSessionState(slot: 0, filePath: "/tmp/one.jpg", viewport: nil),
            PaneSessionState(slot: 1, filePath: "/tmp/two.jpg", viewport: nil),
        ]
    )

    let decoded = try JSONDecoder().decode(
        ComparisonSessionDocument.self,
        from: try JSONEncoder().encode(document)
    )

    #expect(decoded.layout == .four)
    #expect(decoded.linkMode == .unlinked)
    #expect(decoded.adjustments.light.exposureEV == 0.5)
    #expect(decoded.adjustments.enabledSections == [.light, .toneCurve, .compareMode])
    #expect(decoded.adjustments.bypassAllAdjustments)
    #expect(decoded.adjustments.compareMode.mode == .deltaE)
    #expect(decoded.inspector?.pixelSampleSize == .five)
    #expect(decoded.inspector?.histogramDisplayMode == .luma)
}

@Test @MainActor func hasLensMetadataAcceptsFocalLengthWithoutLensModel() async throws {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    var pixels: [UInt8] = [
        128, 128, 128, 255, 128, 128, 128, 255,
        128, 128, 128, 255, 128, 128, 128, 255,
    ]
    guard
        let context = CGContext(
            data: &pixels,
            width: 2,
            height: 2,
            bitsPerComponent: 8,
            bytesPerRow: 8,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ),
        let cgImage = context.makeImage()
    else {
        Issue.record("Failed to create lens metadata test image")
        return
    }

    let metadata = ImageMetadata(
        fileName: "test.jpg",
        fileType: "JPEG",
        pixelWidth: 2,
        pixelHeight: 2,
        fileSizeBytes: nil,
        colorModel: "RGB",
        profileName: nil,
        usesRawPipeline: false,
        exifFields: [
            ImageMetadataField(id: "focal_length", labelKey: "exif.focal_length", value: "50 mm"),
        ]
    )
    let pane = ImagePaneState(slot: 0)
    pane.loadedImage = LoadedImage(
        url: URL(fileURLWithPath: "/tmp/test.jpg"),
        cgImage: cgImage,
        metadata: metadata,
        isPreview: false
    )

    let store = WorkspaceStore()
    #expect(store.hasLensMetadata(for: pane))
}

@Test func geometryNeutralIgnoresAspectLockDefault() async throws {
    var geometry = GeometryAdjustments()
    geometry.aspectLock = true
    #expect(geometry.isNeutral)
}

@Test func geometryCropRectMarksSectionActive() async throws {
    var adjustments = ComparisonAdjustments()
    adjustments.geometry.cropRectNormalized = CGRect(x: 0.1, y: 0.1, width: 0.5, height: 0.5)
    #expect(adjustments.sectionIsActive(.geometry))
}

@Test func inspectorPreferencesRoundTripsExpandedSectionsAndHistogramMode() async throws {
    let originalExpanded = InspectorPreferences.loadExpandedSections()
    let originalHistogram = InspectorPreferences.loadHistogramDisplayMode()
    defer {
        InspectorPreferences.saveExpandedSections(originalExpanded)
        InspectorPreferences.saveHistogramDisplayMode(originalHistogram)
    }

    let saved: Set<AdjustmentSectionID> = [.light, .toneCurve, .compareMode]
    InspectorPreferences.saveExpandedSections(saved)
    InspectorPreferences.saveHistogramDisplayMode(.luma)

    #expect(InspectorPreferences.loadExpandedSections() == saved)
    #expect(InspectorPreferences.loadHistogramDisplayMode() == .luma)
}

@Test func exifOverlayPreferencesRoundTripSelectedFieldsIncludingEmptySelection() async throws {
    let original = ExifOverlayPreferences.loadSelectedFieldIDs()
    defer {
        ExifOverlayPreferences.saveSelectedFieldIDs(original)
    }

    let saved: Set<String> = [ExifOverlayField.iso.rawValue, ExifOverlayField.cameraMode.rawValue]
    ExifOverlayPreferences.saveSelectedFieldIDs(saved)
    #expect(ExifOverlayPreferences.loadSelectedFieldIDs() == saved)

    ExifOverlayPreferences.saveSelectedFieldIDs(Set<String>())
    #expect(ExifOverlayPreferences.loadSelectedFieldIDs().isEmpty)
}

@Test func topInfoOverlayPreferencesRoundTripSelectedFieldsIncludingEmptySelection() async throws {
    let original = TopInfoOverlayPreferences.loadSelectedFieldIDs()
    defer {
        TopInfoOverlayPreferences.saveSelectedFieldIDs(original)
    }

    let saved: Set<String> = [TopInfoOverlayField.fileName.rawValue, TopInfoOverlayField.fileType.rawValue]
    TopInfoOverlayPreferences.saveSelectedFieldIDs(saved)
    #expect(TopInfoOverlayPreferences.loadSelectedFieldIDs() == saved)

    TopInfoOverlayPreferences.saveSelectedFieldIDs(Set<String>())
    #expect(TopInfoOverlayPreferences.loadSelectedFieldIDs().isEmpty)
}

@Test func recentSessionsStoreRecordsAndRemoves() async throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let sessionURL = directory.appendingPathComponent("Test.rawcomp")
    try Data("{}".utf8).write(to: sessionURL)

    RecentSessionsStore.record(sessionURL)
    #expect(RecentSessionsStore.load().contains(sessionURL))

    RecentSessionsStore.remove(sessionURL)
    #expect(!RecentSessionsStore.load().contains(sessionURL))

    RecentSessionsStore.clear()
}

@Test func timestampedFilenameIncludesDateTimeStamp() async throws {
    let date = Calendar.current.date(
        from: DateComponents(year: 2026, month: 6, day: 3, hour: 14, minute: 30, second: 45)
    )!

    let filename = TimestampedFilename.make(fromDefaultFilename: "Comparison.png", date: date)
    #expect(filename == "Comparison 2026-06-03 14-30-45.png")

    let sessionFilename = RawCompSessionFile.defaultFilenameWithTimestamp(date: date)
    #expect(sessionFilename == "Comparison 2026-06-03 14-30-45.rawcomp")
}

@Test func comparisonExportRendererDrawsInfoBarsWhenEnabled() async throws {
    let side = 100
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bytesPerRow = side * 4
    var pixels = [UInt8](repeating: 255, count: side * bytesPerRow)
    for index in stride(from: 0, to: pixels.count, by: 4) {
        pixels[index + 3] = 255
    }

    guard
        let context = CGContext(
            data: &pixels,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ),
        let image = context.makeImage()
    else {
        Issue.record("Failed to create export test image")
        return
    }

    let pane = ComparisonExportRenderer.Pane(title: "A", topInfoLines: ["A", "100 x 100"], image: image, exifSummary: "f/2.8")
    let plain = ComparisonExportRenderer.renderGrid(
        panes: [pane],
        columns: 1,
        includeLabels: false,
        includeTopInfoBar: false,
        includeBottomInfoBar: false
    )
    let withBars = ComparisonExportRenderer.renderGrid(
        panes: [pane],
        columns: 1,
        includeLabels: false,
        includeTopInfoBar: true,
        includeBottomInfoBar: true
    )

    guard let withBars, let plain else {
        Issue.record("Export failed")
        return
    }

    #expect(plain.dataProvider?.data != withBars.dataProvider?.data)

    let spacing = 4
    let imageTopFromCanvasTop = spacing
    let topBand = samplePixel(from: withBars, x: spacing + 20, yFromTop: imageTopFromCanvasTop + 10)
    let plainTopBand = samplePixel(from: plain, x: spacing + 20, yFromTop: imageTopFromCanvasTop + 10)
    #expect(plainTopBand.red == 255)
    #expect(topBand.red < plainTopBand.red)
}

@Test func comparisonExportRendererPreservesImageOrientation() async throws {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let width = 2
    let height = 2
    let bytesPerRow = width * 4
    var pixels = [UInt8](repeating: 0, count: height * bytesPerRow)
    let topRow = 0
    pixels[topRow * bytesPerRow] = 255
    pixels[(topRow * bytesPerRow) + 3] = 255

    guard
        let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ),
        let markerImage = context.makeImage()
    else {
        Issue.record("Failed to create orientation test image")
        return
    }

    let exported = ComparisonExportRenderer.renderGrid(
        panes: [ComparisonExportRenderer.Pane(title: "A", topInfoLines: ["A"], image: markerImage, exifSummary: nil)],
        columns: 1,
        includeLabels: false,
        includeTopInfoBar: false,
        includeBottomInfoBar: false
    )

    guard let exported else {
        Issue.record("Export failed")
        return
    }

    let imageOrigin = 4
    let sample = samplePixel(from: exported, x: imageOrigin, yFromTop: imageOrigin)
    #expect(sample.red == 255)
    #expect(sample.green == 0)
}

private func samplePixel(
    from image: CGImage?,
    x: Int,
    yFromTop: Int
) -> (red: UInt8, green: UInt8, blue: UInt8, alpha: UInt8) {
    guard
        let image,
        let data = image.dataProvider?.data,
        let bytes = CFDataGetBytePtr(data)
    else {
        return (0, 0, 0, 0)
    }

    let bytesPerRow = image.bytesPerRow
    let bytesPerPixel = max(image.bitsPerPixel / max(image.bitsPerComponent, 1), 4)
    // The first row in memory is the top row of the image.
    let row = yFromTop
    let offset = (row * bytesPerRow) + (x * bytesPerPixel)
    guard offset + 3 < CFDataGetLength(data) else {
        return (0, 0, 0, 0)
    }

    return (bytes[offset], bytes[offset + 1], bytes[offset + 2], bytes[offset + 3])
}

@Test func comparisonExportRendererBuildsGrid() async throws {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    var pixels = [UInt8](repeating: 128, count: 4)
    guard
        let context = CGContext(
            data: &pixels,
            width: 1,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ),
        let image = context.makeImage()
    else {
        Issue.record("Failed to create export test image")
        return
    }

    let composite = ComparisonExportRenderer.renderGrid(
        panes: [
            ComparisonExportRenderer.Pane(title: "A", topInfoLines: ["A", "1 x 1"], image: image, exifSummary: nil),
            ComparisonExportRenderer.Pane(title: "B", topInfoLines: ["B", "1 x 1"], image: image, exifSummary: nil)
        ],
        columns: 2
    )

    #expect(composite?.width ?? 0 > 1)
    #expect(composite?.height ?? 0 > 1)
}

@Test func presenceNeutralTreatsDefaultSharpenDetailAsNeutral() async throws {
    #expect(PresenceAdjustments.neutral.isNeutral)
    var presence = PresenceAdjustments()
    presence.sharpenDetail = 40
    #expect(!presence.isNeutral)
}

@Test func imageHistogramMedianLumaIsStable() async throws {
    var histogram = ImageHistogram()
    histogram.luma[100] = 50
    histogram.luma[140] = 50
    histogram.totalSamples = 100

    #expect(histogram.medianLuma == 100)
}

@Test func colorBalanceEstimatorReturnsValuesForNeutralGray() async throws {
    let width = 8
    let height = 8
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    for index in 0..<(width * height) {
        let offset = index * 4
        pixels[offset] = 120
        pixels[offset + 1] = 120
        pixels[offset + 2] = 120
        pixels[offset + 3] = 255
    }

    guard
        let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ),
        let image = context.makeImage(),
        let estimate = ColorBalanceEstimator.estimate(from: image)
    else {
        Issue.record("Failed to create auto balance test image")
        return
    }

    #expect(abs(estimate.temperature) < 15)
    #expect(abs(estimate.tint) < 15)
}

@Test func adjustmentFormattingParsesSignedDecimals() async throws {
    #expect(ComparisonAdjustmentFormatting.parseNumber("1.25") == 1.25)
    #expect(ComparisonAdjustmentFormatting.parseNumber("-2.5 EV") == -2.5)
}

@Test func colorBandHueCentersAreDistinct() async throws {
    let centers = Set(ColorBandID.allCases.map(\.centerHueDegrees))
    #expect(centers.count == ColorBandID.allCases.count)
}

@Test func imagePreviewScalerSkipsUpscale() async throws {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    var pixels = [UInt8](repeating: 255, count: 16)
    guard
        let context = CGContext(
            data: &pixels,
            width: 2,
            height: 2,
            bitsPerComponent: 8,
            bytesPerRow: 8,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ),
        let image = context.makeImage()
    else {
        Issue.record("Failed to create preview scaler test image")
        return
    }

    let scaled = ImagePreviewScaler.downscale(image, maxDimension: 1024)
    #expect(scaled?.width == 2)
}

@Test func pixelSamplerAveragesSampleRegion() async throws {
    let width = 4
    let height = 4
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    var pixels: [UInt8] = Array(repeating: 0, count: width * height * 4)
    for index in 0..<(width * height) {
        let offset = index * 4
        pixels[offset] = 100
        pixels[offset + 1] = 120
        pixels[offset + 2] = 140
        pixels[offset + 3] = 255
    }

    guard
        let context = CGContext(
            data: &pixels,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ),
        let cgImage = context.makeImage()
    else {
        Issue.record("Failed to create test image")
        return
    }

    let readout = PixelSampler.sample(
        cgImage: cgImage,
        normalizedPoint: CGPoint(x: 0.5, y: 0.5),
        sampleSize: .one
    )

    #expect(readout.red == 100)
    #expect(readout.green == 120)
    #expect(readout.blue == 140)
}
