import Foundation

public struct Sender: Hashable, Codable, Sendable {
    public var name: String
    public var address: String
    public var city: String
    public var email: String
    public var phone: String

    public init(name: String = "", address: String = "", city: String = "", email: String = "", phone: String = "") {
        self.name = name
        self.address = address
        self.city = city
        self.email = email
        self.phone = phone
    }

    public var place: String {
        let trimmed = city.trimmingCharacters(in: .whitespaces)
        let words = trimmed.split(separator: " ")
        guard let first = words.first else {
            return ""
        }
        let code = first.hasPrefix("CH-") ? first.dropFirst(3) : first
        guard code.allSatisfy(\.isNumber) else {
            return trimmed
        }
        return words.dropFirst().joined(separator: " ")
    }

    public var lines: [StyledText] {
        lines(in: .current)
    }

    public func lines(in language: DocumentLanguage) -> [StyledText] {
        let labels = language == .french ? ["Votre nom", "Votre adresse", "Votre NPA et localité"] : ["Your name", "Your address", "Your postcode and town"]
        func field(_ value: String, _ placeholder: String) -> StyledText {
            let trimmed = value.trimmingCharacters(in: .whitespaces)
            return trimmed.isEmpty ? .placeholder(placeholder) : StyledText(trimmed)
        }
        let contact = [email, phone].map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return [field(name, labels[0]), field(address, labels[1]), field(city, labels[2])]
            + (contact.isEmpty ? [] : [StyledText(contact.joined(separator: " · "))])
    }
}

extension StyledText {
    public static func placeholder(_ label: String, _ traits: InlineTraits = []) -> StyledText {
        StyledText(label, style: InlineStyle(traits.union(.placeholder)))
    }

    public static func + (lhs: StyledText, rhs: StyledText) -> StyledText {
        var result = lhs
        result.append(rhs)
        return result
    }
}
