import Foundation

final class MarkupElement {
    enum Child {
        case element(MarkupElement)
        case text(String)
    }

    let name: String
    let attributes: [String: String]
    var children: [Child] = []

    init(_ name: String, attributes: [String: String] = [:]) {
        self.name = name
        self.attributes = attributes
    }

    func append(_ text: String) {
        if case let .text(last) = children.last {
            children[children.count - 1] = .text(last + text)
        } else {
            children.append(.text(text))
        }
    }

    var kids: [MarkupElement] {
        children.compactMap { child in
            guard case let .element(element) = child else {
                return nil
            }
            return element
        }
    }

    var text: String {
        children.map { child in
            switch child {
            case let .text(text): text
            case let .element(element): element.text
            }
        }.joined()
    }

    func kids(_ name: String) -> [MarkupElement] {
        kids.filter { $0.name == name }
    }

    func kid(_ name: String) -> MarkupElement? {
        kids.first { $0.name == name }
    }

    func attr(_ name: String) -> String? {
        attributes[name]
    }

    func value(_ name: String) -> String? {
        kid(name)?.attr("val")
    }

    func flag(_ name: String) -> Bool? {
        guard let element = kid(name) else {
            return nil
        }
        return !["0", "false", "off", "none"].contains(element.attr("val") ?? "1")
    }

    func descendants(_ name: String) -> [MarkupElement] {
        kids.flatMap { ($0.name == name ? [$0] : []) + $0.descendants(name) }
    }
}

final class XMLTree: NSObject, XMLParserDelegate {
    static let maximumDepth = 128

    let root = MarkupElement("")
    var stack: [MarkupElement]

    override init() {
        stack = [root]
    }

    static func read(_ data: Data) -> MarkupElement? {
        let tree = XMLTree()
        let parser = XMLParser(data: data)
        parser.delegate = tree
        guard parser.parse() else {
            return nil
        }
        return tree.root.kids.first
    }

    static func local(_ name: String) -> String {
        name.split(separator: ":").last.map(String.init) ?? name
    }

    func parser(_: XMLParser, didStartElement name: String, namespaceURI _: String?, qualifiedName _: String?, attributes: [String: String]) {
        let element = MarkupElement(Self.local(name), attributes: Dictionary(attributes.map { (Self.local($0.key), $0.value) }) { first, _ in first })
        let parent = stack[stack.count - 1]
        parent.children.append(.element(element))
        stack.append(stack.count < Self.maximumDepth ? element : parent)
    }

    func parser(_: XMLParser, didEndElement _: String, namespaceURI _: String?, qualifiedName _: String?) {
        stack.removeLast()
    }

    func parser(_: XMLParser, foundCharacters text: String) {
        stack[stack.count - 1].append(text)
    }

    func parser(_: XMLParser, foundCDATA data: Data) {
        stack[stack.count - 1].append(String(decoding: data, as: UTF8.self))
    }
}

