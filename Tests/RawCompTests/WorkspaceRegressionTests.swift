import AppKit
import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import RawComp

@MainActor
private func waitUntil(_ timeout: TimeInterval = 15, _ condition: () -> Bool) async {
    let deadline = Date().addingTimeInterval(timeout)
    while !condition(), Date() < deadline {
        try? await Task.sleep(nanoseconds: 20_000_000)
    }
}

@MainActor
private func settle(_ seconds: Double = 0.6) async {
    try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
}

private func solidImage(_ rgb: RGB, width: Int = 60, height: Int = 40) -> CGImage {
    makeTestImage(width: width, height: height) { _, _ in rgb }
}

@Suite(.serialized) @MainActor struct WorkspaceStoreRegressionTests {
    @Test func mutationsInTheSameTurnAccumulate() async throws {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        await settle(0.05)
        store.updateAdjustmentValue(\.light.exposureEV, to: 1)
        store.updateAdjustmentValue(\.light.contrast, to: 1.5)
        await settle(0.05)
        #expect(store.adjustments.light.exposureEV == 1)
        #expect(store.adjustments.light.contrast == 1.5)
    }

    @Test func revertingInTheSameTurnCancelsThePendingChange() async throws {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        await settle(0.05)
        store.updateAdjustmentValue(\.light.exposureEV, to: 1)
        store.updateAdjustmentValue(\.light.exposureEV, to: 0)
        await settle(0.05)
        #expect(store.adjustments.light.exposureEV == 0)
    }

    @Test func histogramIgnoresTheClippingOverlay() async throws {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        store.panes[0].loadedImage = makeLoadedImage(
            makeTestImage(width: 60, height: 40) { x, _ in x < 30 ? RGB(0, 0, 0) : RGB(120, 120, 120) }
        )
        store.updateAdjustmentValue(\.light.exposureEV, to: 0.01)
        await waitUntil { store.activeHistogram != nil && store.panes[0].renderedCGImage != nil }
        await settle(0.3)
        let before = try #require(store.activeHistogram)
        store.setCompareMode(.clippingOverlay)
        await settle()
        #expect(store.adjustments.compareMode.mode == .clippingOverlay)
        #expect(store.activeHistogram == before)
    }

    @Test func hiddenPanesRefreshWhenTheyBecomeVisible() async throws {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        store.layout = .four
        for pane in store.panes.prefix(4) {
            pane.loadedImage = makeLoadedImage(solidImage(RGB(100, 100, 100)))
        }
        store.layout = .two
        await settle(0.1)
        store.updateAdjustmentValue(\.light.exposureEV, to: 2)
        await settle()
        store.layout = .four
        await waitUntil { store.panes[3].renderedCGImage != nil }
        let rendered = try #require(store.panes[3].renderedCGImage)
        #expect(pixel(rendered, x: 30, yFromTop: 20).red > 130)
    }

    @Test func disabledCompareSectionTurnsOffTwoPaneModes() async throws {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        store.layout = .two
        store.panes[0].loadedImage = makeLoadedImage(solidImage(RGB(180, 40, 40)))
        store.panes[1].loadedImage = makeLoadedImage(solidImage(RGB(180, 40, 40)))
        await settle(0.1)
        // Nothing is rendered yet (nil) until the first pass is done.
        func red() -> Int? {
            store.panes[0].renderedCGImage.map { pixel($0, x: 30, yFromTop: 20).red }
        }
        store.setCompareMode(.absoluteDifference)
        await waitUntil { red().map { $0 < 10 } ?? false }
        #expect(try #require(red()) < 10)
        store.toggleSectionEnabled(.compareMode)
        await waitUntil { red().map { $0 > 150 } ?? false }
        #expect(try #require(red()) > 150)
    }

    @Test func autoBalanceIsIdempotent() async throws {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        store.layout = .two
        store.panes[0].loadedImage = makeLoadedImage(solidImage(RGB(170, 128, 90)))
        await settle(0.1)
        store.autoBalanceColorFromActivePane()
        await settle()
        let first = store.adjustments.color.temperature
        store.autoBalanceColorFromActivePane()
        await settle()
        #expect(first != 0)
        #expect(store.adjustments.color.temperature == first)
    }

