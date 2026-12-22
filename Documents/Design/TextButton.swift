import SwiftUI

struct TextButton: View {
    enum Role {
        case primary
        case secondary
        case quiet
        case destructive
    }

    let title: String
    var role = Role.primary
    var isLarge = false
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: isLarge ? 13 : 12, weight: .medium))
                .foregroundStyle(Color(foreground))
                .padding(.horizontal, isLarge ? 15 : 11)
                .frame(height: isLarge ? 30 : 24)
                .background {
                    RoundedRectangle(cornerRadius: isLarge ? 8 : 6, style: .continuous)
                        .fill(background)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .opacity(isEnabled ? 1 : 0.4)
    }

    var foreground: NSColor {
        switch role {
        case .primary: Palette.onAccent
        case .secondary: Palette.text
        case .quiet: Palette.secondaryText
        case .destructive: Palette.destructive
        }
    }

    var background: Color {
        switch role {
        case .primary: Color(Palette.accent)
        case .secondary: Color(Palette.neutralButton)
        case .quiet: Color.clear
        case .destructive: Color(Palette.destructive).opacity(0.1)
        }
    }
}
