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

    public static func date(_ date: Date, calendar: Calendar = .current, language: DocumentLanguage = .current) -> String {
        let months = ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"]
        let englishMonths = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
        let parts = calendar.dateComponents([.day, .month, .year], from: date)
        let month = (parts.month ?? 1) - 1
        guard language == .french else {
            return "\(parts.day ?? 1) \(englishMonths[month]) \(parts.year ?? 0)"
        }
        let day = parts.day == 1 ? "1er" : "\(parts.day ?? 1)"
        return "le \(day) \(months[month]) \(parts.year ?? 0)"
    }
}

public enum LetterTemplate: String, CaseIterable, Sendable {
    case simple
    case professional
    case termination

    public var title: String {
        title(in: .current)
    }

    public func title(in language: DocumentLanguage) -> String {
        LetterWording.words(in: language).titles[self] ?? rawValue
    }

    public func letter(sender: Sender, date: Date = Date(), calendar: Calendar = .current, language: DocumentLanguage = .current) -> Letter {
        let words = LetterWording.words(in: language)
        let lines = sender.lines(in: language)
        let recipient = words.recipient.map { StyledText.placeholder($0) }
        let place = sender.place
        let placeAndDate = (place.isEmpty ? .placeholder(words.place) : StyledText(place)) + StyledText(", " + Letter.date(date, calendar: calendar, language: language))
        let signature = lines[0]
        switch self {
        case .simple:
            return Letter(
                placeAndDate: placeAndDate,
                salutation: StyledText(words.greeting),
                body: [.placeholder(words.message)],
                closing: StyledText(words.regards),
                signature: signature
            )
        case .professional:
            return Letter(
                sender: lines,
                recipient: recipient,
                placeAndDate: placeAndDate,
                subject: .placeholder(words.subject),
                salutation: StyledText(words.salutation),
                body: [.placeholder(words.message)],
                closing: StyledText(words.closing),
                signature: signature
            )
        case .termination:
            return Letter(
                sender: lines,
                recipient: [StyledText(words.registered, style: InlineStyle(.bold))] + recipient,
                placeAndDate: placeAndDate,
                subject: StyledText(words.termination) + .placeholder(words.contract),
                reference: StyledText(words.reference) + .placeholder(words.number),
                salutation: StyledText(words.salutation),
                body: [
                    StyledText(words.notice) + .placeholder(words.terminationDate) + ".",
                    StyledText(words.alternative),
                    StyledText(words.confirmation),
                ],
                closing: StyledText(words.closing),
                signature: signature
            )
        }
    }
}
