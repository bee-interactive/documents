import AgentKit
import AppKit
import DocAgent
import DocCore
import DocStore
import SwiftUI
import Testing

@MainActor
final class SettingsHarness {
    let library: Library
    let preferences = Preferences.testing()
    let window: NSWindow
    let hosting: NSView
    var opened: [URL] = []
    var relaunches = 0

    init(_ tab: SettingsTab = .general, library: Library = .testing(), claude: ClaudeLink? = nil, dark: Bool = false) {
        self.library = library
        window = KeyableWindow(contentRect: CGRect(origin: .zero, size: SettingsView.size), styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let visits = Visits()
        hosting = NSHostingView(rootView: SettingsView(library: library, preferences: preferences, claude: claude ?? ClaudeLink(app: DocumentTool.app, folder: URL(fileURLWithPath: "/nulle/part")), relaunch: { visits.harness?.relaunches += 1 }, open: { visits.open($0) }, tab: tab))
        window.contentView = hosting
        visits.harness = self
        settle()
    }

    final class Visits {
        weak var harness: SettingsHarness?

        func open(_ url: URL) {
            harness?.opened.append(url)
        }
    }

    func settle() {
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.07))
        hosting.layoutSubtreeIfNeeded()
    }

    func click(_ x: Double, _ y: Double) {
        if !window.isVisible {
            window.alphaValue = 0
            window.ignoresMouseEvents = true
            window.orderBack(nil)
            window.makeKey()
        }
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            NSApp.sendEvent(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: hosting.bounds.height - y), modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1)!)
        }
        settle()
    }

    func hover(_ x: Double, _ y: Double) {
        let point = NSPoint(x: x, y: hosting.bounds.height - y)
        for area in hosting.trackingAreas {
            let event = NSEvent.enterExitEvent(with: .mouseEntered, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, trackingNumber: Int(bitPattern: ObjectIdentifier(area)), userData: nil)
            event.map(hosting.mouseEntered)
        }
        NSEvent.mouseEvent(with: .mouseMoved, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 0, pressure: 0).map(hosting.mouseMoved)
        settle()
    }

    func choose(_ tab: SettingsTab) {
        click(100, 68 + Double(SettingsTab.allCases.firstIndex(of: tab)!) * 35)
    }
}

@MainActor
struct SettingsWindowTests {
    static let emptyTrash = CGPoint(x: 640, y: 380)

    func trashedLibrary() -> Library {
        let library = Library.testing()
        library.delete(library.visible[0])
        return library
    }

    @Test
    func theSidebarChoosesATab() {
        var chosen: [SettingsTab] = []
        let sidebar = SettingsSidebar(selection: Binding(get: { .general }, set: { chosen.append($0) })).environment(WindowBox())
        let harness = SettingsHarness()
        harness.window.contentView = NSHostingView(rootView: sidebar.frame(width: SettingsView.size.width, height: SettingsView.size.height, alignment: .leading).ignoresSafeArea())
        harness.settle()
        SettingsTab.allCases.forEach(harness.choose)
        #expect(chosen == SettingsTab.allCases)
        #expect(SettingsTab.allCases.map(\.title) == ["Général", "Expéditeur", "iCloud", "Assistants", "À propos"])
    }

    @Test
    func aTabLightsUpUnderThePointer() throws {
        let harness = SettingsHarness()
        harness.click(400, 420)
        let before = try #require(harness.hosting.snapshot("settings-rest")?.colorAt(x: 360, y: 206))
        harness.hover(100, 103)
        let after = try #require(harness.hosting.snapshot("settings-hover")?.colorAt(x: 360, y: 206))
        #expect(after != before)
    }

