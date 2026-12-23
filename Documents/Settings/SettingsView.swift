import AgentKit
import SwiftUI

struct SettingsView: View {
    static let windowID = "settings"
    static let size = CGSize(width: 740, height: 440)
    static let barHeight = 52.0

    let library: Library
    let preferences: Preferences
    let claude: ClaudeLink
    let relaunch: () -> Void
    let open: (URL) -> Void
    @State var tab = SettingsTab.general
    @State private var window = WindowBox()

    var body: some View {
        HStack(spacing: 0) {
            SettingsSidebar(selection: $tab)
            VStack(spacing: 0) {
                Text(tab.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color(Palette.text))
                    .accessibilityAddTraits(.isHeader)
                    .allowsHitTesting(false)
                    .padding(.horizontal, 28)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: Self.barHeight)
                    .background(WindowDragArea(color: Palette.windowBackground))
                panel
                Spacer(minLength: 0)
            }
        }
        .ignoresSafeArea()
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color(Palette.windowBackground))
        .focusEffectDisabled()
        .environment(window)
        .background(WindowChrome(box: window))
    }

    var panel: some View {
        VStack(alignment: .leading, spacing: 22) {
            switch tab {
            case .general: GeneralSettings(library: library, preferences: preferences, relaunch: relaunch)
            case .sender: SenderSettings(preferences: preferences)
            case .cloud: CloudSettings(library: library)
            case .assistants: AgentSettings(preferences: preferences, claude: claude)
            case .about: AboutSettings(preferences: preferences, open: open)
            }
        }
        .padding(.horizontal, 28)
        .padding(.top, 4)
        .padding(.bottom, 28)
    }
}
