import AppKit
import CloudKit
import DocCore
import DocStore
import Testing

nonisolated final class RecordingDriver: SyncEngineDriver, @unchecked Sendable {
    var saves: [CKRecord.ID] = []
    var deletes: [CKRecord.ID] = []
    var sends = 0

    func add(saves: [CKRecord.ID], deletes: [CKRecord.ID], zone: Bool) {
        self.saves += saves
        self.deletes += deletes
    }

    func removeSave(_ recordID: CKRecord.ID) {}

    func send() async {
        sends += 1
    }

    func fetch() async {}
}

nonisolated struct StaticAccount: CloudAccount {
    let state: AccountState

    func current() async -> AccountState {
        state
    }
}

nonisolated final class DriverBox: @unchecked Sendable {
    var drivers: [RecordingDriver] = []
}

@MainActor
struct SyncTests {
    let folder: Folder
    let box = DriverBox()

    init() throws {
        folder = try Folder()
    }

    func connect(_ library: Library, account: AccountState = .available("alice"), owner: String? = nil, uploaded: [ImageID] = []) throws -> CloudSync {
        let ledger = LedgerStore(url: folder.url.appending(path: "ledger.plist"))
        if let owner {
            var known = SyncLedger(owner: owner)
            uploaded.forEach { known.pendingSaves[.image($0)] = 1 }
            try ledger.save(known)
        }
        let sync = CloudSync(host: library, ledger: ledger, account: StaticAccount(state: account), outgoing: folder.url.appending(path: "Outgoing")) { [box] _, _ in
            let driver = RecordingDriver()
            box.drivers.append(driver)
            return driver
        }
        library.connect(sync)
        return sync
    }

    func other(_ harness: EditorHarness) -> DocumentController {
        DocumentController(document: harness.controller.document, node: UUID())
    }

    static var long: [BlockContent] {
        (0..<120).map { .body("Paragraphe \($0) " + String(repeating: "mot ", count: 30)) }
    }

    @Test
    func remoteChangesKeepTheCaretAndTheScroll() {
        let harness = EditorHarness(Self.long)
        harness.select(60, 4, to: (60, 9))
        harness.editor.revealSelection()
        let remote = other(harness)
        remote.perform("") {
            remote.engine.insert([.body("Nouveau"), .block(.title, "Grand titre")], at: 0)
            remote.engine.setContent(.body("Paragraphe dix " + String(repeating: "plus long ", count: 60)), at: 12)
            return nil
        }
        let before = harness.editor.scroll.contentView.bounds.minY
        let distance = harness.editor.y(of: harness.selection.start) - before
        #expect(before > 0)
        #expect(harness.controller.absorb(remote.document))
        #expect(harness.selection == DocumentRange(block: 62, 4..<9))
        #expect(harness.view.selectedRange().length == 5)
        #expect(abs(harness.editor.y(of: harness.selection.start) - harness.editor.scroll.contentView.bounds.minY - distance) < 1)
        #expect(harness.controller.document.contents == remote.document.contents)
        #expect(harness.mismatch == nil)
    }

    @Test
    func theCaretFollowsAParagraphChangedElsewhere() {
        let harness = EditorHarness([.body("Un"), .body("Deux mots"), .body("Trois")])
        harness.select(1, 9)
        let remote = other(harness)
        remote.perform("") {
            remote.engine.remove(1..<2)
            return nil
        }
        harness.controller.absorb(remote.document)
        #expect(harness.texts == ["Un", "Trois"])
        #expect(harness.selection.isEmpty)
        #expect(harness.selection.start.block < 2)
        #expect(harness.mismatch == nil)
    }

