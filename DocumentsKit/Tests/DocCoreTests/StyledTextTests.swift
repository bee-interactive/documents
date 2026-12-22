import Foundation
import Testing
@testable import DocCore

struct StyledTextTests {
    let sample = StyledText("Bonjour le monde", spans: [StyleSpan(start: 0, length: 7, style: bold)])

    @Test func runsCoverTheWholeText() {
        #expect(sample.runs.map(\.length) == [7, 9])
        #expect(sample.runs.map(\.style) == [bold, .plain])
        #expect(StyledText().runs.isEmpty)
        #expect(sample.style(at: 6) == bold)
        #expect(sample.style(at: 7) == .plain)
    }

    @Test func overlappingAndTouchingSpansAreNormalized() {
        let text = StyledText("abcdef", spans: [
            StyleSpan(start: 2, length: 2, style: bold),
            StyleSpan(start: 0, length: 3, style: bold),
            StyleSpan(start: 5, length: 40, style: InlineStyle(.italic)),
            StyleSpan(start: 4, length: 1, style: .plain),
        ])
        #expect(text.spans == [StyleSpan(start: 0, length: 4, style: bold), StyleSpan(start: 5, length: 1, style: InlineStyle(.italic))])
    }

    @Test func slicingAndReplacingKeepStyles() {
        #expect(sample.slice(3..<10) == StyledText("jour le", spans: [StyleSpan(start: 0, length: 4, style: bold)]))
        var text = sample
        text.replace(7..<10, with: StyledText(" à toi,", style: InlineStyle(.italic)))
        #expect(text.text == "Bonjour à toi, monde")
        #expect(text.runs.map(\.style) == [bold, InlineStyle(.italic), .plain])
        text.replace(900..<1_000, with: "!")
        #expect(text.text.hasSuffix("monde!"))
    }

    @Test func restylingOnlyTouchesTheRange() {
        var text = sample
        text.restyle(3..<10) { $0.traits.insert(.underline) }
        #expect(text.runs.map(\.style.traits) == [.bold, [.bold, .underline], .underline, []])
        text.restyle(0..<text.count) { $0 = .plain }
        #expect(text.spans.isEmpty)
        text.restyle(4..<4) { $0 = bold }
        #expect(text.spans.isEmpty)
    }

    @Test func placeholdersCanBeRemoved() {
        let text = "Contrat " + StyledText.placeholder("Numéro") + " du " + .placeholder("Date", .bold)
        #expect(text.placeholders == [8..<14, 18..<22])
        #expect(text.withoutPlaceholders.text == "Contrat  du ")
        #expect(text.style(at: 19).withoutPlaceholder == bold)
    }

    @Test func aFieldOpeningALineTakesItsCommaAway() {
        let date = StyledText.placeholder("Lieu") + ", le 22 décembre"
        #expect(date.omissions == [0..<6])
        #expect(date.withoutPlaceholders.text == "le 22 décembre")
        #expect(date.markingOmissions.placeholders == [0..<6])
        #expect(date.markingOmissions.text == date.text)
        let street: StyledText = .placeholder("Rue") + ", 3, "
        let place: StyledText = .placeholder("Lieu") + ", fin"
        let lines = StyledText("Vevey" + StyledText.lineBreak) + street + place
        #expect(lines.withoutPlaceholders.text == "Vevey\u{2028}3, , fin")
        #expect(StyledText.placeholder("Lieu").omissions == [0..<4])
    }

    @Test func splittingAndJoiningAreInverse() {
        let text = StyledText("un\u{2028}deux\u{2028}", spans: [StyleSpan(start: 1, length: 4, style: bold)])
        let parts = text.components(separatedBy: StyledText.lineBreak)
        #expect(parts.map(\.text) == ["un", "deux", ""])
        #expect(StyledText.joined(parts, separator: StyledText.lineBreak).text == text.text)
        #expect(StyledText("a  ").trimmingTrailing().text == "a")
        #expect(StyledText("   ").trimmingTrailing().isEmpty)
    }

    @Test func codingRoundTrips() throws {
        let style = InlineStyle([.bold, .placeholder], color: .blue, highlight: .yellow, link: "https://example.ch")
        for text in [sample, "", StyledText("é👩‍👧", style: style)] {
            let data = try JSONEncoder().encode(text)
            #expect(try JSONDecoder().decode(StyledText.self, from: data) == text)
        }
        #expect(try String(decoding: JSONEncoder().encode(StyledText("a")), as: UTF8.self) == "{\"t\":\"a\"}")
    }
}
