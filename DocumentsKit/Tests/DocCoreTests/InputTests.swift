import Testing
@testable import DocCore

struct InputTests {
    @Test(arguments: [
        ("# ", TextKind.title), ("## ", .subtitle), ("### ", .heading), ("- ", .bullet),
        ("1. ", .numbered), ("[] ", .checkbox), ("> ", .quote),
    ])
    func charactersAtTheStartOfALineChangeItsKind(typed: String, kind: TextKind) throws {
        let block = TextBlock(.body, StyledText(typed + "suite"))
        let match = try #require(InputShortcut.match(block, typed: " ", caret: typed.count))
        #expect(match.shortcut == .kind(kind))
        let engine = engine([.text(block)])
        #expect(engine.apply(match.shortcut, length: match.length, at: 0) == at(0, 0))
        #expect(engine.contents == [text("suite", kind)])
    }

    @Test func otherTextIsLeftAlone() {
        #expect(InputShortcut.match(TextBlock(.body, "a- "), typed: " ", caret: 3) == nil)
        #expect(InputShortcut.match(TextBlock(.title, "- "), typed: " ", caret: 2) == nil)
        #expect(InputShortcut.match(TextBlock(.bullet, "- "), typed: " ", caret: 2)?.shortcut == .kind(.bullet))
        #expect(InputShortcut.match(TextBlock(.bullet, "[] "), typed: " ", caret: 3)?.shortcut == .kind(.checkbox))
        #expect(InputShortcut.match(TextBlock(.body, "- "), typed: "x", caret: 2) == nil)
        #expect(InputShortcut.match(TextBlock(.body, StyledText("- ", style: bold)), typed: " ", caret: 2) == nil)
        #expect(InputShortcut.match(TextBlock(.body, "- "), typed: " ", caret: 9) == nil)
    }

    @Test func threeDashesDrawADivider() throws {
        let match = try #require(InputShortcut.match(TextBlock(.body, "---"), typed: "-", caret: 3))
        #expect(match.shortcut == .divider)
        #expect(InputShortcut.match(TextBlock(.body, "---x"), typed: "-", caret: 3) == nil)
        let engine = engine([text("---")])
        #expect(engine.apply(.divider, length: 3, at: 0) == at(1, 0))
        #expect(engine.contents == [.divider, text("")])
        #expect(engine.apply(.divider, length: 0, at: 0) == at(0, 0))
        let followed = DocCoreTests.engine([text("---"), text("suite")])
        followed.apply(.divider, length: 3, at: 0)
        #expect(followed.contents == [.divider, text("suite")])
    }

    @Test func objectsLandOnTheirOwnLine() {
        let table = BlockContent.table(TableBlock(rowCount: 1, columnCount: 1))
        let empty = engine([text("")])
        #expect(empty.insertObject(table, at: at(0, 0)) == at(0, 0))
        #expect(empty.contents == [table, text("")])
        let middle = engine([text("abcd")])
        #expect(middle.insertObject(.pageBreak, at: at(0, 2)) == at(2, 0))
        #expect(middle.contents == [text("ab"), .pageBreak, text("cd")])
        let start = engine([text("abcd")])
        #expect(start.insertObject(.divider, at: at(0, 0)) == at(1, 0))
        #expect(start.contents == [.divider, text("abcd")])
        let end = engine([text("ab"), .divider])
        end.insertObject(.pageBreak, at: at(0, 2))
        #expect(end.contents == [text("ab"), .pageBreak, text(""), .divider])
        end.insertObject(.divider, at: at(3, 0))
        #expect(end.contents.suffix(3) == [.divider, .divider, text("")])
    }

    @Test func quotesFollowTheText() {
        #expect(Typography.replacement(for: "\"", after: nil) == "«\u{A0}")
        #expect(Typography.replacement(for: "\"", after: " ") == "«\u{A0}")
        #expect(Typography.replacement(for: "\"", after: "’") == "«\u{A0}")
        #expect(Typography.replacement(for: "\"", after: "t") == "\u{A0}»")
        #expect(Typography.replacement(for: "'", after: "l") == "’")
        #expect(Typography.replacement(for: "a", after: "l") == nil)
    }

    @Test func numbersRestartAndNest() {
        let blocks: [BlockContent] = [
            text("a", .numbered), .text(TextBlock(.numbered, "b", level: 1)), .text(TextBlock(.numbered, "c", level: 1)), text("d", .numbered),
            text("x"), text("e", .numbered), text("•", .bullet), .text(TextBlock(.numbered, "f", start: 7)), text("g", .numbered), .divider,
        ]
        #expect(Numbering.numbers(for: blocks) == [1, 1, 2, 2, nil, 1, nil, 7, 8, nil])
        let explicit: [BlockContent] = [.text(TextBlock(.numbered, "a", start: 1)), .text(TextBlock(.numbered, "b", start: 2)), .text(TextBlock(.numbered, "c", start: 5)), text("x")]
        #expect(Numbering.simplified(explicit).map { $0.textBlock?.start } == [nil, nil, 5, nil])
        #expect(Numbering.label(3, level: 0) == "3.")
        #expect(Numbering.label(28, level: 1) == "ab.")
        #expect(Numbering.label(1_994, level: 2) == "mcmxciv.")
        #expect(Numbering.label(0, level: 2) == "0.")
        #expect(Numbering.label(4, level: 3) == "4.")
    }

    @Test func searchIgnoresCaseAndAccents() {
        let engine = engine([text("Été à Genève"), .table(TableBlock(rows: [[TableCell("été")]])), .divider, text("l’ete")])
        #expect(engine.matches("ETE").count == 3)
        #expect(engine.matches("geneve") == [DocumentRange(block: 0, 6..<12)])
        #expect(engine.matches("").isEmpty)
        #expect("Élève".searchable == "eleve")
        #expect("Un, deux  trois !".wordCount == 3)
    }

    @Test func placeholdersAreFoundInOrder() {
        let cell = TableCell("a " + .placeholder("Prix"))
        let engine = engine([text(.placeholder("Nom") + " et " + .placeholder("Lieu")), .divider, .table(TableBlock(rows: [[TableCell("x"), cell]]))])
        #expect(engine.placeholders == [DocumentRange(block: 0, 0..<3), DocumentRange(block: 0, 7..<11), DocumentRange(block: 2, 4..<8)])
    }
}

struct TypographyTests {
    @Test
    func aWholeTextIsConverted() {
        let text = "\"L'été\" " + StyledText("l'an", style: InlineStyle(.bold)) + StyledText.placeholder("l'id")
        let converted = Typography.applied(to: text)
        #expect(converted.text == "«\u{A0}L’été\u{A0}» l’anl'id")
        #expect(converted.runs.map(\.style.traits) == [[], .bold, .placeholder])
        #expect(Typography.applied(to: "") == "")
    }
}
