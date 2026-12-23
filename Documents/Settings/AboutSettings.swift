import SwiftUI

struct AboutSettings: View {
    static let site = URL(string: "https://www.bee-interactive.ch")!

    let preferences: Preferences
    let open: (URL) -> Void
    @Environment(WindowBox.self) private var window

    var body: some View {
        Button {
            open(Self.site)
        } label: {
            BeeLogo()
                .frame(height: 43)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Bee Interactive")
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        SettingsSection {
            SettingsRow(title: String(localized: "Version")) {
                SettingsValue(text: Self.version(Bundle.main.infoDictionary))
                    .textSelection(.enabled)
            }
            SettingsSeparator()
            SettingsRow(title: String(localized: "Présentation")) {
                LinkButton(title: String(localized: "Revoir")) {
                    preferences.replayOnboarding()
                    window.window?.performClose(nil)
                }
            }
        }
        SettingsSection(title: String(localized: "Crédits")) {
            SettingsRow(title: "Yves Engetschwiler, Bee Interactive") {
                LinkButton(title: String(localized: "Site")) {
                    open(Self.site)
                }
            }
        }
    }

    static func version(_ info: [String: Any]?) -> String {
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        guard let build = info?["CFBundleVersion"] as? String else {
            return short
        }
        return "\(short) (\(build))"
    }
}