    @Test func draggingCustomCurveBackToLinearClearsThePreset() async throws {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        await settle(0.05)
        store.setToneCurvePreset(.strongContrast, channel: .master)
        await settle(0.05)
        store.setToneCurveCustomPoints(.linear, channel: .master)
        await settle(0.05)
        #expect(store.adjustments.toneCurve.resolvedPoints(for: .master).isLinear)
    }

    @Test func opticsStayWithTheirOwnImage() async throws {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        store.layout = .two
        store.panes[0].loadedImage = makeLoadedImage(solidImage(RGB(100, 100, 100)))
        store.panes[1].loadedImage = makeLoadedImage(solidImage(RGB(100, 100, 100)))
        await settle(0.05)
        store.updateAdjustmentValue(\.optics.vignettingAmount, to: 40)
        store.selectPane(store.panes[1].id)
        await settle(0.05)
        #expect(store.adjustments.optics.vignettingAmount == 0)
        store.selectPane(store.panes[0].id)
        await settle(0.05)
        #expect(store.adjustments.optics.vignettingAmount == 40)
    }

    @Test func blinkAlternatesBetweenPanes() async throws {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        store.layout = .two
        store.panes[0].loadedImage = makeLoadedImage(solidImage(RGB(200, 0, 0)))
        store.panes[1].loadedImage = makeLoadedImage(solidImage(RGB(0, 0, 200), width: 90, height: 40))
        await settle(0.1)
        store.setCompareMode(.blink)
        await waitUntil { store.blinkShowsSecondary }
        #expect(store.displayCGImage(for: store.panes[0])?.width == 90)
        #expect(store.displaySize(for: store.panes[0])?.width == 90)
        await waitUntil { !store.blinkShowsSecondary }
        #expect(store.displayCGImage(for: store.panes[1])?.width == 60)
        store.setCompareMode(.normal)
        await settle(0.1)
        #expect(!store.blinkShowsSecondary)
    }

    @Test func blinkingStopsForGoodWhenTheModeEnds() async throws {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        store.layout = .two
        store.panes[0].loadedImage = makeLoadedImage(solidImage(RGB(200, 0, 0)))
        store.panes[1].loadedImage = makeLoadedImage(solidImage(RGB(0, 0, 200)))
        await settle(0.1)
        store.setCompareMode(.blink)
        await waitUntil { store.blinkShowsSecondary }
        store.setCompareMode(.normal)
        await waitUntil { !store.isBlinkCompareActive }
        for _ in 0..<20 {
            #expect(!store.blinkShowsSecondary)
            await settle(0.05)
        }
    }

    @Test func highlightCapturedOnRotatedPaneIsStoredInImageSpace() async throws {
        let store = WorkspaceStore()
        store.panes[0].loadedImage = makeLoadedImage(solidImage(RGB(100, 100, 100)))
        store.panes[0].viewport.rotationQuarterTurns = 1
        // Top strip of a clockwise-rotated image is the left strip of the source image.
        store.panes[0].viewport.visibleRectNormalized = CGRect(x: 0, y: 0, width: 1, height: 0.25)
        store.captureHighlightFromActivePane()
        let rect = try #require(store.highlightRect)
        #expect(abs(rect.minX) < 0.001 && abs(rect.minY) < 0.001)
        #expect(abs(rect.width - 0.25) < 0.001 && abs(rect.height - 1) < 0.001, "\(rect)")
    }
}

// MARK: - Models

/// Writes a small image to disk, for code that loads by URL.
private func temporaryImage(_ name: String, _ rgb: RGB) throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent("RawCompTests", isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appendingPathComponent(name + ".png")
    let data = try #require(NSBitmapImageRep(cgImage: solidImage(rgb)).representation(using: .png, properties: [:]))
    try data.write(to: url)
    return url
}

