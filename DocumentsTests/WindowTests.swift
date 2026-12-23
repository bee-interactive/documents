import AppKit
import DocCore
import SwiftUI
import Testing

@MainActor
final class WindowHarness {
    private static var latestPopups: PopupCenter?

    let library: Library
    let preferences: Preferences
    let popups = PopupCenter()
    let window: NSWindow
    let hosting: NSView

    init(library: Library = Library.testing(), preferences: Preferences = .testing(), size: CGSize = CGSize(width: 1180, height: 760), dark: Bool = false) {
        Self.latestPopups?.dismiss()
        Self.latestPopups = popups
        self.library = library
        self.preferences = preferences
        window = KeyableWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: [.titled, .fullSizeContentView, .resizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        hosting = NSHostingView(rootView: RootView(library: library, preferences: preferences, popups: popups))
        window.contentView = hosting
        settle()
    }

    func present() {
        guard !window.isVisible else {
            return
        }
        window.alphaValue = 0
        window.ignoresMouseEvents = true
        window.orderBack(nil)
        window.makeKey()
    }

    func settle() {
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.07))
        hosting.layoutSubtreeIfNeeded()
    }

    func wait(_ condition: () -> Bool) async {
        let deadline = Date().addingTimeInterval(3)
        while !condition(), Date() < deadline {
            try? await Task.sleep(for: .milliseconds(20))
            hosting.layoutSubtreeIfNeeded()
        }
    }

    @discardableResult
    func snapshot(_ name: String) -> NSBitmapImageRep? {
        settle()
        return hosting.snapshot(name)
    }

    var editor: PageEditor? {
        library.selected?.editor as? PageEditor
    }

    func find<T: NSView>(_ type: T.Type, in view: NSView? = nil) -> T? {
        let view = view ?? hosting
        if let match = view as? T {
            return match
        }
        for subview in view.subviews {
            if let match = find(type, in: subview) {
                return match
            }
        }
        return nil
    }
}

extension NSView {
    @discardableResult
    func snapshot(_ name: String) -> NSBitmapImageRep? {
        guard let rep = bitmapImageRepForCachingDisplay(in: bounds) else {
            return nil
        }
        cacheDisplay(in: bounds, to: rep)
        if let directory = ProcessInfo.processInfo.environment["DOCUMENTS_SNAPSHOTS"], let data = rep.representation(using: .png, properties: [:]) {
            try? data.write(to: URL(fileURLWithPath: directory).appending(path: "\(name).png"))
        }
        return rep
    }
}

extension Preferences {
    static func testing(onboarding: Bool = false) -> Preferences {
        let suite = "documents.preferences.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.set(!onboarding, forKey: onboardingKey)
        return Preferences(defaults: defaults, domain: suite, systemLanguages: ["fr"], applyAppearance: { _ in })
    }
}

extension Library {
    static func testing(now: Date = Date(timeIntervalSince1970: 1_790_000_000)) -> Library {
        let library = Library(documents: samples(now: now), node: UUID())
        library.selectedID = TravelDocument.id
        return library
    }
}

@MainActor
struct WindowTests {
    @Test
    func theWindowShowsTheSelectedDocument() throws {
        let harness = WindowHarness()
        #expect(harness.library.selected?.title == "Lisbonne en avril")
        #expect(harness.library.visible.count == 2)
        let editor = try #require(harness.editor)
        #expect(editor.controller === harness.library.selected)
        #expect(harness.window.firstResponder === editor.pages[0].text, "\(String(describing: harness.window.firstResponder)) \(editor.scroll.window === harness.window)")
        harness.snapshot("window")
        WindowHarness(size: CGSize(width: 800, height: 500)).snapshot("window-small")
        WindowHarness(size: CGSize(width: 800, height: 500), dark: true).snapshot("window-small-dark")
    }

    @Test
    func switchingDocumentsSwapsTheEditor() throws {
        let harness = WindowHarness()
        let letter = try #require(harness.library.visible.last)
        harness.library.select(letter)
        harness.settle()
        #expect(harness.editor?.controller === letter)
        harness.library.isSidebarVisible = false
        harness.snapshot("window-letter")
    }
}

@MainActor
struct LetterWindowTests {
    @Test
    func aBlankDocumentOffersTheLetters() throws {
        let harness = WindowHarness()
        harness.library.create()
        harness.snapshot("window-blank")
        let editor = try #require(harness.editor)
        #expect(harness.find(NSHostingView<BlankHint>.self) != nil)
        editor.active.insertText("B", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(harness.find(NSHostingView<BlankHint>.self) == nil)
        harness.library.create(.professional, sender: Sender(name: "Camille Rochat", address: "Rue du Lac 14", city: "1400 Yverdon-les-Bains"))
        harness.snapshot("window-professional")
        harness.library.create(.termination, sender: Sender())
        harness.snapshot("window-termination")
        harness.library.create(.simple, sender: Sender())
        harness.snapshot("window-simple")
        if let controller = harness.library.selected {
            harness.library.output(.pdf, of: controller)
        }
        #expect(harness.library.warning != nil)
        harness.snapshot("window-warning")
    }
}

@MainActor
struct PanelTests {
    @Test
    func panelsRenderAboveThePages() throws {
        let harness = WindowHarness()
        let controller = try #require(harness.library.selected)
        let anchor = CGRect(x: 1140, y: 12, width: 28, height: 28)
        harness.popups.toggle("more", anchor: anchor) {
            MoreMenu(controller: controller, library: harness.library, popups: harness.popups, collapsed: [.alignment, .lists, .insertion])
        }
        harness.snapshot("window-more")
        harness.popups.toggle("style", anchor: CGRect(x: 760, y: 12, width: 80, height: 28)) {
            StyleMenuButton.menu(controller: controller, popups: harness.popups)
        }
        harness.snapshot("window-style")
        harness.popups.toggle("highlight", anchor: anchor) {
            ColorPalette(kind: .highlight, selected: nil) { _ in }
        }
        harness.snapshot("window-highlight")
        #expect(harness.popups.isOpen("highlight"))
        harness.popups.dismiss()
        controller.openSearch()
        controller.search.query = "tram"
        controller.refreshSearch()
        harness.snapshot("window-search")
        harness.library.history = controller
        harness.snapshot("window-history")
    }
}

@MainActor
struct PresentationTests {
    @Test
    func thePresentationHasFourSteps() {
        for step in OnboardingStep.allCases {
            let view = NSHostingView(rootView: OnboardingOverlay(step: step) {}.frame(width: 900, height: 620).environment(\.artTime, 1.6))
            view.frame = CGRect(x: 0, y: 0, width: 900, height: 620)
            let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = view
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            view.snapshot("onboarding-\(step.rawValue)")
        }
    }
}
