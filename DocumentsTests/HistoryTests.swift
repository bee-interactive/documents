import DocCore
import DocStore
import Foundation
import Testing

@MainActor
struct HistoryTests {
    let folder: Folder

    init() throws {
        folder = try Folder()
    }

    @Test
    func aVersionIsKeptEveryTenMinutesOfWriting() throws {
        let harness = EditorHarness([.body("Un")], versions: folder.versions)
        let history = try #require(harness.controller.history)
        var now = Date(timeIntervalSince1970: 1_790_000_000)
        history.now = { now }
        harness.select(0, 2)
        harness.type(" deux")
        #expect(history.versions.map(\.reason) == [.writing])
        #expect(folder.versions.document(for: history.versions[0])?.contents.first?.displayText == "Un")
        now += 300
        harness.type(" trois")
        #expect(history.versions.count == 1)
        now += 301
        harness.type(" quatre")
        #expect(history.versions.count == 2)
        #expect(folder.versions.document(for: history.versions[0])?.contents.first?.displayText == "Un deux trois")
    }

    @Test
    func anEmptyDocumentLeavesNoVersion() {
        let harness = EditorHarness(versions: folder.versions)
        harness.type("Bonjour")
        #expect(harness.controller.history?.versions.isEmpty == true)
    }

    @Test
    func restoringKeepsTheCurrentTextInTheHistory() throws {
        let harness = EditorHarness([.block(.title, "Avant"), .body("Texte")], versions: folder.versions)
        let old = harness.controller.document
        harness.select(0, 5)
        harness.type(" et après")
        harness.controller.setFormat(.a5)
        harness.controller.restoreVersion(old)
        #expect(harness.texts == ["Avant", "Texte"])
        #expect(harness.controller.format == .a4)
        #expect(harness.controller.history?.versions.contains { $0.reason == .restoration } == true)
        #expect(harness.mismatch == nil)
        harness.undo()
        #expect(harness.texts == ["Avant et après", "Texte"])
        #expect(harness.controller.format == .a5)
        #expect(harness.mismatch == nil)
    }
}
