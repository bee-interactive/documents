import AppKit
import DocCore

extension DocumentController {
    static let pasteboardType = NSPasteboard.PasteboardType("swiss.interactive.documents.blocks")
    static let imageTypes: [NSPasteboard.PasteboardType] = [.png, .tiff, NSPasteboard.PasteboardType("public.jpeg"), NSPasteboard.PasteboardType("public.heic")]
    static let imageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "heic", "heif", "tif", "tiff", "webp", "bmp"]

    func copySelection(to pasteboard: NSPasteboard) {
        editor?.commitEditing()
        let blocks = engine.fragment(selection)
        guard !blocks.isEmpty, !selection.isEmpty else {
            return
        }
        pasteboard.clearContents()
        pasteboard.setString(PlainText.text(for: blocks), forType: .string)
        pasteboard.setString(HTMLWriter.html(for: blocks, images: images.data), forType: .html)
        if let rich = RichText.data(for: blocks, font: font) {
            pasteboard.setData(rich, forType: .rtf)
        }
        if let data = try? JSONEncoder().encode(blocks) {
            pasteboard.setData(data, forType: Self.pasteboardType)
        }
        if blocks.count == 1, let image = blocks[0].imageBlock, let data = images.data(for: image.image) {
            pasteboard.setData(data, forType: ImageKind(data) == .png ? .png : NSPasteboard.PasteboardType("public.\(ImageKind(data)?.rawValue ?? "image")"))
        }
    }

    func cutSelection(to pasteboard: NSPasteboard) {
        guard !selection.isEmpty else {
            return
        }
        copySelection(to: pasteboard)
        let range = selection
        perform("Couper") {
            DocumentRange(engine.delete(range))
        }
    }

    func paste(from pasteboard: NSPasteboard, plain: Bool = false) {
        editor?.commitEditing()
        if plain {
            guard let text = pasteboard.string(forType: .string) else {
                return
            }
            insert(PlainText.blocks(from: text))
            return
        }
        if let data = pasteboard.data(forType: Self.pasteboardType), let blocks = try? JSONDecoder().decode([BlockContent].self, from: data) {
            insert(blocks)
            return
        }
        let files = Self.imageFiles(on: pasteboard)
        if !files.isEmpty {
            insertImages(files)
            return
        }
        if let html = pasteboard.string(forType: .html) {
            let imported = HTMLReader.read(html)
            if !imported.contents.isEmpty {
                insert(images.adopt(imported, in: format))
                return
            }
        }
        if let rich = pasteboard.data(forType: .rtf), let imported = RichText.read(rich), !imported.contents.isEmpty {
            insert(images.adopt(imported, in: format))
            return
        }
        if let text = pasteboard.string(forType: .string) {
            insert(PlainText.blocks(from: text))
            return
        }
        for type in Self.imageTypes {
            if let data = pasteboard.data(forType: type), insertImages([(data, "")]) {
                return
            }
        }
    }

    func insert(_ blocks: [BlockContent]) {
        let range = selection
        perform("Coller") {
            let start = range.isEmpty ? range.start : engine.delete(range)
            let isInTable = engine.content(at: start.block).tableBlock != nil
            let caret = engine.insert(blocks, at: start)
            guard engine.content(at: caret.block).textBlock == nil, !isInTable || caret.block != start.block else {
                return DocumentRange(caret)
            }
            return DocumentRange(engine.paragraph(after: caret.block))
        }
    }

    static func imageFiles(on pasteboard: NSPasteboard) -> [(data: Data, name: String)] {
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        return imageFiles(urls)
    }

    static func imageFiles(_ urls: [URL]) -> [(data: Data, name: String)] {
        urls.filter { imageExtensions.contains($0.pathExtension.lowercased()) }.compactMap { url in
            (try? Data(contentsOf: url)).map { ($0, url.deletingPathExtension().lastPathComponent) }
        }
    }
}
