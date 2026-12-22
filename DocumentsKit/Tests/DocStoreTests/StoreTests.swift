import DocCore
import Foundation
import Testing
@testable import DocStore

struct StoreTests {
    let store = DocumentStore(directory: FileManager.default.temporaryDirectory.appending(path: "documents-store-\(UUID().uuidString)"))

    @Test func savesLoadsAndRemoves() throws {
        let demo = TravelDocument.make()
        let letter = SampleLetter.make()
        try store.save(demo)
        try store.save(letter)
        try Data("junk".utf8).write(to: store.directory.appending(path: "broken.document"))
        try Data("notes".utf8).write(to: store.directory.appending(path: "readme.txt"))
        let loaded = store.loadAll().sorted { $0.displayTitle < $1.displayTitle }
        #expect(loaded.map(\.id) == [demo.id, letter.id])
        try store.remove(demo.id)
        try store.remove(demo.id)
        #expect(store.loadAll().map(\.id) == [letter.id])
        try? FileManager.default.removeItem(at: store.directory)
    }

    @Test func missingDirectoryLoadsNothing() {
        #expect(store.loadAll().isEmpty)
    }

    @Test func standardStoreLivesInApplicationSupport() {
        #expect(DocumentStore.standard().directory.path.hasSuffix("Application Support/Documents/Documents"))
    }

    @Test func trashExpiresAfterThirtyDays() {
        var document = TextDocument()
        let now = Date(timeIntervalSinceReferenceDate: 100_000_000)
        #expect(!TrashPolicy.isExpired(document, now: now))
        document.trashed = Register(now.addingTimeInterval(-29 * 86_400), stamp: .zero)
        #expect(!TrashPolicy.isExpired(document, now: now))
        document.trashed = Register(now.addingTimeInterval(-30 * 86_400), stamp: .zero)
        #expect(TrashPolicy.isExpired(document, now: now))
    }

    @Test func trashRetentionCanChangeOrNeverExpire() {
        var document = TextDocument()
        let now = Date(timeIntervalSinceReferenceDate: 100_000_000)
        document.trashed = Register(now.addingTimeInterval(-8 * 86_400), stamp: .zero)
        #expect(TrashPolicy.isExpired(document, now: now, after: 7 * 86_400))
        #expect(!TrashPolicy.isExpired(document, now: now, after: 90 * 86_400))
        document.trashed = Register(now.addingTimeInterval(-3_650 * 86_400), stamp: .zero)
        #expect(!TrashPolicy.isExpired(document, now: now, after: nil))
    }

    @Test func writerSkipsStaleGenerations() async throws {
        let writer = DocumentWriter(store: store)
        var document = TextDocument(title: "Neuf")
        try await writer.save(document, generation: 2)
        document.title = Register("Ancien", stamp: .zero)
        try await writer.save(document, generation: 1)
        #expect(store.loadAll().first?.title.value == "Neuf")
        try await writer.remove(document.id, generation: 4)
        try await writer.save(document, generation: 3)
        #expect(store.loadAll().isEmpty)
        try await writer.remove(document.id, generation: 3)
        try await writer.save(document, generation: 5)
        #expect(store.loadAll().map(\.title.value) == ["Ancien"])
        try? FileManager.default.removeItem(at: store.directory)
    }
}

final class ImageStoreTests {
    let store = ImageStore(directory: FileManager.default.temporaryDirectory.appending(path: "documents-images-\(UUID().uuidString)"))

    deinit {
        store.removeAll()
    }

    @Test func savesReadsAndRemoves() throws {
        let id = ImageID()
        #expect(!store.contains(id))
        #expect(store.data(for: id) == nil)
        try store.save(Data("image".utf8), as: id)
        #expect(store.contains(id))
        #expect(store.data(for: id) == Data("image".utf8))
        store.remove(id)
        store.remove(id)
        #expect(!store.contains(id))
        #expect(ImageStore.standard().directory.path.hasSuffix("Application Support/Documents/Images"))
    }

    @Test func onlyOldAndUnusedImagesCanGo() throws {
        let used = ImageID()
        let unused = ImageID()
        try store.save(Data([1]), as: used)
        try store.save(Data([2]), as: unused)
        try Data([3]).write(to: store.directory.appending(path: "notes.txt"))
        #expect(store.candidates(besides: [used]).isEmpty)
        #expect(store.candidates(besides: [used], now: Date().addingTimeInterval(ImageStore.grace + 60)) == [unused])
        #expect(store.candidates(besides: [], grace: 0).count == 2)
    }
}

final class HistoryStoreTests {
    let store = HistoryStore(directory: FileManager.default.temporaryDirectory.appending(path: "documents-history-\(UUID().uuidString)"))
    let id = DocumentID()

    deinit {
        store.removeAll()
    }

    func document(_ text: String, image: ImageID? = nil) -> TextDocument {
        let picture = image.map { [BlockContent.image(ImageBlock(image: $0, width: 1, height: 1))] } ?? []
        return TextDocument(id: id, contents: [.text(TextBlock(.body, StyledText(text)))] + picture)
    }

    @Test func versionsAreListedFromTheNewest() throws {
        let image = ImageID()
        #expect(store.versions(of: id).isEmpty)
        #expect(try store.add(document("un", image: image), reason: .writing, date: Date(timeIntervalSince1970: 100)))
        #expect(try store.add(document("deux"), reason: .conflict, date: Date(timeIntervalSince1970: 200)))
        let versions = store.versions(of: id)
        #expect(versions.map(\.reason) == [.conflict, .writing])
        #expect(versions.map(\.date.timeIntervalSince1970) == [200, 100])
        #expect(Set(versions.map(\.id)).count == 2)
        #expect(store.document(for: versions[1])?.contents == document("un", image: image).contents)
        #expect(store.images == [image])
    }

    @Test func anIdenticalVersionIsNotKeptTwice() throws {
        #expect(try store.add(document("un"), reason: .writing))
        #expect(try !store.add(document("un"), reason: .writing))
        #expect(store.versions(of: id).count == 1)
    }

    @Test func fiftyVersionsAtMost() throws {
        for index in 0..<53 {
            try store.add(document("version \(index)"), reason: .writing, date: Date(timeIntervalSince1970: Double(index)))
        }
        let versions = store.versions(of: id)
        #expect(versions.count == HistoryStore.limit)
        #expect(versions.last?.date.timeIntervalSince1970 == 3)
        store.remove(id)
        #expect(store.versions(of: id).isEmpty)
    }

    @Test func damagedFilesAreSkipped() throws {
        try store.add(document("un"), reason: .restoration)
        let version = try #require(store.versions(of: id).first)
        let folder = version.url.deletingLastPathComponent()
        try Data("junk".utf8).write(to: folder.appending(path: "a.version"))
        try Data("DCHV".utf8 + [0, 0, 9, 9, 1]).write(to: folder.appending(path: "b.version"))
        #expect(store.versions(of: id) == [version])
        try Data("DCHV".utf8).write(to: version.url)
        #expect(store.document(for: version) == nil)
        try FileManager.default.removeItem(at: version.url)
        #expect(store.document(for: version) == nil)
        #expect(HistoryStore.standard().directory.path.hasSuffix("Application Support/Documents/History"))
    }
}
