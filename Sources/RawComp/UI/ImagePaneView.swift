import SwiftUI
import UniformTypeIdentifiers

struct ImagePaneView: View {
    var store: WorkspaceStore
    var pane: ImagePaneState
    var showsSelection = true
    @State private var isDropTarget = false

    var body: some View {
        VStack(spacing: 0) {
            if store.showTopInfoBar {
                if store.isCombinedView {
                    CombinedPaneHeader(store: store)
                } else {
                    PaneHeader(store: store, pane: pane, isSelected: showsSelection && store.isSelected(pane))
                }
                Divider()
            }

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(InterfaceStyle.canvas)

            if store.showExifOverlay,
               let metadata = pane.loadedImage?.metadata,
               let summary = store.exifSummary(for: metadata) {
                Divider()
                Text(summary)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .textSelection(.enabled)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(nsColor: .windowBackgroundColor))
            }
        }
        .clipped()
        .overlay {
            if isDropTarget {
                Rectangle()
                    .strokeBorder(Color.accentColor, lineWidth: 4)
                    .background(Color.accentColor.opacity(0.12))
                    .allowsHitTesting(false)
            } else if showsSelection, store.isSelected(pane) {
                Rectangle()
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            store.selectPane(pane.id)
        }
        .contextMenu {
            PaneActions(store: store, pane: pane)
        }
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: $isDropTarget) { providers in
            store.loadDroppedItemProviders(providers, into: pane.id)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let loadedImage = pane.loadedImage {
            ImageCanvasView(
                loadedImage: loadedImage,
                displayCGImage: store.displayCGImage(for: pane) ?? loadedImage.cgImage,
                displaySize: store.displaySize(for: pane)
                    ?? CGSize(width: loadedImage.cgImage.width, height: loadedImage.cgImage.height),
                viewport: pane.viewport,
                highlightRect: store.highlightRect,
                showCropOverlay: store.showsCropOverlay(for: pane),
                cropRectNormalized: store.cropRectNormalized,
                allowsCropEditing: store.allowsCropEditing(for: pane),
                locksCropAspect: store.adjustments.geometry.aspectLock,
                wipePosition: store.isCombinedView && store.isWipeCompareActive
                    ? store.adjustments.compareMode.wipePosition
                    : nil,
                onViewportChange: { store.updateViewport(from: pane.id, viewport: $0) },
                onDisplayedRegionChange: { scale, visibleRect in
                    store.updateDisplayedRegion(for: pane.id, scale: scale, visibleRect: visibleRect)
                },
                onSelect: { store.selectPane(pane.id) },
                onCropRectChange: { rect in
                    store.setCropRectNormalized(rect)
                },
                onWipePositionChange: { store.setWipePosition($0) },
                onImageCursorMove: { point in
                    Task { @MainActor in
                        store.updatePixelReadout(normalizedPoint: point, from: pane.id)
                    }
                }
            )
            .accessibilityElement()
            .accessibilityLabel(pane.title)
            .accessibilityAddTraits(.isImage)
        } else {
            emptyState
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            switch pane.loadState {
            case .loading, .ready:
                ProgressView()
                    .controlSize(.small)
                L10n.text("pane.state.loading")
                    .foregroundStyle(.secondary)
            case let .failed(message):
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 26))
                    .foregroundStyle(.orange)
                Text(message)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
                loadButton
            case .empty:
                Image(systemName: "photo.badge.plus")
                    .font(.system(size: 28, weight: .light))
                    .foregroundStyle(.secondary)
                L10n.text("pane.drop_hint")
                    .foregroundStyle(.secondary)
                loadButton
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var loadButton: some View {
        Button(L10n.string("pane.choose_image")) {
            store.openImages(replacing: pane.id)
        }
    }
}

/// File name and details above the image, where they don't cover the pixels being compared.
private struct PaneHeader: View {
    var store: WorkspaceStore
    var pane: ImagePaneState
    let isSelected: Bool

