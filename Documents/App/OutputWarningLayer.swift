import SwiftUI

struct OutputWarningLayer: View {
    let library: Library

    var body: some View {
        if let warning = library.warning {
            ModalLayer(dismiss: { library.warning = nil }) {
                VStack(alignment: .leading, spacing: 18) {
                    Text(Self.title(warning.count))
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(Color(Palette.text))
                        .accessibilityAddTraits(.isHeader)
                    HStack(spacing: 8) {
                        TextButton(title: String(localized: "Annuler"), role: .quiet, isLarge: true) { library.warning = nil }
                        Spacer(minLength: 0)
                        TextButton(title: warning.request.confirmation, role: .secondary, isLarge: true) {
                            library.output(warning.request, of: warning.controller, checking: false)
                        }
                        TextButton(title: String(localized: "Compléter"), isLarge: true) { library.completeWarning() }
                    }
                }
                .padding(22)
                .frame(width: 400)
                .modalCard()
            }
        }
    }

    static func title(_ count: Int) -> String {
        count == 1 ? String(localized: "1 champ à compléter") : String(localized: "\(count) champs à compléter")
    }
}

struct ModalLayer<Content: View>: View {
    let dismiss: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        ZStack {
            Color(Palette.backdrop)
                .contentShape(Rectangle())
                .onTapGesture(perform: dismiss)
                .accessibilityHidden(true)
            EscapeKey(action: dismiss)
                .frame(width: 1, height: 1)
                .accessibilityHidden(true)
            content
                .accessibilityElement(children: .contain)
                .accessibilityAddTraits(.isModal)
        }
    }
}

struct EscapeKey: NSViewRepresentable {
    let action: () -> Void

    func makeNSView(context: Context) -> KeyView {
        KeyView()
    }

    func updateNSView(_ view: KeyView, context: Context) {
        view.action = action
    }

    final class KeyView: NSView {
        var action: (() -> Void)?

        override var acceptsFirstResponder: Bool {
            true
        }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.makeFirstResponder(self)
        }

        override func keyDown(with event: NSEvent) {
            if event.keyCode == 53 {
                action?()
            } else {
                super.keyDown(with: event)
            }
        }
    }
}

extension View {
    func modalCard() -> some View {
        background {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(Palette.windowBackground))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color(Palette.menuBorder))
        }
        .shadow(color: Color(Palette.menuShadow), radius: 30, y: 12)
    }
}
