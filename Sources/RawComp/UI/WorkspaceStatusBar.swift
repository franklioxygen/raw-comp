import SwiftUI

struct WorkspaceStatusBar: View {
    var store: WorkspaceStore
    @State private var showsMessage = true

    private static let zoomLevels = [25, 50, 100, 200, 400]

    var body: some View {
        HStack(spacing: 12) {
            // Messages are news; once read, the space goes back to the tip.
            Text(showsMessage || !store.hasLoadedImages ? store.statusMessage : L10n.string("adjustments.bypass_hold_hint"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
                .help(store.statusMessage)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !store.showInspector, let readout = store.activePixelReadout, readout != .empty {
                Text(readout.rgbText)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            if store.activePane?.loadedImage != nil {
                viewControls
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(Color(nsColor: .windowBackgroundColor))
        .task(id: store.statusMessage) {
            showsMessage = true
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled {
                showsMessage = false
            }
        }
    }

    private var viewControls: some View {
        HStack(spacing: 2) {
            iconButton("rotate.left", "toolbar.rotate_left", action: store.rotateLeft)
            iconButton("rotate.right", "toolbar.rotate_right", action: store.rotateRight)

            Divider()
                .frame(height: 14)
                .padding(.horizontal, 6)

            Button(L10n.string("zoom.fit"), action: store.fitToWindow)
                .buttonStyle(BarButtonStyle(isSelected: store.activePane?.viewport.zoomMode == .fit))
                .help(L10n.string("toolbar.fit_to_window"))
            Button(L10n.string("format.percent", 100), action: store.actualPixels)
                .buttonStyle(BarButtonStyle(isSelected: store.activePane?.viewport.zoomMode == .actual))
                .help(L10n.string("toolbar.actual_pixels"))

            Divider()
                .frame(height: 14)
                .padding(.horizontal, 6)

            iconButton("minus", "toolbar.zoom_out", action: store.zoomOut)
            Menu {
                ForEach(Self.zoomLevels, id: \.self) { level in
                    Button(L10n.string("format.percent", level)) {
                        store.setZoomScale(CGFloat(level) / 100)
                    }
                }
            } label: {
                if let viewport = store.activePane?.viewport {
                    ZoomText(viewport: viewport)
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 46)
            .help(L10n.string("inspector.zoom"))
            iconButton("plus", "toolbar.zoom_in", action: store.zoomIn)
        }
        .font(.caption)
        .fixedSize()
    }

    private func iconButton(_ symbol: String, _ titleKey: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
        }
        .buttonStyle(BarButtonStyle())
        .help(L10n.string(titleKey))
        .accessibilityLabel(L10n.string(titleKey))
    }
}
