import SwiftUI

struct WorkspaceToolbar: ToolbarContent {
    @Bindable var store: WorkspaceStore

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button {
                store.openImages()
            } label: {
                Label(L10n.string("toolbar.open_images"), systemImage: "photo.badge.plus")
            }
            .help(L10n.string("toolbar.open_images"))

            Menu {
                Button(L10n.string("menu.open_session"), action: store.openSessionFromFile)
                Button(L10n.string("menu.save_session"), action: store.saveSessionToFile)
                RecentSessionItems(store: store)
            } label: {
                Label(L10n.string("toolbar.session"), systemImage: "folder")
            }
            .help(L10n.string("toolbar.session_menu"))
        }

        ToolbarItem(placement: .principal) {
            Picker(L10n.string("toolbar.layout"), selection: $store.layout) {
                ForEach(ComparisonLayout.allCases) { layout in
                    Label(layout.title, systemImage: layout.menuIconSystemName)
                        .labelStyle(.iconOnly)
                        .help(layout.title)
                        .tag(layout)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .help(L10n.string("toolbar.layout"))
        }

        ToolbarItemGroup(placement: .primaryAction) {
            Toggle(isOn: $store.linksPanes) {
                Label(L10n.string("toolbar.link"), systemImage: "link")
            }
            .help(L10n.string(store.linksPanes ? "toolbar.linked" : "toolbar.unlinked"))

            Toggle(isOn: $store.showsHighlightRegion) {
                Label(L10n.string("toolbar.mark_region"), systemImage: "viewfinder")
            }
            .disabled(store.activePane?.loadedImage == nil && store.highlightRect == nil)
            .help(L10n.string(store.showsHighlightRegion ? "toolbar.remove_region" : "toolbar.mark_region"))

            ImageInfoButton(store: store)

            Button(action: store.exportComparisonToFile) {
                Label(L10n.string("toolbar.export_comparison"), systemImage: "square.and.arrow.up")
            }
            .disabled(!store.hasLoadedImages)
            .help(L10n.string("toolbar.export_comparison"))

            Button(action: store.toggleInspector) {
                Label(
                    L10n.string(store.showInspector ? "toolbar.hide_inspector" : "toolbar.show_inspector"),
                    systemImage: "sidebar.right"
                )
            }
            .disabled(store.isWorkspaceEmpty)
            .help(L10n.string(store.showInspector ? "toolbar.hide_inspector" : "toolbar.show_inspector"))
        }
    }
}

struct RecentSessionItems: View {
    var store: WorkspaceStore

    var body: some View {
        if !store.recentSessions.isEmpty {
            Divider()
            ForEach(store.recentSessions, id: \.path) { url in
                Button(url.lastPathComponent) {
                    store.openRecentSession(at: url)
                }
            }
            Divider()
            Button(L10n.string("toolbar.clear_recent_sessions"), role: .destructive, action: store.clearRecentSessions)
        }
    }
}

/// Chooses which file details are shown above and which EXIF values below each image.
private struct ImageInfoButton: View {
    var store: WorkspaceStore
    @State private var isPresented = false

    var body: some View {
        Button {
            isPresented.toggle()
        } label: {
            Label(L10n.string("toolbar.info"), systemImage: "info.circle")
        }
        .help(L10n.string("toolbar.info"))
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            ImageInfoPicker(store: store)
        }
    }
}

struct ImageInfoPicker: View {
    var store: WorkspaceStore

    var body: some View {
        HStack(alignment: .top, spacing: 24) {
            FieldList(
                title: L10n.string("top_info.title"),
                canSelectAll: store.canSelectAllTopInfoOverlayFields,
                canClear: store.showTopInfoBar,
                onSelectAll: store.selectAllTopInfoOverlayFields,
                onClear: store.clearTopInfoOverlayFields
            ) {
                ForEach(store.topInfoOverlayFields) { field in
                    Toggle(field.label, isOn: Binding(
                        get: { store.isTopInfoOverlayFieldSelected(field) },
                        set: { store.setTopInfoOverlayField(field, isSelected: $0) }
                    ))
                }
            }

            Divider()

            FieldList(
                title: L10n.string("inspector.exif"),
                canSelectAll: store.canSelectAllExifOverlayFields,
                canClear: store.showExifOverlay,
                onSelectAll: store.selectAllExifOverlayFields,
                onClear: store.clearExifOverlayFields
            ) {
                ForEach(store.exifOverlayFields) { field in
                    Toggle(field.label, isOn: Binding(
                        get: { store.isExifOverlayFieldSelected(field) },
                        set: { store.setExifOverlayField(field, isSelected: $0) }
                    ))
                    .disabled(!store.isExifOverlayFieldSelected(field) && !store.isExifOverlayFieldAvailable(field))
                }
            }
        }
        .padding(16)
        .fixedSize()
    }
}

private struct FieldList<Content: View>: View {
    let title: String
    let canSelectAll: Bool
    let canClear: Bool
    let onSelectAll: () -> Void
    let onClear: () -> Void
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.headline)
            content()
            HStack(spacing: 8) {
                Button(L10n.string("picker.all"), action: onSelectAll)
                    .disabled(!canSelectAll)
                Button(L10n.string("picker.clear"), action: onClear)
                    .disabled(!canClear)
            }
            .controlSize(.small)
            .padding(.top, 4)
        }
        .toggleStyle(.checkbox)
        .frame(minWidth: 170, alignment: .leading)
    }
}
