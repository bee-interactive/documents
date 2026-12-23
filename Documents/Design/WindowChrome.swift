import AppKit
import Observation
import SwiftUI

@Observable
final class WindowBox {
    @ObservationIgnored weak var window: NSWindow?
}

struct WindowChrome: NSViewRepresentable {
    let box: WindowBox

    func makeNSView(context: Context) -> ChromeView {
        let view = ChromeView()
        view.box = box
        return view
    }

    func updateNSView(_ nsView: ChromeView, context: Context) {}

    final class ChromeView: NSView {
        weak var box: WindowBox?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let window else {
                return
            }
            box?.window = window
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.styleMask.insert(.fullSizeContentView)
            window.isMovableByWindowBackground = false
            window.backgroundColor = Palette.windowBackground
            for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                window.standardWindowButton(button)?.isHidden = true
            }
        }
    }
}

struct TrafficLights: View {
    var minimizes = true
    var zooms = true
    @Environment(WindowBox.self) private var box
    @Environment(\.appearsActive) private var appearsActive
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 9) {
            light(Palette.trafficClose, symbol: "xmark", label: String(localized: "Fermer")) { box.window?.performClose(nil) }
            light(Palette.trafficMinimize, symbol: "minus", label: String(localized: "window.minimize", defaultValue: "Réduire"), isEnabled: minimizes) { box.window?.miniaturize(nil) }
            light(Palette.trafficZoom, symbol: "arrow.up.left.and.arrow.down.right", label: String(localized: "Plein écran"), isEnabled: zooms) { box.window?.toggleFullScreen(nil) }
        }
        .onHover { isHovering = $0 }
    }

    func light(_ color: NSColor, symbol: String, label: String, isEnabled: Bool = true, action: @escaping () -> Void) -> some View {
        let lit = isEnabled && (appearsActive || isHovering)
        return Button(action: action) {
            Circle()
                .fill(Color(lit ? color : Palette.trafficInactive))
                .overlay(Circle().strokeBorder(Color(Palette.trafficStroke), lineWidth: 0.5))
                .overlay {
                    Image(systemName: symbol)
                        .font(.system(size: 7.5, weight: .bold))
                        .foregroundStyle(Color.black.opacity(0.55))
                        .opacity(isHovering && isEnabled ? 1 : 0)
                }
                .frame(width: 14, height: 14)
        }
        .buttonStyle(PressableStyle())
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }
}

struct WindowDragArea: View {
    let color: NSColor
    @Environment(WindowBox.self) private var box

    var body: some View {
        Color(color)
            .gesture(WindowDragGesture())
            .simultaneousGesture(TapGesture(count: 2).onEnded { TitleBarAction.perform(on: box.window) })
            .allowsWindowActivationEvents(true)
    }
}

enum TitleBarAction {
    static func perform(on window: NSWindow?, defaults: UserDefaults = .standard) {
        switch defaults.string(forKey: "AppleActionOnDoubleClick") {
        case "None":
            break
        case "Minimize":
            window?.miniaturize(nil)
        default:
            window?.zoom(nil)
        }
    }
}
