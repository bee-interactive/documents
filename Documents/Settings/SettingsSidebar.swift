import SwiftUI

struct SettingsSidebar: View {
    static let width = 200.0

    @Binding var selection: SettingsTab

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TrafficLights(minimizes: false, zooms: false)
                Spacer(minLength: 0)
            }
            .padding(.leading, 15)
            .frame(height: SettingsView.barHeight)
            .background(WindowDragArea(color: Palette.sidebarBackground))
            VStack(spacing: 3) {
                ForEach(SettingsTab.allCases, id: \.self) { tab in
                    SettingsTabRow(tab: tab, isSelected: tab == selection) {
                        selection = tab
                    }
                }
            }
            .padding(.horizontal, 10)
            Spacer(minLength: 0)
        }
        .frame(width: Self.width)
        .background(Color(Palette.sidebarBackground))
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color(Palette.sidebarBorder))
                .frame(width: 1)
        }
    }
}

struct SettingsTabRow: View {
    let tab: SettingsTab
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                SymbolIcon(name: tab.symbol, size: 14)
                    .foregroundStyle(Color(isSelected ? Palette.accent : Palette.sidebarIcon))
                    .frame(width: 20)
                    .accessibilityHidden(true)
                Text(tab.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color(Palette.text))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .frame(height: 32)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(background)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onHover { isHovering = $0 }
    }

    var background: Color {
        if isSelected {
            return Color(Palette.sidebarSelection)
        }
        return isHovering ? Color(Palette.sidebarHover) : .clear
    }
}