@Suite(.serialized) @MainActor struct WorkspaceInteractionTests {
    private func emptyStore() async -> WorkspaceStore {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        store.layout = .two
        await settle(0.05)
        return store
    }

    private func loadTwoImages(into store: WorkspaceStore) {
        store.panes[0].loadedImage = makeLoadedImage(solidImage(RGB(40, 40, 40)))
        store.panes[1].loadedImage = makeLoadedImage(solidImage(RGB(200, 200, 200)))
    }

    @Test func aSingleFileFillsAFreePaneBeforeReplacingAnImage() async throws {
        let store = await emptyStore()
        store.importImages(urls: [try temporaryImage("one", RGB(10, 10, 10))])
        await waitUntil { store.panes[0].loadedImage != nil }
        store.importImages(urls: [try temporaryImage("two", RGB(20, 20, 20))])
        await waitUntil { store.panes[1].loadedImage != nil }
        #expect(store.panes[0].loadedImage?.url.lastPathComponent == "one.png")
        #expect(store.panes[1].loadedImage?.url.lastPathComponent == "two.png")
    }

    @Test func openingTheSamplesComparesTwoAlignedImages() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "samples-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = WorkspaceStore()
        store.layout = .six
        store.openSampleImages(installingIn: directory)
        await waitUntil { store.panes[0].loadedImage != nil && store.panes[1].loadedImage != nil }

        #expect(store.layout == .two)
        let images = try store.panes.prefix(2).map { try #require($0.loadedImage) }
        #expect(images.map(\.url.lastPathComponent) == SampleImages.fileNames)
        #expect(images[0].cgImage.width == images[1].cgImage.width)
        #expect(images[0].cgImage.height == images[1].cgImage.height)
    }

    @Test func installingTheSamplesAgainRepairsADamagedCopy() async throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "samples-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let copy = try #require(try SampleImages.install(in: directory).first)
        let original = try Data(contentsOf: copy)
        try Data("damaged".utf8).write(to: copy)
        _ = try SampleImages.install(in: directory)
        #expect(try Data(contentsOf: copy) == original)
    }

    @Test func droppingMoreFilesThanPanesGrowsTheLayout() async throws {
        let store = await emptyStore()
        let urls = try (1...3).map { try temporaryImage("many\($0)", RGB(10 * $0, 10, 10)) }
        store.importDroppedFiles(urls, into: store.panes[1].id)
        #expect(store.layout == .three)
        await waitUntil { store.visiblePanes.allSatisfy { $0.loadedImage != nil } }
        #expect(store.visiblePanes.compactMap { $0.loadedImage?.url.lastPathComponent } == urls.map(\.lastPathComponent))
    }

    @Test func combinedModesShowOnePictureAndOtherModesShowAll() async throws {
        let store = await emptyStore()
        loadTwoImages(into: store)
        #expect(store.displayedPanes.count == 2)
        store.setCompareMode(.wipe)
        await settle(0.05)
        #expect(store.displayedPanes.count == 1)
        store.setCompareMode(.edgeMap)
        await settle(0.05)
        #expect(store.displayedPanes.count == 2)
        store.setCompareMode(.wipe)
        await settle(0.05)
        store.removeImage(from: store.panes[1].id)
        #expect(store.displayedPanes.count == 2, "a missing image must leave its empty pane reachable")
    }

    @Test func changingAControlTurnsItsSectionBackOn() async throws {
        let store = await emptyStore()
        store.toggleSectionEnabled(.light)
        await settle(0.05)
        #expect(!store.adjustments.inspector.enabledSections.contains(.light))
        store.updateAdjustmentValue(\.light.exposureEV, to: 1)
        await settle(0.05)
        #expect(store.adjustments.inspector.enabledSections.contains(.light))
    }

    @Test func resettingAdjustmentsKeepsTheCompareMode() async throws {
        let store = await emptyStore()
        loadTwoImages(into: store)
        store.setCompareMode(.wipe)
        store.updateAdjustmentValue(\.light.exposureEV, to: 1)
        await settle(0.05)
        store.resetAllAdjustments()
        await settle(0.05)
        #expect(store.adjustments.light == .neutral)
        #expect(store.activeCompareMode == .wipe)
    }

    @Test func steppingSkipsModesThatCannotBeUsed() async throws {
        let store = await emptyStore()
        store.layout = .four
        store.setCompareMode(.normal)
        await settle(0.05)
        store.stepCompareMode(by: 1)
        await settle(0.05)
        #expect(store.activeCompareMode == .lumaOnly)
        store.stepCompareMode(by: -2)
        await settle(0.05)
        #expect(store.activeCompareMode == .noiseEmphasis)
    }

    @Test func swappingExchangesImagesAndRefreshesTheHistogram() async throws {
        let store = await emptyStore()
        loadTwoImages(into: store)
        store.selectPane(store.panes[0].id)
        store.updateAdjustmentValue(\.light.exposureEV, to: 0.01)
        await waitUntil { store.activeHistogram != nil }
        await settle(0.3)
        let before = try #require(store.activeHistogram)
        let first = store.panes[0].loadedImage?.cgImage
        store.swapFirstTwoPanes()
        #expect(store.panes[1].loadedImage?.cgImage === first)
        await waitUntil { store.activeHistogram != nil && store.activeHistogram != before }
        #expect(store.activeHistogram != before)
    }
}

