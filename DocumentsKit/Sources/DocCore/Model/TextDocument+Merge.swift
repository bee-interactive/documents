import Foundation

public struct MergeOutcome: Equatable, Sendable {
    public var changed = false
    public var lostHere: [BlockID] = []
    public var lostThere: [BlockID] = []

    public init() {}
}

extension Block {
    public func merged(with other: Block) -> Block {
        Block(order: order.merged(with: other.order), content: content.merged(with: other.content))
    }
}

extension TextDocument {
    public func merged(with other: TextDocument) -> TextDocument {
        guard other.id == id else {
            return self
        }
        var result = self
        result.created = min(created, other.created)
        result.modified = max(modified, other.modified)
        result.title = title.merged(with: other.title)
        result.trashed = trashed.merged(with: other.trashed)
        result.format = format.merged(with: other.format)
        result.font = font.merged(with: other.font)
        for (id, block) in other.blocks {
            result.blocks[id] = result.blocks[id].map { $0.merged(with: block) } ?? block
        }
        return result
    }

    public func conflicts(with other: TextDocument) -> (lostHere: [BlockID], lostThere: [BlockID]) {
        var lostHere: [BlockID] = []
        var lostThere: [BlockID] = []
        for (id, theirs) in other.blocks {
            guard let mine = blocks[id], mine.content.conflicts(with: theirs.content) else {
                continue
            }
            if theirs.content.stamp > mine.content.stamp {
                if mine.isLive {
                    lostHere.append(id)
                }
            } else if theirs.isLive {
                lostThere.append(id)
            }
        }
        return (lostHere.sorted(), lostThere.sorted())
    }

    public var latestStamp: Timestamp {
        blocks.values.reduce(max(title.stamp, trashed.stamp, format.stamp, font.stamp)) { max($0, $1.latestStamp) }
    }
}
