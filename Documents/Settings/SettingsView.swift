import AgentKit
import AppKit
import DocCore
import DocStore
import SwiftUI

struct SettingsView: View {
    static let windowID = "settings"
    static let height = 640.0
    static let site = URL(string: "https://www.bee-interactive.ch")!

    let library: Library
    @Bindable var preferences: Preferences
    let claude: ClaudeLink
    var open: (URL) -> Void = { NSWorkspace.shared.open($0) }
    @State private var window = WindowBox()
    @State private var confirmsEmptying = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TrafficLights(minimizes: false, zooms: false)
                Spacer(minLength: 0)
            }
            .padding(.leading, 15)
            .frame(height: 44)
            .background(WindowDragArea(color: Palette.windowBackground))
            ScrollView {
                sections
            }
            .scrollIndicators(.never)
        }
        .ignoresSafeArea()
        .frame(width: 560, height: Self.height)
        .background(Color(Palette.windowBackground))
        .focusEffectDisabled()
        .environment(window)
        .background(WindowChrome(box: window))
        .onChange(of: library.trashed.isEmpty) {
            confirmsEmptying = false
        }
    }

    var sections: some View {
        VStack(alignment: .leading, spacing: 22) {
            SettingsSection(title: String(localized: "Apparence")) {
                SettingsRow(title: String(localized: "Thème")) {
                    SegmentedChoice(label: String(localized: "Thème"), options: AppearanceChoice.allCases, selection: $preferences.appearance, title: \.title)
                }
            }
            SettingsSection(title: String(localized: "Saisie")) {
                SettingsRow(title: String(localized: "Guillemets et apostrophes typographiques")) {
                    SwitchControl(label: String(localized: "Guillemets et apostrophes typographiques"), isOn: $preferences.usesTypography)
                }
            }
            SettingsSection(title: String(localized: "Expéditeur")) {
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
            SettingsSection(title: "iCloud") {
                SettingsRow(title: String(localized: "État")) {
                    status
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
            AgentSettings(preferences: preferences, claude: claude)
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
            about
        }
        .padding(.horizontal, 28)
        .padding(.top, 12)
        .padding(.bottom, 28)
        .fixedSize(horizontal: false, vertical: true)
    }

    var about: some View {
        VStack(alignment: .leading, spacing: 22) {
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
            .padding(.top, 8)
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
    }

    var status: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(Color(isConnected ? Palette.accent : Palette.secondaryText))
                .frame(width: 7, height: 7)
            SettingsValue(text: Self.statusText(library.cloudStatus, offline: library.isOffline))
        }
        .accessibilityElement(children: .combine)
    }

    var isConnected: Bool {
        library.cloudStatus == .available && !library.isOffline
    }

    var canSync: Bool {
        (library.cloudStatus == .available || library.cloudStatus == .full) && !library.isOffline && !library.isSyncing
    }

    func emptyTrash() {
        guard confirmsEmptying else {
            confirmsEmptying = true
            return
        }
        confirmsEmptying = false
        library.emptyTrash()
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

    static func describe(_ date: Date?, now: Date) -> String {
        guard let date else {
            return String(localized: "Jamais")
        }
        guard now.timeIntervalSince(date) >= 60 else {
            return String(localized: "À l’instant")
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = DocumentLanguage.current == .french ? Locale(identifier: "fr_CH") : .current
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: now)
    }

    static func count(_ documents: Int) -> String {
        switch documents {
        case 0: String(localized: "Corbeille vide")
        case 1: String(localized: "1 document")
        default: String(localized: "\(documents) documents")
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
