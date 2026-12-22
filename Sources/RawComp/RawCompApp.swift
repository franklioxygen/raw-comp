import Sparkle
import SwiftUI
import os.log

@main
struct RawCompApp: App {
    @State private var workspaceStore = WorkspaceStore()
    @State private var settingsController: AppSettingsController
    private let updaterController: SPUStandardUpdaterController?

    init() {
        let settingsController = AppSettingsController(updater: nil)
        _settingsController = State(initialValue: settingsController)

        let updaterController = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: nil, userDriverDelegate: nil)
        self.updaterController = updaterController

        let updater: SPUUpdater?
        do {
            try updaterController.updater.start()
            updater = updaterController.updater
        } catch {
            Logger.updater.warning("Sparkle updater failed to start: \(error.localizedDescription, privacy: .public)")
            updater = nil
        }

        settingsController.attachUpdater(updater)
    }

    var body: some Scene {
        WindowGroup {
            ContentView(store: workspaceStore, settingsController: settingsController)
                .frame(minWidth: 980, minHeight: 620)
                .preferredColorScheme(settingsController.colorScheme)
                .environment(\.locale, settingsController.locale)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1440, height: 900)
        .commands {
            WorkspaceCommands(store: workspaceStore, settingsController: settingsController)
        }

        Settings {
            SettingsView(settingsController: settingsController)
                .preferredColorScheme(settingsController.colorScheme)
                .environment(\.locale, settingsController.locale)
        }
    }
}

private extension Logger {
    static let updater = Logger(subsystem: "com.rawcomp.app", category: "updater")
}
