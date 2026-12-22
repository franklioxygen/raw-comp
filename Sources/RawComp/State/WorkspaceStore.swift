import AppKit
import Foundation
import ImageIO
import Observation
import UniformTypeIdentifiers

enum LinkMode: String, CaseIterable, Identifiable, Codable {
    case unlinked = "Free"
    case synced = "Synced"

    var id: String { rawValue }
}

private final class KeyMonitorHandle {
    private let monitor: Any

    init(_ monitor: Any) {
        self.monitor = monitor
    }

    deinit {
        NSEvent.removeMonitor(monitor)
    }
}

private final class NotificationObserverHandle {
    private let token: NSObjectProtocol

    init(_ token: NSObjectProtocol) {
        self.token = token
    }

    deinit {
        NotificationCenter.default.removeObserver(token)
    }
}

@Observable
@MainActor
final class WorkspaceStore {
    var layout: ComparisonLayout = .two {
        didSet {
            if !visiblePanes.contains(where: { $0.id == activePaneID }) {
                activePaneID = visiblePanes.first?.id
            }
            publishOnNextMainTurn { [weak self] in
                self?.sanitizeCompareModeForLayout()
                self?.updateBlinkTimer()
            }
            // Panes hidden by the previous layout may have missed adjustment changes.
            requestRender()
            scheduleWorkspaceSnapshotSave()
        }
    }
    var linkMode: LinkMode = .synced {
        didSet {
            scheduleWorkspaceSnapshotSave()
        }
    }
    var highlightRect: CGRect?
    var showInspector = true
    var selectedTopInfoFieldIDs = TopInfoOverlayPreferences.loadSelectedFieldIDs() {
        didSet {
            guard selectedTopInfoFieldIDs != oldValue else {
                return
            }

            TopInfoOverlayPreferences.saveSelectedFieldIDs(selectedTopInfoFieldIDs)
        }
    }
    var selectedExifFieldIDs = ExifOverlayPreferences.loadSelectedFieldIDs() {
        didSet {
            guard selectedExifFieldIDs != oldValue else {
                return
            }

            ExifOverlayPreferences.saveSelectedFieldIDs(selectedExifFieldIDs)
        }
    }
    var adjustments = ComparisonAdjustments() {
        didSet {
            guard adjustments != oldValue else {
                return
            }

            if adjustments.optics != oldValue.optics {
                storeOpticsForActivePane()
            }

            let previous = oldValue
            let current = adjustments
            publishOnNextMainTurn { [weak self] in
                self?.processAdjustmentsChange(from: previous, to: current)
            }
        }
    }
    var activeHistogram: ImageHistogram?
    var activePixelReadout: PixelReadout?
    var referencePixelReadout: PixelReadout?
    var activePixelDeltaE: Double?
    var comparisonCanvasSize: CGSize = .zero
    var blinkShowsSecondary = false
    private(set) var emphasizesClippingIndicators = false
    var savedPresets: [SavedAdjustmentPreset] = AdjustmentPresetStore.loadPresets()
    private(set) var recentSessions: [URL] = RecentSessionsStore.load()
    var statusMessage = L10n.string("status.open_images")

    let panes: [ImagePaneState]

    private let imageLoader = ImageLoader.shared
    private let imageAdjustmentRenderer = ImageAdjustmentRenderer.shared
    private let imageAnalysisRenderer = ImageAnalysisRenderer.shared
    private let twoPaneAnalysisRenderer = TwoPaneAnalysisRenderer.shared
    private var activePaneID: UUID?
    private var renderTask: Task<Void, Never>?
    private var needsRender = false
    private var blinkTask: Task<Void, Never>?
    private var blinkInterval: Double?
    private var resignActiveObserver: NotificationObserverHandle?
    private var bypassKeyMonitorHandle: KeyMonitorHandle?
    private(set) var temporaryBypassPreview = false
    private var adjustedImageCache: [UUID: CGImage] = [:]
    private var adjustmentDragCount = 0
    private var usesPreviewQuality = false
    private var autosaveTask: Task<Void, Never>?
    private var snapshotTask: Task<Void, Never>?
    private var opticsByFilePath: [String: OpticsAdjustments] = PaneOpticsStore.load()
    private var pendingAdjustments: ComparisonAdjustments?
    private var isAdjustmentCommitScheduled = false

    /// Adjustments including edits that are queued but not published yet.
    /// New edits must build on this, or they would drop the queued ones.
    private var latestAdjustments: ComparisonAdjustments {
        pendingAdjustments ?? adjustments
    }

    init() {
        panes = (0..<6).map { ImagePaneState(slot: $0) }
        activePaneID = panes.first?.id
        var initial = ComparisonAdjustments()
        initial.inspector.expandedSections = InspectorPreferences.loadExpandedSections()
        initial.inspector.histogramDisplayMode = InspectorPreferences.loadHistogramDisplayMode()
        let autosaved = AdjustmentSessionPersistence.loadValues()
        let restoredAutosave = autosaved != nil
        if let autosaved {
            initial = autosaved.applying(to: initial)
            initial.inspector.expandedSections = InspectorPreferences.loadExpandedSections()
        }
        adjustments = initial
        installBypassKeyMonitor()

        if restoredAutosave {
            statusMessage = L10n.string("status.autosave_restored")
        }
    }


    var visiblePanes: [ImagePaneState] {
        Array(panes.prefix(layout.paneCount))
    }

    /// Difference, Delta E, wipe and blink put both images into one picture, so the grid shows that
    /// picture once, at full size, instead of repeating it in both panes.
    var isCombinedView: Bool {
        layout == .two
            && activeCompareMode.requiresTwoPanes
            && visiblePanes.allSatisfy { $0.loadedImage != nil }
    }

    /// The panes the grid shows.
    var displayedPanes: [ImagePaneState] {
        guard isCombinedView else {
            return visiblePanes
        }
        return Array(visiblePanes.filter(isSelected).prefix(1))
    }

    var hasLoadedImages: Bool {
        visiblePanes.contains { $0.loadedImage != nil }
    }

    /// Nothing is loaded, loading or failed: there is only something to open.
    var isWorkspaceEmpty: Bool {
        visiblePanes.allSatisfy { $0.loadedImage == nil && $0.loadState == .empty }
    }

    var activePane: ImagePaneState? {
        if let activePaneID {
            return panes.first(where: { $0.id == activePaneID })
        }

        return visiblePanes.first
    }

    func isSelected(_ pane: ImagePaneState) -> Bool {
        pane.id == activePane?.id
    }

    func selectPane(_ paneID: UUID) {
        guard activePaneID != paneID else {
            return
        }

        publishOnNextMainTurn { [weak self] in
            self?.applySelectPane(paneID)
        }
    }

    private func applySelectPane(_ paneID: UUID) {
        guard activePaneID != paneID else {
            return
        }

        flushPendingAdjustments()
        activePaneID = paneID
        loadOpticsForActivePane()
        clearPixelReadout()
        refreshActiveHistogram()
    }

    func openImages(replacing paneID: UUID? = nil) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = paneID == nil
        panel.message = L10n.string("open_panel.message")

