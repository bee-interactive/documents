import AgentKit
import DocAgent
import DocCore
import Foundation

final class AgentDesk {
    static let readLimit = 60_000

    let library: Library
    let preferences: Preferences

    init(library: Library, preferences: Preferences) {
        self.library = library
        self.preferences = preferences
    }

    func perform(_ call: AgentCall) -> AgentReply {
        guard preferences.allowsAgents else {
            return .refused("L’accès des assistants est désactivé dans les réglages de Documents.")
        }
        guard let tool = DocumentTool(rawValue: call.tool) else {
            return .refused("Outil inconnu : \(call.tool).")
        }
        do {
            return .done(try run(tool, AgentArguments(call, for: tool)))
        } catch {
            return .refused(error.message)
        }
    }

    func run(_ tool: DocumentTool, _ arguments: AgentArguments) throws(AgentProblem) -> JSONValue {
        switch tool {
        case .listDocuments: return try list(arguments)
        case .createDocument: return try create(arguments)
        case .createLetter: return try createLetter(arguments)
        case .readDocument: return try read(document(arguments), arguments)
        case .fillFields: return try fill(document(arguments), arguments)
        case .insertBlocks: return try insert(document(arguments), arguments)
        case .replaceBlocks: return try rewrite(document(arguments), arguments)
        case .replaceText: return try replaceText(document(arguments), arguments)
        case .deleteBlocks: return try delete(document(arguments), arguments)
        case .moveBlocks: return try move(document(arguments), arguments)
        case .formatBlocks: return try format(document(arguments), arguments)
        case .updateDocument: return try update(document(arguments), arguments)
        case .showDocument:
            library.select(try document(arguments))
            return ["shown": true]
        }
    }

    func document(_ arguments: AgentArguments) throws(AgentProblem) -> DocumentController {
        let id = try arguments.string("document") ?? ""
        guard let controller = library.documents.first(where: { $0.id.uuid.uuidString.caseInsensitiveCompare(id) == .orderedSame }) else {
            throw AgentProblem("Aucun document « \(id) ». Appelle list_documents.")
        }
        guard !controller.isTrashed else {
            throw AgentProblem("Ce document est dans la corbeille.")
        }
        return controller
    }

    var isTypographic: Bool {
        preferences.usesTypography
    }

    func list(_ arguments: AgentArguments) throws(AgentProblem) -> JSONValue {
        let query = try arguments.string("query") ?? ""
        let documents = library.documents.filter { !$0.isTrashed && $0.matches(query) }.sorted { $0.modified > $1.modified }
        return ["documents": .array(documents.map { controller in
            [
                "id": .string(controller.id.uuid.uuidString),
                "title": .string(controller.title),
                "modified": .string(controller.modified.formatted(.iso8601)),
                "shown": .bool(controller.id == library.selectedID),
            ]
        })]
    }

    func create(_ arguments: AgentArguments) throws(AgentProblem) -> JSONValue {
        let markdown = try arguments.markdown("markdown") ?? ""
        let title = try arguments.string("title")?.trimmingCharacters(in: .whitespacesAndNewlines)
        let format = try arguments.choice("format", among: DocumentTool.formats) ?? .a4
        let font = try arguments.choice("font", among: DocumentTool.fonts) ?? .helveticaNeue
        return add(title: title?.isEmpty == true ? nil : title, format: format, font: font, contents: contents(of: markdown, in: format))
    }

    func createLetter(_ arguments: AgentArguments) throws(AgentProblem) -> JSONValue {
        guard let template = try arguments.choice("template", among: DocumentTool.templates) else {
            throw AgentProblem("Paramètre manquant : template.")
        }
        let fields = try arguments.fields("fields")
        let draft = DocumentEngine(document: TextDocument(contents: template.letter(sender: preferences.sender).blocks), clock: HybridLogicalClock(node: library.node))
        try check(fields, in: draft)
        draft.fill(fields, typographic: isTypographic)
        return add(title: nil, format: .a4, font: .helveticaNeue, contents: draft.contents)
    }

