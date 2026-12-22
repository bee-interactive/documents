import AgentKit
import AppKit
import DocAgent
import DocCore
import DocStore
import SwiftUI
import Testing

@MainActor
struct AgentDeskTests {
    let library = Library.testing()
    let preferences = Preferences.testing()
    let desk: AgentDesk

    init() {
        preferences.allowsAgents = true
        desk = AgentDesk(library: library, preferences: preferences)
    }

    func call(_ tool: DocumentTool, _ arguments: [String: JSONValue] = [:]) throws -> JSONValue {
        switch desk.perform(AgentCall(tool: tool.rawValue, arguments: .object(arguments))) {
        case let .done(value): return value
        case let .refused(message): throw AgentProblem(message)
        }
    }

    func refusal(_ tool: DocumentTool, _ arguments: [String: JSONValue] = [:]) -> String? {
        do {
            _ = try call(tool, arguments)
            return nil
        } catch {
            return (error as? AgentProblem)?.message
        }
    }

    func create(_ markdown: String) throws -> (id: JSONValue, controller: DocumentController) {
        let id = try #require(try call(.createDocument, ["markdown": .string(markdown)])["document"])
        return (id, try #require(library.documents.last))
    }

    func texts(_ controller: DocumentController) -> [String] {
        controller.engine.contents.map(\.displayText)
    }

    func names(_ controller: DocumentController) -> [JSONValue] {
        let names = BlockNames(controller.engine.order)
        return controller.engine.order.map { .string(names[$0]) }
    }

    @Test func accessIsOffUntilAllowed() throws {
        let folder = try Folder()
        let preferences = Preferences(defaults: folder.defaults, applyAppearance: { _ in })
        let closed = AgentDesk(library: library, preferences: preferences)
        let call = AgentCall(tool: "list_documents", arguments: [:])
        #expect(closed.perform(call) == .refused("L’accès des assistants est désactivé dans les réglages de Documents."))
        preferences.allowsAgents = true
        #expect(closed.perform(call) != .refused("L’accès des assistants est désactivé dans les réglages de Documents."))
        #expect(Preferences(defaults: folder.defaults, applyAppearance: { _ in }).allowsAgents)
    }

    @Test func unknownToolsAndDocumentsAreRefused() throws {
        #expect(desk.perform(AgentCall(tool: "print", arguments: [:])) == .refused("Outil inconnu : print."))
        #expect(refusal(.readDocument, ["document": "abc"]) == "Aucun document « abc ». Appelle list_documents.")
        let (id, controller) = try create("a")
        library.delete(controller)
        #expect(refusal(.readDocument, ["document": id]) == "Ce document est dans la corbeille.")
    }

    @Test func listingSearchesInsideDocuments() throws {
        library.query = "zzz"
        let all = try #require(try call(.listDocuments)["documents"]?.array)
        #expect(all.first?["title"] == "Lisbonne en avril")
        #expect(all.map { $0["shown"] } == [true, false])
        #expect(all[0]["modified"]?.string?.hasSuffix("Z") == true)
        _ = try create("Rendez-vous à Échallens")
        let found = try #require(try call(.listDocuments, ["query": "echallens"])["documents"]?.array)
        #expect(found.map { $0["title"] } == ["Rendez-vous à Échallens"])
    }

    @Test func creatingDoesNotTakeTheScreen() throws {
        let before = library.selectedID
        let created = try call(.createDocument, ["markdown": "# L'offre\n\nPour {{Client}}", "format": "a5", "font": "Georgia"])
        let controller = try #require(library.documents.last)
        #expect(created == ["document": .string(controller.id.uuid.uuidString), "title": "L’offre", "fields": ["Client"]])
        #expect(controller.format == .a5)
        #expect(controller.font == .georgia)
        #expect(library.selectedID == before)
        #expect(try call(.showDocument, ["document": created["document"]!]) == ["shown": true])
        #expect(library.selected === controller)
        #expect(try call(.createDocument, ["title": " Notes "])["title"] == "Notes")
        #expect(library.documents.last?.isBlank == true)
        #expect(try call(.createDocument, ["title": " ", "markdown": "Un"])["title"] == "Un")
        #expect(refusal(.createDocument, ["format": "a3"]) == "format accepte : a4, a5, letter.")
    }

    @Test func theFirstDocumentIsShown() throws {
        let empty = Library(documents: [], node: UUID())
        guard case .done = AgentDesk(library: empty, preferences: preferences).perform(AgentCall(tool: "create_document", arguments: ["title": "Un"])) else {
            Issue.record("refusé")
            return
        }
        #expect(empty.selected?.title == "Un")
    }

    @Test func aLetterStartsFromTheSender() throws {
        preferences.sender = Sender(name: "Ada Morel", address: "Rue du Lac 1", city: "1800 Vevey")
        let created = try call(.createLetter, ["template": "termination", "fields": ["Entreprise": "Sunrise", "nom du contrat": "Mobile"]])
        let controller = try #require(library.documents.last)
        #expect(created["title"] == "Résiliation du contrat Mobile")
        #expect(created["fields"] == ["Nom du destinataire", "Rue et numéro", "NPA et localité", "Numéro", "Date de résiliation"])
        #expect(texts(controller)[0].hasPrefix("Ada Morel"))
        let left = try call(.fillFields, ["document": created["document"]!, "fields": ["Numéro": 42, "Nom du destinataire": ""]])
        #expect(left["fields"] == ["Rue et numéro", "NPA et localité", "Date de résiliation"])
        #expect(texts(controller).contains("Numéro de client ou de contrat : 42"))
        controller.undo()
        #expect(controller.engine.fields.count == 5)
        #expect(!controller.undoManager.canUndo)
    }

    @Test func unknownFieldsAreExplained() throws {
        #expect(refusal(.createLetter, ["template": "simple", "fields": ["Objet": "a"]]) == "Aucun champ « Objet ». Champs vides : Lieu, Votre message, Votre nom.")
        #expect(refusal(.createLetter, ["template": .null]) == "Paramètre manquant : template.")
        let (id, _) = try create("a")
        #expect(refusal(.fillFields, ["document": id, "fields": ["Objet": "a"]]) == "Aucun champ « Objet ». Aucun champ n’est vide.")
    }

    @Test func readingDescribesEachBlock() throws {
        let (id, controller) = try create("# Titre\n\n1. un\n2. deux\n\n| A | B |\n| --- | --- |\n| {{Prix}} | é |")
        let all = try call(.readDocument, ["document": id])
        #expect(all["title"] == "Titre")
        #expect(all["format"] == "a4")
        #expect(all["font"] == "Helvetica Neue")
        #expect(all["fields"] == ["Prix"])
        #expect(all["next"] == nil)
        #expect(all["blocks"]?.array?.map { $0["markdown"] } == ["# Titre", "1. un", "2. deux", "| A | B |\n| --- | --- |\n| {{Prix}} | é |"])
        #expect(all["blocks"]?.array?.map { $0["id"] } == names(controller))
        #expect(try call(.readDocument, ["document": id, "query": "E"])["blocks"]?.array?.count == 3)
        #expect(try call(.readDocument, ["document": id, "from": names(controller)[2]])["blocks"]?.array?.count == 2)
    }

    @Test func aLongDocumentIsReadInParts() throws {
        let paragraph = String(repeating: "mot ", count: 5_000).trimmingCharacters(in: .whitespaces)
        let (id, controller) = try create(Array(repeating: paragraph, count: 5).joined(separator: "\n\n"))
        let first = try call(.readDocument, ["document": id])
        #expect(first["blocks"]?.array?.count == 3)
        #expect(first["next"] == names(controller)[3])
        let rest = try call(.readDocument, ["document": id, "from": first["next"]!])
        #expect(rest["blocks"]?.array?.count == 2)
        #expect(rest["next"] == nil)
    }

    @Test func contentIsAddedWhereAsked() throws {
        let (id, controller) = try create("un\n\ntrois")
        let blocks = names(controller)
        let added = try call(.insertBlocks, ["document": id, "markdown": "deux", "after": blocks[0]])
        #expect(added["blocks"] == [names(controller)[1]])
        _ = try call(.insertBlocks, ["document": id, "markdown": "zéro", "before": blocks[0]])
        _ = try call(.insertBlocks, ["document": id, "markdown": "Pour {{Client}}"])
        #expect(texts(controller) == ["zéro", "un", "deux", "trois", "Pour Client"])
        #expect(refusal(.insertBlocks, ["document": id, "markdown": "a", "after": blocks[0], "before": blocks[1]]) == "Donne after ou before, pas les deux.")
        #expect(refusal(.insertBlocks, ["document": id, "markdown": " \n"]) == "Le contenu est vide. Pour enlever un bloc, appelle delete_blocks.")
        #expect(refusal(.insertBlocks, ["document": id, "markdown": "a", "after": "zz"])?.hasPrefix("Aucun bloc « zz »") == true)
    }

    @Test func imagesInTheMarkdownAreAdopted() throws {
        let source = "data:image/png;base64," + Picture.png().base64EncodedString()
        let (id, controller) = try create("![Plan](\(source))")
        let image = try #require(controller.engine.content(at: 0).imageBlock)
        #expect(library.images.data(for: image.image) != nil)
        _ = try call(.formatBlocks, ["document": id, "blocks": .array(names(controller)), "alignment": "center"])
        let read = try call(.readDocument, ["document": id])
        #expect(read["blocks"]?.array?.first == ["id": names(controller)[0], "markdown": "![Plan]", "alignment": "center"])
        _ = try call(.replaceBlocks, ["document": id, "edits": [["block": names(controller)[0], "markdown": "![Plan]"]]])
        #expect(controller.engine.content(at: 0).imageBlock?.image == image.image)
    }

    @Test func rewritingIsOneUndoableStep() throws {
        let (id, controller) = try create("un\n\ndeux\n\ntrois")
        let blocks = names(controller)
        let result = try call(.replaceBlocks, ["document": id, "edits": [
            ["block": blocks[0], "markdown": "**UN**\n\nun bis"], ["block": blocks[1], "markdown": "deux"], ["block": blocks[2], "markdown": "TROIS"],
        ]])
        #expect(texts(controller) == ["UN", "un bis", "deux", "TROIS"])
        #expect(result["blocks"] == [blocks[0], names(controller)[1], blocks[2]])
        #expect(controller.undoManager.undoActionName == "Assistant")
        controller.undo()
        #expect(texts(controller) == ["un", "deux", "trois"])
        #expect(!controller.undoManager.canUndo)
        controller.redo()
        #expect(texts(controller).count == 4)
        #expect(refusal(.replaceBlocks, ["document": id, "edits": [["block": blocks[0], "markdown": ""]]])?.hasPrefix("Le contenu est vide") == true)
    }

    @Test func textIsReplaced() throws {
        let (id, controller) = try create("Offre 2026\n\n2026 et 2026")
        #expect(try call(.replaceText, ["document": id, "find": "2026", "replacement": "2027"]) == ["replaced": 3])
        #expect(try call(.replaceText, ["document": id, "find": "2027", "replacement": "l'an", "blocks": [names(controller)[0]]]) == ["replaced": 1])
        #expect(texts(controller) == ["Offre l’an", "2027 et 2027"])
        #expect(refusal(.replaceText, ["document": id, "find": "offre", "replacement": ""]) == "« offre » est introuvable. Le texte doit être exact, sans Markdown.")
    }

    @Test func blocksAreDeletedAndMoved() throws {
        let (id, controller) = try create("a\n\nb\n\nc")
        let blocks = names(controller)
        #expect(try call(.moveBlocks, ["document": id, "blocks": [blocks[2]], "before": blocks[0]]) == ["moved": 1])
        #expect(try call(.moveBlocks, ["document": id, "blocks": [blocks[2]], "after": blocks[0]]) == ["moved": 1])
        #expect(texts(controller) == ["a", "c", "b"])
        #expect(try call(.deleteBlocks, ["document": id, "blocks": [blocks[0], blocks[0], blocks[1]]]) == ["deleted": 2])
        #expect(texts(controller) == ["c"])
        controller.undo()
        #expect(texts(controller) == ["a", "c", "b"])
        #expect(refusal(.moveBlocks, ["document": id, "blocks": [blocks[0]]]) == "Donne after ou before.")
        #expect(refusal(.moveBlocks, ["document": id, "blocks": [blocks[0]], "after": blocks[0]])?.contains("lui-même") == true)
        #expect(refusal(.moveBlocks, ["document": id, "blocks": [blocks[0], blocks[0]], "after": blocks[1]])?.contains("deux fois") == true)
    }

    @Test func formattingChangesOnlyWhatIsGiven() throws {
        let (id, controller) = try create("Prix net\n\n- a")
        let blocks = names(controller)
        _ = try call(.formatBlocks, ["document": id, "blocks": [blocks[0]], "text": "net", "bold": true, "text_color": "red", "highlight": "yellow"])
        _ = try call(.formatBlocks, ["document": id, "blocks": [blocks[0]], "style": "quote", "alignment": "right", "italic": true])
        let block = try #require(controller.engine.content(at: 0).textBlock)
        #expect(block.kind == .quote)
        #expect(block.alignment == .right)
        #expect(block.content.style(at: 0) == InlineStyle(.italic))
        #expect(block.content.style(at: 6) == InlineStyle([.bold, .italic], color: TextColor.inks[1], highlight: .yellow))
        let read = try call(.readDocument, ["document": id, "styles": true])["blocks"]?.array
        #expect(read?[0] == ["id": blocks[0], "markdown": "> *Prix* ***net***", "alignment": "right", "styles": [["text": "net", "text_color": "red", "highlight": "yellow"]]])
        #expect(read?[1] == ["id": blocks[1], "markdown": "- a"])
        _ = try call(.formatBlocks, ["document": id, "blocks": .array(blocks), "text_color": .null, "highlight": .null, "bold": false])
        #expect(controller.engine.content(at: 0).textBlock?.content.runs.map(\.style) == [InlineStyle(.italic)])
        #expect(refusal(.formatBlocks, ["document": id, "blocks": [blocks[1]], "text": "net", "bold": true])?.contains("introuvable") == true)
    }

    @Test func listsAreFormatted() throws {
        let (id, controller) = try create("a")
        let blocks = JSONValue.array(names(controller))
        _ = try call(.formatBlocks, ["document": id, "blocks": blocks, "style": "checkbox", "level": 2, "checked": true])
        #expect(controller.engine.content(at: 0) == .text(TextBlock(.checkbox, "a", level: 2, isChecked: true)))
        _ = try call(.formatBlocks, ["document": id, "blocks": blocks, "bold": true])
        #expect(controller.engine.content(at: 0).textBlock?.level == 2)
        #expect(controller.engine.content(at: 0).textBlock?.isChecked == true)
        _ = try call(.formatBlocks, ["document": id, "blocks": blocks, "style": "body", "level": 1, "checked": true])
        #expect(controller.engine.content(at: 0).textBlock?.level == 0)
        #expect(controller.engine.content(at: 0).textBlock?.isChecked == false)
    }

    @Test func tableColorsAreDescribed() throws {
        let (id, controller) = try create("| A | B |\n| --- | --- |\n| c | d |")
        _ = try call(.formatBlocks, ["document": id, "blocks": .array(names(controller)), "text": "d", "highlight": "blue"])
        controller.engine.format(DocumentRange(block: 0, 0..<1)) { $0.color = TextColor(rgb: 0x0A0B0C) }
        #expect(try call(.readDocument, ["document": id, "styles": true])["blocks"]?.array?[0]["styles"] == [["text": "A", "text_color": "#0A0B0C"], ["text": "d", "highlight": "blue"]])
    }

    @Test func documentSettingsAreOneUndoableStep() throws {
        let (id, controller) = try create("Un")
        #expect(try call(.updateDocument, ["document": id, "title": "Deux", "format": "letter", "font": "Georgia"]) == ["title": "Deux", "format": "letter", "font": "Georgia"])
        #expect(try call(.updateDocument, ["document": id, "font": "Avenir Next"])["title"] == "Deux")
        #expect(try call(.updateDocument, ["document": id, "title": .null])["title"] == "Un")
        controller.undo()
        controller.undo()
        controller.undo()
        #expect(controller.title == "Un")
        #expect(controller.format == .a4)
        #expect(controller.font == .helveticaNeue)
    }
}

@MainActor
struct AgentEditingTests {
    func assist(_ harness: EditorHarness, _ body: () -> Void) {
        harness.controller.performForAgent(body)
    }

