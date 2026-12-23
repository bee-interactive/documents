import DocCore
import DocStore
import SwiftUI

struct CloudSettings: View {
    let library: Library

    var body: some View {
        SettingsSection {
            SettingsRow(title: String(localized: "État")) {
                HStack(spacing: 7) {
                    Circle()
                        .fill(Color(isConnected ? Palette.accent : Palette.secondaryText))
                        .frame(width: 7, height: 7)
                    SettingsValue(text: Self.statusText(library.cloudStatus, offline: library.isOffline))
                }
                .accessibilityElement(children: .combine)
            }
            SettingsSeparator()
            SettingsRow(title: String(localized: "Dernière synchronisation")) {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    SettingsValue(text: Self.describe(library.lastSync, now: context.date))
                }
                TextButton(title: library.isSyncing ? String(localized: "Synchronisation…") : String(localized: "Synchroniser"), role: .secondary) {
                    Task {
                        await library.syncNow()
                    }
                }
                .disabled(!canSync)
            }
        }
    }

    var isConnected: Bool {
        library.cloudStatus == .available && !library.isOffline
    }

    var canSync: Bool {
        (library.cloudStatus == .available || library.cloudStatus == .full) && !library.isOffline && !library.isSyncing
    }

    static func statusText(_ status: CloudStatus, offline: Bool) -> String {
        switch status {
        case .available: offline ? String(localized: "Hors ligne") : String(localized: "Connecté")
        case .inactive: String(localized: "Inactif")
        case .signedOut: String(localized: "Déconnecté")
        case .unavailable: String(localized: "Indisponible")
        case .full: String(localized: "Espace plein")
        case .accountChanged: String(localized: "Autre compte")
        }
    }

    static func describe(_ date: Date?, now: Date, language: DocumentLanguage = .current) -> String {
        guard let date else {
            return String(localized: "Jamais")
        }
        guard now.timeIntervalSince(date) >= 60 else {
            return String(localized: "À l’instant")
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = language == .french ? Locale(identifier: "fr_CH") : .current
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: now)
    }
}
