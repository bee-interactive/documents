import Foundation
import Observation

enum OnboardingStep: Int, CaseIterable {
    case welcome
    case typing
    case letters
    case everywhere

    var label: String {
        switch self {
        case .welcome: "Bienvenue dans Documents"
        case .typing: "01 · Écrire"
        case .letters: "02 · Lettres"
        case .everywhere: "03 · Partout"
        }
    }

    var title: String {
        switch self {
        case .welcome: "Des textes, sans fichiers."
        case .typing: "Tout s’enregistre pendant que vous tapez."
        case .letters: "Des lettres prêtes à compléter."
        case .everywhere: "Sur tous vos Macs, via iCloud."
        }
    }

    var paragraph: String {
        switch self {
        case .welcome: "Ouvrez, cliquez, écrivez."
        case .typing: "Pas de bouton Enregistrer, pas de fichier à ranger."
        case .letters: "Tab passe d’un champ au suivant."
        case .everywhere: "Hors ligne, rien ne se perd."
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
