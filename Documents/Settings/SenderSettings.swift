import SwiftUI

struct SenderSettings: View {
    @Bindable var preferences: Preferences

    var body: some View {
        SettingsSection {
            SettingsField(title: String(localized: "Nom"), text: $preferences.sender.name)
            SettingsSeparator()
            SettingsField(title: String(localized: "Adresse"), text: $preferences.sender.address)
            SettingsSeparator()
            SettingsField(title: String(localized: "NPA et localité"), text: $preferences.sender.city)
            SettingsSeparator()
            SettingsField(title: String(localized: "E-mail"), text: $preferences.sender.email)
            SettingsSeparator()
            SettingsField(title: String(localized: "Téléphone"), text: $preferences.sender.phone)
        }
    }
}
