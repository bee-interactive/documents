import Foundation

enum SettingsTab: CaseIterable {
    case general
    case sender
    case cloud
    case assistants
    case about

    var title: String {
        switch self {
        case .general: String(localized: "Général")
        case .sender: String(localized: "Expéditeur")
        case .cloud: "iCloud"
        case .assistants: String(localized: "Assistants")
        case .about: String(localized: "À propos")
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .sender: "envelope"
        case .cloud: "icloud"
        case .assistants: "sparkles"
        case .about: "info.circle"
        }
    }
}