struct HTMLTree {
    static let maximumDepth = 64
    static let void: Set<String> = ["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "source", "track", "wbr"]
    static let raw: Set<String> = ["script", "style", "title", "textarea"]
    static let cells: Set<String> = ["td", "th"]
    static let sections: Set<String> = ["thead", "tbody", "tfoot"]

    let characters: [UInt8]
    var cursor = 0
    var stack = [MarkupElement("")]

    static func read(_ html: String) -> MarkupElement {
        var tree = HTMLTree(characters: Array(html.utf8))
        tree.read()
        return tree.stack[0]
    }

    func string(_ range: Range<Int>) -> String {
        String(decoding: characters[range], as: UTF8.self)
    }

    func matches(_ pattern: [UInt8], at index: Int) -> Bool {
        index + pattern.count <= characters.count && zip(characters[index..<index + pattern.count], pattern).allSatisfy { Self.lowered($0) == $1 }
    }

    func find(_ text: String, from start: Int) -> Int? {
        let pattern = Array(text.lowercased().utf8)
        var index = start
        while index + pattern.count <= characters.count {
            if matches(pattern, at: index) {
                return index
            }
            index += 1
        }
        return nil
    }

    static func lowered(_ byte: UInt8) -> UInt8 {
        (65...90).contains(byte) ? byte + 32 : byte
    }

    static func isLetter(_ byte: UInt8) -> Bool {
        (97...122).contains(lowered(byte))
    }

    static func isSpace(_ byte: UInt8) -> Bool {
        byte == 32 || (9...13).contains(byte)
    }

    mutating func read() {
        let open = UInt8(ascii: "<")
        while cursor < characters.count {
            let start = cursor
            while cursor < characters.count, characters[cursor] != open {
                cursor += 1
            }
            if cursor > start {
                stack[stack.count - 1].append(Markup.decode(string(start..<cursor)))
            }
            guard cursor + 1 < characters.count else {
                cursor = characters.count
                return
            }
            let next = characters[cursor + 1]
            if next == UInt8(ascii: "!") || next == UInt8(ascii: "?") {
                let isComment = matches(Array("<!--".utf8), at: cursor)
                let end = isComment ? "-->" : ">"
                cursor = find(end, from: cursor + 2).map { $0 + end.count } ?? characters.count
            } else if next == UInt8(ascii: "/") {
                cursor += 2
                close(tagName())
                cursor = find(">", from: cursor).map { $0 + 1 } ?? characters.count
            } else if Self.isLetter(next) {
                cursor += 1
                openTag()
            } else {
                stack[stack.count - 1].append("<")
                cursor += 1
            }
        }
    }

    mutating func tagName() -> String {
        let start = cursor
        while cursor < characters.count, !Self.isSpace(characters[cursor]), characters[cursor] != UInt8(ascii: ">"), characters[cursor] != UInt8(ascii: "/") {
            cursor += 1
        }
        return string(start..<cursor).lowercased()
    }

    mutating func openTag() {
        let name = tagName()
        var attributes: [String: String] = [:]
        var isClosed = false
        while cursor < characters.count, characters[cursor] != UInt8(ascii: ">") {
            let byte = characters[cursor]
            if Self.isSpace(byte) || byte == UInt8(ascii: "/") {
                isClosed = byte == UInt8(ascii: "/")
                cursor += 1
                continue
            }
            isClosed = false
            let (key, value) = attribute()
            attributes[key] = attributes[key] ?? value
        }
        cursor += 1
        open(MarkupElement(name, attributes: attributes), isClosed: isClosed && name.contains(":"))
    }

    mutating func attribute() -> (String, String) {
        let equals = UInt8(ascii: "=")
        let start = cursor
        cursor += 1
        while cursor < characters.count, !Self.isSpace(characters[cursor]), characters[cursor] != equals, characters[cursor] != UInt8(ascii: ">"), characters[cursor] != UInt8(ascii: "/") {
            cursor += 1
        }
        let key = string(start..<cursor).lowercased()
        var next = cursor
        while next < characters.count, Self.isSpace(characters[next]) {
            next += 1
        }
        guard next < characters.count, characters[next] == equals else {
            return (key, "")
        }
        cursor = next + 1
        while cursor < characters.count, Self.isSpace(characters[cursor]) {
            cursor += 1
        }
        guard cursor < characters.count else {
            return (key, "")
        }
        let quote = characters[cursor]
        let isQuoted = quote == UInt8(ascii: "\"") || quote == UInt8(ascii: "'")
        let first = isQuoted ? cursor + 1 : cursor
        cursor = first
        while cursor < characters.count, isQuoted ? characters[cursor] != quote : !Self.isSpace(characters[cursor]) && characters[cursor] != UInt8(ascii: ">") {
            cursor += 1
        }
        let value = Markup.decode(string(first..<cursor))
        if isQuoted {
            cursor += 1
        }
        return (key, value)
    }

    mutating func open(_ element: MarkupElement, isClosed: Bool) {
        switch element.name {
        case "li": closeOpen(["li"], within: ["ul", "ol"])
        case "td", "th": closeOpen(Self.cells, within: ["tr", "table"])
        case "tr": closeOpen(["tr"], within: ["table"])
        case _ where Self.sections.contains(element.name): closeOpen(Self.sections, within: ["table"])
        case _ where HTMLReader.containers.contains(element.name): closeOpen(["p"], within: Self.cells.union(["table", "li", "blockquote", "div"]))
        default: break
        }
        stack[stack.count - 1].children.append(.element(element))
        guard !isClosed, !Self.void.contains(element.name) else {
            return
        }
        if Self.raw.contains(element.name) {
            let end = find("</" + element.name, from: cursor) ?? characters.count
            element.append(string(cursor..<end))
            cursor = find(">", from: end).map { $0 + 1 } ?? characters.count
            return
        }
        if stack.count < Self.maximumDepth {
            stack.append(element)
        }
    }

    mutating func closeOpen(_ names: Set<String>, within limits: Set<String>) {
        for index in stack.indices.reversed() {
            if names.contains(stack[index].name) {
                stack.removeSubrange(index...)
                return
            }
            if limits.contains(stack[index].name) {
                return
            }
        }
    }

    mutating func close(_ name: String) {
        let limits: Set<String> = name == "table" || name == "tr" || Self.sections.contains(name) || Self.cells.contains(name) ? ["table"] : Self.cells.union(["table"])
        for index in stack.indices.reversed() where index > 0 {
            if stack[index].name == name {
                stack.removeSubrange(index...)
                return
            }
            if limits.contains(stack[index].name) {
                return
            }
        }
    }
}
