import AppKit
import SwiftUI

struct ImageCanvasView: NSViewRepresentable {
    let loadedImage: LoadedImage
    let displayCGImage: CGImage
    let displaySize: CGSize
    let viewport: ViewportState
    let highlightRect: CGRect?
    let showCropOverlay: Bool
    let cropRectNormalized: CGRect
    let allowsCropEditing: Bool
    let locksCropAspect: Bool
    /// Where the wipe divider sits, as a fraction of the image width; nil outside wipe mode.
    var wipePosition: Double?
    let onViewportChange: (ViewportState) -> Void
    let onDisplayedRegionChange: (_ scale: CGFloat, _ visibleRect: CGRect) -> Void
    let onSelect: () -> Void
    var onCropRectChange: ((CGRect) -> Void)?
    var onWipePositionChange: ((Double) -> Void)?
    var onImageCursorMove: ((CGPoint) -> Void)?

    func makeCoordinator() -> Coordinator {
        Coordinator(
            onViewportChange: onViewportChange,
            onDisplayedRegionChange: onDisplayedRegionChange,
            onSelect: onSelect
        )
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.contentView = CenteringClipView()
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.drawsBackground = false
        scrollView.allowsMagnification = true
        scrollView.minMagnification = 0.05
        scrollView.maxMagnification = 20.0
        scrollView.hasHorizontalScroller = true
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.contentView.postsBoundsChangedNotifications = true
        scrollView.postsFrameChangedNotifications = true

        let documentView = ImageDocumentView()
        documentView.owningScrollView = scrollView
        documentView.onSelect = { [weak coordinator = context.coordinator] in
            coordinator?.handleSelection()
        }
        documentView.onImageCursorMove = { [weak coordinator = context.coordinator] point in
            coordinator?.onImageCursorMove?(point)
        }
        scrollView.documentView = documentView

        context.coordinator.attach(to: scrollView, documentView: documentView)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.onViewportChange = onViewportChange
        context.coordinator.onDisplayedRegionChange = onDisplayedRegionChange
        context.coordinator.onSelect = onSelect
        context.coordinator.onImageCursorMove = onImageCursorMove
        if let documentView = scrollView.documentView as? ImageDocumentView {
            documentView.wipePosition = wipePosition
            documentView.onWipePositionChange = onWipePositionChange
        }
        context.coordinator.update(
            scrollView: scrollView,
            loadedImage: loadedImage,
            displayCGImage: displayCGImage,
            displaySize: displaySize,
            viewport: viewport,
            highlightRect: highlightRect,
            showCropOverlay: showCropOverlay,
            cropRectNormalized: cropRectNormalized,
            allowsCropEditing: allowsCropEditing,
            locksCropAspect: locksCropAspect,
            onCropRectChange: onCropRectChange
        )
    }

    static func dismantleNSView(_ scrollView: NSScrollView, coordinator: Coordinator) {
        coordinator.detach()
        scrollView.documentView = nil
    }

    @MainActor
    final class Coordinator: NSObject {
        private struct PendingViewportApplication {
            let viewport: ViewportState
            let documentSize: CGSize
            let imageChanged: Bool
        }

        var onViewportChange: (ViewportState) -> Void
        var onDisplayedRegionChange: (CGFloat, CGRect) -> Void
        var onSelect: () -> Void
        var onImageCursorMove: ((CGPoint) -> Void)?

        private weak var scrollView: NSScrollView?
        private weak var documentView: ImageDocumentView?
        private var observers: [NSObjectProtocol] = []
        private var isApplyingState = false
        private var lastImageURL: URL?
        private var pendingViewportApplication: PendingViewportApplication?
        private var viewportApplicationScheduled = false
        private var appliedViewport: ViewportState?
        private var appliedScale: CGFloat = 1
        private var appliedDocumentSize = CGSize.zero
        private var appliedFrameSize = CGSize.zero
        /// Viewports this view reported itself. The store echoes them back asynchronously, and applying
        /// a stale echo would fight the user's ongoing scroll.
        private var reportedViewports: [ViewportState] = []

