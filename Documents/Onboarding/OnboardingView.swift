import AppKit
import SwiftUI

struct OnboardingLayer: View {
    let preferences: Preferences
    let onFinish: () -> Void

    var body: some View {
        if preferences.showsOnboarding {
            OnboardingOverlay(onFinish: onFinish)
        }
    }
}

struct OnboardingOverlay: View {
    @State private var tour: OnboardingTour

    init(step: OnboardingStep = .welcome, onFinish: @escaping () -> Void) {
        _tour = State(initialValue: OnboardingTour(step: step, onFinish: onFinish))
    }

    var body: some View {
        ZStack {
            Color(Palette.backdrop)
                .contentShape(Rectangle())
                .gesture(WindowDragGesture())
                .allowsWindowActivationEvents(true)
                .accessibilityHidden(true)
            OnboardingKeys(tour: tour)
                .frame(width: 1, height: 1)
                .accessibilityHidden(true)
            OnboardingCard(tour: tour)
        }
    }
}

struct OnboardingKeys: NSViewRepresentable {
    let tour: OnboardingTour

    func makeNSView(context: Context) -> KeyView {
        let view = KeyView()
        view.tour = tour
        return view
    }

    func updateNSView(_ view: KeyView, context: Context) {
        view.tour = tour
    }

    final class KeyView: NSView {
        var tour: OnboardingTour?

        override var acceptsFirstResponder: Bool {
            true
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.makeFirstResponder(self)
        }

        override func resignFirstResponder() -> Bool {
            guard let tour, !tour.isDone else {
                return super.resignFirstResponder()
            }
            return false
        }

        override func keyDown(with event: NSEvent) {
            guard let tour, tour.consume(keyCode: event.keyCode, command: event.modifierFlags.contains(.command)) else {
                super.keyDown(with: event)
                return
            }
        }
    }
}

struct OnboardingCard: View {
    let tour: OnboardingTour

    var body: some View {
        let step = tour.step
        VStack(alignment: .leading, spacing: 0) {
            OnboardingArt(step: step)
                .frame(width: 552, height: 250)
                .background(Color(Palette.settingsCard))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(step.label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(Palette.accent))
                Text(step.title)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Color(Palette.text))
                    .accessibilityAddTraits(.isHeader)
                Text(step.paragraph)
                    .font(.system(size: 14))
                    .foregroundStyle(Color(Palette.secondaryText))
            }
            .padding(.horizontal, 28)
            footer
                .padding(.horizontal, 24)
                .padding(.top, 30)
                .padding(.bottom, 24)
        }
        .frame(width: 600)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(Palette.windowBackground))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color(Palette.menuBorder))
        }
        .shadow(color: Color(Palette.menuShadow), radius: 30, y: 12)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }

    var footer: some View {
        HStack(spacing: 8) {
            progress
                .padding(.leading, 4)
            Spacer(minLength: 0)
            if tour.step.previous == nil {
                TextButton(title: String(localized: "Passer"), role: .quiet, isLarge: true) {
                    tour.finish()
                }
            } else {
                TextButton(title: String(localized: "Retour"), role: .quiet, isLarge: true) {
                    tour.back()
                }
            }
            TextButton(title: tour.step.next == nil ? String(localized: "Commencer") : String(localized: "Continuer"), isLarge: true) {
                tour.advance()
            }
        }
    }

    var progress: some View {
        HStack(spacing: 5) {
            ForEach(OnboardingStep.allCases, id: \.self) { item in
                Capsule()
                    .fill(Color(item.rawValue <= tour.step.rawValue ? Palette.accent : Palette.segmentTrack))
                    .frame(width: item == tour.step ? 18 : 6, height: 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Étape \(tour.step.rawValue + 1) sur \(OnboardingStep.allCases.count)")
    }
}