    @Test func theCaretStaysInItsParagraph() {
        let harness = EditorHarness([.body("un"), .body("deux")])
        harness.select(1, 2)
        harness.type("X")
        assist(harness) { harness.controller.engine.place([.body("zéro")], at: 0) }
        #expect(harness.texts == ["zéro", "un", "deXux"])
        #expect(harness.selection == DocumentRange(DocumentPosition(block: 2, offset: 3)))
        #expect(harness.mismatch == nil)
        harness.type("Y")
        #expect(harness.text(2) == "deXYux")
        harness.undo()
        #expect(harness.texts == ["zéro", "un", "deXux"])
        harness.undo()
        #expect(harness.texts == ["un", "deXux"])
        #expect(harness.mismatch == nil)
        harness.redo()
        #expect(harness.texts == ["zéro", "un", "deXux"])
    }

    @Test func nothingChangedIsNotAStep() {
        let harness = EditorHarness([.body("un")])
        assist(harness) { harness.controller.engine.setContent(.body("un"), at: 0) }
        #expect(!harness.controller.undoManager.canUndo)
        #expect(harness.controller.revision == 0)
    }

    @Test func aVersionIsKeptBeforeTheAssistant() throws {
        let folder = try Folder()
        let harness = EditorHarness([.body("un")], versions: folder.versions)
        let recorder = try #require(harness.controller.history)
        var date = Date(timeIntervalSince1970: 1_790_000_000)
        recorder.now = { date }
        func write(_ text: String) {
            date.addTimeInterval(60)
            assist(harness) { harness.controller.engine.setContent(.body(text), at: 0) }
        }
        func kept() -> [String] {
            recorder.versions.filter { $0.reason == .assistant }.compactMap { recorder.store.document(for: $0)?.contents.first?.displayText }
        }
        write("deux")
        write("trois")
        #expect(kept() == ["un"])
        harness.type("X")
        write("quatre")
        #expect(kept() == ["Xtrois", "un"])
        date.addTimeInterval(HistoryStore.interval)
        write("cinq")
        #expect(kept().first == "quatre")
        #expect(HistoryVersion.Reason.assistant.label == "Avant assistant")
    }

