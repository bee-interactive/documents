import AppKit
import UniformTypeIdentifiers

enum ImageImport {
    static func run(_ controller: DocumentController) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else {
            return
        }
        controller.insertImages(DocumentController.imageFiles(panel.urls))
    }
}