/// Sends real mouse events to a slider and checks that an edit always begins and ends.
@Test @MainActor func valueSliderFollowsTheMouseAndEndsTheEdit() async throws {
    final class Model { var value = 0.0; var editing: [Bool] = [] }
    let model = Model()
    struct Host: View {
        let model: Model
        @State private var value = 0.0
        var body: some View {
            ValueSlider(
                title: "Test", value: $value, range: -100...100, step: 1, neutral: 0,
                onEditingChanged: { model.editing.append($0) }
            )
            .onChange(of: value) { _, new in model.value = new }
            .frame(width: 213, height: 18)
        }
    }
    let window = NSWindow(
        contentRect: CGRect(x: 0, y: 0, width: 213, height: 18), styleMask: [.borderless], backing: .buffered, defer: false
    )
    window.isReleasedWhenClosed = false
    window.contentView = NSHostingView(rootView: Host(model: model))
    window.orderFrontRegardless()
    await settle(0.2)
    for (type, x) in [(NSEvent.EventType.leftMouseDown, 106.5), (.leftMouseDragged, 140), (.leftMouseDragged, 156.5), (.leftMouseUp, 156.5)] {
        window.sendEvent(mouseEvent(type, at: CGPoint(x: x, y: 9), in: window))
        await settle(0.05)
    }
    await settle(0.2)
    #expect(model.value == 50)
    #expect(model.editing == [true, false])
    window.close()
}

@MainActor
private func mouseEvent(_ type: NSEvent.EventType, at point: CGPoint, in window: NSWindow) -> NSEvent {
    NSEvent.mouseEvent(
        with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
        windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1
    )!
}

@Test func lockedCropKeepsImageAspectInsideTheFrame() async throws {
    let rect = CropGeometry.rect(from: CGPoint(x: 0.2, y: 0.2), to: CGPoint(x: 0.6, y: 0.3), locksAspect: true)
    #expect(abs(rect.width - 0.4) < 0.001 && abs(rect.height - 0.4) < 0.001, "\(rect)")

    let nearEdge = CropGeometry.rect(from: CGPoint(x: 0.5, y: 0.9), to: CGPoint(x: 1, y: 1), locksAspect: true)
    #expect(abs(nearEdge.width - nearEdge.height) < 0.001, "\(nearEdge)")

    let backwards = CropGeometry.rect(from: CGPoint(x: 0.8, y: 0.8), to: CGPoint(x: 0.5, y: 0.7), locksAspect: false)
    #expect(abs(backwards.minX - 0.5) < 0.001 && abs(backwards.minY - 0.7) < 0.001)
}

