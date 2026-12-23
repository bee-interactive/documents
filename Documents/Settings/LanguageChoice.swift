import DocCore
import Foundation

enum LanguageChoice: CaseIterable {
    case automatic
    case french
    case english

    static let key = "AppleLanguages"

    static func languages(of application: CFString = kCFPreferencesAnyApplication) -> [String] {
        CFPreferencesCopyValue(key as CFString, application, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String] ?? []
    }

    var title: String {
        switch self {
        case .automatic: String(localized: "Automatique")
        case .french: "Français"
        case .english: "English"
        }
    }

    var language: DocumentLanguage? {
        switch self {
        case .automatic: nil
        case .french: .french
        case .english: .english
        }
    }

    static func stored(in domain: [String: Any]?) -> LanguageChoice {
        let first = (domain?[key] as? [String])?.first.map { Locale.Language(identifier: $0).languageCode?.identifier }
        return allCases.first { $0.language != nil && $0.language?.rawValue == first } ?? .automatic
    }

    func store(in defaults: UserDefaults) {
        defaults.set(language.map { [$0.rawValue] }, forKey: Self.key)
    }

    func resolved(system: [String]) -> DocumentLanguage {
        let available = [DocumentLanguage.english, .french].map(\.rawValue)
        let preferred = Bundle.preferredLocalizations(from: available, forPreferences: system)
        return language ?? (preferred.first == DocumentLanguage.french.rawValue ? .french : .english)
    }
}