        init(
            onViewportChange: @escaping (ViewportState) -> Void,
            onDisplayedRegionChange: @escaping (CGFloat, CGRect) -> Void,
            onSelect: @escaping () -> Void
        ) {
            self.onViewportChange = onViewportChange
            self.onDisplayedRegionChange = onDisplayedRegionChange
            self.onSelect = onSelect
        }

        func handleSelection() {
            onSelect()
        }

        fileprivate func attach(to scrollView: NSScrollView, documentView: ImageDocumentView) {
            self.scrollView = scrollView
            self.documentView = documentView

            // These arrive synchronously on the main thread. They must be handled right away, while
            // `isApplyingState` still tells programmatic changes apart from the user's.
            func observe(_ name: Notification.Name, of object: NSView, _ action: @escaping @MainActor (Coordinator) -> Void) {
                observers.append(
                    NotificationCenter.default.addObserver(forName: name, object: object, queue: .main) { [weak self] _ in
                        MainActor.assumeIsolated {
                            if let self {
                                action(self)
                            }
                        }
                    }
                )
            }

            observe(NSView.boundsDidChangeNotification, of: scrollView.contentView) { $0.reportViewportChange() }
            observe(NSScrollView.didEndLiveMagnifyNotification, of: scrollView) { $0.reportViewportChange() }
            observe(NSScrollView.didEndLiveScrollNotification, of: scrollView) { $0.reportViewportChange() }
            observe(NSView.frameDidChangeNotification, of: scrollView) { $0.handleResize() }
        }

        fileprivate func detach() {
            let center = NotificationCenter.default
            for observer in observers {
                center.removeObserver(observer)
            }
            observers.removeAll()
        }

        func update(
            scrollView: NSScrollView,
            loadedImage: LoadedImage,
            displayCGImage: CGImage,
            displaySize: CGSize,
            viewport: ViewportState,
            highlightRect: CGRect?,
            showCropOverlay: Bool,
            cropRectNormalized: CGRect,
            allowsCropEditing: Bool,
            locksCropAspect: Bool,
            onCropRectChange: ((CGRect) -> Void)?
        ) {
            guard let documentView = scrollView.documentView as? ImageDocumentView else {
                return
            }

            let imageChanged = lastImageURL != loadedImage.url
            lastImageURL = loadedImage.url

            documentView.image = NSImage(cgImage: displayCGImage, size: displaySize)
            documentView.imageSize = displaySize
            documentView.rotationQuarterTurns = viewport.rotationQuarterTurns
            documentView.highlightRectNormalized = highlightRect?.clampedUnit()
            documentView.showCropOverlay = showCropOverlay
            documentView.cropRectNormalized = cropRectNormalized.clampedUnit()
            documentView.allowsCropEditing = allowsCropEditing
            documentView.locksCropAspect = locksCropAspect
            documentView.onCropRectChange = onCropRectChange
            documentView.displayScale = viewport.zoomScale
            isApplyingState = true
            let documentSize = documentView.updateDocumentSize()
            isApplyingState = false

            pendingViewportApplication = PendingViewportApplication(
                viewport: viewport.clamped(),
                documentSize: documentSize,
                imageChanged: imageChanged || pendingViewportApplication?.imageChanged == true
            )
            scheduleViewportApplication()
        }

        private func scheduleViewportApplication() {
            guard !viewportApplicationScheduled else {
                return
            }

            viewportApplicationScheduled = true
            DispatchQueue.main.async { [weak self] in
                guard let self else {
                    return
                }

                self.viewportApplicationScheduled = false
                guard
                    let pending = self.pendingViewportApplication,
                    let scrollView = self.scrollView
                else {
                    return
                }

                self.pendingViewportApplication = nil
                self.applyViewport(
                    pending.viewport,
                    to: scrollView,
                    documentSize: pending.documentSize,
                    imageChanged: pending.imageChanged
                )
            }
        }