@Test func sessionDocumentToleratesMissingFields() async throws {
    let json = Data(#"{"panes":[{"slot":0,"filePath":"/tmp/a.jpg"}]}"#.utf8)
    let document = try JSONDecoder().decode(ComparisonSessionDocument.self, from: json)
    #expect(document.layout == .two)
    #expect(document.panes.count == 1)
    #expect(throws: (any Error).self) {
        try JSONDecoder().decode(ComparisonSessionDocument.self, from: Data("{}".utf8))
    }
}

// MARK: - Canvas

@Suite(.serialized) @MainActor struct ImageCanvasRegressionTests {
    /// Hosts the real SwiftUI pane in an offscreen window.
    private func host(_ store: WorkspaceStore, size: CGSize) -> (NSWindow, NSScrollView)? {
        let window = NSWindow(
            contentRect: CGRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: ImagePaneView(store: store, pane: store.panes[0]))
        window.layoutIfNeeded()
        func find(_ view: NSView) -> NSScrollView? {
            (view as? NSScrollView) ?? view.subviews.lazy.compactMap(find).first
        }
        return find(window.contentView!).map { (window, $0) }
    }

    @Test func fitStaysFitAndIsStable() async throws {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        store.panes[0].loadedImage = makeLoadedImage(solidImage(RGB(90, 90, 90), width: 1600, height: 800))
        let (window, scrollView) = try #require(host(store, size: CGSize(width: 400, height: 300)))
        await settle(0.4)
        #expect(abs(scrollView.magnification - 0.25) < 0.01, "initial fit: \(scrollView.magnification)")
        #expect(store.panes[0].viewport.zoomMode == .fit)

        store.zoomIn()
        await settle(0.3)
        #expect(abs(scrollView.magnification - 0.3125) < 0.01, "zoom in from fit: \(scrollView.magnification)")

        store.fitToWindow()
        await settle(0.3)
        store.fitToWindow()
        await settle(0.3)
        #expect(abs(scrollView.magnification - 0.25) < 0.01, "fit again: \(scrollView.magnification)")

        window.setContentSize(CGSize(width: 800, height: 600))
        window.layoutIfNeeded()
        await settle(0.4)
        #expect(abs(scrollView.magnification - 0.5) < 0.01, "fit follows resize: \(scrollView.magnification)")
        window.close()
    }

    @Test func fittedImageIsCenteredInThePane() async throws {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        store.panes[0].loadedImage = makeLoadedImage(solidImage(RGB(90, 90, 90), width: 1600, height: 400))
        let (window, scrollView) = try #require(host(store, size: CGSize(width: 400, height: 300)))
        await settle(0.4)
        let document = try #require(scrollView.documentView)
        let image = document.convert(document.bounds, to: nil)
        let pane = scrollView.convert(scrollView.bounds, to: nil)
        #expect(abs(image.midY - pane.midY) < 1, "\(image) in \(pane)")
        #expect(abs(image.midX - pane.midX) < 1, "\(image) in \(pane)")
        window.close()
    }

    @Test func draggingTheWipeDividerMovesItAndNotTheImage() async throws {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        store.layout = .two
        for pane in store.panes.prefix(2) {
            pane.loadedImage = makeLoadedImage(solidImage(RGB(90, 90, 90), width: 1600, height: 800))
        }
        store.setCompareMode(.wipe)
        store.setWipePosition(0.5)
        let (window, scrollView) = try #require(host(store, size: CGSize(width: 400, height: 300)))
        await settle(0.5)
        let document = try #require(scrollView.documentView)
        let frame = document.convert(document.bounds, to: nil)
        for (type, x) in [(NSEvent.EventType.leftMouseDown, 0.5), (.leftMouseDragged, 0.6), (.leftMouseDragged, 0.75), (.leftMouseUp, 0.75)] {
            let event = mouseEvent(type, at: CGPoint(x: frame.minX + frame.width * x, y: frame.midY), in: window)
            switch type {
            case .leftMouseDown: document.mouseDown(with: event)
            case .leftMouseDragged: document.mouseDragged(with: event)
            default: document.mouseUp(with: event)
            }
            await settle(0.05)
        }
        await settle(0.2)
        #expect(abs(store.adjustments.compareMode.wipePosition - 0.75) < 0.01)
        #expect(document.convert(document.bounds, to: nil).equalTo(frame))
        window.close()
    }