    @Test func aBlankDocumentIsNotKept() throws {
        let folder = try Folder()
        let harness = EditorHarness(versions: folder.versions)
        assist(harness) { harness.controller.engine.setContent(.body("un"), at: 0) }
        #expect(harness.controller.history?.versions.isEmpty == true)
    }
}

@MainActor
struct AgentSettingsTests {
    let pasteboard = NSPasteboard(name: NSPasteboard.Name("documents.agent.\(UUID().uuidString)"))

    func link(_ folder: Folder) -> ClaudeLink {
        let grant = FolderGrant(ask: { $0 }, remember: { Data($0.path.utf8) }, recall: { URL(fileURLWithPath: String(decoding: $0, as: UTF8.self)) })
        return ClaudeLink(app: DocumentTool.app, defaults: folder.defaults, folder: folder.url, command: "/x/Documents", grant: grant)
    }

    @Test func connectingOrCopyingOpensTheAccess() throws {
        let folder = try Folder()
        let preferences = Preferences.testing()
        let settings = AgentSettings(preferences: preferences, claude: link(folder), executable: "/x/Documents", pasteboard: pasteboard)
        #expect(!preferences.allowsAgents)
        settings.toggleClaude()
        #expect(preferences.allowsAgents)
        #expect(link(folder).state == .connected)
        preferences.allowsAgents = false
        settings.toggleClaude()
        #expect(!preferences.allowsAgents)
        settings.copy(.claudeCode)
        #expect(preferences.allowsAgents)
        #expect(pasteboard.string(forType: .string) == "claude mcp add --scope user documents -- /x/Documents mcp")
    }

    @Test func theSectionRendersInBothAppearances() throws {
        let folder = try Folder()
        let preferences = Preferences.testing()
        let claude = link(folder)
        claude.toggle()
        preferences.allowsAgents = true
        for name in [NSAppearance.Name.aqua, .darkAqua] {
            let hosting = NSHostingView(rootView: AgentSettings(preferences: preferences, claude: claude).padding(28).background(Color(Palette.windowBackground)))
            hosting.frame = CGRect(x: 0, y: 0, width: 560, height: 290)
            hosting.appearance = NSAppearance(named: name)
            RunLoop.main.run(until: Date().addingTimeInterval(0.1))
            #expect(hosting.snapshot(name == .aqua ? "assistants" : "assistants-dark") != nil)
        }
    }
}