        private func applyViewport(
            _ viewport: ViewportState,
            to scrollView: NSScrollView,
            documentSize: CGSize,
            imageChanged: Bool
        ) {
            guard
                documentSize.width > 0,
                documentSize.height > 0,
                let documentView = documentView
            else {
                return
            }

            let layoutChanged = imageChanged
                || documentSize != appliedDocumentSize
                || scrollView.frame.size != appliedFrameSize
            if !layoutChanged, reportedViewports.contains(where: { $0.isNearlyEqual(to: viewport) }) {
                return
            }
            reportedViewports.removeAll()

            isApplyingState = true
            defer { isApplyingState = false }

            let desiredCenter = CGPoint(
                x: viewport.normalizedCenter.x * documentSize.width,
                y: viewport.normalizedCenter.y * documentSize.height
            )

            let desiredScale: CGFloat
            switch viewport.zoomMode {
            case .fit:
                desiredScale = fitScale(documentSize: documentSize, availableSize: scrollView.frame.size)
            case .actual:
                desiredScale = 1.0
            case .manual:
                desiredScale = viewport.zoomScale
            }

            let clampedScale = min(max(desiredScale, scrollView.minMagnification), scrollView.maxMagnification)
            if imageChanged || abs(scrollView.magnification - clampedScale) > 0.001 {
                scrollView.setMagnification(clampedScale, centeredAt: desiredCenter)
            }

            documentView.displayScale = clampedScale
            let clipView = scrollView.contentView
            let targetOrigin = clipView.constrainBoundsRect(
                CGRect(
                    x: desiredCenter.x - (clipView.bounds.width / 2),
                    y: desiredCenter.y - (clipView.bounds.height / 2),
                    width: clipView.bounds.width,
                    height: clipView.bounds.height
                )
            ).origin

            if pointsDiffer(scrollView.contentView.bounds.origin, targetOrigin, tolerance: 0.5) {
                scrollView.contentView.scroll(to: targetOrigin)
                scrollView.reflectScrolledClipView(scrollView.contentView)
            }

            appliedViewport = viewport
            appliedScale = clampedScale
            appliedDocumentSize = documentSize
            appliedFrameSize = scrollView.frame.size
            if let visible = normalizedVisibleRect() {
                onDisplayedRegionChange(clampedScale, visible)
            }
        }

        /// Keeps "fit" fitting, and other modes centered, when the pane changes size.
        private func handleResize() {
            guard
                let scrollView,
                let documentView,
                scrollView.frame.size != appliedFrameSize,
                pendingViewportApplication == nil,
                let appliedViewport
            else {
                return
            }

            pendingViewportApplication = PendingViewportApplication(
                viewport: appliedViewport,
                documentSize: documentView.bounds.size,
                imageChanged: false
            )
            scheduleViewportApplication()
        }

        private func normalizedVisibleRect() -> CGRect? {
            guard let scrollView, let bounds = documentView?.bounds, bounds.width > 0, bounds.height > 0 else {
                return nil
            }

            let visible = scrollView.documentVisibleRect
            return CGRect(
                x: visible.minX / bounds.width,
                y: visible.minY / bounds.height,
                width: visible.width / bounds.width,
                height: visible.height / bounds.height
            ).clampedUnit()
        }

