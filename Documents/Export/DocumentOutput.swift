import AppKit
import DocCore
import PDFKit
import UniformTypeIdentifiers

enum DocumentOutput {
    static func data(_ request: OutputRequest, for controller: DocumentController) -> Data? {
        switch request {
        case .print, .pdf:
            return PaperRenderer(controller).pdf(title: controller.title)
        case .word:
            let pages = PaperRenderer(controller).layout.pageCount
            return WordWriter.data(for: controller.document, numbersPages: pages > 1, images: controller.images.data)
        case .markdown:
            return Data(MarkdownWriter.markdown(for: controller.document.contents, images: controller.images.data).utf8)
        }
    }

    static func fileName(for title: String, _ request: OutputRequest) -> String {
        let cleaned = title.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        return (cleaned.isEmpty ? String(localized: "Sans titre") : cleaned) + "." + request.fileExtension
    }

    static func run(_ request: OutputRequest, for controller: DocumentController, in library: Library) {
        guard let data = data(request, for: controller) else {
            library.notice = String(localized: "Export impossible")
            return
        }
        guard request != .print else {
            printPages(data, of: controller)
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [request.contentType]
        panel.nameFieldStringValue = fileName(for: controller.title, request)
        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            library.notice = String(localized: "Export impossible")
        }
    }

    static func printPages(_ data: Data, of controller: DocumentController) {
        let operation = PaperRenderer.printOperation(data, format: controller.format, title: controller.title)
        operation?.showsPrintPanel = true
        operation?.showsProgressPanel = false
        operation?.run()
    }
}

extension OutputRequest {
    var fileExtension: String {
        switch self {
        case .print, .pdf: "pdf"
        case .word: "docx"
        case .markdown: "md"
        }
    }

    var contentType: UTType {
        switch self {
        case .print, .pdf: .pdf
        case .word: FileImport.word
        case .markdown: FileImport.markdown
        }
    }
}
