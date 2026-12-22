import AppKit
import DocCore
import DocStore
import Testing

@MainActor
struct ImportTests {
    let folder: Folder

    init() throws {
        folder = try Folder()
    }

    @Test
    func markdownBecomesADocument() throws {
        let library = folder.library()
        let url = try folder.write("# Recette\n\nDe la **farine**.\n\n- [x] Beurre\n- [ ] Sucre\n\n1. Mélanger\n", "recette.md")
        let controller = try #require(library.importFile(at: url))
        #expect(controller.title == "Recette")
        #expect(controller.engine.contents.map { $0.textBlock?.kind } == [.title, .body, .checkbox, .checkbox, .numbered])
        #expect(controller.engine.content(at: 1).textBlock?.content.style(at: 6).traits == .bold)
        #expect(library.selected === controller)
        #expect(library.notice == nil)
    }

    @Test
    func plainTextIsReadInAnyEncoding() throws {
        let library = folder.library()
        let url = try folder.write(#require("Été à Nyon\r\nDeuxième ligne".data(using: .windowsCP1252)), "note.txt")
        let controller = try #require(library.importFile(at: url))
        #expect(controller.engine.contents.map(\.displayText) == ["Été à Nyon", "Deuxième ligne"])
    }

    @Test
    func richTextKeepsItsStyles() throws {
        let library = folder.library()
        let source = NSMutableAttributedString(string: "Un mot gras dans la phrase", attributes: [.font: NSFont(name: "Helvetica", size: 12)!])
        source.addAttribute(.font, value: NSFont(name: "Helvetica-Bold", size: 12)!, range: NSRange(location: 7, length: 4))
        let url = try folder.write(#require(source.rtf(from: NSRange(location: 0, length: source.length))), "note.rtf")
        let controller = try #require(library.importFile(at: url))
        #expect(controller.engine.content(at: 0).textBlock?.content.style(at: 8).traits == .bold)
        #expect(controller.engine.content(at: 0).textBlock?.content.style(at: 2) == .plain)
    }

    @Test
    func aWordFileBringsItsImagesAndFormat() async throws {
        let images = ImageLibrary()
        let picture = images.add(Picture.png())
        let harness = EditorHarness([.block(.title, "Voyage"), .image(ImageBlock(image: picture, width: 80, height: 40))], format: .a5, images: images)
        harness.controller.setFont(.georgia)
        let url = try folder.write(#require(DocumentOutput.data(.word, for: harness.controller)), "voyage.docx")
        let library = folder.library()
        let controller = try #require(library.importFile(at: url))
        #expect(controller.format == .a5)
        #expect(controller.font == .georgia)
        let block = try #require(controller.engine.content(at: 1).imageBlock)
        #expect(block.image != picture)
        #expect(folder.images.data(for: block.image) == Picture.png())
        await library.flush()
        #expect(folder.library().selected?.document == controller.document)
    }

    @Test
    func unreadableFilesAreExplained() throws {
        let library = folder.library()
        #expect(library.importFile(at: try folder.write("", "vide.txt")) == nil)
        #expect(library.notice == "Fichier vide")
        #expect(library.importFile(at: try folder.write("\n\n", "blanc.txt")) == nil)
        #expect(library.notice == "Fichier vide")
        for name in ["faux.docx", "faux.rtf"] {
            library.notice = nil
            #expect(library.importFile(at: try folder.write("rien à voir", name)) == nil)
            #expect(library.notice == "Fichier illisible")
        }
        library.notice = nil
        #expect(library.importFile(at: folder.url.appending(path: "absent.txt")) == nil)
        #expect(library.notice == "Fichier illisible")
        #expect(library.documents.count == 2)
    }

    @Test
    func onlyKnownFilesAreOpened() throws {
        let library = folder.library()
        let text = try folder.write("Bonjour", "a.TXT")
        let picture = try folder.write(Picture.png(), "b.png")
        #expect(FileImport.open([picture, text], in: library))
        #expect(library.documents.count == 3)
        #expect(!FileImport.open([picture], in: library))
        #expect(["docx", "rtf", "txt", "md", "markdown", "text"].allSatisfy { FileImport.accepts(URL(fileURLWithPath: "/a.\($0)")) })
    }

    @Test
    func brokenImagesLeaveATrace() {
        let id = ImageID()
        let imported = ImportedDocument(contents: [.image(ImageBlock(image: id, width: 10, height: 10, name: "Schéma")), .image(ImageBlock(image: id, width: 10, height: 10))], images: [id: Data("non".utf8)])
        let adopted = ImageLibrary().adopt(imported, in: .a4)
        #expect(adopted.map(\.displayText) == ["Schéma", "Image illisible"])
    }

    @Test
    func largePhotosAreReduced() throws {
        let large = Picture.png(width: 3_000, height: 1_500)
        let normalized = try #require(ImageLibrary.normalized(large))
        let rep = try #require(NSBitmapImageRep(data: normalized.data))
        #expect(rep.pixelsWide == ImageLibrary.maximumPixels)
        #expect(rep.pixelsHigh == ImageLibrary.maximumPixels / 2)
        #expect(ImageKind(normalized.data) == .jpeg)
        let transparent = try #require(ImageLibrary.normalized(Picture.png(width: 3_000, height: 1_500, alpha: true)))
        #expect(ImageKind(transparent.data) == .png)
        #expect(ImageLibrary.normalized(Data("non".utf8)) == nil)
        let block = try #require(ImageLibrary().block(for: large, name: "Photo", in: .a4))
        #expect(block.width <= PageFormat.a4.contentWidth + 0.01)
        #expect(ImageLibrary().block(for: Data(), name: "", in: .a4) == nil)
    }

    @Test
    func sharedImagesAreAdoptedOnce() {
        let id = ImageID()
        let imported = ImportedDocument(contents: [.image(ImageBlock(image: id, width: 10, height: 10)), .image(ImageBlock(image: id, width: 10, height: 10))], images: [id: Picture.png()])
        let adopted = ImageLibrary().adopt(imported, in: .a4).compactMap(\.imageBlock?.image)
        #expect(adopted.count == 2)
        #expect(Set(adopted).count == 1)
        #expect(adopted[0] != id)
    }
}