    @Test func magnifyingAnImageSmallerThanThePaneKeepsItsCenter() async throws {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        store.panes[0].loadedImage = makeLoadedImage(solidImage(RGB(90, 90, 90), width: 1600, height: 400))
        let (window, scrollView) = try #require(host(store, size: CGSize(width: 400, height: 300)))
        await settle(0.4)
        scrollView.magnification = 0.2
        await settle(0.3)
        #expect(store.panes[0].viewport.zoomMode == .manual)
        #expect(abs(store.panes[0].viewport.normalizedCenter.y - 0.5) < 0.01, "\(store.panes[0].viewport)")
        window.close()
    }

    @Test func linkedPanesFitIndependentlyAndPanTogether() async throws {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        store.linkMode = .synced
        store.layout = .two
        store.panes[0].loadedImage = makeLoadedImage(solidImage(RGB(90, 90, 90), width: 1600, height: 800))
        store.panes[1].loadedImage = makeLoadedImage(solidImage(RGB(90, 90, 90), width: 800, height: 400))
        let (window, first) = try #require(host(store, size: CGSize(width: 400, height: 300)))
        await settle(0.3)
        store.fitToWindow()
        await settle(0.2)
        #expect(store.panes[1].viewport.zoomMode == .fit)

        store.actualPixels()
        await settle(0.2)
        first.contentView.scroll(to: NSPoint(x: 900, y: 300))
        await settle(0.2)
        #expect(abs(first.documentVisibleRect.minX - 900) < 1, "\(first.documentVisibleRect)")
        #expect(store.panes[0].viewport.zoomMode == .actual)
        #expect(store.panes[1].viewport.normalizedCenter == store.panes[0].viewport.normalizedCenter)
        #expect(store.panes[0].viewport.normalizedCenter.x > 0.6)
        window.close()
    }

    @Test func previewQualityRenderKeepsOnScreenSize() async throws {
        let store = WorkspaceStore()
        store.resetAllAdjustmentsIncludingInspector()
        store.panes[0].loadedImage = makeLoadedImage(solidImage(RGB(90, 90, 90), width: 4096, height: 2048))
        let (window, scrollView) = try #require(host(store, size: CGSize(width: 400, height: 300)))
        await settle(0.4)
        store.actualPixels()
        await settle(0.3)
        store.setAdjustmentDragActive(true)
        store.updateAdjustmentValue(\.light.exposureEV, to: 1)
        await waitUntil { store.panes[0].renderedCGImage?.width == 1024 }
        await settle(0.2)
        #expect(store.panes[0].renderedCGImage?.width == 1024)
        #expect(scrollView.documentView?.frame.width == 4096, "\(String(describing: scrollView.documentView?.frame))")
        store.setAdjustmentDragActive(false)
        await settle(0.3)
        window.close()
    }
}

@Test func fileAccessStoreFindsAMovedFileAfterRelaunch() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let storage = directory.appending(path: "Access/FileAccess.plist")
    let original = directory.appending(path: "Original.jpg")
    let moved = directory.appending(path: "Moved.jpg")
    try Data("image".utf8).write(to: original)

    FileAccessStore(storageURL: storage).remember(original)
    try FileManager.default.moveItem(at: original, to: moved)

    // A new store has only what was saved, like the app after a relaunch.
    let restored = FileAccessStore(storageURL: storage).restore(original)
    #expect(restored.lastPathComponent == "Moved.jpg")
    #expect(try Data(contentsOf: restored) == Data("image".utf8))
}

@Test func fileAccessStoreLeavesUnknownFilesAlone() throws {
    let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    let missing = directory.appending(path: "Missing.jpg")

    #expect(FileAccessStore(storageURL: directory.appending(path: "FileAccess.plist")).restore(missing) == missing)
    #expect(FileAccessStore(storageURL: nil).restore(missing) == missing)
}