        private func reportViewportChange() {
            if documentView?.wipePosition != nil {
                // The divider's handle stays in the middle of the visible part.
                documentView?.needsDisplay = true
            }
            guard
                !isApplyingState,
                let scrollView,
                let documentView,
                // Bounds also change while the pane is resized; handleResize() deals with that.
                scrollView.frame.size == appliedFrameSize,
                let normalizedVisible = normalizedVisibleRect()
            else {
                return
            }

            // The pane can be larger than the image, so use the part of the image that is visible.
            let normalizedCenter = CGPoint(x: normalizedVisible.midX, y: normalizedVisible.midY)
            documentView.displayScale = scrollView.magnification
            // Panning keeps the "fit" or "100%" mode; only an actual zoom turns it into a manual one.
            let keepsMode = abs(scrollView.magnification - appliedScale) < 0.0005
            let viewport = ViewportState(
                zoomMode: keepsMode ? appliedViewport?.zoomMode ?? .manual : .manual,
                zoomScale: scrollView.magnification,
                normalizedCenter: normalizedCenter,
                visibleRectNormalized: normalizedVisible,
                rotationQuarterTurns: documentView.rotationQuarterTurns
            ).clamped()
            guard appliedViewport?.isNearlyEqual(to: viewport) != true else {
                return
            }

            appliedViewport = viewport
            appliedScale = scrollView.magnification
            reportedViewports.append(viewport)
            if reportedViewports.count > 64 {
                reportedViewports.removeFirst()
            }
            DispatchQueue.main.async { [onViewportChange] in
                onViewportChange(viewport)
            }
        }

        /// `availableSize` is in screen points; the clip view's bounds would already include the zoom.
        private func fitScale(documentSize: CGSize, availableSize: CGSize) -> CGFloat {
            guard documentSize.width > 0, documentSize.height > 0 else {
                return 1
            }

            return min(availableSize.width / documentSize.width, availableSize.height / documentSize.height)
        }

        private func pointsDiffer(_ lhs: CGPoint, _ rhs: CGPoint, tolerance: CGFloat) -> Bool {
            abs(lhs.x - rhs.x) > tolerance || abs(lhs.y - rhs.y) > tolerance
        }
    }
}

/// Keeps an image that is smaller than the pane in its middle instead of in the top left corner.
private final class CenteringClipView: NSClipView {
    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var rect = super.constrainBoundsRect(proposedBounds)
        guard let documentFrame = documentView?.frame else {
            return rect
        }

        if rect.width > documentFrame.width {
            rect.origin.x = documentFrame.midX - (rect.width / 2)
        }
        if rect.height > documentFrame.height {
            rect.origin.y = documentFrame.midY - (rect.height / 2)
        }
        return rect
    }
}

