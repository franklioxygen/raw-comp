import SwiftUI

struct WorkspaceCommands: Commands {
    @Bindable var store: WorkspaceStore
    var settingsController: AppSettingsController

    var body: some Commands {
        // Reading the language rebuilds the menus when it changes.
        let _ = settingsController.language

        // There is one shared workspace; a second window would only mirror and fight over it.
        CommandGroup(replacing: .newItem) {
            Button(L10n.string("menu.open_images")) {
                store.openImages()
            }
            .keyboardShortcut("o")

            Button(L10n.string("menu.open_session"), action: store.openSessionFromFile)
                .keyboardShortcut("o", modifiers: [.command, .shift])

            Menu(L10n.string("menu.open_recent")) {
                RecentSessionItems(store: store)
            }
            .disabled(store.recentSessions.isEmpty)

            Button(L10n.string("menu.open_samples")) {
                store.openSampleImages()
            }
        }

        CommandGroup(after: .saveItem) {
            Button(L10n.string("menu.save_session"), action: store.saveSessionToFile)
                .keyboardShortcut("s")
                .disabled(!store.hasLoadedImages)

            Button(L10n.string("menu.export"), action: store.exportComparisonToFile)
                .keyboardShortcut("e", modifiers: [.command, .shift])
                .disabled(!store.hasLoadedImages)
        }

        CommandGroup(before: .sidebar) {
            Group {
                Button(L10n.string("toolbar.zoom_in"), action: store.zoomIn)
                    .keyboardShortcut("+")
                Button(L10n.string("toolbar.zoom_out"), action: store.zoomOut)
                    .keyboardShortcut("-")
                Button(L10n.string("toolbar.fit_to_window"), action: store.fitToWindow)
                    .keyboardShortcut("0")
                Button(L10n.string("toolbar.actual_pixels"), action: store.actualPixels)
                    .keyboardShortcut("1")
                Divider()
                Button(L10n.string("toolbar.rotate_left"), action: store.rotateLeft)
                    .keyboardShortcut("[")
                Button(L10n.string("toolbar.rotate_right"), action: store.rotateRight)
                    .keyboardShortcut("]")
            }
            .disabled(!store.hasLoadedImages)

            Divider()

            Menu(L10n.string("toolbar.layout")) {
                ForEach(ComparisonLayout.allCases) { layout in
                    Toggle(layout.title, isOn: Binding(
                        get: { store.layout == layout },
                        set: { _ in store.layout = layout }
                    ))
                    .keyboardShortcut(KeyEquivalent(Character("\(layout.paneCount)")), modifiers: [.command, .option])
                }
            }
            Toggle(L10n.string("toolbar.link"), isOn: $store.linksPanes)
                .keyboardShortcut("l")

            Divider()

            Button(
                L10n.string(store.showInspector ? "toolbar.hide_inspector" : "toolbar.show_inspector"),
                action: store.toggleInspector
            )
            .keyboardShortcut("i", modifiers: [.command, .option])
            .disabled(store.isWorkspaceEmpty)
            Divider()
        }

        CommandMenu(L10n.string("menu.compare")) {
            modeItems(CompareMode.imageComparisons)
            Divider()
            modeItems(CompareMode.analysisViews)
            Divider()
            Button(L10n.string("compare.next_mode")) {
                store.stepCompareMode(by: 1)
            }
            .keyboardShortcut("]", modifiers: [.command, .shift])
            Button(L10n.string("compare.previous_mode")) {
                store.stepCompareMode(by: -1)
            }
            .keyboardShortcut("[", modifiers: [.command, .shift])
            Divider()
            Button(L10n.string("compare.swap"), action: store.swapFirstTwoPanes)
                .disabled(!store.showsTwoPaneDeltaReadout)
        }

        CommandGroup(replacing: .help) {
            Link(L10n.string("menu.help"), destination: AppLinks.help)
            Link(L10n.string("menu.privacy_policy"), destination: AppLinks.privacyPolicy)
        }

        #if canImport(Sparkle)
        CommandGroup(after: .appInfo) {
            if settingsController.canManageAutoUpdate {
                Button(L10n.string("settings.check_updates"), action: settingsController.checkForUpdates)
                    .disabled(!settingsController.canCheckForUpdates)
            }
        }
        #endif
    }

    private func modeItems(_ modes: [CompareMode]) -> some View {
        ForEach(modes, id: \.self) { mode in
            Toggle(L10n.string(mode.titleKey), isOn: Binding(
                get: { store.activeCompareMode == mode },
                set: { _ in store.setCompareMode(mode) }
            ))
            .disabled(!store.canUseCompareMode(mode))
        }
    }
}
