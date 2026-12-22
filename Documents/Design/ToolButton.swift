import SwiftUI

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct ToolButton<Label: View>: View {
    var isActive = false
    var tint = Palette.buttonInactive
    let action: () -> Void
    @ViewBuilder let label: Label
    @State private var isHovering = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            label
                .foregroundStyle(Color(isActive ? Palette.accent : tint))
                .frame(width: 28, height: 28)
                .background {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(background)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .opacity(isEnabled ? 1 : 0.35)
        .onHover { isHovering = $0 }
    }

    var background: Color {
        if isActive {
            return Color(Palette.buttonActiveBackground)
        }
        return isHovering && isEnabled ? Color(Palette.buttonHover) : .clear
    }
}

struct SymbolIcon: View {
    let name: String
    var size: CGFloat = 15
    var weight: Font.Weight = .regular

    var body: some View {
        Image(systemName: name)
            .font(.system(size: size, weight: weight))
    }
}
