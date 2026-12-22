import Foundation
import Testing
@testable import DocCore

struct LetterTests {
    let sender = Sender(name: "Claire Monnier", address: "Rue du Lac 12", city: "1400 Yverdon-les-Bains", email: "claire@example.ch", phone: "024 000 00 00")
    let calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        return calendar
    }()
    let day = Date(timeIntervalSince1970: 1_797_940_800)

    func blocks(_ template: LetterTemplate, sender: Sender? = nil) -> [TextBlock] {
        template.letter(sender: sender ?? self.sender, date: day, calendar: calendar).blocks.compactMap(\.textBlock)
    }

    func labels(_ blocks: [TextBlock]) -> [String] {
        blocks.flatMap { block in block.content.placeholders.map { block.content.text(in: $0) } }
    }

    @Test func thereAreExactlyThreeTemplates() {
        #expect(LetterTemplate.allCases.map(\.title) == ["Lettre simple", "Lettre professionnelle", "Résiliation"])
    }

    @Test func theSimpleLetter() {
        let blocks = blocks(.simple)
        #expect(blocks.map(\.content.text) == [
            "Yverdon-les-Bains, le 22 décembre 2026", "Chère Madame, cher Monsieur,", "Votre message", "Avec mes meilleures salutations", "Claire Monnier",
        ])
        #expect(labels(blocks) == ["Votre message"])
    }

    @Test func theProfessionalLetter() {
        let blocks = blocks(.professional)
        #expect(blocks[0].content.text == "Claire Monnier\u{2028}Rue du Lac 12\u{2028}1400 Yverdon-les-Bains\u{2028}claire@example.ch · 024 000 00 00")
        #expect(labels(blocks) == ["Entreprise", "Nom du destinataire", "Rue et numéro", "NPA et localité", "Objet de la lettre", "Votre message"])
        let subject = blocks.first(where: \.isSubject)
        #expect(subject?.content.spans.allSatisfy { $0.style.traits.contains(.bold) } == true)
        #expect(blocks.last?.content.text == "Claire Monnier")
    }

    @Test func theTerminationLetter() {
        let blocks = blocks(.termination)
        let whole = blocks.map(\.content.text).joined(separator: "\n")
        #expect(blocks[1].content.text.hasPrefix("Recommandé\u{2028}Entreprise"))
        #expect(labels(blocks).suffix(3) == ["Nom du contrat", "Numéro", "Date de résiliation"])
        #expect(whole.contains("Numéro de client ou de contrat : "))
        #expect(whole.contains("confirmer par écrit"))
    }

    @Test func theRecipientFacesTheWindowOfTheEnvelope() {
        #expect(abs(LetterLayout.recipientLeft - 334.49) < 0.01)
        #expect(abs(LetterLayout.recipientTop - 141.73) < 0.01)
        for sender in [Sender(), self.sender] {
            for template in [LetterTemplate.professional, .termination] {
                let blocks = blocks(template, sender: sender)
                let lines = Double(blocks[0].content.components(separatedBy: StyledText.lineBreak).count)
                let top = PageFormat.margin + lines * TextKind.body.lineHeight + TextKind.spaceAfter + blocks[1].spaceBefore
                #expect(abs(top - LetterLayout.recipientTop) < 0.01)
                #expect(abs(PageFormat.margin + blocks[1].indent - LetterLayout.recipientLeft) < 0.01)
            }
        }
    }

    @Test func missingDetailsBecomePlaceholders() {
        #expect(labels(blocks(.professional, sender: Sender())).prefix(3) == ["Votre nom", "Votre adresse", "Votre NPA et localité"])
        #expect(labels(blocks(.simple, sender: Sender())) == ["Lieu", "Votre message", "Votre nom"])
        #expect(Sender(name: " Luc ").lines.count == 3)
    }

    @Test func thePlaceComesFromTheTown() {
        #expect(sender.place == "Yverdon-les-Bains")
        #expect(Sender(city: "CH-1003 Lausanne").place == "Lausanne")
        #expect(Sender(city: "La Chaux-de-Fonds").place == "La Chaux-de-Fonds")
        #expect(Sender(city: " ").place.isEmpty)
    }

    @Test func theFirstOfTheMonthIsOrdinal() {
        #expect(Letter.date(Date(timeIntervalSince1970: 1_798_801_200), calendar: calendar) == "le 1er janvier 2027")
    }

    @Test func samplesKeepTheirIdentifiers() {
        let first = TravelDocument.make(now: Date(timeIntervalSince1970: 1))
        let second = TravelDocument.make(now: Date(timeIntervalSince1970: 9))
        #expect(first.blocks == second.blocks)
        #expect(first.id == second.id)
        #expect(first.displayTitle == "Lisbonne en avril")
        #expect(first.contents.contains { $0.tableBlock != nil })
        let letter = SampleLetter.make()
        #expect(letter.id != first.id)
        #expect(letter.displayTitle.hasPrefix("Rénovation"))
        #expect(letter.contents.allSatisfy { $0.textBlock?.content.placeholders.isEmpty == true })
    }
}
