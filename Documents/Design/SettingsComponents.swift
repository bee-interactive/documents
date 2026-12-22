import SwiftUI

struct SettingsSection<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(Palette.text))
                    .padding(.leading, 4)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) {
                content
            }
            .background {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(Palette.settingsCard))
            }
        }
    }
}

struct SettingsRow<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(Color(Palette.text))
            Spacer(minLength: 12)
            trailing
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 46)
    }
}

struct SettingsField: View {
    let title: String
    @Binding var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 13))
                .foregroundStyle(Color(Palette.text))
                .accessibilityHidden(true)
            TextField("", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .foregroundStyle(Color(Palette.text))
                .multilineTextAlignment(.trailing)
                .focused($isFocused)
                .accessibilityLabel(title)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 46)
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
    }
}

struct SwitchControl: View {
    let label: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            Capsule()
                .fill(Color(isOn ? Palette.accent : Palette.segmentTrack))
                .frame(width: 36, height: 22)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Circle()
                        .fill(Color.white)
                        .shadow(color: Color(Palette.menuShadow), radius: 1, y: 0.5)
                        .padding(2)
                }
                .animation(.easeOut(duration: 0.15), value: isOn)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "Activé" : "Désactivé")
        .accessibilityAddTraits(.isToggle)
    }
}

struct SettingsSeparator: View {
    var body: some View {
        Rectangle()
            .fill(Color(Palette.settingsSeparator))
            .frame(height: 1)
            .padding(.leading, 14)
    }
}

struct SettingsValue: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(Color(Palette.secondaryText))
            .monospacedDigit()
    }
}

struct SegmentedChoice<Value: Hashable>: View {
    let label: String
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                segment(option, isSelected: option == selection)
            }
        }
        .padding(2)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color(Palette.segmentTrack))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }

    func segment(_ option: Value, isSelected: Bool) -> some View {
        Button {
            selection = option
        } label: {
            Text(title(option))
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color(isSelected ? Palette.text : Palette.secondaryText))
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background {
                    if isSelected {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Color(Palette.segmentSelected))
                            .shadow(color: Color(Palette.menuShadow), radius: 1, y: 0.5)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct LinkButton: View {
    let title: String
    let action: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color(Palette.accent))
                .underline(isHovering)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(.isLink)
        .onHover { isHovering = $0 }
    }
}

struct BeeLogo: View {
    var body: some View {
        ZStack {
            Image(.beeMark)
                .resizable()
                .scaledToFit()
            Image(.beeWordmark)
                .resizable()
                .scaledToFit()
                .foregroundStyle(Color(Palette.text))
        }
    }
}
