import Foundation

public struct MarkdownReader {
    var lines: [String]
    var cursor = 0
    var result = ImportedDocument()
    var definitions: [String: String] = [:]
    var images: [String: ImageID] = [:]
    var indents: [Int] = []
    var restarts = false

    static let maximumDepth = 64

    public static func read(_ markdown: String) -> ImportedDocument {
        let unified = markdown.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var reader = MarkdownReader(lines: unified.components(separatedBy: "\n"))
        reader.readDefinitions()
        reader.read()
        reader.result.contents = Numbering.simplified(reader.result.contents)
        return reader.result
    }

    init(lines: [String]) {
        self.lines = lines
    }

    static func groups(_ pattern: String, in text: String) -> [String]? {
        guard let expression = try? NSRegularExpression(pattern: pattern), let match = expression.firstMatch(in: text, range: NSRange(location: 0, length: text.utf16.count)) else {
            return nil
        }
        return (0..<match.numberOfRanges).map { index in
            let range = match.range(at: index)
            return range.location == NSNotFound ? "" : (text as NSString).substring(with: range)
        }
    }

    mutating func readDefinitions() {
        var isFenced = false
        lines = lines.filter { line in
            if line.hasPrefix("```") || line.hasPrefix("~~~") {
                isFenced.toggle()
            }
            guard !isFenced, line.hasPrefix("["), let groups = Self.groups("^\\[([^\\]]+)\\]:\\s*<?(\\S+?)>?(?:\\s+[\"'(].*)?$", in: line) else {
                return true
            }
            definitions[groups[1].lowercased()] = groups[2]
            return false
        }
    }

    static func isRule(_ line: String) -> Bool {
        let marks = line.filter { !$0.isWhitespace }
        return marks.count >= 3 && ["-", "*", "_"].contains { mark in marks.allSatisfy { String($0) == mark } }
    }

    static func isBlank(_ line: String) -> Bool {
        line.allSatisfy(\.isWhitespace)
    }

    static let item = "^([ \\t]*)([-*+]|[0-9]{1,9}[.)])(?:[ \\t]+(.*))?$"

    func startsBlock(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return Self.isBlank(line) || Self.isRule(line) || trimmed.hasPrefix(">") || trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") || trimmed.hasPrefix("<!--")
            || Self.groups("^#{1,6}(\\s|$)", in: trimmed) != nil || Self.groups(Self.item, in: line) != nil
    }

