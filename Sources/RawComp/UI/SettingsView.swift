import SwiftUI

struct SettingsView: View {
    @Bindable var settingsController: AppSettingsController
    @State private var opensLastSession = LaunchWorkspacePreferences.openLastSessionOnLaunch

    var body: some View {
        Form {
            Section {
                Picker(L10n.string("settings.appearance"), selection: $settingsController.theme) {
                    ForEach(AppTheme.allCases) { theme in
                        L10n.text(theme.titleKey).tag(theme)
                    }
                }

                Picker(L10n.string("settings.language"), selection: $settingsController.language) {
                    ForEach(AppLanguage.allCases) { language in
                        L10n.text(language.titleKey).tag(language)
                    }
                }

                Toggle(L10n.string("settings.open_last_session"), isOn: $opensLastSession)
                    .onChange(of: opensLastSession) { _, newValue in
                        LaunchWorkspacePreferences.openLastSessionOnLaunch = newValue
                    }
            }

            #if canImport(Sparkle)
            Section {
                Toggle(
                    L10n.string("settings.autoupdate"),
                    isOn: Binding(
                        get: { settingsController.autoUpdateEnabled },
                        set: { settingsController.setAutoUpdateEnabled($0) }
                    )
                )
                .disabled(!settingsController.canManageAutoUpdate)

                LabeledContent(L10n.string("settings.software_version")) {
                    HStack(spacing: 10) {
                        Text(L10n.string("settings.version", AppVersion.marketingVersion, AppVersion.buildNumber))
                        Button(L10n.string("settings.check_updates"), action: settingsController.checkForUpdates)
                            .disabled(!settingsController.canCheckForUpdates)
                    }
                }
            } footer: {
                if !settingsController.canManageAutoUpdate {
                    L10n.text("settings.footer.unavailable")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            #else
            Section {
                LabeledContent(
                    L10n.string("settings.software_version"),
                    value: L10n.string("settings.version", AppVersion.marketingVersion, AppVersion.buildNumber)
                )
            }
            #endif
        }
        .formStyle(.grouped)
        .frame(width: 480)
        .fixedSize(horizontal: false, vertical: true)
        .id(settingsController.language.rawValue)
    }
}