    var body: some View {
        let lines = store.topInfoLines(for: pane).reduce(into: [String]()) { result, line in
            if !result.contains(line) {
                result.append(line)
            }
        }

        HStack(spacing: 8) {
            PaneBadge(number: pane.slot + 1, isSelected: isSelected)

            if let title = lines.first {
                Text(title)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            if lines.count > 1 {
                Text(lines.dropFirst().joined(separator: "  ·  "))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .layoutPriority(-1)
            }

            Spacer(minLength: 4)

            if pane.loadedImage != nil {
                ZoomText(viewport: pane.viewport)

                Menu {
                    PaneActions(store: store, pane: pane)
                } label: {
                    Label(L10n.string("pane.actions"), systemImage: "ellipsis.circle")
                        .labelStyle(.iconOnly)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(L10n.string("pane.actions"))
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 30)
        .background(Color(nsColor: .windowBackgroundColor))
        .help(lines.joined(separator: "\n"))
    }
}

/// Header of the single picture that combines both images. Its sides match the sides of a wipe.
private struct CombinedPaneHeader: View {
    var store: WorkspaceStore

    var body: some View {
        let panes = orderedPanes

        HStack(spacing: 8) {
            if let first = panes.first {
                label(for: first, isLeading: true)
            }

            Spacer(minLength: 8)
            if let pane = store.displayedPanes.first {
                ZoomText(viewport: pane.viewport)
            }
            Spacer(minLength: 8)

            if let second = panes.dropFirst().first {
                label(for: second, isLeading: false)
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 30)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    /// A picture turned by half or three quarters shows the first image on the right or at the bottom.
    private var orderedPanes: [ImagePaneState] {
        let turns = store.displayedPanes.first?.viewport.rotationQuarterTurns ?? 0
        let isReversed = store.isWipeCompareActive && ((turns % 4) + 4) % 4 >= 2
        return isReversed ? store.visiblePanes.reversed() : store.visiblePanes
    }

    private func label(for pane: ImagePaneState, isLeading: Bool) -> some View {
        Button {
            store.selectPane(pane.id)
        } label: {
            HStack(spacing: 8) {
                if isLeading {
                    PaneBadge(number: pane.slot + 1, isSelected: isHighlighted(pane))
                }
                Text(pane.title)
                    .font(.callout.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                if !isLeading {
                    PaneBadge(number: pane.slot + 1, isSelected: isHighlighted(pane))
                }
            }
        }
        .buttonStyle(BarButtonStyle())
        .contextMenu {
            PaneActions(store: store, pane: pane)
        }
        .accessibilityAddTraits(store.isSelected(pane) ? .isSelected : [])
    }

    /// While blinking, marks the image on screen; otherwise the selected one.
    private func isHighlighted(_ pane: ImagePaneState) -> Bool {
        store.isBlinkCompareActive
            ? pane.slot == (store.blinkShowsSecondary ? 1 : 0)
            : store.isSelected(pane)
    }
}

private struct PaneBadge: View {
    let number: Int
    let isSelected: Bool

    var body: some View {
        Text("\(number)")
            .font(.caption2.weight(.bold).monospacedDigit())
            .foregroundStyle(isSelected ? Color.white : Color.secondary)
            .frame(width: 18, height: 18)
            .background(
                isSelected ? Color.accentColor : Color.primary.opacity(0.1),
                in: RoundedRectangle(cornerRadius: 5, style: .continuous)
            )
            .accessibilityLabel(L10n.string("pane.title", number))
    }
}

struct ZoomText: View {
    let viewport: ViewportState

    var body: some View {
        Text(L10n.string("format.percent", Int((viewport.zoomScale * 100).rounded())))
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            .fixedSize()
    }
}

private struct PaneActions: View {
    var store: WorkspaceStore
    var pane: ImagePaneState

    var body: some View {
        Button(L10n.string(pane.loadedImage == nil ? "pane.choose_image" : "pane.replace")) {
            store.openImages(replacing: pane.id)
        }

        if let url = pane.loadedImage?.url {
            Button(L10n.string("pane.reveal")) {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
            Button(L10n.string("pane.copy_path")) {
                store.copyPathToPasteboard(of: pane)
            }
            Divider()
            Button(L10n.string("pane.remove"), role: .destructive) {
                store.removeImage(from: pane.id)
            }
        }
    }
}