    mutating func read() {
        while cursor < lines.count {
            let line = lines[cursor]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                cursor += 1
                continue
            }
            if let item = Self.groups(Self.item, in: line), !Self.isRule(line) {
                list(item)
                continue
            }
            if !line.hasPrefix(" "), !line.hasPrefix("\t") {
                indents = []
            }
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                code(String(trimmed.prefix(3)))
            } else if trimmed.hasPrefix("<!--") {
                while cursor < lines.count, !lines[cursor].contains("-->") {
                    cursor += 1
                }
                cursor += 1
                indents = []
                restarts = true
            } else if trimmed.hasPrefix("<"), trimmed.contains("page-break") {
                result.contents.append(.pageBreak)
                cursor += 1
            } else if Self.isRule(line) {
                result.contents.append(.divider)
                cursor += 1
            } else if let heading = Self.groups("^(#{1,6})(?:\\s+(.*?))?(?:\\s+#+)?\\s*$", in: trimmed) {
                add(WordReader.heading(heading[1].count), heading[2])
                cursor += 1
            } else if trimmed.hasPrefix(">") {
                quote()
            } else if cursor + 1 < lines.count, line.contains("|"), Self.isTableRule(lines[cursor + 1]) {
                table()
            } else {
                paragraph()
            }
        }
    }

    mutating func add(_ kind: TextKind, _ text: String, level: Int = 0, start: Int? = nil) {
        var kind = kind
        var text = text
        var isChecked = false
        if kind.isList, let task = Self.groups("^\\[([ xX])\\](?:\\s+(.*))?$", in: text) {
            kind = .checkbox
            isChecked = task[1] != " "
            text = task[2]
        }
        let pieces = inline(text)
        var block = TextBlock(kind, "", level: level, isChecked: isChecked, start: kind == .numbered ? start : nil)
        if pieces.isEmpty {
            result.contents.append(.text(block))
        }
        for piece in pieces {
            switch piece {
            case let .text(content):
                block.content = content
                result.contents.append(.text(block))
                block = block.continuation("")
            case let .image(image):
                result.contents.append(.image(image))
            }
        }
    }

    static func join(_ lines: [String]) -> String {
        var text = ""
        for (index, line) in lines.enumerated() {
            let isLast = index == lines.count - 1
            var line = String(line.drop { $0 == " " || $0 == "\t" })
            let isHard = line.hasSuffix("  ") || line.hasSuffix("\\")
            if line.hasSuffix("\\"), !isLast {
                line.removeLast()
            }
            while line.last?.isWhitespace == true {
                line.removeLast()
            }
            text += line + (isLast ? "" : isHard ? StyledText.lineBreak : " ")
        }
        return text
    }

    mutating func continuation(_ first: String) -> [String] {
        var collected = [first]
        cursor += 1
        while cursor < lines.count, !startsBlock(lines[cursor]) {
            collected.append(lines[cursor])
            cursor += 1
        }
        return collected
    }

    mutating func paragraph() {
        var collected = [lines[cursor]]
        cursor += 1
        while cursor < lines.count {
            let line = lines[cursor]
            let marks = line.trimmingCharacters(in: .whitespaces)
            if !marks.isEmpty, marks.allSatisfy({ $0 == "=" }) || marks.allSatisfy({ $0 == "-" }) {
                cursor += 1
                add(marks.hasPrefix("=") ? .title : .subtitle, Self.join(collected))
                return
            }
            guard !startsBlock(line) else {
                break
            }
            collected.append(line)
            cursor += 1
        }
        add(.body, Self.join(collected))
    }

    mutating func quote() {
        var paragraphs: [[String]] = [[]]
        while cursor < lines.count {
            let line = lines[cursor].trimmingCharacters(in: CharacterSet(charactersIn: "\t")).drop { $0 == " " }
            guard line.hasPrefix(">") else {
                break
            }
            let content = String(line.drop { $0 == ">" || $0 == " " })
            if content.isEmpty {
                paragraphs.append([])
            } else {
                paragraphs[paragraphs.count - 1].append(content)
            }
            cursor += 1
        }
        for paragraph in paragraphs where !paragraph.isEmpty {
            add(.quote, Self.join(paragraph))
        }
    }

    mutating func code(_ fence: String) {
        cursor += 1
        var collected: [String] = []
        while cursor < lines.count, !lines[cursor].trimmingCharacters(in: .whitespaces).hasPrefix(fence) {
            collected.append(lines[cursor])
            cursor += 1
        }
        cursor += 1
        result.contents.append(.text(TextBlock(.body, StyledText(collected.joined(separator: StyledText.lineBreak)))))
    }

    mutating func list(_ item: [String]) {
        let indent = item[1].reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
        while let last = indents.last, indent < last {
            indents.removeLast()
        }
        if indents.last.map({ indent > $0 + 1 }) ?? true {
            indents.append(indent)
        }
        let level = min(indents.count - 1, TextKind.maximumLevel)
        let number = Int(item[2].dropLast())
        let previous = result.contents.reversed().lazy.map(\.textBlock).first { ($0?.kind.isList != true) || ($0?.level ?? 0) <= level }
        let isFirst = restarts || previous??.kind != .numbered || previous??.level != level
        restarts = false
        let collected = continuation(item[3])
        add(number == nil ? .bullet : .numbered, Self.join(collected), level: level, start: isFirst ? number : nil)
    }

    static func isTableRule(_ line: String) -> Bool {
        line.contains("-") && groups("^\\s*\\|?\\s*:?-+:?\\s*(\\|\\s*:?-+:?\\s*)*\\|?\\s*$", in: line) != nil
    }

    static func cells(_ line: String) -> [String] {
        var cells = [""]
        var isEscaped = false
        var trimmed = line.trimmingCharacters(in: .whitespaces)[...]
        if trimmed.hasPrefix("|") {
            trimmed.removeFirst()
        }
        for character in trimmed {
            if character == "|", !isEscaped {
                cells.append("")
            } else {
                if character == "|" {
                    cells[cells.count - 1].removeLast()
                }
                cells[cells.count - 1].append(character)
            }
            isEscaped = character == "\\" && !isEscaped
        }
        if cells.count > 1, isBlank(cells[cells.count - 1]) {
            cells.removeLast()
        }
        return cells.map { $0.trimmingCharacters(in: .whitespaces) }
    }

    mutating func table() {
        var rows = [Self.cells(lines[cursor])]
        let alignments = Self.cells(lines[cursor + 1]).map { rule -> ParagraphAlignment in
            rule.hasSuffix(":") ? (rule.hasPrefix(":") ? .center : .right) : .left
        }
        cursor += 2
        while cursor < lines.count, lines[cursor].contains("|"), !Self.isBlank(lines[cursor]) {
            rows.append(Self.cells(lines[cursor]))
            cursor += 1
        }
        let table = rows.map { row in
            row.enumerated().map { column, text in
                TableCell(plain(text), alignment: column < alignments.count ? alignments[column] : .left)
            }
        }
        result.contents.append(.table(TableBlock(rows: table).withPlainHeader))
    }

    mutating func plain(_ text: String) -> StyledText {
        .joined(inline(text).map { piece in
            switch piece {
            case let .text(text): text
            case let .image(image): StyledText(image.name)
            }
        }, separator: " ")
    }

    enum Piece {
        case text(StyledText)
        case image(ImageBlock)
    }

    mutating func inline(_ text: String) -> [Piece] {
        var pieces: [Piece] = []
        scan(Array(text), .plain, &pieces, depth: 0)
        return pieces
    }

    static func add(_ text: StyledText, to pieces: inout [Piece]) {
        if case var .text(last) = pieces.last {
            last.append(text)
            pieces[pieces.count - 1] = .text(last)
        } else {
            pieces.append(.text(text))
        }
    }

    static func hasPrefix(_ prefix: String, _ characters: [Character], at index: Int) -> Bool {
        let prefix = Array(prefix)
        return index + prefix.count <= characters.count && Array(characters[index..<index + prefix.count]) == prefix
    }

    static func run(_ characters: [Character], at index: Int) -> Int {
        characters[index...].prefix { $0 == characters[index] }.count
    }

    static func codeEnd(_ characters: [Character], from index: Int) -> (content: Range<Int>, next: Int)? {
        let length = run(characters, at: index)
        var cursor = index + length
        while cursor < characters.count {
            guard characters[cursor] == "`" else {
                cursor += 1
                continue
            }
            let closing = run(characters, at: cursor)
            if closing == length {
                return (index + length..<cursor, cursor + length)
            }
            cursor += closing
        }
        return nil
    }

    static func closing(_ delimiter: String, _ characters: [Character], from start: Int) -> Int? {
        let mark = Character(String(delimiter.prefix(1)))
        var cursor = start
        while cursor < characters.count {
            if characters[cursor] == "\\" {
                cursor += 2
                continue
            }
            if characters[cursor] == "`", let code = codeEnd(characters, from: cursor) {
                cursor = code.next
                continue
            }
            guard characters[cursor] == mark else {
                cursor += 1
                continue
            }
            let length = run(characters, at: cursor)
            let follows = cursor + length < characters.count ? characters[cursor + length] : " "
            let closes = cursor > start && !characters[cursor - 1].isWhitespace && (mark != "_" || !follows.isLetter && !follows.isNumber)
            if closes, length >= delimiter.count, delimiter.count == 2 || length != 2 {
                return cursor + length - delimiter.count
            }
            cursor += length
        }
        return nil
    }

    static func bracketEnd(_ characters: [Character], from start: Int, open: Character, close: Character) -> Int? {
        var depth = 0
        var cursor = start
        while cursor < characters.count {
            switch characters[cursor] {
            case "\\": cursor += 1
            case "`" where open == "[":
                if let code = codeEnd(characters, from: cursor) {
                    cursor = code.next - 1
                }
            case open: depth += 1
            case close:
                depth -= 1
                if depth == 0 {
                    return cursor
                }
            default: break
            }
            cursor += 1
        }
        return nil
    }

    func target(_ characters: [Character], after bracket: Int, label: String) -> (url: String, next: Int)? {
        let next = bracket + 1
        if next < characters.count, characters[next] == "(", let end = Self.bracketEnd(characters, from: next, open: "(", close: ")") {
            let inner = String(characters[next + 1..<end]).trimmingCharacters(in: .whitespaces)
            let url = Self.groups("^<?([^\\s>]*)>?(?:\\s+[\"'(].*)?$", in: inner)?[1] ?? inner
            return (url.replacingOccurrences(of: "\\\\([()])", with: "$1", options: .regularExpression), end + 1)
        }
        if next < characters.count, characters[next] == "[", let end = Self.bracketEnd(characters, from: next, open: "[", close: "]") {
            let name = String(characters[next + 1..<end])
            return definitions[(name.isEmpty ? label : name).lowercased()].map { ($0, end + 1) }
        }
        return definitions[label.lowercased()].map { ($0, next) }
    }

    mutating func image(_ source: String, name: String) -> ImageBlock? {
        if let known = images[source], let data = result.images[known], let size = ImageKind.size(of: data) {
            return ImageBlock(image: known, width: size.width * 0.75, height: size.height * 0.75, name: name)
        }
        guard let data = Markup.image(fromDataURL: source), let size = ImageKind.size(of: data) else {
            return nil
        }
        let id = ImageID()
        images[source] = id
        result.images[id] = data
        return ImageBlock(image: id, width: size.width * 0.75, height: size.height * 0.75, name: name)
    }

    mutating func scan(_ characters: [Character], _ style: InlineStyle, _ pieces: inout [Piece], depth: Int) {
        guard depth < Self.maximumDepth else {
            Self.add(StyledText(String(characters), style: style), to: &pieces)
            return
        }
        var style = style
        var literal = ""
        var cursor = 0
        func flush(_ pieces: inout [Piece]) {
            if !literal.isEmpty {
                Self.add(StyledText(Markup.decode(literal), style: style), to: &pieces)
                literal = ""
            }
        }
        while cursor < characters.count {
            let character = characters[cursor]
            if character == "\\", cursor + 1 < characters.count, characters[cursor + 1].isPunctuation || characters[cursor + 1].isSymbol {
                flush(&pieces)
                Self.add(StyledText(String(characters[cursor + 1]), style: style), to: &pieces)
                cursor += 2
                continue
            }
            if character == "`", let code = Self.codeEnd(characters, from: cursor) {
                flush(&pieces)
                Self.add(StyledText(String(characters[code.content]).trimmingCharacters(in: .whitespaces), style: style), to: &pieces)
                cursor = code.next
                continue
            }
            let isImage = Self.hasPrefix("![", characters, at: cursor)
            if isImage || character == "[" {
                let open = isImage ? cursor + 1 : cursor
                if let end = Self.bracketEnd(characters, from: open, open: "[", close: "]") {
                    let label = Array(characters[open + 1..<end])
                    if let target = target(characters, after: end, label: String(label)) {
                        if !isImage {
                            flush(&pieces)
                            var linked = style
                            linked.link = Markup.link(target.url) ?? style.link
                            scan(label, linked, &pieces, depth: depth + 1)
                            if linked.link == nil, !target.url.isEmpty {
                                Self.add(StyledText(" (\(target.url))", style: style), to: &pieces)
                            }
                            cursor = target.next
                            continue
                        }
                        if let image = image(target.url, name: String(label).replacingOccurrences(of: "\\", with: "")) {
                            flush(&pieces)
                            pieces.append(.image(image))
                            cursor = target.next
                            continue
                        }
                        literal += String(characters[cursor..<target.next])
                        cursor = target.next
                        continue
                    }
                }
            }
            if character == "<", let end = characters[cursor...].firstIndex(of: ">") {
                let tag = String(characters[cursor + 1..<end])
                if let link = Markup.link(tag) ?? (tag.contains("@") && !tag.contains(" ") ? "mailto:" + tag : nil) {
                    flush(&pieces)
                    var linked = style
                    linked.link = link
                    Self.add(StyledText(tag, style: linked), to: &pieces)
                    cursor = end + 1
                    continue
                }
                let name = tag.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " /"))
                let isClosing = tag.hasPrefix("/")
                let traits: [String: InlineTraits] = ["u": .underline, "b": .bold, "strong": .bold, "i": .italic, "em": .italic, "s": .strikethrough, "del": .strikethrough]
                if name == "br" {
                    flush(&pieces)
                    Self.add(StyledText(StyledText.lineBreak), to: &pieces)
                    cursor = end + 1
                    continue
                }
                if let trait = traits[name] {
                    flush(&pieces)
                    if isClosing {
                        style.traits.remove(trait)
                    } else {
                        style.traits.insert(trait)
                    }
                    cursor = end + 1
                    continue
                }
            }
            if "*_~".contains(character) {
                let length = Self.run(characters, at: cursor)
                let delimiter = character == "~" ? "~~" : String(repeating: character, count: length >= 2 ? 2 : 1)
                let next = cursor + delimiter.count
                let previous = cursor > 0 ? characters[cursor - 1] : " "
                let opens = length >= delimiter.count && next < characters.count && !characters[next].isWhitespace && (character != "_" || !previous.isLetter && !previous.isNumber)
                if opens, let end = Self.closing(delimiter, characters, from: next) {
                    flush(&pieces)
                    var emphasized = style
                    emphasized.traits.insert(character == "~" ? .strikethrough : delimiter.count == 2 ? .bold : .italic)
                    scan(Array(characters[next..<end]), emphasized, &pieces, depth: depth + 1)
                    cursor = end + delimiter.count
                    continue
                }
                literal += String(repeating: character, count: length)
                cursor += length
                continue
            }
            literal.append(character)
            cursor += 1
        }
        flush(&pieces)
    }
}