    @Test
    func theParagraphBeingTypedWaitsForAPause() throws {
        let harness = EditorHarness([.body("Bonjour"), .body("Autre")], versions: folder.versions)
        let remote = other(harness)
        harness.select(0, 7)
        harness.type(" à")
        Thread.sleep(forTimeInterval: 0.01)
        remote.perform("") {
            remote.engine.setContent(.body("Bonsoir"), at: 0)
            return nil
        }
        #expect(harness.controller.absorb(remote.document))
        #expect(harness.text(0) == "Bonjour à")
        #expect(harness.controller.waiting != nil)
        #expect(harness.controller.document.contents.first?.displayText == "Bonsoir")
        harness.type(" tous")
        #expect(harness.text(0) == "Bonjour à tous")
        harness.controller.absorb(remote.document, now: Date().addingTimeInterval(10))
        #expect(harness.controller.waiting == nil)
        #expect(harness.text(0) == "Bonjour à tous")
        let history = try #require(harness.controller.history)
        let conflict = try #require(history.versions.first { $0.reason == .conflict })
        #expect(folder.versions.document(for: conflict)?.contents.first?.displayText == "Bonsoir")
        #expect(harness.mismatch == nil)
    }

    @Test
    func anotherParagraphArrivesWhileTyping() {
        let harness = EditorHarness([.body("Bonjour"), .body("Autre")])
        let remote = other(harness)
        harness.select(0, 7)
        harness.type("!")
        remote.perform("") {
            remote.engine.setContent(.body("Autre texte"), at: 1)
            return nil
        }
        harness.controller.absorb(remote.document)
        #expect(harness.texts == ["Bonjour!", "Autre texte"])
        harness.type("?")
        #expect(harness.texts == ["Bonjour!?", "Autre texte"])
        #expect(harness.mismatch == nil)
    }

    @Test
    func aComposedAccentIsNeverInterrupted() async {
        let harness = EditorHarness([.body("Caf"), .body("Autre")])
        let remote = other(harness)
        harness.select(0, 3)
        harness.view.setMarkedText("´", selectedRange: NSRange(location: 1, length: 0), replacementRange: NSRange(location: NSNotFound, length: 0))
        remote.perform("") {
            remote.engine.setContent(.body("Autre texte"), at: 1)
            return nil
        }
        harness.controller.absorb(remote.document)
        #expect(harness.view.hasMarkedText())
        #expect(harness.text(1) == "Autre")
        harness.view.insertText("é", replacementRange: NSRange(location: NSNotFound, length: 0))
        #expect(await eventually { harness.text(1) == "Autre texte" })
        #expect(harness.text(0) == "Café")
        #expect(harness.mismatch == nil)
    }

    @Test
    func twoLibrariesConverge() {
        let first = Library(documents: [], node: UUID())
        let second = Library(documents: [], node: UUID())
        let mine = first.create()
        mine.insertText("Départ")
        second.absorb([mine.document])
        let theirs = second.documents[0]
        #expect(second.selected === theirs)
        mine.setTitle("Voyage")
        theirs.select(DocumentRange(DocumentPosition(block: 0, offset: 6)))
        theirs.insertText(" matinal")
        first.absorb([theirs.document])
        second.absorb([mine.document])
        #expect(mine.document == theirs.document)
        #expect(mine.title == "Voyage")
        #expect(mine.engine.content(at: 0).displayText == "Départ matinal")
    }

    @Test
    func editsAreAnnouncedOnceTypingStops() async throws {
        let library = Library.testing()
        library.syncDelay = .milliseconds(30)
        _ = try connect(library)
        #expect(await eventually { library.cloudStatus == .available })
        let driver = try #require(box.drivers.last)
        #expect(driver.saves.count >= 2)
        driver.saves = []
        let controller = try #require(library.selected)
        controller.insertText("A")
        controller.insertText("B")
        let recordID = CloudRecords.recordID(for: .document(controller.id))
        #expect(await eventually { driver.saves.contains(recordID) })
        #expect(driver.saves.filter { $0 == recordID }.count == 1)
    }

