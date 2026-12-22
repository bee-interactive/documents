import Foundation

public enum LetterLayout {
    public static let recipientLeft = Millimeters.points(118)
    public static let recipientTop = Millimeters.points(50)

    static let indent = recipientLeft - PageFormat.margin

    static func recipientSpace(below lines: Int) -> Double {
        let sender = Double(lines) * TextKind.body.lineHeight + TextKind.spaceAfter
        return max(recipientTop - PageFormat.margin - sender, 0)
    }
}

public struct Letter: Sendable {
    public var sender: [StyledText]
    public var recipient: [StyledText]
    public var placeAndDate: StyledText
    public var subject: StyledText?
    public var reference: StyledText?
    public var salutation: StyledText
    public var body: [StyledText]
    public var closing: StyledText
    public var signature: StyledText

    public init(
        sender: [StyledText] = [],
        recipient: [StyledText] = [],
        placeAndDate: StyledText,
        subject: StyledText? = nil,
        reference: StyledText? = nil,
        salutation: StyledText,
        body: [StyledText],
        closing: StyledText,
        signature: StyledText
    ) {
        self.sender = sender
        self.recipient = recipient
        self.placeAndDate = placeAndDate
        self.subject = subject
        self.reference = reference
        self.salutation = salutation
        self.body = body
        self.closing = closing
        self.signature = signature
    }

    public var blocks: [BlockContent] {
        let indent = LetterLayout.indent
        var blocks: [TextBlock] = []
        if !sender.isEmpty {
            blocks.append(TextBlock(.body, .joined(sender, separator: StyledText.lineBreak)))
        }
        if !recipient.isEmpty {
            let space = LetterLayout.recipientSpace(below: sender.count)
            blocks.append(TextBlock(.body, .joined(recipient, separator: StyledText.lineBreak), indent: indent, spaceBefore: space))
        }
        blocks.append(TextBlock(.body, placeAndDate, alignment: .right, spaceBefore: blocks.isEmpty ? 0 : 30))
        if var subject {
            subject.restyle(0..<subject.count) { $0.traits.insert(.bold) }
            blocks.append(TextBlock(.body, subject, spaceBefore: 24, isSubject: true))
        }
        if let reference {
            blocks.append(TextBlock(.body, reference))
        }
        blocks.append(TextBlock(.body, salutation, spaceBefore: 18))
        blocks += body.map { TextBlock(.body, $0, spaceBefore: 3) }
        blocks.append(TextBlock(.body, closing, spaceBefore: 3))
        blocks.append(TextBlock(.body, signature, indent: indent, spaceBefore: 48))
        return blocks.map(BlockContent.text)
    }

    public static func date(_ date: Date, calendar: Calendar = .current) -> String {
        let months = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]
        let parts = calendar.dateComponents([.day, .month, .year], from: date)
        let day = parts.day == 1 ? "1er" : "\(parts.day ?? 1)"
        return "le \(day) \(months[(parts.month ?? 1) - 1]) \(parts.year ?? 0)"
    }
}

public enum LetterTemplate: String, CaseIterable, Sendable {
    case simple
    case professional
    case termination

    public var title: String {
        switch self {
        case .simple: "Lettre simple"
        case .professional: "Lettre professionnelle"
        case .termination: "Résiliation"
        }
    }

    public func letter(sender: Sender, date: Date = Date(), calendar: Calendar = .current) -> Letter {
        let place = sender.place
        let placeAndDate = (place.isEmpty ? .placeholder("Lieu") : StyledText(place)) + StyledText(", " + Letter.date(date, calendar: calendar))
        let signature = sender.lines[0]
        switch self {
        case .simple:
            return Letter(
                placeAndDate: placeAndDate,
                salutation: "Chère Madame, cher Monsieur,",
                body: [.placeholder("Votre message")],
                closing: "Avec mes meilleures salutations",
                signature: signature
            )
        case .professional:
            return Letter(
                sender: sender.lines,
                recipient: Self.recipient,
                placeAndDate: placeAndDate,
                subject: .placeholder("Objet de la lettre"),
                salutation: "Madame, Monsieur,",
                body: [.placeholder("Votre message")],
                closing: "Je vous prie d’agréer, Madame, Monsieur, mes salutations distinguées.",
                signature: signature
            )
        case .termination:
            return Letter(
                sender: sender.lines,
                recipient: [StyledText("Recommandé", style: InlineStyle(.bold))] + Self.recipient,
                placeAndDate: placeAndDate,
                subject: "Résiliation du contrat " + .placeholder("Nom du contrat"),
                reference: "Numéro de client ou de contrat : " + .placeholder("Numéro"),
                salutation: "Madame, Monsieur,",
                body: [
                    "Par la présente, je résilie le contrat mentionné ci-dessus avec effet au " + .placeholder("Date de résiliation") + ".",
                    "Si cette date ne peut pas être retenue, je vous prie de considérer cette résiliation comme valable pour la prochaine échéance possible.",
                    "Je vous remercie de me confirmer par écrit la réception de cette lettre ainsi que la date de fin du contrat.",
                ],
                closing: "Je vous prie d’agréer, Madame, Monsieur, mes salutations distinguées.",
                signature: signature
            )
        }
    }

    static let recipient: [StyledText] = [
        .placeholder("Entreprise"),
        .placeholder("Nom du destinataire"),
        .placeholder("Rue et numéro"),
        .placeholder("NPA et localité"),
    ]
}
