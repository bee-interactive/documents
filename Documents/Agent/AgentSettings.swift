import AgentKit
import DocAgent
import SwiftUI

struct AgentSettings: View {
    @Bindable var preferences: Preferences
    let claude: ClaudeLink
    var executable = Bundle.main.executablePath ?? ""
    var pasteboard = NSPasteboard.general
    @State private var copied: AgentCommand?

    var body: some View {
        SettingsSection(title: String(localized: "Assistants")) {
            SettingsRow(title: String(localized: "Accès")) {
                SwitchControl(label: String(localized: "Accès des assistants"), isOn: $preferences.allowsAgents)
            }
            if claude.state != .absent {
                SettingsSeparator()
                SettingsRow(title: "Claude") {
                    if let status = claude.state.label {
                        SettingsValue(text: String(localized: String.LocalizationValue(status)))
                    }
                    TextButton(title: claude.isLinked ? String(localized: "Déconnecter") : String(localized: "Connecter"), role: .secondary, action: toggleClaude)
                }
            }
            ForEach(AgentCommand.allCases, id: \.self) { command in
                SettingsSeparator()
                SettingsRow(title: command.title) {
                    TextButton(title: copied == command ? String(localized: "Copiée") : String(localized: "Copier la commande"), role: .secondary) {
                        copy(command)
                    }
                }
            }
        }
        .onAppear(perform: claude.refresh)
    }

    func toggleClaude() {
        claude.toggle()
        if claude.isLinked {
            preferences.allowsAgents = true
        }
    }

    func copy(_ command: AgentCommand) {
        command.copy(for: DocumentTool.app, executable: executable, to: pasteboard)
        copied = command
        preferences.allowsAgents = true
    }
}
