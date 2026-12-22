import DocCore
import Foundation

public struct BlockNames: Sendable {
    private var names: [BlockID: String] = [:]
    private var ids: [String: BlockID] = [:]

    public init(_ order: [BlockID]) {
        for (short, group) in Dictionary(grouping: order, by: Self.short) {
            for id in group {
                let full = id.uuid.uuidString.lowercased()
                let name = group.count == 1 ? short : full
                names[id] = name
                ids[name] = id
                ids[full] = id
            }
        }
    }

    public subscript(id: BlockID) -> String {
        names[id] ?? id.uuid.uuidString.lowercased()
    }

    public func id(named name: String) -> BlockID? {
        ids[name.lowercased()]
    }

    static func short(_ id: BlockID) -> String {
        let bytes = id.uuid.uuid
        return [bytes.8, bytes.9, bytes.10, bytes.11].map { String(format: "%02x", $0) }.joined()
    }
}
