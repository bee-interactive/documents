import AppKit
import DocCore
import PDFKit
import Testing

@MainActor
struct ExportTests {
    static var three: [BlockContent] {
        [.block(.title, "Rapport")] + (0..<34).map { .body("Paragraphe \($0). " + String(repeating: "Une phrase qui tient sa place. ", count: 7)) }
    }

    func pdf(_ harness: EditorHarness) throws -> PDFDocument {
        try #require(DocumentOutput.data(.pdf, for: harness.controller).flatMap(PDFDocument.init(data:)))
    }

    func squeezed(_ text: String) -> String {
        text.filter { !$0.isWhitespace }
    }

    @Test(arguments: PageFormat.allCases)
    func thePaperHasExactlyThePagesOfTheScreen(format: PageFormat) throws {
        let harness = EditorHarness(Self.three, format: format)
        let pdf = try pdf(harness)
        #expect(pdf.pageCount == harness.editor.pages.count)
        #expect(pdf.pageCount >= 3)
        for index in 0..<pdf.pageCount {
            let page = try #require(pdf.page(at: index))
            let screen = (harness.editor.layout.storage.string as NSString).substring(with: harness.editor.layout.characters(onPage: index))
            #expect(squeezed(page.string ?? "") == squeezed(screen) + "\(index + 1)")
            #expect(abs(page.bounds(for: .mediaBox).width - format.size.width) < 0.01)
            #expect(abs(page.bounds(for: .mediaBox).height - format.size.height) < 0.01)
        }
    }

    @Test
    func aSinglePageHasNoNumber() throws {
        let harness = EditorHarness([.body("Une seule page")])
        #expect(try pdf(harness).string?.trimmingCharacters(in: .whitespacesAndNewlines) == "Une seule page")
        #expect(harness.editor.pages[0].number.isHidden)
    }

    func bitmap(_ page: PDFPage) throws -> NSBitmapImageRep {
        let size = page.bounds(for: .mediaBox).size
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let context = try #require(NSGraphicsContext(bitmapImageRep: rep))
        context.cgContext.setFillColor(.white)
        context.cgContext.fill(CGRect(origin: .zero, size: size))
        page.draw(with: .mediaBox, to: context.cgContext)
        context.flushGraphics()
        return rep
    }

    @Test
    func thePaperStaysWhiteInTheDark() throws {
        let harness = EditorHarness([.block(.title, "Titre noir"), .body("Texte"), .table(TableBlock(rowCount: 2, columnCount: 2))])
        let light = try #require(DocumentOutput.data(.pdf, for: harness.controller).flatMap(PDFDocument.init(data:))?.page(at: 0))
        harness.window.appearance = NSAppearance(named: .darkAqua)
        var data: Data?
        NSAppearance(named: .darkAqua)?.performAsCurrentDrawingAppearance {
            data = DocumentOutput.data(.pdf, for: harness.controller)
        }
        let dark = try #require(data.flatMap(PDFDocument.init(data:))?.page(at: 0))
        let first = try bitmap(light), second = try bitmap(dark)
        var darkest = 1.0
        for y in stride(from: 60, to: 200, by: 1) {
            for x in stride(from: 60, to: 400, by: 1) {
                let a = first.colorAt(x: x, y: y)?.brightnessComponent ?? 0
                let b = second.colorAt(x: x, y: y)?.brightnessComponent ?? 1
                #expect(abs(a - b) < 0.02)
                darkest = min(darkest, b)
            }
        }
        #expect(darkest < 0.25)
        #expect((second.colorAt(x: 10, y: 10)?.brightnessComponent ?? 0) > 0.99)
    }

    @Test
    func linksStayClickableInThePDF() throws {
        let harness = EditorHarness([.text(TextBlock(.body, StyledText("notre site", style: InlineStyle(link: "https://interactive.swiss/"))))])
        let page = try #require(try pdf(harness).page(at: 0))
        let link = try #require(page.annotations.first { $0.type == "Link" })
        #expect((link.action as? PDFActionURL)?.url?.absoluteString == "https://interactive.swiss/")
        #expect(link.bounds.minX >= PageFormat.margin - 2)
    }

