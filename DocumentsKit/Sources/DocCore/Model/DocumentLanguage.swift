import Foundation

public enum DocumentLanguage: String, CaseIterable, Sendable {
    case french = "fr"
    case english = "en"

    public static let current = DocumentLanguage(available: Bundle.main.localizations, preferred: Bundle.main.preferredLocalizations)

    init(available: [String], preferred: [String]) {
        let isTranslated = Self.allCases.allSatisfy { available.contains($0.rawValue) }
        self = isTranslated ? preferred.lazy.compactMap(Self.init).first ?? .french : .french
    }
}
