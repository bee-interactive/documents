import AppKit
import DocCore
import Testing

@MainActor
struct PageLayoutTests {
    static let sentence = "Le tram monte lentement vers les belvédères, puis redescend vers le fleuve. "

    func paragraph(_ sentences: Int, _ kind: TextKind = .body) -> BlockContent {
        .text(TextBlock(kind, StyledText(String(repeating: Self.sentence, count: sentences))))
    }

    func layout(_ contents: [BlockContent], format: PageFormat = .a4, font: DocumentFont = .helveticaNeue) -> PageLayout {
        let layout = PageLayout()
        layout.update(ids: contents.map { _ in BlockID() }, contents: contents, format: format, font: font)
        return layout
    }

    static let everything: [BlockContent] = {
        let table = TableBlock(rows: (0..<30).map { row in
            [TableCell(StyledText("Ligne \(row)")), TableCell(StyledText(String(repeating: "mot ", count: row % 7 * 9))), TableCell("fin", alignment: .right)]
        })
        var contents: [BlockContent] = [.text(TextBlock(.title, "Titre")), .text(TextBlock(.subtitle, "Sous-titre"))]
        for index in 0..<24 {
            contents.append(.text(TextBlock(TextKind.allCases[index % 8], StyledText(String(repeating: sentence, count: index % 9 + 1)), spaceBefore: index % 5 == 0 ? 11 : 0, level: index % 8 > 4 ? index % 4 : 0)))
        }
        contents.append(.table(table))
        contents.append(.divider)
        contents.append(.image(ImageBlock(image: ImageID(), width: 900, height: 700)))
        contents.append(.pageBreak)
        contents.append(.text(TextBlock(.body, "Fin 👩‍👧 émoji")))
        contents.append(.table(TableBlock(rowCount: 2, columnCount: 2)))
        contents.append(.text(TextBlock()))
        return contents
    }()

    @Test(arguments: DocumentFont.allCases, PageFormat.allCases)
    func theDrawnLinesMatchTheComputedPages(font: DocumentFont, format: PageFormat) {
        let layout = layout(Self.everything, format: format, font: font)
        #expect(layout.pageCount > 2)
        for page in 0..<layout.pageCount {
            let container = layout.containers[page]
            let glyphs = layout.manager.glyphRange(for: container)
            let characters = layout.manager.characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
            #expect(characters == layout.characters(onPage: page))
            var y = 0.0
            let start = layout.starts[page]
            let end = page + 1 < layout.starts.count ? layout.starts[page + 1] : PageStart(block: layout.blocks.count, line: 0)
            for block in start.block...min(end.block, layout.blocks.count - 1) {
                let metrics = layout.metrics[block]
                let first = block == start.block ? start.line : 0
                let last = block == end.block ? end.line : metrics.lines.count
                var character = layout.offsets[block] + metrics.lines.prefix(first).reduce(0) { $0 + $1.length }
                for line in first..<max(first, last) {
                    let current = metrics.lines[line]
                    let isTop = block == start.block && line == first
                    y += isTop ? 0 : current.before
                    let glyph = layout.manager.glyphIndexForCharacter(at: character)
                    let rect = layout.manager.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
                    let inset = metrics.flow == .rows ? 5.5 : 0
                    let before = isTop || metrics.flow == .rows ? 0 : current.before
                    #expect(abs(rect.minY + before - inset - y) < 1.2, "page \(page) bloc \(block) ligne \(line) \(metrics.flow): \(rect.minY + before - inset) au lieu de \(y)")
                    y += current.height + current.after
                    character += current.length
                }
            }
        }
    }

    @Test(arguments: [1.0, 1.25, 2.0, 3.0])
    func tableLinesFillWholePixels(scale: Double) throws {
        let context = try #require(CGContext(data: nil, width: 400, height: 400, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.scaleBy(x: scale, y: scale)
        var thicknesses: Set<Double> = []
        for step in 0..<20 {
            for edge in HairlineBlock.edges(of: NSRect(x: 10 + Double(step) * 0.17, y: 12 + Double(step) * 0.31, width: 40.3, height: 20.6), width: 0.5) {
                let device = context.convertToDeviceSpace(HairlineBlock.snapped(edge, in: context))
                #expect(abs(device.minX - device.minX.rounded()) < 0.001)
                #expect(abs(device.minY - device.minY.rounded()) < 0.001)
                thicknesses.insert((min(device.width, device.height) * 100).rounded() / 100)
            }
        }
        #expect(thicknesses == [max((0.5 * scale).rounded(), 1)])
    }
}
