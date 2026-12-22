import CloudKit
import DocCore
import Foundation

public enum RecordKey: Hashable, Comparable, Codable, Sendable {
    case document(DocumentID)
    case image(ImageID)

    static let imagePrefix = "image-"

    public var recordName: String {
        switch self {
        case let .document(id): id.uuid.uuidString
        case let .image(id): Self.imagePrefix + id.uuid.uuidString
        }
    }

    public init?(recordName: String) {
        if recordName.hasPrefix(Self.imagePrefix) {
            guard let uuid = UUID(uuidString: String(recordName.dropFirst(Self.imagePrefix.count))) else {
                return nil
            }
            self = .image(ImageID(uuid))
        } else {
            guard let uuid = UUID(uuidString: recordName) else {
                return nil
            }
            self = .document(DocumentID(uuid))
        }
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        guard let key = try RecordKey(recordName: container.decode(String.self)) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "")
        }
        self = key
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(recordName)
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        switch (lhs, rhs) {
        case (.image, .document): true
        case (.document, .image): false
        default: lhs.recordName < rhs.recordName
        }
    }

    public var image: ImageID? {
        guard case let .image(id) = self else {
            return nil
        }
        return id
    }
}

public enum CloudRecords {
    public static let containerIdentifier = "iCloud.swiss.interactive.documents"
    public static let zoneID = CKRecordZone.ID(zoneName: "Documents", ownerName: CKCurrentUserDefaultName)
    public static let documentType = "Document"
    public static let imageType = "Image"

    public enum Field {
        public static let title = "title"
        public static let created = "created"
        public static let modified = "modified"
        public static let trashed = "trashed"
        public static let version = "version"
        public static let content = "content"
    }

    public enum Failure: Error, Equatable {
        case missingContent
        case mismatchedIdentifier
    }

    public static func recordID(for key: RecordKey) -> CKRecord.ID {
        CKRecord.ID(recordName: key.recordName, zoneID: zoneID)
    }

    public static func key(of recordID: CKRecord.ID) -> RecordKey? {
        guard recordID.zoneID == zoneID else {
            return nil
        }
        return RecordKey(recordName: recordID.recordName)
    }

    public static func record(for document: TextDocument, content: URL, systemFields: Data?) -> CKRecord {
        let record = systemFields.flatMap(restore) ?? CKRecord(recordType: documentType, recordID: recordID(for: .document(document.id)))
        record.encryptedValues[Field.title] = document.displayTitle
        record[Field.created] = document.created
        record[Field.modified] = document.modified
        record[Field.trashed] = document.trashed.value
        record[Field.version] = Int64(DocumentArchive.version)
        record[Field.content] = CKAsset(fileURL: content)
        return record
    }

    public static func record(for image: ImageID, content: URL) -> CKRecord {
        let record = CKRecord(recordType: imageType, recordID: recordID(for: .image(image)))
        record[Field.content] = CKAsset(fileURL: content)
        return record
    }

    static func content(of record: CKRecord) throws -> Data {
        guard let asset = record[Field.content] as? CKAsset, let url = asset.fileURL else {
            throw Failure.missingContent
        }
        return try Data(contentsOf: url)
    }

    public static func document(from record: CKRecord) throws -> TextDocument {
        let document = try DocumentArchive.decode(content(of: record))
        guard recordID(for: .document(document.id)) == record.recordID else {
            throw Failure.mismatchedIdentifier
        }
        return document
    }

    public static func image(from record: CKRecord) throws -> Data {
        try content(of: record)
    }

    public static func systemFields(of record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    public static func restore(_ systemFields: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: systemFields) else {
            return nil
        }
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        return CKRecord(coder: coder)
    }
}
