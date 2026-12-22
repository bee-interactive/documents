import AppKit
import SwiftUI

@MainActor
final class SecondaryClicks {
    var frames: [AnyHashable: CGRect] = [:]
    var clip = CGRect.zero
    var handler: ((AnyHashable, CGPoint) -> Void)?
    private var monitor: Any?

    static func isSecondary(_ type: NSEvent.EventType, _ modifiers: NSEvent.ModifierFlags) -> Bool {
        type == .rightMouseDown || (type == .leftMouseDown && modifiers.contains(.control))
    }

    func target(at point: CGPoint) -> AnyHashable? {
        guard clip.contains(point) else {
            return nil
        }
        return frames.first { $0.value.contains(point) }?.key
    }

    func handle(_ type: NSEvent.EventType, _ modifiers: NSEvent.ModifierFlags, at point: CGPoint) -> Bool {
        guard Self.isSecondary(type, modifiers), let target = target(at: point) else {
            return false
        }
        handler?(target, point)
        return true
    }

    func start(in box: WindowBox) {
        guard monitor == nil else {
            return
        }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { [weak self, weak box] event in
            let type = event.type
            let modifiers = event.modifierFlags
            let location = event.locationInWindow
            let number = event.windowNumber
            let consumed = MainActor.assumeIsolated { () -> Bool in
                guard let self, let window = box?.window, window.windowNumber == number, let content = window.contentView else {
                    return false
                }
                return self.handle(type, modifiers, at: CGPoint(x: location.x, y: content.bounds.height - location.y))
            }
            return consumed ? nil : event
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
    }
}

extension View {
    func secondaryClickTarget(_ id: AnyHashable, in clicks: SecondaryClicks) -> some View {
        onGeometryChange(for: CGRect.self, of: { $0.frame(in: .named(PopupCenter.space)) }) { clicks.frames[id] = $0 }
            .onDisappear { clicks.frames[id] = nil }
    }
}
