import AppKit
import DocCore
import PDFKit

final class PaperRenderer {
    let layout: PageLayout

    init(contents: [BlockContent], format: PageFormat, font: DocumentFont, image: @escaping (ImageID) -> NSImage?) {
        layout = PageLayout(isPaper: true, image: image)
        let contents = contents.map { content in
            guard case var .text(block) = content else {
                return content
            }
            block.content = block.content.markingOmissions
            return .text(block)
        }
        layout.update(ids: contents.map { _ in BlockID() }, contents: contents, format: format, font: font)
    }

    convenience init(_ controller: DocumentController) {
        let engine = controller.engine
        self.init(contents: engine.contents, format: engine.document.format.value, font: engine.document.font.value) { controller.images.image(for: $0) }
    }

    func pdf(title: String) -> Data? {
        let output = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: layout.format.size.width, height: layout.format.size.height)
        let info = [kCGPDFContextTitle: title] as CFDictionary
        guard let consumer = CGDataConsumer(data: output), let context = CGContext(consumer: consumer, mediaBox: &box, info) else {
            return nil
        }
        NSAppearance(named: .aqua)?.performAsCurrentDrawingAppearance {
            for page in 0..<layout.pageCount {
                context.beginPDFPage(nil)
                context.saveGState()
                context.translateBy(x: 0, y: box.height)
                context.scaleBy(x: 1, y: -1)
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
                draw(page)
                NSGraphicsContext.restoreGraphicsState()
                context.restoreGState()
                addLinks(page, to: context)
                context.endPDFPage()
            }
        }
        context.closePDF()
        return output as Data
    }

    func draw(_ page: Int) {
        let origin = NSPoint(x: PageFormat.margin, y: PageFormat.margin)
        let glyphs = layout.manager.glyphRange(for: layout.containers[page])
        layout.manager.drawBackground(forGlyphRange: glyphs, at: origin)
        layout.manager.drawGlyphs(forGlyphRange: glyphs, at: origin)
        if layout.pageCount > 1 {
            PageNumber.draw(page + 1, in: layout.format)
        }
    }

    func addLinks(_ page: Int, to context: CGContext) {
        layout.storage.enumerateAttribute(.inlineStyle, in: layout.characters(onPage: page)) { value, range, _ in
            guard let link = (value as? InlineStyleBox)?.style.link, let url = URL(string: link) else {
                return
            }
            let glyphs = layout.manager.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
            layout.manager.enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: NSRange(location: NSNotFound, length: 0), in: layout.containers[page]) { rect, _ in
                let x = PageFormat.margin + rect.minX
                let y = self.layout.format.size.height - PageFormat.margin - rect.maxY
                context.setURL(url as CFURL, for: CGRect(x: x, y: y, width: rect.width, height: rect.height))
            }
        }
    }

    static func printOperation(_ data: Data, format: PageFormat, title: String) -> NSPrintOperation? {
        guard let document = PDFDocument(data: data) else {
            return nil
        }
        let info = NSPrintInfo()
        info.paperSize = NSSize(width: format.size.width, height: format.size.height)
        info.orientation = .portrait
        info.topMargin = 0
        info.bottomMargin = 0
        info.leftMargin = 0
        info.rightMargin = 0
        let operation = document.printOperation(for: info, scalingMode: .pageScaleNone, autoRotate: false)
        operation?.jobTitle = title
        return operation
    }
}
