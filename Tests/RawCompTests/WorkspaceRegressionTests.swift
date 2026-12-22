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
        store.resetControl(\.light.exposureEV)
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