    @Test
    func aWordFileComesBackIdentical() throws {
        let images = ImageLibrary()
        let picture = images.add(Picture.png(width: 120, height: 60))
        var table = TableBlock(rowCount: 2, columnCount: 2)
        table[CellPosition(row: 0, column: 0)].content = "Date"
        table[CellPosition(row: 1, column: 1)].content = StyledText("Nyon", style: InlineStyle(.italic))
        let contents: [BlockContent] = [
            .block(.title, "Titre"), .block(.subtitle, "Sous-titre"), .block(.heading, "Intertitre"),
            .text(TextBlock(.body, StyledText("gras", style: InlineStyle(.bold)) + " et normal", alignment: .center)),
            .block(.quote, "Citation"), .block(.bullet, "Puce"), .text(TextBlock(.bullet, "Dedans", level: 1)),
            .block(.numbered, "Un"), .block(.numbered, "Deux"),
            .text(TextBlock(.checkbox, "Fait", isChecked: true)), .block(.checkbox, "À faire"),
            .table(table), .image(ImageBlock(image: picture, width: 120, height: 60, name: "Plage")), .divider, .pageBreak, .body("Fin"),
        ]
        let harness = EditorHarness(contents, images: images)
        let data = try #require(DocumentOutput.data(.word, for: harness.controller))
        if let directory = ProcessInfo.processInfo.environment["DOCUMENTS_SNAPSHOTS"] {
            try data.write(to: URL(fileURLWithPath: directory).appending(path: "export.docx"))
        }
        let read = try WordReader.read(data)
        #expect(read.format == .a4)
        #expect(read.contents.map(\.displayText) == contents.map(\.displayText))
        #expect(read.contents.map { $0.textBlock?.kind } == contents.map { $0.textBlock?.kind })
        #expect(read.contents.map { $0.textBlock?.level } == contents.map { $0.textBlock?.level })
        #expect(read.contents[3].textBlock?.content.style(at: 0).traits == .bold)
        #expect(read.contents[3].textBlock?.alignment == .center)
        #expect(read.contents[9].textBlock?.isChecked == true)
        #expect(read.contents[11].tableBlock?[CellPosition(row: 1, column: 1)].content.style(at: 0).traits == .italic)
        let image = try #require(read.contents[12].imageBlock)
        #expect(read.images[image.image] == Picture.png(width: 120, height: 60))
        #expect(abs(image.width - 120) < 1)
    }

    @Test
    func anotherReaderUnderstandsTheWordFile() throws {
        let harness = EditorHarness([.block(.title, "Titre"), .block(.bullet, "Puce"), .body("Le corps du texte")])
        let data = try #require(DocumentOutput.data(.word, for: harness.controller))
        let text = try NSAttributedString(data: data, options: [.documentType: NSAttributedString.DocumentType.officeOpenXML], documentAttributes: nil)
        #expect(text.string.contains("Titre"))
        #expect(text.string.contains("Le corps du texte"))
        #expect(text.string.contains("Puce"))
    }

    @Test
    func markdownIsReadable() throws {
        let harness = EditorHarness([.block(.title, "Titre"), .body("Texte"), .block(.checkbox, "Lait")])
        let text = try String(decoding: #require(DocumentOutput.data(.markdown, for: harness.controller)), as: UTF8.self)
        #expect(text.hasPrefix("# Titre\n\nTexte\n\n- [ ] Lait"))
    }

    @Test
    func fileNamesAreClean() {
        #expect(DocumentOutput.fileName(for: "Offre 3/4 : cuisine", .pdf) == "Offre 3-4 - cuisine.pdf")
        #expect(DocumentOutput.fileName(for: "  ", .word) == "Sans titre.docx")
        #expect(DocumentOutput.fileName(for: "Notes", .markdown) == "Notes.md")
        #expect(OutputRequest.allCases.map(\.format) == ["PDF", "Word", "PDF", "Markdown"])
        #expect(OutputRequest.allCases.map(\.confirmation) == ["Imprimer ainsi", "Exporter ainsi", "Exporter ainsi", "Exporter ainsi"])
        #expect(OutputRequest.allCases.map(\.contentType.preferredFilenameExtension) == ["pdf", "docx", "pdf", "md"])
        #expect(OutputRequest.allCases.allSatisfy { !$0.title.isEmpty })
    }

    @Test
    func printingUsesThePageSize() throws {
        let harness = EditorHarness([.body("Texte")], format: .a5)
        let data = try #require(DocumentOutput.data(.print, for: harness.controller))
        let operation = try #require(PaperRenderer.printOperation(data, format: .a5, title: "Essai"))
        #expect(operation.jobTitle == "Essai")
        #expect(abs(operation.printInfo.paperSize.width - PageFormat.a5.size.width) < 1)
        #expect(operation.printInfo.topMargin == 0)
        #expect(PaperRenderer.printOperation(Data(), format: .a4, title: "") == nil)
    }
}
