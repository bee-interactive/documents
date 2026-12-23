import Foundation
import Observation

enum OnboardingStep: Int, CaseIterable {
    case welcome
    case typing
    case letters
    case everywhere

    var label: String {
        switch self {
        case .welcome: String(localized: "Bienvenue dans Documents")
        case .typing: String(localized: "01 · Écrire")
        case .letters: String(localized: "02 · Lettres")
        case .everywhere: String(localized: "03 · Partout")
        }
    }

    var title: String {
        switch self {
        case .welcome: String(localized: "Des textes, sans fichiers.")
        case .typing: String(localized: "Tout s’enregistre pendant que vous tapez.")
        case .letters: String(localized: "Des lettres prêtes à compléter.")
        case .everywhere: String(localized: "Sur tous vos Macs, via iCloud.")
        }
    }

    var paragraph: String {
        switch self {
        case .welcome: String(localized: "Ouvrez, cliquez, écrivez.")
        case .typing: String(localized: "Pas de bouton Enregistrer, pas de fichier à ranger.")
        case .letters: String(localized: "Tab passe d’un champ au suivant.")
        case .everywhere: String(localized: "Hors ligne, rien ne se perd.")
        }
    }

    var next: OnboardingStep? {
        OnboardingStep(rawValue: rawValue + 1)
    }

    var previous: OnboardingStep? {
        OnboardingStep(rawValue: rawValue - 1)
    }
}

@Observable
final class OnboardingTour {
    var step: OnboardingStep
    var isDone = false
    @ObservationIgnored let onFinish: () -> Void

    init(step: OnboardingStep = .welcome, onFinish: @escaping () -> Void) {
        self.step = step
        self.onFinish = onFinish
    }

    func advance() {
        if let next = step.next {
            step = next
        } else {
            finish()
        }
    }

    func back() {
        if let previous = step.previous {
            step = previous
        }
    }

    func finish() {
        isDone = true
        onFinish()
    }

    func consume(keyCode: UInt16, command: Bool) -> Bool {
        guard !command else {
            return false
        }
        switch keyCode {
        case 36, 76:
            advance()
        case 53:
            finish()
        case 123:
            back()
        case 124 where step.next != nil:
            advance()
        default:
            break
        }
        return true
    }
}
