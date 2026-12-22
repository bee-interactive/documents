import DocCore
import DocStore
import Foundation
import Testing

@MainActor
struct LibraryTests {
    let folder: Folder

    init() throws {
        folder = try Folder()
    }

    @Test
    func firstLaunchSeedsTheSamplesOnce() throws {
        let library = folder.library()
        #expect(library.visible.map(\.id) == [TravelDocument.id, SampleLetter.id])
        #expect(library.selected?.id == TravelDocument.id)
        #expect(folder.store.loadAll().count == 2)
        for document in library.documents {
            try folder.store.remove(document.id)
        }
        #expect(folder.library().documents.isEmpty)
    }

    @Test
    func editsAreWrittenAndReloaded() async throws {
        let library = folder.library()
        library.saveDelay = .milliseconds(20)
        let controller = library.create()
        controller.insertText("Bonjour")
        #expect(await eventually { folder.store.loadAll().contains { $0.displayTitle == "Bonjour" } })
        let reloaded = folder.library()
        #expect(reloaded.selected?.id == controller.id)
        #expect(reloaded.selected?.document == controller.document)
    }

    @Test
    func aFailedSaveIsReportedAndKept() async throws {
        let blocked = DocumentStore(directory: try folder.write("x", "blocked"))
        let library = Library(documents: [], store: blocked, node: UUID())
        library.create().insertText("A")
        await library.flush()
        #expect(library.notice == "Enregistrement impossible")
        #expect(library.pending.count == 1)
    }

    @Test
    func creatingSelectsAnEmptyDocument() {
        let library = Library.testing()
        library.query = "tram"
        let created = library.create()
        #expect(library.selected === created)
        #expect(created.isBlank)
        #expect(library.query.isEmpty)
        #expect(library.visible.first === created)
    }

    @Test
    func duplicatesAreIndependent() throws {
        let library = Library.testing()
        let original = try #require(library.selected)
        let copy = library.duplicate(original)
        #expect(copy.title == "Lisbonne en avril copie")
        #expect(library.selected === copy)
        #expect(Set(copy.engine.order).isDisjoint(with: original.engine.order))
        #expect(copy.document.contents == original.document.contents)
        #expect(library.duplicate(library.create()).title == "Sans titre copie")
    }

    @Test
    func deletingMovesOnAndRestoringComesBack() async throws {
        let library = folder.library()
        let first = library.visible[0], second = library.visible[1]
        library.delete(first)
        #expect(library.selected === second)
        #expect(library.trashed.map(\.id) == [first.id])
        library.delete(second)
        #expect(library.selected == nil)
        library.restore(first)
        #expect(library.selected === first)
        #expect(library.trashed.map(\.id) == [second.id])
        library.destroy(second)
        #expect(library.documents.count == 1)
        #expect(library.selected === first)
        #expect(await eventually { folder.store.loadAll().map(\.id) == [first.id] })
    }

    @Test
    func deletingAnotherDocumentKeepsTheSelection() {
        let library = Library.testing()
        library.delete(library.visible[1])
        #expect(library.selected?.id == TravelDocument.id)
    }

    @Test
    func launchingNeverOpensATrashedDocument() async {
        let library = folder.library()
        let trashed = library.visible[0]
        library.delete(trashed)
        library.selectedID = trashed.id
        await library.flush()
        let again = folder.library()
        #expect(again.trashed.map(\.id) == [trashed.id])
        #expect(again.selected === again.visible[0])
    }

    @Test
    func emptyingTheTrashRemovesHistoryToo() async throws {
        let library = folder.library()
        let doomed = library.visible[0]
        doomed.insertText("Avant")
        #expect(!folder.versions.versions(of: doomed.id).isEmpty)
        library.delete(doomed)
        library.selectedID = doomed.id
        library.emptyTrash()
        #expect(library.trashed.isEmpty)
        #expect(library.selected?.id == library.visible[0].id)
        #expect(folder.versions.versions(of: doomed.id).isEmpty)
        library.emptyTrash()
        #expect(library.documents.count == 1)
    }

    @Test
    func expiredTrashIsPurgedAtLaunch() async throws {
        let library = folder.library()
        let doomed = library.visible[0]
        library.delete(doomed, now: Date().addingTimeInterval(-40 * 86_400))
        await library.flush()
        let reloaded = folder.library()
        #expect(reloaded.documents.count == 1)
        #expect(reloaded.purged == [doomed.id])
        #expect(folder.store.loadAll().count == 1)
    }

    @Test
    func trashedDocumentsAreReadOnly() throws {
        let harness = EditorHarness([.body("Texte")])
        harness.controller.trash(at: Date())
        harness.editor.modelChanged()
        #expect(!harness.view.isEditable)
        harness.controller.insertText("Non")
        harness.controller.toggle(.bold)
        harness.controller.setKind(.title)
        harness.controller.insertTable()
        #expect(harness.texts == ["Texte"])
        #expect(harness.kinds == [.body])
    }

    @Test
    func searchIgnoresCaseAndAccents() {
        let library = Library.testing()
        library.query = "LISBONNE"
        #expect(library.visible.count == 1)
        library.query = "belvederes"
        #expect(library.visible.map(\.id) == [TravelDocument.id])
        library.query = "renovation"
        #expect(library.visible.map(\.id) == [SampleLetter.id])
        library.query = "introuvable"
        #expect(library.visible.isEmpty)
        library.query = "  "
        #expect(library.visible.count == 2)
    }

    @Test
    func theSidebarOpensForASearch() {
        let library = Library.testing()
        library.toggleSidebar()
        #expect(!library.isSidebarVisible)
        library.focusSearch()
        #expect(library.isSidebarVisible)
        #expect(library.searchRequest == 1)
    }

    @Test
    func theTitleFollowsTheFirstLineUntilItIsChosen() {
        let library = Library(documents: [], node: UUID())
        let controller = library.create()
        #expect(controller.title.isEmpty)
        controller.insertText("Courses")
        #expect(controller.title == "Courses")
        controller.setTitle("Liste")
        controller.insertText(" de Noël")
        #expect(controller.title == "Liste")
        #expect(controller.preview == "Courses de Noël")
        controller.setTitle("")
        #expect(controller.title == "Courses de Noël")
    }

    @Test
    func selectingTwiceKeepsTheEditor() {
        let library = Library.testing()
        let current = library.selected
        library.select(library.visible[0])
        #expect(library.selected === current)
        library.select(library.visible[1])
        #expect(library.selected !== current)
        #expect(folder.defaults.string(forKey: Library.selectionKey) == nil)
    }
}