    @Test(arguments: SettingsTab.allCases)
    func everyTabFitsWithoutScrolling(tab: SettingsTab) throws {
        let folder = try Folder()
        let claude = ClaudeLink(app: DocumentTool.app, defaults: folder.defaults, folder: folder.url, command: "/x/Documents", grant: FolderGrant(ask: { $0 }, remember: { Data($0.path.utf8) }, recall: { URL(fileURLWithPath: String(decoding: $0, as: UTF8.self)) }))
        let view = SettingsView(library: trashedLibrary(), preferences: .testing(), claude: claude, relaunch: {}, open: { _ in }, tab: tab)
        let panel = NSHostingView(rootView: view.panel.environment(WindowBox()))
        #expect(panel.fittingSize.width <= SettingsView.size.width - SettingsSidebar.width)
        #expect(panel.fittingSize.height <= SettingsView.size.height - SettingsView.barHeight)
        for dark in [false, true] {
            let harness = SettingsHarness(tab, library: trashedLibrary(), claude: claude, dark: dark)
            #expect(harness.hosting.snapshot("settings-\(tab)\(dark ? "-dark" : "")") != nil)
        }
    }

    @Test
    func anotherLanguageOffersToRelaunch() {
        let harness = SettingsHarness()
        harness.click(455, 152)
        #expect(harness.relaunches == 0)
        harness.click(665, 152)
        #expect(harness.preferences.language == .english)
        #expect(harness.hosting.snapshot("settings-language") != nil)
        harness.click(425, 152)
        #expect(harness.relaunches == 1)
        harness.click(600, 152)
        #expect(harness.preferences.language == .french)
        harness.click(425, 152)
        #expect(harness.relaunches == 1)
    }

    @Test
    func emptyingTheTrashAsksForConfirmation() {
        let harness = SettingsHarness(library: trashedLibrary())
        harness.click(Self.emptyTrash.x, Self.emptyTrash.y)
        #expect(harness.library.trashed.count == 1)
        harness.click(Self.emptyTrash.x, Self.emptyTrash.y)
        #expect(harness.library.trashed.isEmpty)
        harness.library.delete(harness.library.visible[0])
        harness.settle()
        harness.click(Self.emptyTrash.x, Self.emptyTrash.y)
        #expect(harness.library.trashed.count == 1)
    }

    @Test
    func leavingTheTabForgetsTheConfirmation() {
        let harness = SettingsHarness(library: trashedLibrary())
        harness.click(Self.emptyTrash.x, Self.emptyTrash.y)
        harness.choose(.sender)
        harness.choose(.general)
        harness.click(Self.emptyTrash.x, Self.emptyTrash.y)
        #expect(harness.library.trashed.count == 1)
        harness.click(Self.emptyTrash.x, Self.emptyTrash.y)
        #expect(harness.library.trashed.isEmpty)
    }

    @Test
    func syncingNeedsAReachableAccount() async throws {
        let tests = try SyncTests()
        let library = Library.testing()
        let sync = try tests.connect(library)
        await sync.refreshAccount()
        let settings = CloudSettings(library: library)
        #expect(settings.isConnected && settings.canSync)
        library.isOffline = true
        #expect(!settings.isConnected && !settings.canSync)
        library.isOffline = false
        library.cloudStatus = .full
        #expect(!settings.isConnected && settings.canSync)
        library.cloudStatus = .signedOut
        #expect(!settings.canSync)
        library.cloudStatus = .available
        let before = tests.box.drivers.map(\.sends).reduce(0, +)
        clickSync(in: library)
        #expect(await eventually { tests.box.drivers.map(\.sends).reduce(0, +) > before && !library.isSyncing })
    }

    func clickSync(in library: Library) {
        SettingsHarness(.cloud, library: library).click(650, 126)
    }

    @Test
    func aPastSyncIsDescribedInTheLanguageOfTheApp() {
        let now = Date(timeIntervalSince1970: 1_790_000_000)
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = .current
        formatter.dateTimeStyle = .named
        formatter.unitsStyle = .full
        #expect(CloudSettings.describe(now.addingTimeInterval(-7_200), now: now, language: .english) == formatter.localizedString(fromTimeInterval: -7_200))
        #expect(CloudSettings.describe(now.addingTimeInterval(-7_200), now: now, language: .french) == "il y a 2 heures")
    }

    @Test
    func aboutOpensTheSiteAndReplaysTheTour() {
        let harness = SettingsHarness(.about)
        harness.click(470, 86)
        harness.click(690, 304)
        #expect(harness.opened == [AboutSettings.site, AboutSettings.site])
        #expect(!harness.preferences.showsOnboarding)
        harness.click(690, 211)
        #expect(harness.preferences.showsOnboarding)
        #expect(!harness.window.isVisible)
    }
}
