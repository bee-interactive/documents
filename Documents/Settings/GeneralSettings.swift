import SwiftUI

struct GeneralSettings: View {
    let library: Library
    @Bindable var preferences: Preferences
    let relaunch: () -> Void
    @State private var confirmsEmptying = false

    var body: some View {
        SettingsSection(title: String(localized: "Apparence")) {
            SettingsRow(title: String(localized: "Thème")) {
                SegmentedChoice(label: String(localized: "Thème"), options: AppearanceChoice.allCases, selection: $preferences.appearance, title: \.title)
            }
            SettingsSeparator()
            SettingsRow(title: String(localized: "Langue")) {
                if preferences.needsRelaunch() {
                    TextButton(title: String(localized: "Relancer"), action: relaunch)
                }
                SegmentedChoice(label: String(localized: "Langue"), options: LanguageChoice.allCases, selection: $preferences.language, title: \.title)
            }
        }
        SettingsSection(title: String(localized: "Saisie")) {
            SettingsRow(title: String(localized: "Guillemets et apostrophes typographiques")) {
                SwitchControl(label: String(localized: "Guillemets et apostrophes typographiques"), isOn: $preferences.usesTypography)
            }
        }
        SettingsSection(title: String(localized: "Corbeille")) {
            SettingsRow(title: String(localized: "Suppression définitive")) {
                SegmentedChoice(label: String(localized: "Suppression définitive"), options: TrashRetention.allCases, selection: $preferences.retention, title: \.title)
            }
            SettingsSeparator()
            SettingsRow(title: Self.count(library.trashed.count)) {
                TextButton(title: confirmsEmptying ? String(localized: "Confirmer") : String(localized: "Vider la corbeille"), role: .destructive) {
                    emptyTrash()
                }
                .disabled(library.trashed.isEmpty)
            }
        }
        .onChange(of: library.trashed.isEmpty) {
            confirmsEmptying = false
        }
    }

    func emptyTrash() {
        guard confirmsEmptying else {
            confirmsEmptying = true
            return
        }
        library.emptyTrash()
    }

    static func count(_ documents: Int) -> String {
        switch documents {
        case 0: String(localized: "Corbeille vide")
        case 1: String(localized: "1 document")
        default: String(localized: "\(documents) documents")
        }
    }
}