    @Test
    func destroyedDocumentsAndUnusedImagesLeaveTheCloud() async throws {
        let library = folder.library()
        let kept = ImageID(), old = ImageID(), recent = ImageID()
        for id in [kept, old, recent] {
            try folder.images.save(Picture.png(), as: id)
        }
        for id in [kept, old] {
            try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-200_000)], ofItemAtPath: folder.images.url(for: id).path)
        }
        let doomed = library.create()
        doomed.insertObject(.image(ImageBlock(image: kept, width: 10, height: 10)), name: "")
        let holder = library.duplicate(doomed)
        let sync = try connect(library, owner: "alice", uploaded: [old, kept])
        #expect(await eventually { library.cloudStatus == .available })
        let driver = try #require(box.drivers.last)
        library.delete(doomed)
        library.destroy(doomed)
        #expect(await eventually { driver.deletes.contains(CloudRecords.recordID(for: .document(doomed.id))) })
        await sync.fetch()
        #expect(await eventually { driver.deletes.contains(CloudRecords.recordID(for: .image(old))) })
        #expect(!driver.deletes.contains(CloudRecords.recordID(for: .image(kept))))
        #expect(!folder.images.contains(old))
        #expect(folder.images.contains(kept))
        #expect(folder.images.contains(recent))
        #expect(holder.usedImages == [kept])
        #expect(library.lastSync != nil)
    }

    @Test
    func anotherAccountAsksBeforeMixing() async throws {
        let library = Library.testing()
        _ = try connect(library, account: .available("bob"), owner: "alice")
        #expect(await eventually { library.cloudStatus == .accountChanged })
        #expect(box.drivers.isEmpty)
        library.resolveAccountChange(.replace)
        #expect(await eventually { library.cloudStatus == .available })
        #expect(library.documents.isEmpty)
        #expect(library.selected == nil)
    }

    @Test
    func syncingNowSendsEverything() async throws {
        let library = Library.testing()
        library.selected?.insertText("X")
        await library.syncNow()
        #expect(library.lastSync == nil)
        _ = try connect(library)
        #expect(await eventually { library.cloudStatus == .available })
        library.selected?.insertText("Y")
        await library.syncNow()
        #expect(library.lastSync != nil)
        #expect(!library.isSyncing)
        #expect(library.syncPending.isEmpty)
        #expect((box.drivers.last?.sends ?? 0) > 0)
    }

    @Test
    func imagesFromAnotherMacAppearInThePage() {
        let id = ImageID()
        let images = ImageLibrary()
        let harness = EditorHarness([.image(ImageBlock(image: id, width: 80, height: 40)), .body("")], images: images)
        func picture() -> NSImage? {
            let attachment = harness.editor.layout.storage.attribute(.attachment, at: 0, effectiveRange: nil) as? NSTextAttachment
            return (attachment?.attachmentCell as? ImageCell)?.picture
        }
        #expect(picture() == nil)
        images.receive([id: Picture.png()])
        #expect(picture() != nil)
    }

    @Test
    func forgottenDocumentsMoveTheSelection() throws {
        let library = Library.testing()
        let selected = try #require(library.selected)
        library.forget([selected.id])
        #expect(library.documents.count == 1)
        #expect(library.selected === library.documents[0])
        library.cloudStatusChanged(.full)
        #expect(library.cloudStatus == .full)
    }

    @Test
    func aWaitingChangeIsKeptWhenQuitting() async throws {
        let library = folder.library()
        let controller = try #require(library.selected)
        let editor = PageEditor(controller: controller)
        controller.editor = editor
        let remote = DocumentController(document: controller.document, node: UUID())
        controller.lastTyping = Date()
        remote.perform("") {
            remote.engine.setContent(.block(.title, "Porto en mai"), at: 0)
            return nil
        }
        library.absorb([remote.document])
        #expect(controller.waiting != nil)
        await library.prepareToQuit()
        #expect(controller.waiting == nil)
        #expect(folder.library().documents.first { $0.id == controller.id }?.title == "Porto en mai")
    }
}
