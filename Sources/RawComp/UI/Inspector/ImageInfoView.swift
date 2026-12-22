import SwiftUI

/// File details, view state and EXIF data of the selected image.
struct ImageInfoView: View {
    var store: WorkspaceStore

    var body: some View {
        let pane = store.activePane
        let metadata = pane?.loadedImage?.metadata

        if let pane, let metadata {
            VStack(alignment: .leading, spacing: 18) {
                group("inspector.file") {
                    row(L10n.string("inspector.file"), metadata.fileName)
                    if let path = pane.loadedImage?.url.deletingLastPathComponent().path {
                        row(L10n.string("inspector.path"), (path as NSString).abbreviatingWithTildeInPath)
                    }
                    row(L10n.string("inspector.type"), metadata.fileType)
                    row(L10n.string("inspector.size"), metadata.dimensionsText)
                    row(L10n.string("inspector.disk"), metadata.fileSizeText)
                    row(L10n.string("inspector.color"), metadata.colorModel ?? L10n.string("common.unknown"))
                    row(L10n.string("inspector.profile"), metadata.profileName ?? L10n.string("common.unknown"))
                    row(L10n.string("inspector.pipeline"), metadata.pipelineText)
                }

                if !metadata.exifFields.isEmpty {
                    group("inspector.exif") {
                        ForEach(metadata.exifFields) { field in
                            row(L10n.string(field.labelKey), field.value)
                        }
                    }
                }
            }
        } else {
            L10n.text("inspector.empty")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func group<Content: View>(_ titleKey: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            L10n.text(titleKey)
                .font(.headline)
            content()
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .foregroundStyle(.secondary)
                .frame(width: 92, alignment: .leading)

            Text(value)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.callout)
    }
}
