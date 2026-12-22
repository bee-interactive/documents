import Foundation

public struct StyleSpan: Hashable, Codable, Sendable {
    public var start: Int
    public var length: Int
    public var style: InlineStyle

    public init(start: Int, length: Int, style: InlineStyle) {
        self.start = start
        self.length = length
        self.style = style
    }

    enum CodingKeys: String, CodingKey {
        case start = "s", length = "n", style = "f"
    }

    public var end: Int {
        start + length
    }

    public var range: Range<Int> {
        start..<end
    }
}

public struct StyledText: Hashable, Codable, Sendable, ExpressibleByStringLiteral {
    public static let lineBreak = "\u{2028}"

    public private(set) var text: String
    public private(set) var spans: [StyleSpan]

    public init(_ text: String = "", spans: [StyleSpan] = []) {
        self.text = text
        self.spans = Self.normalized(spans, limit: text.utf16.count)
    }

    public init(_ text: String, style: InlineStyle) {
        self.init(text, spans: [StyleSpan(start: 0, length: text.utf16.count, style: style)])
    }

    public init(stringLiteral value: String) {
        self.init(value)
    }

    enum CodingKeys: String, CodingKey {
        case text = "t", spans = "s"
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(container.decode(String.self, forKey: .text), spans: container.decodeIfPresent([StyleSpan].self, forKey: .spans) ?? [])
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(text, forKey: .text)
        if !spans.isEmpty {
            try container.encode(spans, forKey: .spans)
        }
    }

    public var count: Int {
        text.utf16.count
    }

    public var isEmpty: Bool {
        text.isEmpty
    }

    public var runs: [StyleSpan] {
        var runs: [StyleSpan] = []
        var cursor = 0
        for span in spans {
            if span.start > cursor {
                runs.append(StyleSpan(start: cursor, length: span.start - cursor, style: .plain))
            }
            runs.append(span)
            cursor = span.end
        }
        if cursor < count {
            runs.append(StyleSpan(start: cursor, length: count - cursor, style: .plain))
        }
        return runs
    }

    public func text(in range: Range<Int>) -> String {
        (text as NSString).substring(with: NSRange(clamped(range)))
    }

    public func style(at offset: Int) -> InlineStyle {
        spans.first { $0.range.contains(offset) }?.style ?? .plain
    }

    public func slice(_ range: Range<Int>) -> StyledText {
        let range = clamped(range)
        let kept = spans.compactMap { span -> StyleSpan? in
            let overlap = span.range.clamped(to: range)
            guard !overlap.isEmpty else {
                return nil
            }
            return StyleSpan(start: overlap.lowerBound - range.lowerBound, length: overlap.count, style: span.style)
        }
        return StyledText(text(in: range), spans: kept)
    }

    public mutating func append(_ other: StyledText) {
        let offset = count
        spans = Self.normalized(spans + other.spans.map { StyleSpan(start: $0.start + offset, length: $0.length, style: $0.style) }, limit: offset + other.count)
        text += other.text
    }

    public mutating func replace(_ range: Range<Int>, with other: StyledText) {
        let range = clamped(range)
        var result = slice(0..<range.lowerBound)
        result.append(other)
        result.append(slice(range.upperBound..<count))
        self = result
    }

    public mutating func restyle(_ range: Range<Int>, _ change: (inout InlineStyle) -> Void) {
        let range = clamped(range)
        guard !range.isEmpty else {
            return
        }
        let changed = slice(range).runs.map { run -> StyleSpan in
            var style = run.style
            change(&style)
            return StyleSpan(start: run.start, length: run.length, style: style)
        }
        replace(range, with: StyledText(text(in: range), spans: changed))
    }

    public var placeholders: [Range<Int>] {
        spans.filter(\.style.isPlaceholder).map(\.range)
    }

    public var omissions: [Range<Int>] {
        let string = text as NSString
        func character(_ index: Int) -> String {
            string.substring(with: NSRange(location: index, length: 1))
        }
        return placeholders.map { range in
            guard range.lowerBound == 0 || character(range.lowerBound - 1) == Self.lineBreak else {
                return range
            }
            var end = range.upperBound
            while end < string.length, [",", " "].contains(character(end)) {
                end += 1
            }
            return range.lowerBound..<end
        }
    }

    public var withoutPlaceholders: StyledText {
        var result = self
        for range in omissions.reversed() {
            result.replace(range, with: StyledText())
        }
        return result
    }

    public var markingOmissions: StyledText {
        var result = self
        for range in omissions {
            result.restyle(range) { $0.traits.insert(.placeholder) }
        }
        return result
    }

    public func trimmingTrailing(_ characters: CharacterSet = .whitespaces) -> StyledText {
        let string = text as NSString
        let end = string.rangeOfCharacter(from: characters.inverted, options: .backwards)
        return slice(0..<(end.location == NSNotFound ? 0 : NSMaxRange(end)))
    }

    public func components(separatedBy separator: String) -> [StyledText] {
        let string = text as NSString
        var parts: [StyledText] = []
        var cursor = 0
        while cursor <= string.length {
            let found = string.range(of: separator, options: .literal, range: NSRange(location: cursor, length: string.length - cursor))
            guard found.location != NSNotFound else {
                break
            }
            parts.append(slice(cursor..<found.location))
            cursor = NSMaxRange(found)
        }
        parts.append(slice(cursor..<string.length))
        return parts
    }

    public static func joined(_ parts: [StyledText], separator: String) -> StyledText {
        var result = StyledText()
        for (index, part) in parts.enumerated() {
            if index > 0 {
                result.append(StyledText(separator))
            }
            result.append(part)
        }
        return result
    }

    func clamped(_ range: Range<Int>) -> Range<Int> {
        range.clamped(to: 0..<count)
    }

    static func normalized(_ spans: [StyleSpan], limit: Int) -> [StyleSpan] {
        var result: [StyleSpan] = []
        for span in spans.sorted(by: { $0.start < $1.start }) {
            let start = max(span.start, result.last?.end ?? 0)
            let end = min(span.end, limit)
            guard end > start, span.style != .plain else {
                continue
            }
            if let last = result.last, last.end == start, last.style == span.style {
                result[result.count - 1].length = end - last.start
            } else {
                result.append(StyleSpan(start: start, length: end - start, style: span.style))
            }
        }
        return result
    }
}
