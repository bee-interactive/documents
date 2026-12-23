import Foundation
import Testing
@testable import DocCore

struct LanguageTests {
    static let calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Zurich")!
        return calendar
    }()

    func date(_ month: Int, _ day: Int) throws -> Date {
        try #require(Self.calendar.date(from: DateComponents(year: 2027, month: month, day: day)))
    }

    @Test func theLanguageFollowsTheApp() {
        #expect(DocumentLanguage(available: ["fr", "en"], preferred: ["en"]) == .english)
        #expect(DocumentLanguage(available: ["fr", "en"], preferred: ["fr"]) == .french)
        #expect(DocumentLanguage(available: ["fr", "en"], preferred: []) == .french)
        #expect(DocumentLanguage(available: ["en"], preferred: ["en"]) == .french)
    }

    @Test func englishDatesHaveNoArticle() throws {
        #expect(try Letter.date(date(1, 1), calendar: Self.calendar, language: .english) == "1 January 2027")
        #expect(try Letter.date(date(12, 24), calendar: Self.calendar, language: .english) == "24 December 2027")
    }

    @Test func englishLettersKeepTheSameShape() throws {
        #expect(LetterTemplate.allCases.map { $0.title(in: .english) } == ["Simple Letter", "Business Letter", "Contract Termination"])
        for template in LetterTemplate.allCases {
            let english = try template.letter(sender: Sender(), date: date(1, 12), calendar: Self.calendar, language: .english).blocks
            let french = try template.letter(sender: Sender(), date: date(1, 12), calendar: Self.calendar, language: .french).blocks
            #expect(english.count == french.count)
            #expect(engine(english).placeholders.count == engine(french).placeholders.count)
        }
    }

    @Test func englishLettersAskForTheSender() throws {
        let letter = try LetterTemplate.termination.letter(sender: Sender(city: "1400 Yverdon-les-Bains"), date: date(1, 12), calendar: Self.calendar, language: .english)
        #expect(letter.sender.map(\.text) == ["Your name", "Your address", "1400 Yverdon-les-Bains"])
        #expect(letter.placeAndDate.text == "Yverdon-les-Bains, 12 January 2027")
        #expect(letter.subject?.text == "Termination of contract Contract name")
    }

    @Test func samplesExistInBothLanguages() {
        for (french, english) in [(TravelDocument.make(language: .french), TravelDocument.make(language: .english)), (SampleLetter.make(language: .french), SampleLetter.make(language: .english))] {
            #expect(french.id != english.id)
            #expect(french.contents.map { $0.textBlock?.kind } == english.contents.map { $0.textBlock?.kind })
            #expect(french.contents.first != nil)
        }
        #expect(TravelDocument.make(language: .english).contents.first?.displayText == "Lisbon in April")
        #expect(TravelDocument.id == TravelDocument.make(language: .current).id)
        #expect(SampleLetter.id == SampleLetter.make(language: .current).id)
    }

    @Test func englishQuotesAreCurly() {
        #expect(Typography.applied(to: "\"It's 'fine'\"", language: .english).text == "“It’s ‘fine’”")
        #expect(Typography.replacement(for: "\"", after: "(", language: .english) == "“")
        #expect(Typography.replacement(for: "\"", after: "t", language: .english) == "”")
    }

    @Test func frenchQuotesOpenAfterAnElision() {
        #expect(Typography.applied(to: "l'\"été\"", language: .french).text == "l’«\u{A0}été\u{A0}»")
    }
}