fileprivate final class ImageDocumentView: NSView {
    weak var owningScrollView: NSScrollView?
    var onSelect: () -> Void = {}
    var image: NSImage?
    var imageSize = CGSize(width: 1, height: 1)
    var rotationQuarterTurns = 0
    var highlightRectNormalized: CGRect?
    var showCropOverlay = false
    var cropRectNormalized = GeometryAdjustments.defaultCropRect
    var allowsCropEditing = false
    var locksCropAspect = true
    var onCropRectChange: ((CGRect) -> Void)?
    var displayScale: CGFloat = 1
    var onImageCursorMove: ((CGPoint) -> Void)?
    var wipePosition: Double?
    var onWipePositionChange: ((Double) -> Void)?

    private var isDraggingWipe = false
    private var lastDragLocationInWindow: NSPoint?
    private var cropDragStartNormalized: CGPoint?
    private var cropDragPreviewRect: CGRect?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        clipsToBounds = true
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        for area in trackingAreas {
            removeTrackingArea(area)
        }

        addTrackingArea(
            NSTrackingArea(
                rect: bounds,
                options: [.activeInKeyWindow, .mouseMoved, .inVisibleRect],
                owner: self,
                userInfo: nil
            )
        )
    }

    override func mouseMoved(with event: NSEvent) {
        if wipePosition != nil {
            (isOnWipeDivider(event) ? NSCursor.resizeLeftRight : NSCursor.arrow).set()
        }
        reportCursor(at: event)
    }

    func updateDocumentSize() -> CGSize {
        let normalizedTurns = abs(rotationQuarterTurns % 2)
        let size = normalizedTurns == 1
            ? CGSize(width: max(imageSize.height, 1), height: max(imageSize.width, 1))
            : CGSize(width: max(imageSize.width, 1), height: max(imageSize.height, 1))
        if frame.size != size {
            setFrameSize(size)
        }
        needsDisplay = true
        return size
    }

    override func draw(_ dirtyRect: NSRect) {

        guard let image else {
            drawPlaceholder(in: dirtyRect)
            return
        }

        let drawSize = CGSize(width: max(imageSize.width, 1), height: max(imageSize.height, 1))
        let drawRect = CGRect(
            x: -drawSize.width / 2,
            y: -drawSize.height / 2,
            width: drawSize.width,
            height: drawSize.height
        )

        NSGraphicsContext.saveGraphicsState()
        let transform = NSAffineTransform()
        transform.translateX(by: bounds.midX, yBy: bounds.midY)
        transform.rotate(byDegrees: CGFloat(rotationQuarterTurns * 90))
        transform.concat()

        image.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)

        if showCropOverlay {
            drawCompositionOverlay(in: drawRect)
            let crop = (cropDragPreviewRect ?? cropRectNormalized).clampedUnit()
            // This view is flipped while crop rects measure y from the bottom.
            drawCropOverlay(in: drawRect, cropNormalized: CropGeometry.flippedVertically(crop))
        }

        if let wipePosition {
            drawWipeDivider(at: wipePosition, in: drawRect)
        }

        if let highlightRectNormalized, highlightRectNormalized.width > 0, highlightRectNormalized.height > 0 {
            let overlayRect = CGRect(
                x: drawRect.minX + (highlightRectNormalized.minX * drawRect.width),
                y: drawRect.minY + (highlightRectNormalized.minY * drawRect.height),
                width: highlightRectNormalized.width * drawRect.width,
                height: highlightRectNormalized.height * drawRect.height
            )

            NSColor.systemYellow.setStroke()
            let path = NSBezierPath(rect: overlayRect)
            path.lineWidth = max(1.5, 3.0 / max(displayScale, 0.001))
            path.stroke()
        }

        NSGraphicsContext.restoreGraphicsState()
    }

    override func mouseDown(with event: NSEvent) {
        onSelect()
        if isOnWipeDivider(event) {
            isDraggingWipe = true
            return
        }
        if allowsCropEditing, showCropOverlay, event.modifierFlags.contains(.option) {
            cropDragStartNormalized = normalizedImagePoint(from: convert(event.locationInWindow, from: nil))
            cropDragPreviewRect = cropRectNormalized
            lastDragLocationInWindow = nil
            reportCursor(at: event)
            return
        }

        lastDragLocationInWindow = event.locationInWindow
        reportCursor(at: event)
    }

    override func mouseDragged(with event: NSEvent) {
        if isDraggingWipe {
            let point = imagePoint(from: convert(event.locationInWindow, from: nil))
            onWipePositionChange?(min(max(point.x, 0), 1))
            return
        }

        if
            allowsCropEditing,
            showCropOverlay,
            let start = cropDragStartNormalized,
            let end = normalizedImagePoint(from: convert(event.locationInWindow, from: nil))
        {
            cropDragPreviewRect = CropGeometry.rect(from: start, to: end, locksAspect: locksCropAspect)
            needsDisplay = true
            return
        }

        guard
            let scrollView = owningScrollView,
            let lastDragLocationInWindow
        else {
            return
        }

        let nextLocationInWindow = event.locationInWindow
        // The mouse moves in screen points, the document scrolls in image pixels.
        let magnification = max(scrollView.magnification, 0.001)
        let delta = CGPoint(
            x: (nextLocationInWindow.x - lastDragLocationInWindow.x) / magnification,
            y: (nextLocationInWindow.y - lastDragLocationInWindow.y) / magnification
        )
        let clipView = scrollView.contentView
        let targetOrigin = clipView.constrainBoundsRect(
            clipView.bounds.offsetBy(dx: -delta.x, dy: delta.y)
        ).origin
        scrollView.contentView.scroll(to: targetOrigin)
        scrollView.reflectScrolledClipView(scrollView.contentView)
        self.lastDragLocationInWindow = nextLocationInWindow
    }

    override func mouseUp(with event: NSEvent) {
        if let cropDragPreviewRect {
            onCropRectChange?(cropDragPreviewRect.clampedUnit())
        }

        isDraggingWipe = false
        cropDragStartNormalized = nil
        cropDragPreviewRect = nil
        lastDragLocationInWindow = nil
        needsDisplay = true
    }

    private func isOnWipeDivider(_ event: NSEvent) -> Bool {
        guard let wipePosition else {
            return false
        }

        let point = imagePoint(from: convert(event.locationInWindow, from: nil))
        let distance = abs(point.x - wipePosition) * max(imageSize.width, 1) * displayScale
        return distance <= 10 && (0...1).contains(point.y)
    }

    private func drawWipeDivider(at position: Double, in drawRect: CGRect) {
        let unit = 1 / max(displayScale, 0.001)
        let x = drawRect.minX + (drawRect.width * position)

        func line(width: CGFloat, color: NSColor) {
            color.setFill()
            CGRect(x: x - (width / 2), y: drawRect.minY, width: width, height: drawRect.height).fill()
        }
        line(width: 4 * unit, color: .black.withAlphaComponent(0.35))
        line(width: 2 * unit, color: .white)

        let visible = visibleRect
        let middle = imagePoint(from: CGPoint(x: visible.midX, y: visible.midY))
        // This view is flipped while image points measure y from the bottom.
        let y = drawRect.minY + (drawRect.height * (1 - min(max(middle.y, 0), 1)))
        let radius = 13 * unit
        let handle = NSBezierPath(ovalIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
        NSColor.white.setFill()
        handle.fill()
        NSColor.black.withAlphaComponent(0.35).setStroke()
        handle.lineWidth = unit
        handle.stroke()

        let arrows = NSBezierPath()
        for direction in [-1.0, 1.0] {
            arrows.move(to: CGPoint(x: x + (direction * 3.5 * unit), y: y - (4 * unit)))
            arrows.line(to: CGPoint(x: x + (direction * 7.5 * unit), y: y))
            arrows.line(to: CGPoint(x: x + (direction * 3.5 * unit), y: y + (4 * unit)))
        }
        arrows.lineWidth = 1.8 * unit
        arrows.lineCapStyle = .round
        arrows.lineJoinStyle = .round
        NSColor.black.withAlphaComponent(0.8).setStroke()
        arrows.stroke()
    }

    private func reportCursor(at event: NSEvent) {
        let location = convert(event.locationInWindow, from: nil)
        guard let normalized = normalizedImagePoint(from: location) else {
            return
        }

        DispatchQueue.main.async { [onImageCursorMove, normalized] in
            onImageCursorMove?(normalized)
        }
    }

    private func normalizedImagePoint(from documentPoint: CGPoint) -> CGPoint? {
        let point = imagePoint(from: documentPoint)
        guard (0...1).contains(point.x), (0...1).contains(point.y) else {
            return nil
        }
        return point
    }

    /// Image position of a document point, y from the bottom; outside 0...1 beyond the image.
    private func imagePoint(from documentPoint: CGPoint) -> CGPoint {
        let centerX = bounds.midX
        let centerY = bounds.midY
        var local = CGPoint(x: documentPoint.x - centerX, y: documentPoint.y - centerY)

        let radians = -CGFloat(rotationQuarterTurns * 90) * .pi / 180
        let cosine = cos(radians)
        let sine = sin(radians)
        local = CGPoint(
            x: local.x * cosine - local.y * sine,
            y: local.x * sine + local.y * cosine
        )

        let width = max(imageSize.width, 1)
        let height = max(imageSize.height, 1)
        let normalizedX = (local.x + width / 2) / width
        let normalizedY = 1 - ((local.y + height / 2) / height)

        return CGPoint(x: normalizedX, y: normalizedY)
    }

    private func drawCropOverlay(in drawRect: CGRect, cropNormalized: CGRect) {
        let cropRect = CGRect(
            x: drawRect.minX + (cropNormalized.minX * drawRect.width),
            y: drawRect.minY + (cropNormalized.minY * drawRect.height),
            width: cropNormalized.width * drawRect.width,
            height: cropNormalized.height * drawRect.height
        )

        let dimAlpha: CGFloat = 0.42
        NSColor.black.withAlphaComponent(dimAlpha).setFill()

        if cropRect.minY > drawRect.minY {
            NSBezierPath(rect: CGRect(x: drawRect.minX, y: drawRect.minY, width: drawRect.width, height: cropRect.minY - drawRect.minY)).fill()
        }
        if cropRect.maxY < drawRect.maxY {
            NSBezierPath(rect: CGRect(x: drawRect.minX, y: cropRect.maxY, width: drawRect.width, height: drawRect.maxY - cropRect.maxY)).fill()
        }
        if cropRect.minX > drawRect.minX {
            NSBezierPath(rect: CGRect(x: drawRect.minX, y: cropRect.minY, width: cropRect.minX - drawRect.minX, height: cropRect.height)).fill()
        }
        if cropRect.maxX < drawRect.maxX {
            NSBezierPath(rect: CGRect(x: cropRect.maxX, y: cropRect.minY, width: drawRect.maxX - cropRect.maxX, height: cropRect.height)).fill()
        }

        NSColor.systemYellow.setStroke()
        let path = NSBezierPath(rect: cropRect)
        path.lineWidth = max(1.5, 2.5 / max(displayScale, 0.001))
        path.stroke()
    }

    private func drawCompositionOverlay(in drawRect: CGRect) {
        NSColor.white.withAlphaComponent(0.42).setStroke()
        let lineWidth = max(0.75, 1.25 / max(displayScale, 0.001))

        for fraction in [1.0 / 3.0, 2.0 / 3.0] {
            let vertical = NSBezierPath()
            let x = drawRect.minX + (drawRect.width * fraction)
            vertical.move(to: CGPoint(x: x, y: drawRect.minY))
            vertical.line(to: CGPoint(x: x, y: drawRect.maxY))
            vertical.lineWidth = lineWidth
            vertical.stroke()

            let horizontal = NSBezierPath()
            let y = drawRect.minY + (drawRect.height * fraction)
            horizontal.move(to: CGPoint(x: drawRect.minX, y: y))
            horizontal.line(to: CGPoint(x: drawRect.maxX, y: y))
            horizontal.lineWidth = lineWidth
            horizontal.stroke()
        }

        NSColor.white.withAlphaComponent(0.2).setStroke()
        let border = NSBezierPath(rect: drawRect.insetBy(dx: 1, dy: 1))
        border.lineWidth = lineWidth
        border.stroke()
    }

    private func drawPlaceholder(in rect: CGRect) {
        let paragraphStyle = NSMutableParagraphStyle()
        paragraphStyle.alignment = .center

        let text = NSAttributedString(
            string: L10n.string("canvas.placeholder"),
            attributes: [
                .font: NSFont.systemFont(ofSize: 16, weight: .medium),
                .foregroundColor: NSColor.secondaryLabelColor,
                .paragraphStyle: paragraphStyle
            ]
        )
        let size = text.size()
        let origin = CGPoint(
            x: rect.midX - (size.width / 2),
            y: rect.midY - (size.height / 2)
        )
        text.draw(at: origin)
    }
}
