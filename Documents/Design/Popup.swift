import AppKit
import Observation
import SwiftUI

@Observable
final class PopupCenter {
    nonisolated static let space = "root"

    struct Popup {
        let id: String
        let anchor: CGRect
        let edge: HorizontalEdge
        let content: AnyView
    }

    var current: Popup?
    @ObservationIgnored private var monitor: Any?

    func toggle(_ id: String, anchor: CGRect, edge: HorizontalEdge = .trailing, @ViewBuilder content: () -> some View) {
        if current?.id == id {
            dismiss()
            return
        }
        current = Popup(id: id, anchor: anchor, edge: edge, content: AnyView(content()))
        installMonitor()
    }

    func isOpen(_ id: String) -> Bool {
        current?.id == id
    }

    func dismiss() {
        current = nil
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
    }

    func installMonitor() {
        guard monitor == nil else {
            return
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == 53, let self else {
                return event
            }
            MainActor.assumeIsolated {
                self.dismiss()
            }
            return nil
        }
    }
}

struct PopupLayer: View {
    let center: PopupCenter
    @State private var size = CGSize.zero

    var body: some View {
        if let popup = center.current {
            GeometryReader { proxy in
                ZStack(alignment: .topLeading) {
                    Color.black.opacity(0.001)
                        .onTapGesture { center.dismiss() }
                        .accessibilityHidden(true)
                    popup.content
                        .fixedSize()
                        .accessibilityAddTraits(.isModal)
                        .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
                        .offset(x: originX(popup, in: proxy.size), y: originY(popup, in: proxy.size))
                }
            }
        }
    }

    func originY(_ popup: PopupCenter.Popup, in container: CGSize) -> CGFloat {
        let below = popup.anchor.maxY + 4
        guard below + size.height > container.height - 8 else {
            return below
        }
        return max(8, popup.anchor.minY - size.height - 4)
    }

    func originX(_ popup: PopupCenter.Popup, in container: CGSize) -> CGFloat {
        let x = popup.edge == .trailing ? popup.anchor.maxX - size.width : popup.anchor.minX
        return min(max(x, 8), container.width - size.width - 8)
    }
}

struct AnchorReader: ViewModifier {
    @Binding var frame: CGRect

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(PopupCenter.space)) }) { frame = $0 }
    }
}

extension View {
    func readAnchor(_ frame: Binding<CGRect>) -> some View {
        modifier(AnchorReader(frame: frame))
    }
}
