import AgentKit
import DocCore
import Foundation
import Testing
@testable import DocAgent

struct DocumentToolTests {
    let engine = makeEngine(.body("a"), .body("b"))

    var names: BlockNames {
        BlockNames(engine.order)
    }

    func arguments(_ values: [String: JSONValue], for tool: DocumentTool = .formatBlocks) throws -> AgentArguments {
        var values = values
        for name in tool.required where values[name] == nil {
            values[name] = "x"
        }
        return try AgentArguments(AgentCall(tool: tool.rawValue, arguments: .object(values)), for: tool)
    }

    func problem(_ body: () throws -> Void) -> String? {
        do {
            try body()
            return nil
        } catch {
            return (error as? AgentProblem)?.message
        }
    }

    @Test func definitionsAreConsistent() {
        for tool in DocumentTool.allCases {
            #expect(!tool.title.isEmpty)
            #expect(!tool.summary.isEmpty)
            #expect(tool.required.allSatisfy { tool.properties[$0] != nil })
            #expect(tool.definition["name"] == .string(tool.rawValue))
        }
        #expect(Set(DocumentTool.allCases.map(\.title)).count == DocumentTool.allCases.count)
        #expect(DocumentTool.allCases.filter(\.isReadOnly) == [.listDocuments, .readDocument])
        #expect(DocumentTool.allCases.filter(\.isDestructive) == [.replaceBlocks, .replaceText, .deleteBlocks])
        #expect(DocumentTool.app == AgentApp(name: "documents", title: "Documents"))
        #expect(DocumentTool.instructions.contains("{{Nom du client}}"))
        #expect(DocumentTool.inks["red"] == TextColor.inks[1])
        #expect(DocumentTool.highlights["yellow"] == .yellow)
        #expect(DocumentTool.fonts["Georgia"] == .georgia)
    }

    @Test func templatesAnnounceTheirFields() throws {
        let guide = try #require(DocumentTool.createLetter.properties["template"]?["description"]?.string)
        #expect(guide.contains("simple (Lettre simple) a pour champs : Votre message."))
        #expect(guide.contains("termination (Résiliation) a pour champs : Entreprise, Nom du destinataire, Rue et numéro, NPA et localité, Nom du contrat, Numéro, Date de résiliation."))
        #expect(!guide.contains("Votre nom"))
    }

    @Test func blockNamesAreShortAndUnique() {
        let first = BlockID(UUID(uuidString: "00000000-0000-4000-8000-AB0000000001")!)
        let twin = BlockID(UUID(uuidString: "11111111-0000-4000-8000-AB0000000002")!)
        let other = BlockID(UUID(uuidString: "00000000-0000-4000-9000-CD0000000001")!)
        let names = BlockNames([first, twin, other])
        #expect(names[other] == "9000cd00")
        #expect(names[first] == "00000000-0000-4000-8000-ab0000000001")
        #expect(names.id(named: "9000CD00") == other)
        #expect(names.id(named: "9000CD00-") == nil)
        #expect(names.id(named: other.uuid.uuidString) == other)
        #expect(names.id(named: names[twin]) == twin)
        #expect(names.id(named: "8000ab00") == nil)
        #expect(names[engine.order[0]] == engine.order[0].uuid.uuidString.lowercased())
    }

    @Test func sampleDocumentsHaveShortNames() {
        for document in [SampleLetter.make(now: Date()), TravelDocument.make(now: Date())] {
            let names = BlockNames(document.liveOrder)
            #expect(document.liveOrder.allSatisfy { names[$0].count == 8 })
        }
    }

    @Test func blocksAreFoundByName() throws {
        let name = names[engine.order[1]]
        let given = try arguments(["blocks": [.string(name)], "text": .string(name)])
        #expect(try given.blocks("blocks", in: names) == [engine.order[1]])
        #expect(try given.block("text", in: names) == engine.order[1])
        #expect(try given.block("style", in: names) == nil)
        #expect(try given.blocks("style", in: names) == nil)
        #expect(problem { _ = try arguments(["text": "zz"]).block("text", in: names) } == "Aucun bloc « zz » dans ce document. Relis-le avec read_document.")
        for wrong: JSONValue in [[], "abc"] {
            #expect(problem { _ = try arguments(["blocks": wrong]).blocks("blocks", in: names) } == "blocks doit être une liste d’identifiants de blocs.")
        }
        #expect(problem { _ = try arguments(["blocks": [1]]).blocks("blocks", in: names) }?.hasPrefix("Aucun bloc «  »") == true)
    }

    @Test func rewritesAreChecked() throws {
        let first = JSONValue.string(names[engine.order[0]])
        func rewrites(_ edits: JSONValue) throws -> [BlockRewrite] {
            try arguments(["edits": edits], for: .replaceBlocks).rewrites("edits", in: names)
        }
        let edits = try rewrites([["block": first, "markdown": "**a**"]])
        #expect(edits.map(\.block) == [engine.order[0]])
        #expect(edits.map(\.markdown) == ["**a**"])
        #expect(problem { _ = try rewrites([]) } == "edits doit être une liste de blocs à réécrire.")
        #expect(problem { _ = try rewrites("a") } == "edits doit être une liste de blocs à réécrire.")
        #expect(problem { _ = try rewrites([["block": first]]) } == "Chaque élément de edits contient block et markdown.")
        #expect(problem { _ = try rewrites([["block": "zz", "markdown": ""]]) }?.hasPrefix("Aucun bloc « zz »") == true)
        #expect(problem { _ = try rewrites([["block": first, "markdown": "a"], ["block": first, "markdown": "b"]]) } == "Un bloc ne peut être réécrit qu’une fois par appel.")
        let long = JSONValue.string(String(repeating: "a", count: AgentArguments.textLimit + 1))
        #expect(problem { _ = try rewrites([["block": first, "markdown": long]]) }?.contains("trop long") == true)
        #expect(problem { _ = try arguments(["markdown": long], for: .insertBlocks).markdown("markdown") } == "markdown est trop long : 500000 caractères au plus.")
        #expect(try arguments([:], for: .createDocument).markdown("markdown") == nil)
        #expect(try arguments(["markdown": "a"], for: .createDocument).markdown("markdown") == "a")
    }

    @Test func fieldsAreTexts() throws {
        #expect(try arguments(["fields": ["Nom": "a", "Numéro": 12]], for: .fillFields).fields("fields") == ["Nom": "a", "Numéro": "12"])
        #expect(try arguments([:], for: .createLetter).fields("fields") == [:])
        #expect(problem { _ = try arguments(["fields": "a"], for: .fillFields).fields("fields") } == "fields doit associer un texte à chaque nom de champ.")
        #expect(problem { _ = try arguments(["fields": ["Nom": true]], for: .fillFields).fields("fields") } == "Le champ « Nom » doit être un texte.")
    }
}
