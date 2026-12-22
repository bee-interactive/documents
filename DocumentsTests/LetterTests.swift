import AppKit
import DocCore
import PDFKit
import Testing

@MainActor
struct LetterTests {
    static let sender = Sender(name: "Camille Rochat", address: "Rue du Lac 14", city: "1400 Yverdon-les-Bains", email: "camille@example.ch", phone: "024 555 00 00")
    static let date = Date(timeIntervalSince1970: 1_798_000_000)

    func harness(_ template: LetterTemplate, sender: Sender = Sender()) -> EditorHarness {
        EditorHarness(template.letter(sender: sender, date: Self.date).blocks)
    }

    @Test
    func clickingAFieldSelectsItAndTypingReplacesIt() throws {
        let harness = harness(.professional)
        let field = try #require(harness.controller.engine.placeholders.dropFirst(3).first)
        harness.click(field.start.block, field.start.offset + 3)
        #expect(harness.selection == field)
        harness.type("Gar")
        let content = try #require(harness.controller.engine.content(at: field.start.block).textBlock?.content)
        #expect(content.text.contains("Gar"))
        #expect(!content.style(at: field.start.offset).isPlaceholder)
        #expect(harness.controller.engine.placeholders.contains(field) == false)
        #expect(harness.mismatch == nil)
    }

    @Test
    func tabWalksThroughTheFields() {
        let harness = harness(.termination)
        let fields = harness.controller.engine.placeholders
        #expect(fields.count > 5)
        harness.controller.select(fields[0])
        for field in fields.dropFirst() {
            harness.view.insertTab(nil)
            #expect(harness.selection == field)
        }
        harness.view.insertTab(nil)
        #expect(harness.selection == fields[0])
        harness.view.insertBacktab(nil)
        #expect(harness.selection == fields[fields.count - 1])
    }

    @Test
    func aLetterCanBeFilledWithTheKeyboardAlone() throws {
        let harness = harness(.professional, sender: Self.sender)
        _ = harness.controller.selectPlaceholder()
        for text in ["Garage du Pont", "Léo Favre", "Quai 3", "1003 Lausanne", "Révision annuelle", "Bonjour."] {
            harness.type(text)
            harness.view.insertTab(nil)
        }
        #expect(harness.controller.engine.placeholders.isEmpty)
        #expect(harness.controller.title == "Révision annuelle")
        #expect(harness.texts.contains { $0.contains("Garage du Pont") && $0.contains("1003 Lausanne") })
        #expect(harness.texts.contains { $0.hasPrefix("Yverdon-les-Bains, le ") })
        #expect(harness.controller.pageCount == 1)
        #expect(harness.mismatch == nil)
    }

    @Test(arguments: LetterTemplate.allCases)
    func emptyFieldsAreNeverPrinted(template: LetterTemplate) throws {
        let harness = harness(template)
        let labels = harness.controller.engine.placeholders.map { range in
            (harness.text(range.start.block) as NSString).substring(with: NSRange(location: range.start.offset, length: range.end.offset - range.start.offset))
        }
        let pdf = try #require(DocumentOutput.data(.pdf, for: harness.controller).flatMap(PDFDocument.init(data:)))
        #expect(pdf.pageCount == 1)
        let word = try #require(DocumentOutput.data(.word, for: harness.controller))
        let read = try WordReader.read(word).contents.map(\.displayText).joined(separator: "\n")
        let markdown = try String(decoding: #require(DocumentOutput.data(.markdown, for: harness.controller)), as: UTF8.self)
        for label in labels where label.count > 6 {
            #expect(!(pdf.string ?? "").contains(label))
            #expect(!read.contains(label))
            #expect(!markdown.contains(label))
        }
        #expect(pdf.string?.contains("salutations") == true)
        #expect(pdf.string?.contains(", le ") == false)
    }

    @Test
    func theAppWarnsBeforeAnIncompleteLetterGoesOut() throws {
        let library = Library.testing()
        let letter = library.create(.simple, sender: Sender(), now: Self.date)
        #expect(letter.selection == letter.engine.placeholders[0])
        library.output(.pdf, of: letter)
        let warning = try #require(library.warning)
        #expect(warning.controller === letter)
        #expect(warning.request == .pdf)
        #expect(warning.count == letter.engine.placeholders.count)
        letter.select(DocumentRange(DocumentPosition(block: 0, offset: 0)))
        library.completeWarning()
        #expect(library.warning == nil)
        #expect(letter.selection == letter.engine.placeholders[0])
    }

    @Test
    func aBlankDocumentTurnsIntoALetter() {
        let harness = EditorHarness()
        harness.controller.fill(with: LetterTemplate.simple.letter(sender: Self.sender, date: Self.date))
        #expect(harness.selection == harness.controller.engine.placeholders[0])
        #expect(harness.texts.first?.hasPrefix("Yverdon-les-Bains") == true)
        #expect(harness.mismatch == nil)
        harness.undo()
        #expect(harness.controller.isBlank)
        #expect(harness.mismatch == nil)
    }

    @Test
    func theAddressSitsBehindAWindowEnvelope() throws {
        let harness = harness(.professional, sender: Self.sender)
        let field = try #require(harness.controller.engine.placeholders.first)
        let frame = harness.editor.layout.frame(of: NSRange(location: harness.editor.layout.location(of: field.start), length: 1))
        let left = (PageFormat.margin + frame.rect.minX) / 72 * 25.4
        let top = (PageFormat.margin + frame.rect.minY) / 72 * 25.4
        #expect(abs(left - 118) < 0.5)
        #expect(abs(top - 50) < 2.5)
    }
}
