import AppKit
import DocCore
import DocStore
import SwiftUI
import Testing

func eventually(_ condition: () -> Bool) async -> Bool {
    let deadline = ContinuousClock.now + .seconds(4)
    while !condition() {
        guard ContinuousClock.now < deadline else {
            return false
        }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return true
}

final class Folder {
    let url = FileManager.default.temporaryDirectory.appending(path: "documents-tests-\(UUID().uuidString)")
    nonisolated(unsafe) let defaults: UserDefaults
    let suite = "documents.tests.\(UUID().uuidString)"

    init() throws {
        defaults = UserDefaults(suiteName: suite)!
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: url)
        defaults.removePersistentDomain(forName: suite)
    }

    var store: DocumentStore {
        DocumentStore(directory: url.appending(path: "Documents"))
    }

    var images: ImageStore {
        ImageStore(directory: url.appending(path: "Images"))
    }

    var versions: HistoryStore {
        HistoryStore(directory: url.appending(path: "History"))
    }

    func library(now: Date = Date()) -> Library {
        Library.load(store: store, images: images, versions: versions, now: now, defaults: defaults, node: UUID())
    }

    func write(_ data: Data, _ name: String) throws -> URL {
        let file = url.appending(path: name)
        try data.write(to: file)
        return file
    }

    func write(_ text: String, _ name: String) throws -> URL {
        try write(Data(text.utf8), name)
    }
}

enum Picture {
    static func png(width: Int = 80, height: Int = 40, alpha: Bool = false) -> Data {
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8, samplesPerPixel: alpha ? 4 : 3, hasAlpha: alpha, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        for x in 0..<width where x % 7 == 0 {
            for y in 0..<height {
                rep.setColor(NSColor(deviceRed: 0.2, green: 0.5, blue: 0.8, alpha: 1), atX: x, y: y)
            }
        }
        return rep.representation(using: .png, properties: [:])!
    }
}

@MainActor
func board() -> NSPasteboard {
    NSPasteboard(name: NSPasteboard.Name("documents-\(UUID().uuidString)"))
}

extension EditorHarness {
    func event(_ type: NSEvent.EventType, block: Int, offset: Int, modifiers: NSEvent.ModifierFlags = [], shift: NSPoint = .zero) -> (event: NSEvent, view: PageTextView) {
        let layout = editor.layout
        let character = NSRange(location: layout.location(of: DocumentPosition(block: block, offset: offset)), length: 1)
        let frame = layout.frame(of: character)
        let view = editor.pages[frame.page].text
        let point = NSPoint(x: view.origin.x + frame.rect.minX + 1 + shift.x, y: view.origin.y + frame.rect.midY + shift.y)
        let event = NSEvent.mouseEvent(with: type, location: view.convert(point, to: nil), modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!
        return (event, view)
    }

    func click(_ block: Int, _ offset: Int, modifiers: NSEvent.ModifierFlags = [], shift: NSPoint = .zero) {
        let down = event(.leftMouseDown, block: block, offset: offset, modifiers: modifiers, shift: shift)
        NSApp.postEvent(event(.leftMouseUp, block: block, offset: offset, modifiers: modifiers, shift: shift).event, atStart: false)
        down.view.mouseDown(with: down.event)
        while NSApp.nextEvent(matching: .leftMouseUp, until: nil, inMode: .default, dequeue: true) != nil {}
    }

    func rightClick(_ block: Int, _ offset: Int) -> ContextTarget? {
        var target: ContextTarget?
        editor.onContextMenu = { target = $1 }
        let right = event(.rightMouseDown, block: block, offset: offset)
        _ = right.view.menu(for: right.event)
        return target
    }

    var selection: DocumentRange {
        controller.selection
    }

    func text(_ block: Int) -> String {
        controller.engine.content(at: block).displayText
    }
}
