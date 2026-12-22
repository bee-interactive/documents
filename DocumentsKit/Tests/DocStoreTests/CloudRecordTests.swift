import CloudKit
import DocCore
@testable import DocStore
import Foundation
import Testing

struct CloudRecordTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "documents-records-\(UUID().uuidString)")

    @Test func recordNamesAreDocumentIdentifiers() {
        let document = TextDocument(title: "Budget")
        let id = recordID(document)
        #expect(id.recordName == document.id.uuid.uuidString)
        #expect(id.zoneID.zoneName == "Documents")
        #expect(CloudRecords.key(of: id) == key(document))
        #expect(CloudRecords.key(of: CKRecord.ID(recordName: "x", zoneID: CloudRecords.zoneID)) == nil)
        #expect(CloudRecords.key(of: CKRecord.ID(recordName: document.id.uuid.uuidString)) == nil)
    }

    @Test func recordsCarryMetadataAndContent() throws {
        var document = note("Lisbonne", ["Vol", "Hôtel"])
        document.trashed = Register(Date(timeIntervalSince1970: 5_000), stamp: Timestamp(wallTime: 2_000, node: UUID()))
        let record = try serverRecord(for: document, in: root)
        #expect(record.recordType == "Document")
        #expect(record.encryptedValues[CloudRecords.Field.title] as? String == "Lisbonne")
        #expect(record[CloudRecords.Field.created] as? Date == document.created)
        #expect(record[CloudRecords.Field.modified] as? Date == document.modified)
        #expect(record[CloudRecords.Field.trashed] as? Date == Date(timeIntervalSince1970: 5_000))
        #expect(record[CloudRecords.Field.version] as? Int64 == 1)
        #expect(try CloudRecords.document(from: record) == document)
        try? FileManager.default.removeItem(at: root)
    }

    @Test func systemFieldsRoundTrip() throws {
        let document = note("Notes")
        let record = try serverRecord(for: document, in: root)
        let fields = CloudRecords.systemFields(of: record)
        let restored = try #require(CloudRecords.restore(fields))
        #expect(restored.recordID == record.recordID)
        #expect(restored.recordType == "Document")
        #expect(restored[CloudRecords.Field.content] == nil)
        let reused = CloudRecords.record(for: document, content: root.appending(path: "x"), systemFields: fields)
        #expect(reused.recordID == record.recordID)
        #expect(CloudRecords.restore(Data("junk".utf8)) == nil)
        try? FileManager.default.removeItem(at: root)
    }

    @Test func unreadableRecordsAreRejected() throws {
        let document = note("Notes")
        let empty = CKRecord(recordType: "Document", recordID: recordID(document))
        #expect(throws: CloudRecords.Failure.missingContent) { try CloudRecords.document(from: empty) }
        let record = try serverRecord(for: document, in: root)
        let moved = CKRecord(recordType: "Document", recordID: CloudRecords.recordID(for: .document(DocumentID())))
        let file = try #require((record[CloudRecords.Field.content] as? CKAsset)?.fileURL)
        moved[CloudRecords.Field.content] = CKAsset(fileURL: file)
        #expect(throws: CloudRecords.Failure.mismatchedIdentifier) { try CloudRecords.document(from: moved) }
        try? FileManager.default.removeItem(at: root)
    }

    @Test func ledgerPersists() throws {
        let store = LedgerStore(url: root.appending(path: "Sync/ledger.plist"))
        #expect(store.load() == SyncLedger())
        var ledger = SyncLedger(owner: "alice")
        let id = RecordKey.document(DocumentID())
        let image = RecordKey.image(ImageID())
        ledger.engineState = Data("state".utf8)
        ledger.systemFields[id] = Data("fields".utf8)
        ledger.pendingSaves[id] = 4
        ledger.pendingSaves[image] = 3
        ledger.pendingDeletes = [.image(ImageID())]
        ledger.zoneReady = true
        try store.save(ledger)
        #expect(store.load() == ledger)
        try Data("junk".utf8).write(to: store.url)
        #expect(store.load() == SyncLedger())
        #expect(LedgerStore.standard().url.path.hasSuffix("Application Support/Documents/Sync/ledger.plist"))
        #expect(CloudSync.standardOutgoing().path.hasSuffix("Caches/Documents/Outgoing"))
        try? FileManager.default.removeItem(at: root)
    }

    @Test func imagesHaveTheirOwnRecords() throws {
        let image = ImageID()
        let record = try serverRecord(for: image, Data([1, 2]), in: root)
        #expect(record.recordType == "Image")
        #expect(record.recordID.recordName == "image-" + image.uuid.uuidString)
        #expect(CloudRecords.key(of: record.recordID) == .image(image))
        #expect(try CloudRecords.image(from: record) == Data([1, 2]))
        #expect(RecordKey(recordName: "image-x") == nil)
        #expect(RecordKey.image(image).image == image)
        #expect(RecordKey.document(DocumentID()).image == nil)
        #expect(RecordKey.image(image) < .document(DocumentID()))
        #expect(!(RecordKey.document(DocumentID()) < .image(image)))
        #expect(throws: (any Error).self) { try JSONDecoder().decode([RecordKey].self, from: Data("[\"x\"]".utf8)) }
        try? FileManager.default.removeItem(at: root)
    }
}
