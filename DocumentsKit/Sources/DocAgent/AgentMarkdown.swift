import DocCore
import Foundation

public enum AgentMarkdown {
    public static func text(for content: BlockContent, number: Int? = nil) -> String {
        MarkdownWriter.fragment(content.mappingText(\.spellingFields), number: number)
    }

    public static func read(_ markdown: String, typographic: Bool = false) -> ImportedDocument {
        var imported = MarkdownReader.read(markdown)
        imported.contents = imported.contents.map { content in
            content.mappingText { text in
                let text = text.recognizingFields
                return typographic ? Typography.applied(to: text) : text
            }
        }
        return imported
    }

    public static func level(of markdown: String) -> Int {
        let line = markdown.split(separator: "\n").first { !$0.allSatisfy(\.isWhitespace) } ?? ""
        guard line.range(of: "^[ \\t]*([-*+]|[0-9]{1,9}[.)])([ \\t]|$)", options: .regularExpression) != nil else {
            return 0
        }
        let indent = line.prefix(while: \.isWhitespace).reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
        return min((indent + 3) / 4, TextKind.maximumLevel)
    }
}

extension BlockContent {
    func mappingText(_ change: (StyledText) -> StyledText) -> BlockContent {
        switch self {
        case var .text(block):
            block.content = change(block.content)
            return .text(block)
        case var .table(table):
            for row in table.rows.indices {
                for column in table.widths.indices {
                    let position = CellPosition(row: row, column: column)
                    table[position].content = change(table[position].content)
                }
            }
            return .table(table)
        case .image, .divider, .pageBreak:
            return self
        }
    }
}

extension StyledText {
    var spellingFields: StyledText {
        var result = self
        for range in placeholders.reversed() {
            result.replace(range, with: StyledText("{{\(text(in: range))}}", style: style(at: range.lowerBound).withoutPlaceholder))
        }
        return result
    }

    var recognizingFields: StyledText {
        var result = self
        let string = text as NSString
        for match in Self.field.matches(in: text, range: NSRange(location: 0, length: string.length)).reversed() {
            let label = string.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespaces)
            guard !label.isEmpty else {
                continue
            }
            var style = style(at: match.range.location)
            style.traits.insert(.placeholder)
            result.replace(match.range.location..<NSMaxRange(match.range), with: StyledText(label, style: style))
        }
        return result
    }

    private static let field = try! NSRegularExpression(pattern: "\\{\\{([^{}]+)\\}\\}")

    func inheritingColors(from old: StyledText) -> StyledText {
        let looks = old.looks(in: 0..<old.count)
        guard looks.contains(where: { $0 != .plain }) else {
            return self
        }
        var result = self
        func paint(_ range: Range<Int>, like look: InlineStyle) {
            result.restyle(range) { run in
                run.color = run.color ?? look.color
                run.highlight = run.highlight ?? look.highlight
            }
        }
        guard looks.count > 1 else {
            paint(0..<count, like: looks[0])
            return result
        }
        let mine = words
        let theirs = old.words
        let (removed, inserted) = Self.changes(from: theirs.map(\.text), to: mine.map(\.text))
        var mineIndex = 0
        var theirIndex = 0
        while mineIndex < mine.count {
            let first = (mine: mineIndex, their: theirIndex)
            while removed.contains(theirIndex) {
                theirIndex += 1
            }
            while inserted.contains(mineIndex) {
                mineIndex += 1
            }
            if mineIndex > first.mine {
                let start = first.their < theirs.count ? theirs[first.their].range.lowerBound : old.count
                let replaced = theirIndex > first.their ? start..<theirs[theirIndex - 1].range.upperBound : max(start - 1, 0)..<min(start + 1, old.count)
                let around = old.looks(in: replaced)
                if around.count == 1, theirIndex > first.their || replaced.count == 2 {
                    paint(mine[first.mine].range.lowerBound..<mine[mineIndex - 1].range.upperBound, like: around[0])
                }
            } else if mineIndex < mine.count, theirIndex == first.their {
                let shift = mine[mineIndex].range.lowerBound - theirs[theirIndex].range.lowerBound
                for run in old.runs where run.range.overlaps(theirs[theirIndex].range) {
                    let shared = run.range.clamped(to: theirs[theirIndex].range)
                    paint(shared.lowerBound + shift..<shared.upperBound + shift, like: run.style)
                }
                mineIndex += 1
                theirIndex += 1
            }
        }
        return result
    }

    private func looks(in range: Range<Int>) -> [InlineStyle] {
        runs.filter { $0.range.overlaps(range) }.reduce(into: []) { looks, run in
            let look = InlineStyle(color: run.style.color, highlight: run.style.highlight)
            if !looks.contains(look) {
                looks.append(look)
            }
        }
    }

    private var words: [(text: String, range: Range<Int>)] {
        var words: [(text: String, range: Range<Int>)] = []
        var isOpen = false
        var offset = 0
        for character in text.agentComparable {
            let end = offset + character.utf16.count
            let isWord = character.isLetter || character.isNumber
            if isWord, isOpen {
                words[words.count - 1].text.append(character)
                words[words.count - 1].range = words[words.count - 1].range.lowerBound..<end
            } else {
                words.append((String(character), offset..<end))
            }
            isOpen = isWord
            offset = end
        }
        return words
    }

    static let comparisonLimit = 1_000_000

    private static func changes(from old: [String], to new: [String]) -> (removed: Set<Int>, inserted: Set<Int>) {
        let head = zip(old, new).prefix { $0 == $1 }.count
        let tail = zip(old.dropFirst(head).reversed(), new.dropFirst(head).reversed()).prefix { $0 == $1 }.count
        let before = old[head..<old.count - tail]
        let after = new[head..<new.count - tail]
        guard before.count * after.count <= comparisonLimit else {
            return (Set(before.indices), Set(after.indices))
        }
        var removed: Set<Int> = []
        var inserted: Set<Int> = []
        for change in Array(after).difference(from: Array(before)) {
            switch change {
            case let .remove(offset, _, _): removed.insert(offset + head)
            case let .insert(offset, _, _): inserted.insert(offset + head)
            }
        }
        return (removed, inserted)
    }
}

extension String {
    var agentComparable: String {
        String(String.UnicodeScalarView(unicodeScalars.map { scalar in
            switch scalar {
            case "’": "'"
            case "\u{A0}", "\u{202F}": " "
            default: scalar
            }
        }))
    }
}
