import AgentKit
import AppKit
import CloudKit
import DocAgent
import DocCore
import DocStore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    let library = Library.load(store: DocumentStore.standard(), images: ImageStore.standard(), versions: HistoryStore.standard())
    let preferences = Preferences()
    let network = NetworkMonitor()
    let claude = ClaudeLink(app: DocumentTool.app)
    var accountObserver: (any NSObjectProtocol)?
    var isRelaunching = false

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        preferences.apply()
        SpellChecking.prepare()
        let preferences = preferences
        library.smartTypography = { preferences.usesTypography }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let library = library
        network.start { online in
            library.isOffline = !online
        }
        let desk = AgentDesk(library: library, preferences: preferences)
        try? AgentListener(socket: .standard()) { await desk.perform($0) }.start()
        guard CloudEntitlement.isPresent else {
            Task {
                await library.collectImages()
            }
            return
        }
        let container = CKContainer(identifier: CloudRecords.containerIdentifier)
        let sync = CloudSync(
            host: library,
            ledger: LedgerStore.standard(),
            account: ContainerAccount(container: container),
            outgoing: CloudSync.standardOutgoing(),
            makeEngine: CloudKitEngine.factory(container: container)
        )
        library.connect(sync)
        accountObserver = NotificationCenter.default.addObserver(forName: .CKAccountChanged, object: nil, queue: nil) { @Sendable _ in
            Task {
                await sync.refreshAccount()
            }
        }
        NSApp.registerForRemoteNotifications()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard let sync = library.sync else {
            return
        }
        Task {
            await sync.fetch()
        }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        FileImport.open(urls, in: library)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Task {
            await library.prepareToQuit()
            var canQuit = true
            if isRelaunching {
                canQuit = await Relaunch.handOver { Relaunch.open(Bundle.main.bundleURL) }
                isRelaunching = false
            }
            sender.reply(toApplicationShouldTerminate: canQuit)
        }
        return .terminateLater
    }

    func relaunch() {
        isRelaunching = true
        NSApp.terminate(nil)
    }
}

struct DocumentsApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var library: Library {
        delegate.library
    }

    var body: some Scene {
        WindowGroup {
            RootView(library: library, preferences: delegate.preferences)
                .frame(minWidth: 800, minHeight: 500)
                .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .defaultSize(width: 1180, height: 760)
        .commands {
            SettingsCommands()
            FileCommands(library: library, preferences: delegate.preferences)
            EditCommands(library: library)
            ViewCommands(library: library)
            FormatCommands(library: library)
        }

        Window("Réglages", id: SettingsView.windowID) {
            SettingsView(library: library, preferences: delegate.preferences, claude: delegate.claude, relaunch: delegate.relaunch, open: { NSWorkspace.shared.open($0) })
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentSize)
        .restorationBehavior(.disabled)
        .defaultPosition(.center)
        .commandsRemoved()
    }
}
