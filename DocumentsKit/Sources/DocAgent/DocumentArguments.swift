import AgentKit
import DocCore

public struct BlockRewrite: Sendable {
    public let block: BlockID
    public let markdown: String
}

extension AgentArguments {
    public static let textLimit = 500_000

    public func markdown(_ name: String) throws(AgentProblem) -> String? {
        guard let text = try string(name) else {
            return nil
        }
        guard text.utf16.count <= Self.textLimit else {
            throw AgentProblem("\(name) est trop long : \(Self.textLimit) caractères au plus.")
        }
        return text
    }

    public func block(_ name: String, in names: BlockNames) throws(AgentProblem) -> BlockID? {
        guard let text = try string(name) else {
            return nil
        }
        return try Self.block(text, in: names)
    }

    public func blocks(_ name: String, in names: BlockNames) throws(AgentProblem) -> [BlockID]? {
        guard let value = values[name], value != .null else {
            return nil
        }
        guard let texts = value.array?.map(\.string), !texts.isEmpty else {
            throw AgentProblem("\(name) doit être une liste d’identifiants de blocs.")
        }
        var blocks: [BlockID] = []
        for text in texts {
            blocks.append(try Self.block(text ?? "", in: names))
        }
        return blocks
    }

    public func rewrites(_ name: String, in names: BlockNames) throws(AgentProblem) -> [BlockRewrite] {
        var rewrites: [BlockRewrite] = []
        for edit in values[name]?.array ?? [] {
            guard let block = edit["block"]?.string, let markdown = edit["markdown"]?.string else {
                throw AgentProblem("Chaque élément de \(name) contient block et markdown.")
            }
            guard markdown.utf16.count <= Self.textLimit else {
                throw AgentProblem("markdown est trop long : \(Self.textLimit) caractères au plus.")
            }
            rewrites.append(BlockRewrite(block: try Self.block(block, in: names), markdown: markdown))
        }
        guard !rewrites.isEmpty else {
            throw AgentProblem("\(name) doit être une liste de blocs à réécrire.")
        }
        guard Set(rewrites.map(\.block)).count == rewrites.count else {
            throw AgentProblem("Un bloc ne peut être réécrit qu’une fois par appel.")
        }
        return rewrites
    }

    public func fields(_ name: String) throws(AgentProblem) -> [String: String] {
        guard let value = values[name], value != .null else {
            return [:]
        }
        guard let object = value.object else {
            throw AgentProblem("\(name) doit associer un texte à chaque nom de champ.")
        }
        var fields: [String: String] = [:]
        for (label, value) in object {
            switch value {
            case let .string(text): fields[label] = text
            case let .number(number): fields[label] = number.description
            default: throw AgentProblem("Le champ « \(label) » doit être un texte.")
            }
        }
        return fields
    }

    static func block(_ text: String, in names: BlockNames) throws(AgentProblem) -> BlockID {
        guard let id = names.id(named: text) else {
            throw AgentProblem("Aucun bloc « \(text) » dans ce document. Relis-le avec read_document.")
        }
        return id
    }
}