        if panel.runModal() == .OK {
            importImages(urls: panel.urls, replacing: paneID)
        }
    }

    func openSampleImages(installingIn directory: URL = SampleImages.defaultDirectory) {
        do {
            let urls = try SampleImages.install(in: directory)
            // Wipe, blink and difference need exactly two panes.
            layout = .two
            importImages(urls: urls)
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func importImages(urls: [URL], replacing paneID: UUID? = nil) {
        let normalizedURLs = urls.filter { !$0.pathExtension.isEmpty && !$0.hasDirectoryPath }
        guard !normalizedURLs.isEmpty else {
            statusMessage = L10n.string("status.no_loadable_files")
            return
        }

        if let paneID, let pane = panes.first(where: { $0.id == paneID }), let firstURL = normalizedURLs.first {
            load(url: firstURL, into: pane)
            return
        }

        if normalizedURLs.count == 1 {
            // Fill a free pane before replacing an image that is already being compared.
            let selected = visiblePanes.first(where: isSelected)
            let free = selected?.loadedImage == nil ? selected : visiblePanes.first { $0.loadedImage == nil }
            if let pane = free ?? selected ?? visiblePanes.first {
                load(url: normalizedURLs[0], into: pane)
            }
            return
        }

        if normalizedURLs.count > layout.paneCount {
            layout = ComparisonLayout.bestFit(forPaneCount: normalizedURLs.count)
        }

        let targets = Array(visiblePanes.prefix(normalizedURLs.count))
        for (index, (pane, url)) in zip(targets, normalizedURLs).enumerated() {
            load(url: url, into: pane, activates: index == 0)
        }

        if normalizedURLs.count > targets.count {
            statusMessage = L10n.string("status.loaded_first_n_files", targets.count, layout.paneCount)
        }
    }

    func loadDroppedItemProviders(_ providers: [NSItemProvider], into paneID: UUID) -> Bool {
        let files = providers.filter { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }
        guard !files.isEmpty else {
            return false
        }

        Task { @MainActor [weak self] in
            var urls: [URL] = []
            for provider in files {
                if let url = await Self.fileURL(from: provider) {
                    urls.append(url)
                }
            }
            self?.importDroppedFiles(urls, into: paneID)
        }
        return true
    }

    /// One file goes to the pane it was dropped on; several files fill the panes in order.
    func importDroppedFiles(_ urls: [URL], into paneID: UUID?) {
        if let session = urls.first, urls.count == 1, session.pathExtension.lowercased() == RawCompSessionFile.preferredExtension {
            loadSession(from: session)
            return
        }
        importImages(urls: urls, replacing: urls.count == 1 ? paneID : nil)
    }

    private static func fileURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            _ = provider.loadDataRepresentation(forTypeIdentifier: UTType.fileURL.identifier) { data, _ in
                continuation.resume(returning: data.flatMap { URL(dataRepresentation: $0, relativeTo: nil) })
            }
        }
    }

    func removeImage(from paneID: UUID) {
        guard let pane = panes.first(where: { $0.id == paneID }) else {
            return
        }

        pane.loadToken = UUID()
        pane.loadedImage = nil
        pane.renderedCGImage = nil
        pane.loadState = .empty
        pane.viewport = ViewportState()
        adjustedImageCache.removeValue(forKey: pane.id)
        if isSelected(pane) {
            activeHistogram = nil
        }
        clearPixelReadout()
        if isWorkspaceEmpty {
            statusMessage = L10n.string("status.open_images")
        }
        requestRender()
        scheduleWorkspaceSnapshotSave()
    }

    func swapFirstTwoPanes() {
        let (first, second) = (panes[0], panes[1])
        guard first.loadedImage != nil, second.loadedImage != nil else {
            return
        }

        (first.loadedImage, second.loadedImage) = (second.loadedImage, first.loadedImage)
        (first.viewport, second.viewport) = (second.viewport, first.viewport)
        for pane in [first, second] {
            pane.loadToken = UUID()
            pane.loadState = .ready
            pane.renderedCGImage = nil
            adjustedImageCache.removeValue(forKey: pane.id)
        }
        clearPixelReadout()
        requestRender()
        scheduleWorkspaceSnapshotSave()
    }

    func updateViewport(from paneID: UUID, viewport: ViewportState) {
        publishOnNextMainTurn { [weak self] in
            self?.applyViewportUpdate(from: paneID, viewport: viewport)
        }
    }

    /// Records what a pane actually shows after its viewport was applied. Unlike `updateViewport`,
    /// this neither changes the zoom mode nor propagates to linked panes.
    func updateDisplayedRegion(for paneID: UUID, scale: CGFloat, visibleRect: CGRect) {
        guard let pane = panes.first(where: { $0.id == paneID }) else {
            return
        }

        var next = pane.viewport
        next.visibleRectNormalized = visibleRect.clampedUnit()
        if next.zoomMode != .manual {
            next.zoomScale = scale
        }
        guard !next.isNearlyEqual(to: pane.viewport) else {
            return
        }
        pane.viewport = next
    }

    func zoomIn() {
        mutateActiveViewport { viewport in
            viewport.zoomMode = .manual
            viewport.zoomScale *= 1.25
        }
    }

    func zoomOut() {
        mutateActiveViewport { viewport in
            viewport.zoomMode = .manual
            viewport.zoomScale /= 1.25
        }
    }

    func fitToWindow() {
        mutateActiveViewport { viewport in
            viewport.zoomMode = .fit
        }
    }

    func actualPixels() {
        mutateActiveViewport { viewport in
            viewport.zoomMode = .actual
            viewport.zoomScale = 1.0
        }
    }

    func setZoomScale(_ scale: CGFloat) {
        mutateActiveViewport { viewport in
            viewport.zoomMode = .manual
            viewport.zoomScale = scale
        }
    }

    func rotateLeft() {
        mutateActiveViewport { viewport in
            viewport.rotationQuarterTurns -= 1
        }
    }

    func rotateRight() {
        mutateActiveViewport { viewport in
            viewport.rotationQuarterTurns += 1
        }
    }

    func captureHighlightFromActivePane() {
        guard let activePane else {
            return
        }

        let rect = activePane.viewport.visibleImageRectNormalized
        guard rect.width > 0, rect.height > 0 else {
            statusMessage = L10n.string("status.no_visible_region")
            return
        }

        highlightRect = rect
        statusMessage = L10n.string("status.captured_region", activePane.title)
    }

    func clearHighlight() {
        highlightRect = nil
        statusMessage = L10n.string("status.cleared_region")
    }

    func updateAdjustmentValue(_ keyPath: WritableKeyPath<ComparisonAdjustments, Double>, to value: Double) {
        var next = latestAdjustments
        guard next[keyPath: keyPath] != value else {
            return
        }
        next[keyPath: keyPath] = value
        commitEdit(next)
    }

    func updateAdjustmentFlag(_ keyPath: WritableKeyPath<ComparisonAdjustments, Bool>, to value: Bool) {
        var next = latestAdjustments
        guard next[keyPath: keyPath] != value else {
            return
        }
        next[keyPath: keyPath] = value
        commitEdit(next)
    }

    func mutateAdjustments(_ transform: (inout ComparisonAdjustments) -> Void) {
        var next = latestAdjustments
        transform(&next)
        commitEdit(next)
    }

    /// Commits a change made with a control. Moving a control of a section that is switched off
    /// switches the section on; otherwise the control would appear to do nothing.
    private func commitEdit(_ edited: ComparisonAdjustments) {
        var next = edited
        let current = latestAdjustments
        for section in AdjustmentSectionID.allCases
        where next.sectionIsActive(section) && next.sectionDiffers(section, from: current) {
            next.inspector.enabledSections.insert(section)
        }
        commitAdjustments(next)
    }

    func resetAdjustments() {
        resetAllAdjustments()
    }

    func resetAllAdjustments() {
        var next = latestAdjustments
        next.resetAllAdjustments()
        // The compare mode is a way of looking at the images, not an adjustment to undo.
        next.compareMode = latestAdjustments.compareMode
        commitAdjustments(next)
    }

    func resetSection(_ section: AdjustmentSectionID, optionKey: Bool = false) {
        var next = latestAdjustments
        next.resetSection(section)
        if optionKey {
            if section.isAdjustmentSection {
                next.inspector.enabledSections.insert(section)
            } else {
                next.inspector.enabledSections = InspectorPresentationState.default.enabledSections
            }
        }
        commitAdjustments(next)
    }

    func toggleSectionExpanded(_ section: AdjustmentSectionID, optionKey: Bool) {
        var next = latestAdjustments
        if optionKey {
            next.inspector.expandedSections = [section]
        } else if next.inspector.expandedSections.contains(section) {
            next.inspector.expandedSections.remove(section)
        } else {
            next.inspector.expandedSections.insert(section)
        }
        commitAdjustments(next)
    }

    func toggleSectionEnabled(_ section: AdjustmentSectionID) {
        guard section.isAdjustmentSection else {
            return
        }

        var next = latestAdjustments
        if next.inspector.enabledSections.contains(section) {
            next.inspector.enabledSections.remove(section)
        } else {
            next.inspector.enabledSections.insert(section)
        }
        commitAdjustments(next)
    }

    func setBypassAllAdjustments(_ bypass: Bool) {
        var next = latestAdjustments
        next.inspector.bypassAllAdjustments = bypass
        commitAdjustments(next)
    }

    func setMonochromeCompare(_ enabled: Bool) {
        var next = latestAdjustments
        next.blackAndWhite.monochromeCompare = enabled
        if enabled, next.compareMode.mode == .lumaOnly {
            next.compareMode.mode = .normal
        }
        commitEdit(next)
    }

    func setCompareMode(_ mode: CompareMode) {
        var next = latestAdjustments
        guard !next.blackAndWhite.monochromeCompare || mode != .lumaOnly else {
            return
        }
        guard CompareMode.cases(for: layout).contains(mode) else {
            return
        }
        next.compareMode.mode = mode
        next.inspector.enabledSections.insert(.compareMode)
        commitAdjustments(next)
        updateBlinkTimer()
        remindActualPixelsIfNeeded(for: mode)
    }

    func canUseCompareMode(_ mode: CompareMode) -> Bool {
        CompareMode.cases(for: layout).contains(mode)
            && (mode != .lumaOnly || !adjustments.blackAndWhite.monochromeCompare)
    }

    /// Moves to the next or previous usable compare mode, in the order of the compare bar.
    func stepCompareMode(by offset: Int) {
        let modes = (CompareMode.imageComparisons + CompareMode.analysisViews).filter(canUseCompareMode)
        let current = modes.firstIndex(of: activeCompareMode) ?? 0
        setCompareMode(modes[(current + offset + modes.count) % modes.count])
    }

    var linksPanes: Bool {
        get { linkMode == .synced }
        set { linkMode = newValue ? .synced : .unlinked }
    }

    var showsHighlightRegion: Bool {
        get { highlightRect != nil }
        set {
            if newValue {
                captureHighlightFromActivePane()
            } else {
                clearHighlight()
            }
        }
    }

    func setNoiseEmphasisPreview(_ enabled: Bool) {
        var next = latestAdjustments
        next.noise.noiseEmphasisPreview = enabled
        commitEdit(next)
        if enabled {
            remindActualPixelsIfNeeded(for: .noiseEmphasis)
        }
    }

    func displayCGImage(for pane: ImagePaneState) -> CGImage? {
        let source = displaySource(for: pane)
        if isBlinkCompareActive {
            return adjustedImageCache[source.id] ?? source.renderedCGImage ?? source.loadedImage?.cgImage
        }

        return source.renderedCGImage ?? source.loadedImage?.cgImage
    }

    /// Size at which the pane's image is laid out, in full-resolution pixels. Reduced-quality
    /// renders keep the full-size layout so the image doesn't jump while a slider is dragged.
    func displaySize(for pane: ImagePaneState) -> CGSize? {
        guard let image = displayCGImage(for: pane) else {
            return nil
        }

        let source = displaySource(for: pane)
        let scale = source.renderedCGImage == nil ? CGSize(width: 1, height: 1) : source.renderedPixelScale
        return CGSize(
            width: (CGFloat(image.width) * scale.width).rounded(),
            height: (CGFloat(image.height) * scale.height).rounded()
        )
    }

    /// The pane whose image is shown in `pane`; differs from it only while blinking.
    private func displaySource(for pane: ImagePaneState) -> ImagePaneState {
        guard isBlinkCompareActive else {
            return pane
        }

        let sources = visiblePanes.prefix(2).filter { $0.loadedImage != nil }
        guard sources.count == 2 else {
            return pane
        }
        return sources[blinkShowsSecondary ? 1 : 0]
    }

    /// The compare mode in effect, taking the section's enable switch into account.
    var activeCompareMode: CompareMode {
        adjustments.inspector.enabledSections.contains(.compareMode) ? adjustments.compareMode.mode : .normal
    }

    var isBlinkCompareActive: Bool {
        layout == .two && activeCompareMode == .blink
    }

    var isWipeCompareActive: Bool {
        layout == .two && activeCompareMode == .wipe
    }

    func setAdjustmentDragActive(_ active: Bool) {
        if active {
            adjustmentDragCount += 1
        } else {
            adjustmentDragCount = max(0, adjustmentDragCount - 1)
        }

        let nextPreview = adjustmentDragCount > 0
        guard usesPreviewQuality != nextPreview else {
            if active {
                requestRender()
            }
            return
        }

        usesPreviewQuality = nextPreview
        requestRender()
    }

    func setLightClippingPreviewActive(_ active: Bool) {
        guard emphasizesClippingIndicators != active else {
            return
        }
        publishOnNextMainTurn { [weak self] in
            self?.emphasizesClippingIndicators = active
            self?.requestRender()
        }
    }

    func setWipePosition(_ position: Double) {
        var next = latestAdjustments
        next.compareMode.wipePosition = min(max(position, 0), 1)
        commitAdjustments(next)
    }

    func copySectionAdjustments(_ section: AdjustmentSectionID) {
        guard section.isAdjustmentSection else {
            return
        }

        SectionClipboard.copy(SectionClipboardPayload(section: section, from: adjustments))
        statusMessage = L10n.string("status.section_copied", L10n.string(section.titleKey))
    }

    func pasteSectionAdjustments() {
        guard let payload = SectionClipboard.paste() else {
            statusMessage = L10n.string("status.section_paste_failed")
            return
        }

        commitAdjustments(payload.applying(to: latestAdjustments))
        statusMessage = L10n.string("status.section_pasted", L10n.string(payload.section.titleKey))
    }

    func saveSessionToFile() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.rawCompSession, .json]
        panel.nameFieldStringValue = RawCompSessionFile.defaultFilenameWithTimestamp()
        panel.message = L10n.string("session.save_panel_message")

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        persistSession(to: url)
    }

    func openSessionFromFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.rawCompSession, .json]
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = L10n.string("session.open_panel_message")

        guard panel.runModal() == .OK, let url = panel.urls.first else {
            return
        }

        loadSession(from: url)
    }

    func showsCropOverlay(for pane: ImagePaneState) -> Bool {
        adjustments.inspector.enabledSections.contains(.geometry)
            && adjustments.geometry.showCropOverlay
    }

    func allowsCropEditing(for pane: ImagePaneState) -> Bool {
        showsCropOverlay(for: pane) && isSelected(pane)
    }

    var cropRectNormalized: CGRect {
        adjustments.geometry.cropRectNormalized.clampedUnit()
    }

    func setCropRectNormalized(_ rect: CGRect) {
        let rect = rect.clampedUnit()
        // Ignore accidental clicks; a sliver-sized crop would make the image unusable.
        guard rect.width >= 0.01, rect.height >= 0.01 else {
            return
        }

        var next = latestAdjustments
        next.geometry.cropRectNormalized = rect
        commitAdjustments(next)
    }

    func resetCropRect() {
        var next = latestAdjustments
        next.geometry.cropRectNormalized = GeometryAdjustments.defaultCropRect
        commitAdjustments(next)
    }

    func reloadRecentSessions() {
        recentSessions = RecentSessionsStore.load()
    }

    func openRecentSession(at url: URL) {
        loadSession(from: url)
    }

    func removeRecentSession(at url: URL) {
        RecentSessionsStore.remove(url)
        reloadRecentSessions()
    }

    func clearRecentSessions() {
        RecentSessionsStore.clear()
        reloadRecentSessions()
    }

    /// With two images side by side, the readout shows both of them and their Delta E.
    var showsTwoPaneDeltaReadout: Bool {
        readoutReferencePane != nil
    }

    /// The image the selected one is measured against.
    private var readoutReferencePane: ImagePaneState? {
        guard layout == .two, visiblePanes.allSatisfy({ $0.loadedImage != nil }) else {
            return nil
        }
        return visiblePanes.first { !isSelected($0) }
    }

    var showTopInfoBar: Bool {
        !selectedTopInfoFieldIDs.isEmpty
    }

    var topInfoOverlayFields: [TopInfoOverlayField] {
        TopInfoOverlayField.allCases
    }

    var canSelectAllTopInfoOverlayFields: Bool {
        Set(TopInfoOverlayField.allCases.map(\.id)) != selectedTopInfoFieldIDs
    }

    var showExifOverlay: Bool {
        !selectedExifFieldIDs.isEmpty
    }

    var exifOverlayFields: [ExifOverlayField] {
        ExifOverlayField.allCases
    }

    var availableExifOverlayFieldIDs: Set<String> {
        guard let metadata = activePane?.loadedImage?.metadata else {
            return Set(ExifOverlayField.allCases.map(\.id))
        }

        return Set(metadata.exifFields.map(\.id))
    }

    var canSelectAllExifOverlayFields: Bool {
        !availableExifOverlayFieldIDs.isSubset(of: selectedExifFieldIDs)
    }

    func hasLensMetadata(for pane: ImagePaneState?) -> Bool {
        guard let pane, let metadata = pane.loadedImage?.metadata else {
            return false
        }

        return metadata.exifFields.contains { field in
            (field.id == "lens_model" || field.id == "focal_length") && !field.value.isEmpty
        }
    }

    func isTopInfoOverlayFieldSelected(_ field: TopInfoOverlayField) -> Bool {
        selectedTopInfoFieldIDs.contains(field.id)
    }

    func selectAllTopInfoOverlayFields() {
        selectedTopInfoFieldIDs = Set(TopInfoOverlayField.allCases.map(\.id))
    }

    func clearTopInfoOverlayFields() {
        selectedTopInfoFieldIDs.removeAll()
    }

    func setTopInfoOverlayField(_ field: TopInfoOverlayField, isSelected: Bool) {
        if isSelected {
            selectedTopInfoFieldIDs.insert(field.id)
        } else {
            selectedTopInfoFieldIDs.remove(field.id)
        }
    }

    func topInfoLines(for pane: ImagePaneState) -> [String] {
        guard let metadata = pane.loadedImage?.metadata else {
            return selectedTopInfoFieldIDs.contains(TopInfoOverlayField.paneTitle.rawValue) ? [pane.title] : []
        }

        return metadata.topInfoLines(for: selectedTopInfoFieldIDs, paneTitle: pane.title)
    }

    func isExifOverlayFieldSelected(_ field: ExifOverlayField) -> Bool {
        selectedExifFieldIDs.contains(field.id)
    }

    func isExifOverlayFieldAvailable(_ field: ExifOverlayField) -> Bool {
        availableExifOverlayFieldIDs.contains(field.id)
    }

    func selectAllExifOverlayFields() {
        selectedExifFieldIDs.formUnion(availableExifOverlayFieldIDs)
    }

    func clearExifOverlayFields() {
        selectedExifFieldIDs.removeAll()
    }

    func setExifOverlayField(_ field: ExifOverlayField, isSelected: Bool) {
        if isSelected {
            selectedExifFieldIDs.insert(field.id)
        } else {
            selectedExifFieldIDs.remove(field.id)
        }
    }

    func exifSummary(for metadata: ImageMetadata) -> String? {
        metadata.exifSummary(for: selectedExifFieldIDs)
    }

    func setTemporaryBypassPreview(_ enabled: Bool) {
        publishOnNextMainTurn { [weak self] in
            guard let self, self.temporaryBypassPreview != enabled else {
                return
            }
            self.temporaryBypassPreview = enabled
            self.requestRender()
        }
    }

    func resetAllAdjustmentsIncludingInspector() {
        var next = ComparisonAdjustments()
        next.inspector.expandedSections = latestAdjustments.inspector.expandedSections
        next.inspector.histogramDisplayMode = latestAdjustments.inspector.histogramDisplayMode
        next.inspector.pixelSampleSize = latestAdjustments.inspector.pixelSampleSize
        commitAdjustments(next)
    }

    func setToneCurvePreset(_ preset: ToneCurvePreset, channel: ToneCurveChannel) {
        var next = latestAdjustments
        next.toneCurve.setPreset(preset, for: channel)
        commitEdit(next)
    }

    func setToneCurveCustomPoints(_ points: ToneCurvePoints, channel: ToneCurveChannel) {
        var next = latestAdjustments
        var stored = points
        stored.clampMonotonic()
        if stored.isLinear {
            // Also drops the preset, which would otherwise take over again.
            next.toneCurve.setPreset(.linear, for: channel)
        } else {
            next.toneCurve.setCustomPoints(stored, for: channel)
        }
        commitEdit(next)
    }

    func resetToneCurveMaster() {
        var next = latestAdjustments
        next.toneCurve.resetMaster()
        commitAdjustments(next)
    }

    func resetToneCurveRGB() {
        var next = latestAdjustments
        next.toneCurve.resetRGB()
        commitAdjustments(next)
    }

    func setPixelSampleSize(_ size: PixelSampleSize) {
        var next = latestAdjustments
        next.inspector.pixelSampleSize = size
        commitAdjustments(next)
    }

    func setHistogramDisplayMode(_ mode: HistogramDisplayMode) {
        var next = latestAdjustments
        next.inspector.histogramDisplayMode = mode
        commitAdjustments(next)
    }

    func exportComparisonToFile() {
        var loaded: [ComparisonExportRenderer.Pane] = []
        let combined = isCombinedView
        for pane in displayedPanes {
            guard let image = displayCGImage(for: pane) ?? pane.loadedImage?.cgImage else {
                continue
            }

            let metadata = pane.loadedImage?.metadata
            loaded.append(
                ComparisonExportRenderer.Pane(
                    title: combined ? combinedTitle : pane.title,
                    topInfoLines: combined && showTopInfoBar
                        ? [combinedTitle, L10n.string(activeCompareMode.titleKey)]
                        : topInfoLines(for: pane),
                    image: ComparisonExportViewportRenderer.renderVisibleImage(image, viewport: pane.viewport) ?? image,
                    exifSummary: metadata.flatMap { exifSummary(for: $0) }
                )
            )
        }

        guard !loaded.isEmpty else {
            statusMessage = L10n.string("status.export_no_images")
            return
        }

        guard
            let composite = ComparisonExportRenderer.renderGrid(
                panes: loaded,
                columns: combined ? 1 : layout.columnCount,
                canvasSize: comparisonCanvasSize,
                spacing: 0,
                includeLabels: false,
                includeTopInfoBar: showTopInfoBar && loaded.contains(where: { !$0.topInfoLines.isEmpty }),
                includeBottomInfoBar: showExifOverlay
            )
        else {
            statusMessage = L10n.string("status.export_failed")
            return
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png, .tiff]
        panel.nameFieldStringValue = TimestampedFilename.make(
            fromDefaultFilename: L10n.string("export.default_filename")
        )
        panel.message = L10n.string("export.save_panel_message")

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }

        let type = UTType(filenameExtension: url.pathExtension) ?? .png
        let success: Bool
        if type.conforms(to: .tiff) {
            success = writeTIFF(cgImage: composite, to: url)
        } else {
            success = writePNG(cgImage: composite, to: url)
        }

        statusMessage = success
            ? L10n.string("status.export_saved", url.lastPathComponent)
            : L10n.string("status.export_failed")
    }

    /// Names both images of a combined picture, in the order they appear.
    private var combinedTitle: String {
        visiblePanes.map(\.title).joined(separator: " | ")
    }

    func toggleInspector() {
        showInspector.toggle()
    }

    func autoBalanceColorFromActivePane() {
        guard
            let activePane,
            // Measure the source: the result replaces the current values instead of adding to them.
            let cgImage = activePane.loadedImage?.cgImage,
            let estimate = ColorBalanceEstimator.estimate(from: cgImage)
        else {
            statusMessage = L10n.string("status.auto_balance_failed")
            return
        }

        var next = latestAdjustments
        next.color.temperature = estimate.temperature
        next.color.tint = estimate.tint
        commitEdit(next)
        statusMessage = L10n.string("status.auto_balance_applied")
    }

    func tryOpenLastSessionOnLaunch() {
        guard visiblePanes.allSatisfy({ $0.loadedImage == nil }) else {
            return
        }

        if LaunchWorkspacePreferences.openLastSessionOnLaunch,
           let url = RecentSessionsStore.load().first,
           loadSession(from: url) {
            statusMessage = L10n.string("status.opened_last_session", url.lastPathComponent)
            return
        }

        restoreWorkspaceSnapshotIfNeeded()
    }

    func updateComparisonCanvasSize(_ size: CGSize) {
        guard size.width.isFinite, size.height.isFinite else {
            return
        }

        let normalized = CGSize(width: max(size.width, 0), height: max(size.height, 0))
        guard comparisonCanvasSize != normalized else {
            return
        }

        comparisonCanvasSize = normalized
    }

    func autoLightToneFromActivePane() {
        guard
            let activePane,
            // Measure the source: the result replaces the current values instead of adding to them.
            let cgImage = activePane.loadedImage?.cgImage,
            let estimate = LightToneEstimator.estimate(from: cgImage)
        else {
            statusMessage = L10n.string("status.auto_light_failed")
            return
        }

        var next = latestAdjustments
        next.light.exposureEV = estimate.exposureEV
        next.light.gamma = estimate.gamma
        commitEdit(next)
        statusMessage = L10n.string("status.auto_light_applied")
    }

    func copyPathToPasteboard(of pane: ImagePaneState) {
        guard let path = pane.loadedImage?.url.path else {
            statusMessage = L10n.string("status.copy_path_failed")
            return
        }

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(path, forType: .string)
        statusMessage = L10n.string("status.copy_path_success")
    }

    var histogramReferenceLabel: String? {
        readoutReferencePane?.title
    }

    func updatePixelReadout(normalizedPoint: CGPoint, from paneID: UUID) {
        guard activePane?.id == paneID else {
            return
        }

        guard
            let activePane,
            let cgImage = adjustedImageCache[activePane.id] ?? activePane.loadedImage?.cgImage
        else {
            publishPixelReadoutState(active: nil, reference: nil, deltaE: nil)
            return
        }

        let activeReadout = PixelSampler.sample(
            cgImage: cgImage,
            normalizedPoint: normalizedPoint,
            sampleSize: adjustments.inspector.pixelSampleSize
        )

        guard let referencePane = readoutReferencePane else {
            publishPixelReadoutState(active: activeReadout, reference: nil, deltaE: nil)
            return
        }

        guard let referenceImage = adjustedImageCache[referencePane.id] ?? referencePane.loadedImage?.cgImage else {
            publishPixelReadoutState(active: activeReadout, reference: nil, deltaE: nil)
            return
        }

        let referenceReadout = PixelSampler.sample(
            cgImage: referenceImage,
            normalizedPoint: normalizedPoint,
            sampleSize: adjustments.inspector.pixelSampleSize
        )

        let deltaE: Double?
        if referenceReadout != .empty {
            deltaE = PixelDelta.deltaE(readoutA: referenceReadout, readoutB: activeReadout)
        } else {
            deltaE = nil
        }

        publishPixelReadoutState(active: activeReadout, reference: referenceReadout, deltaE: deltaE)
    }

    func clearPixelReadout() {
        publishPixelReadoutState(active: nil, reference: nil, deltaE: nil)
    }

    func copyAdjustmentsToPasteboard() {
        AdjustmentPresetStore.copyToPasteboard(adjustments.adjustmentValues)
        statusMessage = L10n.string("status.adjustments_copied")
    }

    func pasteAdjustmentsFromPasteboard() {
        guard let values = AdjustmentPresetStore.pasteFromPasteboard() else {
            statusMessage = L10n.string("status.adjustments_paste_failed")
            return
        }

        commitAdjustments(values.applying(to: latestAdjustments))
        statusMessage = L10n.string("status.adjustments_pasted")
    }

    func saveCurrentAdjustmentsAsPreset(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return
        }

        let preset = SavedAdjustmentPreset(name: trimmed, values: adjustments.adjustmentValues)
        savedPresets.append(preset)
        AdjustmentPresetStore.savePresets(savedPresets)
        statusMessage = L10n.string("status.preset_saved", trimmed)
    }

    func loadPreset(_ preset: SavedAdjustmentPreset) {
        commitAdjustments(preset.values.applying(to: latestAdjustments))
        statusMessage = L10n.string("status.preset_loaded", preset.name)
    }

    func deletePreset(_ preset: SavedAdjustmentPreset) {
        savedPresets.removeAll { $0.id == preset.id }
        AdjustmentPresetStore.savePresets(savedPresets)
    }

    var activePaneIsBelowActualPixels: Bool {
        guard let viewport = activePane?.viewport else {
            return true
        }

        return viewport.zoomMode != .actual && viewport.zoomScale < 0.999
    }

    private func resampleActivePixelReadout() {
        guard
            let paneID = activePane?.id,
            let readout = activePixelReadout
        else {
            return
        }

        updatePixelReadout(
            normalizedPoint: CGPoint(x: readout.normalizedX, y: readout.normalizedY),
            from: paneID
        )
    }

    private func load(
        url: URL,
        into pane: ImagePaneState,
        restoringViewport: ViewportState? = nil,
        activates: Bool = true
    ) {
        let url = FileAccessStore.shared.restore(url)
        pane.loadToken = UUID()
        let loadToken = pane.loadToken
        if activates {
            // Queued edits belong to the pane that was active when they were made.
            flushPendingAdjustments()
            activePaneID = pane.id
        }

        publishOnNextMainTurn { [weak self] in
            guard pane.loadToken == loadToken else {
                return
            }
            pane.loadState = .loading
            pane.loadedImage = nil
            pane.renderedCGImage = nil
            pane.viewport = restoringViewport ?? ViewportState()
            self?.adjustedImageCache.removeValue(forKey: pane.id)
            if pane.id == self?.activePane?.id {
                self?.activeHistogram = nil
                self?.clearPixelReadout()
            }
            self?.statusMessage = L10n.string("status.loading_file", url.lastPathComponent)
        }

        Task {
            await ImageDecodeRenderer.shared.invalidate(url: url)
            do {
                let image = try await imageLoader.loadImage(from: url)
                FileAccessStore.shared.remember(url)
                await MainActor.run { [weak self] in
                    guard let self, pane.loadToken == loadToken else {
                        return
                    }

                    self.publishOnNextMainTurn { [weak self] in
                        guard let self, pane.loadToken == loadToken else {
                            return
                        }

                        pane.loadedImage = image
                        pane.renderedCGImage = image.cgImage
                        pane.renderedPixelScale = CGSize(width: 1, height: 1)
                        pane.loadState = .ready
                        pane.viewport = (restoringViewport ?? ViewportState()).clamped()
                        self.statusMessage = image.isPreview
                            ? L10n.string("status.loaded_preview", image.metadata.fileName)
                            : L10n.string("status.loaded_file", image.metadata.fileName)
                        if pane.id == self.activePane?.id {
                            self.loadOpticsForActivePane()
                        }
                        self.scheduleWorkspaceSnapshotSave()
                        self.requestRender()
                    }
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self, pane.loadToken == loadToken else {
                        return
                    }

                    self.publishOnNextMainTurn { [weak self] in
                        guard let self, pane.loadToken == loadToken else {
                            return
                        }
                        pane.loadState = .failed(error.localizedDescription)
                        pane.renderedCGImage = nil
                        self.statusMessage = error.localizedDescription
                    }
                }
            }
        }
    }

    private func mutateActiveViewport(_ transform: (inout ViewportState) -> Void) {
        applyMutateActiveViewport(transform)
    }

    /// Asks for a render of the visible panes. Renders run one at a time and always use the latest
    /// state, so a continuous drag keeps updating instead of queueing up or cancelling work.
    private func requestRender() {
        needsRender = true
        guard renderTask == nil else {
            return
        }

        renderTask = Task { @MainActor [weak self] in
            while self?.needsRender == true {
                // Collect changes that arrive together before starting.
                try? await Task.sleep(nanoseconds: 30_000_000)
                self?.needsRender = false
                await self?.renderVisiblePanes()
            }
            self?.renderTask = nil
        }
    }

    private struct RenderTarget {
        let pane: ImagePaneState
        let loadedImage: LoadedImage
        let loadToken: UUID
        let adjustments: ComparisonAdjustments
    }

    private static let previewDimension = 1024

    private func renderVisiblePanes() async {
        let currentAdjustments = adjustments
        let compareMode = activeCompareMode
        let forceClippingOverlay = emphasizesClippingIndicators
        let bypass = temporaryBypassPreview || currentAdjustments.inspector.bypassAllAdjustments
        let maxDimension = usesPreviewQuality ? Self.previewDimension : nil
        let activeID = activePane?.id

        let targets = visiblePanes.compactMap { pane -> RenderTarget? in
            guard let loadedImage = pane.loadedImage else {
                return nil
            }

            var paneAdjustments = currentAdjustments
            if pane.id != activeID {
                paneAdjustments.optics = opticsByFilePath[loadedImage.url.path] ?? .neutral
            }
            return RenderTarget(
                pane: pane,
                loadedImage: loadedImage,
                loadToken: pane.loadToken,
                adjustments: paneAdjustments
            )
        }
        guard !targets.isEmpty else {
            return
        }

        var adjustedImages: [UUID: CGImage] = [:]
        await withTaskGroup(of: (UUID, CGImage).self) { group in
            for target in targets {
                let paneID = target.pane.id
                let loadedImage = target.loadedImage
                let paneAdjustments = target.adjustments
                group.addTask { [imageAdjustmentRenderer] in
                    let adjusted = await imageAdjustmentRenderer.render(
                        loadedImage,
                        adjustments: paneAdjustments,
                        forceBypass: bypass,
                        maxPreviewDimension: maxDimension
                    )
                    return (paneID, adjusted ?? loadedImage.cgImage)
                }
            }
            for await (id, image) in group {
                adjustedImages[id] = image
            }
        }

        // Difference, ΔE and wipe show one combined image, sized like the first pane, in both panes.
        var composite: CGImage?
        if
            layout == .two, compareMode.requiresTwoPanes, compareMode != .blink, targets.count == 2,
            let left = adjustedImages[targets[0].pane.id],
            let right = adjustedImages[targets[1].pane.id]
        {
            composite = await twoPaneAnalysisRenderer.render(
                leftImage: left,
                rightImage: right,
                mode: compareMode,
                settings: currentAdjustments.compareMode
            )
        }

        for target in targets {
            let pane = target.pane
            guard let adjusted = adjustedImages[pane.id] else {
                continue
            }

            let finalImage: CGImage
            if let composite {
                finalImage = composite
            } else {
                finalImage = await imageAnalysisRenderer.render(
                    baseCGImage: adjusted,
                    adjustments: currentAdjustments,
                    forceClippingOverlay: forceClippingOverlay
                ) ?? adjusted
            }
            // Measures the picture itself, like the pixel readout, not the colors of an analysis overlay.
            let histogram = pane.id == activeID ? await Self.histogram(of: adjusted) : nil

            // The pane may have been given another image while this one was rendering.
            guard pane.loadToken == target.loadToken, pane.loadedImage?.url == target.loadedImage.url else {
                continue
            }

            let scaleSource = composite == nil ? target.loadedImage : targets[0].loadedImage
            pane.renderedCGImage = finalImage
            pane.renderedPixelScale = Self.pixelScale(of: scaleSource.cgImage, maxDimension: maxDimension)
            adjustedImageCache[pane.id] = adjusted
            if let histogram, pane.id == activePane?.id {
                activeHistogram = histogram
                resampleActivePixelReadout()
            }
        }
    }

    /// Full-resolution pixels represented by one pixel of a render limited to `maxDimension`.
    private static func pixelScale(of image: CGImage, maxDimension: Int?) -> CGSize {
        guard let maxDimension else {
            return CGSize(width: 1, height: 1)
        }

        let reduced = ImagePreviewScaler.targetSize(width: image.width, height: image.height, maxDimension: maxDimension)
        return CGSize(
            width: CGFloat(image.width) / CGFloat(reduced.width),
            height: CGFloat(image.height) / CGFloat(reduced.height)
        )
    }

    private nonisolated static func histogram(of image: CGImage) async -> ImageHistogram {
        HistogramComputer.compute(from: image)
    }

    private func sanitizeCompareModeForLayout() {
        guard !CompareMode.cases(for: layout).contains(adjustments.compareMode.mode) else {
            return
        }

        var next = latestAdjustments
        next.compareMode.mode = .normal
        commitAdjustments(next)
    }

    private func updateBlinkTimer() {
        let interval = isBlinkCompareActive ? max(0.25, adjustments.compareMode.blinkIntervalSeconds) : nil
        guard interval != blinkInterval else {
            return
        }

        blinkTask?.cancel()
        blinkTask = nil
        blinkInterval = interval

        guard let interval else {
            blinkShowsSecondary = false
            return
        }

        // A task instead of a run loop timer: it can't fire late after being cancelled, ends with
        // the store, and keeps going while the main thread is busy.
        blinkTask = Task { [weak self] in
            while true {
                try? await Task.sleep(for: .seconds(interval))
                guard !Task.isCancelled, let self else {
                    return
                }
                self.blinkShowsSecondary.toggle()
            }
        }
    }

    private func scheduleAdjustmentAutosave() {
        autosaveTask?.cancel()
        autosaveTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(nanoseconds: 400_000_000)
            } catch {
                return
            }

            guard let self else {
                return
            }

            AdjustmentSessionPersistence.saveValues(self.adjustments.adjustmentValues)
            PaneOpticsStore.save(self.opticsByFilePath)
        }
    }

    private func persistSession(to url: URL) {
        let document = makeSessionDocument()
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(document)
            try data.write(to: url, options: .atomic)
            FileAccessStore.shared.remember(url)
            RecentSessionsStore.record(url)
            reloadRecentSessions()
            statusMessage = L10n.string("status.session_saved", url.lastPathComponent)
        } catch {
            statusMessage = L10n.string("status.session_save_failed", error.localizedDescription)
        }
    }

    @discardableResult
    func loadSession(from url: URL) -> Bool {
        let url = FileAccessStore.shared.restore(url)
        do {
            let data = try Data(contentsOf: url)
            let raw = try JSONDecoder().decode(ComparisonSessionDocument.self, from: data)
            let document = ComparisonSessionDocument.migrate(raw)
            applySessionDocument(document)
            FileAccessStore.shared.remember(url)
            RecentSessionsStore.record(url)
            reloadRecentSessions()
            statusMessage = L10n.string("status.session_loaded", url.lastPathComponent)
            return true
        } catch {
            statusMessage = L10n.string("status.session_load_failed", error.localizedDescription)
            return false
        }
    }

    private func makeSessionDocument() -> ComparisonSessionDocument {
        flushPendingAdjustments()
        // Session files get shared, so only include optics for the images in this session.
        let sessionPaths = Set(panes.compactMap { $0.loadedImage?.url.path })
        return ComparisonSessionDocument(
            layout: layout,
            linkMode: linkMode,
            adjustments: adjustments.adjustmentValues,
            inspector: adjustments.inspector,
            opticsByFilePath: opticsByFilePath.filter { sessionPaths.contains($0.key) },
            panes: panes.compactMap { pane in
                guard let path = pane.loadedImage?.url.path else {
                    return nil
                }

                return PaneSessionState(
                    slot: pane.slot,
                    filePath: path,
                    viewport: pane.viewport
                )
            }
        )
    }

    private func applySessionDocument(_ document: ComparisonSessionDocument) {
        // Clear the old images first so nothing below is attributed to their files.
        pendingAdjustments = nil
        for pane in panes {
            // A new token makes loads that are still running discard their result.
            pane.loadToken = UUID()
            pane.loadedImage = nil
            pane.renderedCGImage = nil
            pane.loadState = .empty
            pane.viewport = ViewportState()
        }
        adjustedImageCache.removeAll()
        activeHistogram = nil
        highlightRect = nil
        clearPixelReadout()

        layout = document.layout
        linkMode = document.linkMode

        let paneStates = document.panes.sorted { $0.slot < $1.slot }
        for paneState in paneStates {
            // Files outside this session keep the optics stored for them.
            opticsByFilePath[paneState.filePath] = document.opticsByFilePath[paneState.filePath]
        }
        PaneOpticsStore.save(opticsByFilePath)

        let firstState = paneStates.first
        activePaneID = panes.first(where: { $0.slot == firstState?.slot })?.id ?? panes.first?.id

        var next = ComparisonAdjustments()
        if let inspector = document.inspector {
            next.inspector = inspector
        } else {
            next.inspector.expandedSections = InspectorPreferences.loadExpandedSections()
        }
        next = document.adjustments.applying(to: next)
        next.optics = firstState.flatMap { opticsByFilePath[$0.filePath] } ?? .neutral
        if !CompareMode.cases(for: layout).contains(next.compareMode.mode) {
            next.compareMode.mode = .normal
        }
        adjustments = next

        restorePanes(paneStates)
        updateBlinkTimer()
    }

    private func restorePanes(_ paneStates: [PaneSessionState]) {
        for paneState in paneStates {
            guard let pane = panes.first(where: { $0.slot == paneState.slot }) else {
                continue
            }

            load(
                url: URL(fileURLWithPath: paneState.filePath),
                into: pane,
                restoringViewport: paneState.viewport,
                activates: false
            )
        }
    }

    private func installBypassKeyMonitor() {
        let monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] event in
            guard let self else {
                return event
            }

            // keyCode 42 = backslash on ANSI/ISO keyboards, independent of locale.
            guard event.keyCode == 42 else {
                return event
            }

            // Leave typing (preset names, slider values) and shortcuts alone. Releases always
            // pass through so the preview cannot get stuck.
            if event.type == .keyDown {
                let isTyping = NSApp.keyWindow?.firstResponder is NSText
                let hasShortcutModifier = !event.modifierFlags.isDisjoint(with: [.command, .control, .option])
                guard !isTyping, !hasShortcutModifier else {
                    return event
                }
            }

            Task { @MainActor in
                switch event.type {
                case .keyDown:
                    self.setTemporaryBypassPreview(true)
                case .keyUp:
                    self.setTemporaryBypassPreview(false)
                default:
                    break
                }
            }

            return event
        }
        if let monitor {
            bypassKeyMonitorHandle = KeyMonitorHandle(monitor)
        }

        // The key-up event is lost when the user switches apps while holding the key.
        resignActiveObserver = NotificationObserverHandle(
            NotificationCenter.default.addObserver(
                forName: NSApplication.didResignActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.setTemporaryBypassPreview(false)
                }
            }
        )
    }

    private func refreshActiveHistogram() {
        let cgImage = activePane.flatMap { adjustedImageCache[$0.id] ?? $0.loadedImage?.cgImage }
        let histogram = cgImage.map { HistogramComputer.compute(from: $0) }
        publishOnNextMainTurn { [weak self] in
            self?.activeHistogram = histogram
        }
    }

    private func publishOnNextMainTurn(_ update: @escaping @MainActor () -> Void) {
        Task { @MainActor in
            update()
        }
    }

    private func commitAdjustments(_ next: ComparisonAdjustments) {
        guard latestAdjustments != next else {
            return
        }
        pendingAdjustments = next
        guard !isAdjustmentCommitScheduled else {
            return
        }
        isAdjustmentCommitScheduled = true
        Task { @MainActor [weak self] in
            self?.isAdjustmentCommitScheduled = false
            self?.flushPendingAdjustments()
        }
    }

    private func flushPendingAdjustments() {
        guard let pending = pendingAdjustments else {
            return
        }
        pendingAdjustments = nil
        guard adjustments != pending else {
            return
        }
        adjustments = pending
    }

    private func processAdjustmentsChange(from oldValue: ComparisonAdjustments, to newValue: ComparisonAdjustments) {
        if newValue.inspector.expandedSections != oldValue.inspector.expandedSections {
            InspectorPreferences.saveExpandedSections(newValue.inspector.expandedSections)
        }

        if newValue.inspector.histogramDisplayMode != oldValue.inspector.histogramDisplayMode {
            InspectorPreferences.saveHistogramDisplayMode(newValue.inspector.histogramDisplayMode)
        }

        updateBlinkTimer()

        if newValue.inspector.pixelSampleSize != oldValue.inspector.pixelSampleSize {
            resampleActivePixelReadout()
        }

        requestRender()
        scheduleAdjustmentAutosave()
    }

    private func applyViewportUpdate(from paneID: UUID, viewport: ViewportState) {
        guard let sourcePane = panes.first(where: { $0.id == paneID }) else {
            return
        }

        let clamped = viewport.clamped()
        if sourcePane.viewport != clamped {
            sourcePane.viewport = clamped
            scheduleWorkspaceSnapshotSave()
        }

        guard linkMode == .synced else {
            return
        }

        for pane in visiblePanes where pane.id != paneID && pane.loadedImage != nil {
            pane.viewport = clamped
        }
    }

    private func applyMutateActiveViewport(_ transform: (inout ViewportState) -> Void) {
        guard let activePane else {
            return
        }

        var next = activePane.viewport
        transform(&next)
        next = next.clamped()
        activePane.viewport = next
        scheduleWorkspaceSnapshotSave()

        guard linkMode == .synced else {
            return
        }

        for pane in visiblePanes where pane.id != activePane.id && pane.loadedImage != nil {
            pane.viewport = next
        }
    }

    private func publishPixelReadoutState(
        active: PixelReadout?,
        reference: PixelReadout?,
        deltaE: Double?
    ) {
        publishOnNextMainTurn { [weak self] in
            self?.activePixelReadout = active
            self?.referencePixelReadout = reference
            self?.activePixelDeltaE = deltaE
        }
    }

    private func storeOpticsForActivePane() {
        guard let path = activePane?.loadedImage?.url.path else {
            return
        }

        // Missing entries mean neutral, which keeps the store from growing with every file opened.
        opticsByFilePath[path] = adjustments.optics.isNeutral ? nil : adjustments.optics
    }

    private func loadOpticsForActivePane() {
        guard let path = activePane?.loadedImage?.url.path else {
            return
        }

        flushPendingAdjustments()
        // Applied right away: a queued change could land after yet another pane is selected.
        adjustments.optics = opticsByFilePath[path] ?? .neutral
    }

    private func writePNG(cgImage: CGImage, to url: URL) -> Bool {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return false
        }

        CGImageDestinationAddImage(destination, cgImage, nil)
        return CGImageDestinationFinalize(destination)
    }

    private func writeTIFF(cgImage: CGImage, to url: URL) -> Bool {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.tiff.identifier as CFString, 1, nil) else {
            return false
        }

        CGImageDestinationAddImage(destination, cgImage, nil)
        return CGImageDestinationFinalize(destination)
    }

    private func scheduleWorkspaceSnapshotSave() {
        snapshotTask?.cancel()
        snapshotTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(nanoseconds: 350_000_000)
            } catch {
                return
            }

            self?.persistWorkspaceSnapshot()
        }
    }

    private func persistWorkspaceSnapshot() {
        let paneStates = panes.compactMap { pane -> PaneSessionState? in
            guard let path = pane.loadedImage?.url.path else {
                return nil
            }

            return PaneSessionState(slot: pane.slot, filePath: path, viewport: pane.viewport)
        }

        guard !paneStates.isEmpty else {
            return
        }

        WorkspaceSnapshotPersistence.save(
            WorkspaceSnapshot(layout: layout, linkMode: linkMode, panes: paneStates)
        )
    }

    private func restoreWorkspaceSnapshotIfNeeded() {
        guard let snapshot = WorkspaceSnapshotPersistence.load() else {
            return
        }

        layout = snapshot.restoredLayout
        linkMode = snapshot.linkMode

        let paneStates = snapshot.panes.sorted { $0.slot < $1.slot }
        activePaneID = panes.first(where: { $0.slot == paneStates.first?.slot })?.id ?? panes.first?.id
        restorePanes(paneStates)

        statusMessage = L10n.string("status.workspace_snapshot_restored")
    }

    private func remindActualPixelsIfNeeded(for mode: CompareMode) {
        guard activePaneIsBelowActualPixels else {
            return
        }

        switch mode {
        case .noiseEmphasis, .edgeMap:
            statusMessage = L10n.string("status.zoom_hint_noise_detail")
        default:
            break
        }
    }
}
