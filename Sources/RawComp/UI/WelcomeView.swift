import SwiftUI
import UniformTypeIdentifiers

/// Shown while there is nothing to compare: one clear way in instead of a grid of empty panes.
struct WelcomeView: View {
    var store: WorkspaceStore
    @State private var isDropTarget = false

    var body: some View {
        VStack(spacing: 22) {
            Image(systemName: "rectangle.split.2x1")
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(isDropTarget ? Color.accentColor : Color.secondary)
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                L10n.text("welcome.title")
                    .font(.title.weight(.semibold))
                L10n.text("welcome.message")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }

            HStack(spacing: 10) {
                Button(L10n.string("menu.open_images")) {
                    store.openImages()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)

                Button(L10n.string("menu.open_session"), action: store.openSessionFromFile)
            }
            .controlSize(.large)

            Button(L10n.string("menu.open_samples")) {
                store.openSampleImages()
            }
            .buttonStyle(.link)

            if !store.recentSessions.isEmpty {
                recentSessions
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    isDropTarget ? Color.accentColor : Color.secondary.opacity(0.3),
                    style: StrokeStyle(lineWidth: isDropTarget ? 3 : 1.5, dash: isDropTarget ? [] : [7, 6])
                )
                .padding(20)
        }
        .contentShape(Rectangle())
        .onDrop(of: [UTType.fileURL.identifier], isTargeted: $isDropTarget) { providers in
            guard let first = store.visiblePanes.first else {
                return false
            }
            return store.loadDroppedItemProviders(providers, into: first.id)
        }
    }

    private var recentSessions: some View {
        VStack(alignment: .leading, spacing: 4) {
            L10n.text("welcome.recent")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 7)

            ForEach(store.recentSessions.prefix(4), id: \.path) { url in
                Button {
                    store.openRecentSession(at: url)
                } label: {
                    Label(url.deletingPathExtension().lastPathComponent, systemImage: "clock")
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(BarButtonStyle())
                .help(url.path)
            }
        }
        .frame(width: 300)
    }
}
