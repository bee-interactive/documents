import SwiftUI

struct MenuPanel<Content: View>: View {
    var width: CGFloat = 200
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            content
        }
        .padding(5)
        .frame(width: width)
        .panelBackground()
    }
}

struct MenuRow: View {
    let title: String
    var shortcut: String?
    var isChecked = false
    var isDestructive = false
    var showsCheck = true
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if showsCheck {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(Palette.accent))
                        .opacity(isChecked ? 1 : 0)
                }
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(Color(isDestructive ? Palette.destructive : Palette.text))
                Spacer(minLength: 12)
                if let shortcut {
                    Text(shortcut)
                        .font(.system(size: 12))
                        .foregroundStyle(Color(Palette.secondaryText))
                }
            }
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(isHovering ? Color(Palette.menuHover) : .clear)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(title)
        .accessibilityAddTraits(isChecked ? .isSelected : [])
        .onHover { isHovering = $0 }
    }
}

struct MenuSeparator: View {
    var body: some View {
        Rectangle()
            .fill(Color(Palette.menuSeparator))
            .frame(height: 1)
            .padding(.vertical, 4)
            .padding(.horizontal, 6)
    }
}

extension View {
    func panelBackground() -> some View {
        background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(Palette.menuBackground)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color(Palette.menuBorder)))
            .shadow(color: Color(Palette.menuShadow), radius: 14, y: 6)
    }
}
