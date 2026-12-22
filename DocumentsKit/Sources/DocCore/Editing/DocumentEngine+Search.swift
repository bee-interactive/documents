import Foundation

extension String {
    public var searchable: String {
        folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "fr"))
    }

    public var wordCount: Int {
        var count = 0
        enumerateSubstrings(in: startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in
            count += 1
        }
        return count
    }
}

extension DocumentEngine {
    public func matches(_ query: String) -> [DocumentRange] {
        guard !query.isEmpty else {
            return []
        }
        return order.indices.flatMap { index -> [DocumentRange] in
            let text = content(at: index).displayText as NSString
            var ranges: [DocumentRange] = []
            var cursor = 0
            while cursor < text.length {
                let found = text.range(of: query, options: [.caseInsensitive, .diacriticInsensitive], range: NSRange(location: cursor, length: text.length - cursor))
                guard found.location != NSNotFound, found.length > 0 else {
                    break
                }
                ranges.append(DocumentRange(block: index, found.location..<NSMaxRange(found)))
                cursor = NSMaxRange(found)
            }
            return ranges
        }
    }

    public var placeholders: [DocumentRange] {
        order.indices.flatMap { index -> [DocumentRange] in
            switch content(at: index) {
            case let .text(block):
                return block.content.placeholders.map { DocumentRange(block: index, $0) }
            case let .table(table):
                return table.cells(in: 0..<table.displayLength).flatMap { piece -> [DocumentRange] in
                    let offset = table.offset(of: piece.position)
                    return table[piece.position].content.placeholders.map {
                        DocumentRange(block: index, offset + $0.lowerBound..<offset + $0.upperBound)
                    }
                }
            case .image, .divider, .pageBreak:
                return []
            }
        }
    }
}
