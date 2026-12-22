import Foundation

public enum PlainText {
    public static func blocks(from text: String) -> [BlockContent] {
        let unified = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n").replacingOccurrences(of: "\u{2029}", with: "\n")
        var lines = unified.components(separatedBy: "\n")
        if lines.count > 1, lines.last?.isEmpty == true {
            lines.removeLast()
        }
        var blocks: [BlockContent] = []
        for line in lines {
            for (index, piece) in line.components(separatedBy: "\u{0C}").enumerated() {
                if index > 0 {
                    blocks.append(.pageBreak)
                    if piece.isEmpty {
                        continue
                    }
                }
                blocks.append(.text(TextBlock(.body, StyledText(piece))))
            }
        }
        return blocks
    }

    public static func decode(_ data: Data) -> String? {
        guard !data.isEmpty else {
            return ""
        }
        var converted: NSString?
        let encoding = NSString.stringEncoding(
            for: data,
            encodingOptions: [
                .suggestedEncodingsKey: [String.Encoding.utf8.rawValue, String.Encoding.windowsCP1252.rawValue, String.Encoding.macOSRoman.rawValue],
                .likelyLanguageKey: "fr",
            ],
            convertedString: &converted,
            usedLossyConversion: nil
        )
        return encoding == 0 ? nil : converted.map { $0 as String }
    }

    public static func text(for blocks: [BlockContent]) -> String {
        let numbers = Numbering.numbers(for: blocks)
        return zip(blocks, numbers).compactMap { content, number -> String? in
            switch content {
            case let .text(block):
                let indentation = String(repeating: "\t", count: block.level)
                let text = block.content.text.replacingOccurrences(of: StyledText.lineBreak, with: "\n")
                switch block.kind {
                case .bullet: return indentation + "• " + text
                case .numbered: return indentation + Numbering.label(number ?? 1, level: block.level) + " " + text
                case .checkbox: return indentation + (block.isChecked ? "☑ " : "☐ ") + text
                default: return text
                }
            case let .table(table):
                return table.rows.map { $0.map(\.content.text).joined(separator: "\t") }.joined(separator: "\n")
            case .divider:
                return "---"
            case .image, .pageBreak:
                return nil
            }
        }.joined(separator: "\n")
    }
}
