import AppKit
import DocCore
import Observation

enum AppearanceChoice: String, CaseIterable {
    case automatic
    case light
    case dark

    var title: String {
        switch self {
        case .automatic: String(localized: "Automatique")
        case .light: String(localized: "Clair")
        case .dark: String(localized: "Sombre")
        }
    }

    var appearance: NSAppearance? {
        switch self {
        case .automatic: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }
}

enum TrashRetention: Int, CaseIterable {
    case week = 7
    case month = 30
    case quarter = 90
    case never = 0

    static let key = "trashRetention"

    var title: String {
        self == .never ? String(localized: "Jamais") : String(localized: "\(rawValue) jours")
    }

    var interval: TimeInterval? {
        self == .never ? nil : TimeInterval(rawValue) * 86_400
    }

    static func stored(in defaults: UserDefaults) -> TrashRetention {
        (defaults.object(forKey: key) as? Int).flatMap(TrashRetention.init) ?? .month
    }
}

@Observable
final class Preferences {
    static let appearanceKey = "appearance"
    static let onboardingKey = "onboardingSeen"
    static let typographyKey = "smartTypography"
    static let senderKey = "sender"
    static let agentKey = "agentAccess"

    @ObservationIgnored let defaults: UserDefaults
    @ObservationIgnored let applyAppearance: (NSAppearance?) -> Void
    @ObservationIgnored let systemLanguages: [String]

    var appearance: AppearanceChoice {
        didSet {
            defaults.set(appearance.rawValue, forKey: Self.appearanceKey)
            apply()
        }
    }

    var language: LanguageChoice {
        didSet {
            language.store(in: defaults)
        }
    }

    var retention: TrashRetention {
        didSet {
            defaults.set(retention.rawValue, forKey: TrashRetention.key)
        }
    }

    var usesTypography: Bool {
        didSet {
            defaults.set(usesTypography, forKey: Self.typographyKey)
        }
    }

    var sender: Sender {
        didSet {
            defaults.set(try? JSONEncoder().encode(sender), forKey: Self.senderKey)
        }
    }

    var allowsAgents: Bool {
        didSet {
            defaults.set(allowsAgents, forKey: Self.agentKey)
        }
    }

    var showsOnboarding: Bool

    init(
        defaults: UserDefaults = .standard,
        domain: String? = Bundle.main.bundleIdentifier,
        systemLanguages: [String] = LanguageChoice.languages(),
        applyAppearance: @escaping (NSAppearance?) -> Void = { NSApp?.appearance = $0 }
    ) {
        self.defaults = defaults
        self.systemLanguages = systemLanguages
        self.applyAppearance = applyAppearance
        appearance = defaults.string(forKey: Self.appearanceKey).flatMap(AppearanceChoice.init) ?? .automatic
        language = LanguageChoice.stored(in: domain.flatMap(defaults.persistentDomain))
        retention = TrashRetention.stored(in: defaults)
        usesTypography = defaults.object(forKey: Self.typographyKey) as? Bool ?? true
        sender = defaults.data(forKey: Self.senderKey).flatMap { try? JSONDecoder().decode(Sender.self, from: $0) } ?? Sender()
        allowsAgents = defaults.bool(forKey: Self.agentKey)
        showsOnboarding = !defaults.bool(forKey: Self.onboardingKey)
    }

    func needsRelaunch(running: DocumentLanguage = .current) -> Bool {
        language.resolved(system: systemLanguages) != running
    }

    func apply() {
        applyAppearance(appearance.appearance)
    }

    func finishOnboarding() {
        showsOnboarding = false
        defaults.set(true, forKey: Self.onboardingKey)
    }

    func replayOnboarding() {
        showsOnboarding = true
    }
}
