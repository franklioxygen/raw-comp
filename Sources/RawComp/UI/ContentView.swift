import SwiftUI

struct ContentView: View {
    @Bindable var store: WorkspaceStore
    var settingsController: AppSettingsController

    var body: some View {
        Group {
            if store.isWorkspaceEmpty {
                VStack(spacing: 0) {
                    WelcomeView(store: store)
                    Divider()
                    WorkspaceStatusBar(store: store)
                }
            } else {
                workspace
            }
        }
        .toolbar {
            WorkspaceToolbar(store: store)
        }
        .navigationTitle("RawComp")
        .id(settingsController.language.rawValue)
        .task {
            store.tryOpenLastSessionOnLaunch()
        }
    }

    /// The inspector belongs to the images: there is nothing to adjust until one is open.
    private var workspace: some View {
        VStack(spacing: 0) {
            CompareBar(store: store)
            Divider()
            ComparisonGridView(store: store)
            Divider()
            WorkspaceStatusBar(store: store)
        }
        .inspector(isPresented: $store.showInspector) {
            InspectorView(store: store)
                .inspectorColumnWidth(min: 280, ideal: 300, max: 400)
        }
    }
}
