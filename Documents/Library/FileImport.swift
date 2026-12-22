import AppKit
import DocCore
import UniformTypeIdentifiers

enum FileImport {
    static let word = UTType("org.openxmlformats.wordprocessingml.document") ?? .data
    static let markdown = UTType("net.daringfireball.markdown") ?? .plainText
    static let extensions: Set<String> = ["docx", "rtf", "txt", "text", "md", "markdown"]

    static func accepts(_ url: URL) -> Bool {
        extensions.contains(url.pathExtension.lowercased())
    }

    static func read(_ url: URL) throws -> ImportedDocument {
        let data = try Data(contentsOf: url)
        guard !data.isEmpty else {
            throw ImportError.empty
        }
        let imported: ImportedDocument
        switch url.pathExtension.lowercased() {
        case "docx":
            imported = try WordReader.read(data)
        case "rtf":
            guard let read = RichText.read(data) else {
                throw ImportError.unreadable
            }
            imported = read
        case "md", "markdown":
            guard let text = PlainText.decode(data) else {
                throw ImportError.unreadable
            }
            imported = MarkdownReader.read(text)
        default:
            guard let text = PlainText.decode(data) else {
                throw ImportError.unreadable
            }
            imported = ImportedDocument(contents: PlainText.blocks(from: text))
        }
        guard !imported.isBlank else {
            throw ImportError.empty
        }
        return imported
    }

    static func run(_ library: Library) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [word, .rtf, .plainText, markdown]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else {
            return
        }
        open(panel.urls, in: library)
    }

    @discardableResult
    static func open(_ urls: [URL], in library: Library) -> Bool {
        let accepted = urls.filter(accepts)
        accepted.forEach { library.importFile(at: $0) }
        return !accepted.isEmpty
    }
}