    func add(title: String?, format: PageFormat, font: DocumentFont, contents: [BlockContent]) -> JSONValue {
        var clock = HybridLogicalClock(node: library.node)
        let document = TextDocument(title: title, format: format, font: font, contents: contents, stamp: clock.tick())
        let controller = DocumentController(document: document, node: library.node, images: library.images)
        library.add(controller, selecting: false)
        return ["document": .string(controller.id.uuid.uuidString), "title": .string(controller.title), "fields": Self.fields(of: controller)]
    }

    func contents(of markdown: String, in format: PageFormat) -> [BlockContent] {
        library.images.adopt(AgentMarkdown.read(markdown, typographic: isTypographic), in: format)
    }

    func required(_ markdown: String, in format: PageFormat) throws(AgentProblem) -> [BlockContent] {
        let contents = contents(of: markdown, in: format)
        guard !contents.isEmpty else {
            throw AgentProblem("Le contenu est vide. Pour enlever un bloc, appelle delete_blocks.")
        }
        return contents
    }

    func read(_ controller: DocumentController, _ arguments: AgentArguments) throws(AgentProblem) -> JSONValue {
        let engine = controller.engine
        let names = BlockNames(engine.order)
        let query = try arguments.string("query")
        let wantsStyles = try arguments.bool("styles") ?? false
        let first = try arguments.block("from", in: names).flatMap(engine.index) ?? 0
        let contents = engine.contents
        let numbers = Numbering.numbers(for: contents)
        var result: [String: JSONValue] = [
            "title": .string(controller.title),
            "format": .string(controller.format.rawValue),
            "font": .string(controller.font.rawValue),
            "fields": Self.fields(of: controller),
        ]
        var blocks: [JSONValue] = []
        var length = 0
        for index in first..<contents.count {
            let content = contents[index]
            if let query, !content.displayText.searchable.contains(query.searchable) {
                continue
            }
            let markdown = AgentMarkdown.text(for: content, number: numbers[index])
            guard blocks.isEmpty || length + markdown.utf16.count <= Self.readLimit else {
                result["next"] = .string(names[engine.order[index]])
                break
            }
            length += markdown.utf16.count
            blocks.append(Self.describe(content, id: names[engine.order[index]], markdown: markdown, styles: wantsStyles))
        }
        result["blocks"] = .array(blocks)
        return .object(result)
    }

    func fill(_ controller: DocumentController, _ arguments: AgentArguments) throws(AgentProblem) -> JSONValue {
        let fields = try arguments.fields("fields")
        try check(fields, in: controller.engine)
        controller.performForAgent {
            controller.engine.fill(fields, typographic: isTypographic)
        }
        return ["fields": Self.fields(of: controller)]
    }

    func check(_ fields: [String: String], in engine: DocumentEngine) throws(AgentProblem) {
        let known = engine.fields
        let keys = Set(known.map(DocumentEngine.fieldKey))
        guard let stranger = fields.keys.sorted().first(where: { !keys.contains(DocumentEngine.fieldKey($0)) }) else {
            return
        }
        let choices = known.isEmpty ? "Aucun champ n’est vide." : "Champs vides : \(known.joined(separator: ", "))."
        throw AgentProblem("Aucun champ « \(stranger) ». \(choices)")
    }

    func insert(_ controller: DocumentController, _ arguments: AgentArguments) throws(AgentProblem) -> JSONValue {
        let engine = controller.engine
        let place = try place(arguments, in: engine)
        let markdown = try arguments.markdown("markdown") ?? ""
        let contents = try required(markdown, in: controller.format)
        let index = place.flatMap { place in engine.index(of: place.block).map { place.after ? $0 + 1 : $0 } } ?? engine.order.count
        var added: [BlockID] = []
        controller.performForAgent {
            added = engine.place(contents, at: index, level: AgentMarkdown.level(of: markdown))
        }
        return Self.report(added, in: controller)
    }

