import CloudKit
import DocCore
@testable import DocStore
import Foundation

enum Callback {
    @TaskLocal static var isRunning = false
}

final class FakeEngine: SyncEngineDriver, @unchecked Sendable {
    let state: Data?
    var saves: [CKRecord.ID] = []
    var deletes: [CKRecord.ID] = []
    var removed: [CKRecord.ID] = []
    var zones = 0
    var sends = 0
    var fetches = 0
    var misuses = 0
    var failure: CKError?

    init(state: Data?) {
        self.state = state
    }

    func add(saves: [CKRecord.ID], deletes: [CKRecord.ID], zone: Bool) {
        self.saves += saves
        self.deletes += deletes
        if zone {
            zones += 1
        }
    }

    func removeSave(_ recordID: CKRecord.ID) {
        removed.append(recordID)
    }

    func send() async throws {
        misuses += Callback.isRunning ? 1 : 0
        sends += 1
        if let failure {
            throw failure
        }
    }

    func fetch() async throws {
        misuses += Callback.isRunning ? 1 : 0
        fetches += 1
        if let failure {
            throw failure
        }
    }
}

final class FakeAccount: CloudAccount, @unchecked Sendable {
    var state: AccountState

    init(_ state: AccountState) {
        self.state = state
    }

    func current() async -> AccountState {
        state
    }
}

final class EngineLog: @unchecked Sendable {
    var engines: [FakeEngine] = []
}

@MainActor
final class FakeHost: SyncHost {
    var documents: [DocumentID: TextDocument]
    var pictures: [ImageID: Data] = [:]
    var absorbed: [TextDocument] = []
    var forgotten: [DocumentID] = []
    var statuses: [CloudStatus] = []
    var syncs: [Date] = []
    var cleared = false

    init(_ documents: [TextDocument]) {
        self.documents = Dictionary(uniqueKeysWithValues: documents.map { ($0.id, $0) })
    }

    var documentIDs: [DocumentID] {
        documents.keys.sorted()
    }

    func snapshot(of id: DocumentID) -> TextDocument? {
        documents[id]
    }

    func images(of ids: [DocumentID]) -> Set<ImageID> {
        ids.reduce(into: []) { $0.formUnion(documents[$1]?.images ?? []) }
    }

    func imageData(for id: ImageID) -> Data? {
        pictures[id]
    }

    func absorb(_ images: [ImageID: Data]) {
        pictures.merge(images) { $1 }
    }

    func absorb(_ incoming: [TextDocument]) {
        absorbed += incoming
        for document in incoming {
            documents[document.id] = documents[document.id].map { $0.merged(with: document) } ?? document
        }
    }

    func forget(_ ids: [DocumentID]) {
        forgotten += ids
        ids.forEach { documents[$0] = nil }
    }

    func removeAllDocuments() {
        cleared = true
        documents = [:]
    }

    func cloudStatusChanged(_ status: CloudStatus) {
        statuses.append(status)
    }

    func syncCompleted(at date: Date) {
        syncs.append(date)
    }
}

func key(_ document: TextDocument) -> RecordKey {
    .document(document.id)
}

func recordID(_ document: TextDocument) -> CKRecord.ID {
    CloudRecords.recordID(for: key(document))
}

func recordID(_ image: ImageID) -> CKRecord.ID {
    CloudRecords.recordID(for: .image(image))
}

func note(_ title: String, _ lines: [String] = [], image: ImageID? = nil, time: Int64 = 1_000) -> TextDocument {
    let contents = lines.map { BlockContent.text(TextBlock(.body, StyledText($0))) } + (image.map { [.image(ImageBlock(image: $0, width: 10, height: 10))] } ?? [])
    return TextDocument(title: title, contents: contents, stamp: Timestamp(wallTime: time, node: UUID()))
}

func serverRecord(for document: TextDocument, in directory: URL) throws -> CKRecord {
    try CloudRecords.record(for: document, content: file(DocumentArchive.encode(document), in: directory), systemFields: nil)
}

func serverRecord(for image: ImageID, _ data: Data, in directory: URL) throws -> CKRecord {
    try CloudRecords.record(for: image, content: file(data, in: directory))
}

func file(_ data: Data, in directory: URL) throws -> URL {
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let url = directory.appending(path: UUID().uuidString)
    try data.write(to: url)
    return url
}
