import SwiftUI
import os.log
#if canImport(Sparkle)
import Sparkle
#endif

@main
struct RawCompApp: App {
    @State private var workspaceStore = WorkspaceStore()
    @State private var settingsController: AppSettingsController
    #if canImport(Sparkle)
    private let updaterController: SPUStandardUpdaterController?
    #endif

    init() {
        let settingsController = AppSettingsController()
        _settingsController = State(initialValue: settingsController)

        // The App Store build comes without Sparkle; the store updates it.
        #if canImport(Sparkle)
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
        #endif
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

#if canImport(Sparkle)
private extension Logger {
    static let updater = Logger(subsystem: "com.rawcomp.app", category: "updater")
}
#endif