    func place(_ arguments: AgentArguments, in engine: DocumentEngine) throws(AgentProblem) -> (block: BlockID, after: Bool)? {
        let names = BlockNames(engine.order)
        let after = try arguments.block("after", in: names)
        let before = try arguments.block("before", in: names)
        guard after == nil || before == nil else {
            throw AgentProblem("Donne after ou before, pas les deux.")
        }
        return after.map { ($0, true) } ?? before.map { ($0, false) }
    }

    func rewrite(_ controller: DocumentController, _ arguments: AgentArguments) throws(AgentProblem) -> JSONValue {
        let engine = controller.engine
        let numbers = Numbering.numbers(for: engine.contents)
        var edits: [(block: BlockID, contents: [BlockContent], level: Int)] = []
        for edit in try arguments.rewrites("edits", in: BlockNames(engine.order)) {
            let index = engine.index(of: edit.block) ?? 0
            guard edit.markdown != AgentMarkdown.text(for: engine.content(at: index), number: numbers[index]) else {
                continue
            }
            edits.append((edit.block, try required(edit.markdown, in: controller.format), AgentMarkdown.level(of: edit.markdown)))
        }
        var written: [BlockID] = []
        controller.performForAgent {
            for edit in edits {
                written += engine.rewrite(edit.block, with: edit.contents, level: edit.level)
            }
        }
        return Self.report(written, in: controller)
    }

    func replaceText(_ controller: DocumentController, _ arguments: AgentArguments) throws(AgentProblem) -> JSONValue {
        let engine = controller.engine
        let text = try arguments.string("find") ?? ""
        let replacement = try arguments.markdown("replacement") ?? ""
        let blocks = try arguments.blocks("blocks", in: BlockNames(engine.order)) ?? engine.order
        try find(text, in: blocks, of: engine)
        var count = 0
        controller.performForAgent {
            count = engine.replaceText(text, with: replacement, in: blocks, typographic: isTypographic)
        }
        return ["replaced": .number(Decimal(count))]
    }

    func find(_ text: String, in blocks: [BlockID], of engine: DocumentEngine) throws(AgentProblem) {
        guard !engine.occurrences(of: text, in: blocks).isEmpty else {
            throw AgentProblem("« \(text) » est introuvable. Le texte doit être exact, sans Markdown.")
        }
    }

    func delete(_ controller: DocumentController, _ arguments: AgentArguments) throws(AgentProblem) -> JSONValue {
        let engine = controller.engine
        let blocks = try arguments.blocks("blocks", in: BlockNames(engine.order)) ?? []
        controller.performForAgent {
            engine.remove(blocks)
        }
        return ["deleted": .number(Decimal(Set(blocks).count))]
    }

    func move(_ controller: DocumentController, _ arguments: AgentArguments) throws(AgentProblem) -> JSONValue {
        let engine = controller.engine
        let names = BlockNames(engine.order)
        let blocks = try arguments.blocks("blocks", in: names) ?? []
        guard let place = try place(arguments, in: engine) else {
            throw AgentProblem("Donne after ou before.")
        }
        guard !blocks.contains(place.block), Set(blocks).count == blocks.count else {
            throw AgentProblem("Un bloc ne peut pas être déplacé par rapport à lui-même, ni deux fois.")
        }
        controller.performForAgent {
            engine.move(blocks, beside: place.block, after: place.after)
        }
        return ["moved": .number(Decimal(blocks.count))]
    }

    func format(_ controller: DocumentController, _ arguments: AgentArguments) throws(AgentProblem) -> JSONValue {
        let engine = controller.engine
        let blocks = try arguments.blocks("blocks", in: BlockNames(engine.order)) ?? []
        let kind = try arguments.choice("style", among: DocumentTool.kinds)
        let alignment = try arguments.choice("alignment", among: DocumentTool.alignments)
        let level = try arguments.integer("level", in: 0...TextKind.maximumLevel)
        let checked = try arguments.bool("checked")
        let ink = try arguments.clearableChoice("text_color", among: DocumentTool.inks)
        let highlight = try arguments.clearableChoice("highlight", among: DocumentTool.highlights)
        var traits: [(trait: InlineTraits, isOn: Bool)] = []
        for (name, trait) in [("bold", InlineTraits.bold), ("italic", .italic), ("underline", .underline), ("strikethrough", .strikethrough)] {
            if let isOn = try arguments.bool(name) {
                traits.append((trait, isOn))
            }
        }
        let text = try arguments.string("text")
        if let text {
            try find(text, in: blocks, of: engine)
        }
        controller.performForAgent {
            let whole = blocks.compactMap(engine.index).map { DocumentRange(block: $0, 0..<engine.content(at: $0).displayLength) }
            for range in whole {
                engine.updateTextBlocks(range) { block in
                    block.become(kind ?? block.kind)
                    block.level = block.kind.isList ? level ?? block.level : 0
                    block.isChecked = block.kind == .checkbox && checked ?? block.isChecked
                }
                if let alignment {
                    engine.align(range, alignment)
                }
            }
            for range in text.map({ engine.occurrences(of: $0, in: blocks) }) ?? whole {
                engine.format(range) { style in
                    for change in traits {
                        if change.isOn {
                            style.traits.insert(change.trait)
                        } else {
                            style.traits.remove(change.trait)
                        }
                    }
                    style.color = ink ?? style.color
                    style.highlight = highlight ?? style.highlight
                }
            }
        }
        return ["formatted": .number(Decimal(Set(blocks).count))]
    }

    func update(_ controller: DocumentController, _ arguments: AgentArguments) throws(AgentProblem) -> JSONValue {
        let title = try arguments.string("title")?.trimmingCharacters(in: .whitespacesAndNewlines)
        let format = try arguments.choice("format", among: DocumentTool.formats)
        let font = try arguments.choice("font", among: DocumentTool.fonts)
        controller.performForAgent {
            if arguments.contains("title") {
                controller.engine.setTitle(title?.isEmpty == true ? nil : title)
            }
            if let format {
                controller.engine.setFormat(format)
            }
            if let font {
                controller.engine.setFont(font)
            }
        }
        return ["title": .string(controller.title), "format": .string(controller.format.rawValue), "font": .string(controller.font.rawValue)]
    }

    static func fields(of controller: DocumentController) -> JSONValue {
        .array(controller.engine.fields.map(JSONValue.string))
    }

    static func report(_ blocks: [BlockID], in controller: DocumentController) -> JSONValue {
        let names = BlockNames(controller.engine.order)
        return ["blocks": .array(blocks.map { .string(names[$0]) }), "fields": fields(of: controller)]
    }

    static func describe(_ content: BlockContent, id: String, markdown: String, styles: Bool) -> JSONValue {
        var description: [String: JSONValue] = ["id": .string(id), "markdown": .string(markdown)]
        let alignment = content.textBlock?.alignment ?? content.imageBlock?.alignment ?? .left
        if alignment != .left {
            description["alignment"] = .string(alignment.rawValue)
        }
        let cells = content.tableBlock?.rows.flatMap { $0.map(\.content) } ?? []
        let colored = (content.textBlock.map { [$0.content] } ?? cells).flatMap { text in
            text.runs.filter { $0.style.color != nil || $0.style.highlight != nil }.map { run in
                var style: [String: JSONValue] = ["text": .string(text.text(in: run.range))]
                style["text_color"] = run.style.color.map { name(of: $0, DocumentTool.inks) }
                style["highlight"] = run.style.highlight.map { name(of: $0, DocumentTool.highlights) }
                return JSONValue.object(style)
            }
        }
        if styles, !colored.isEmpty {
            description["styles"] = .array(colored)
        }
        return .object(description)
    }

    static func name(of color: TextColor, _ names: [String: TextColor]) -> JSONValue {
        .string(names.first { $0.value == color }?.key ?? "#" + String(format: "%06X", color.rgb))
    }
}
