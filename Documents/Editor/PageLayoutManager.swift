import AppKit
import DocCore

nonisolated final class PageContainer: NSTextContainer {
    var limit = Int.max

    init(width: Double) {
        super.init(size: NSSize(width: width, height: 1_000_000))
        lineFragmentPadding = 0
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError()
    }

    override var isSimpleRectangularTextContainer: Bool {
        false
    }

    override func lineFragmentRect(forProposedRect proposedRect: NSRect, at characterIndex: Int, writingDirection: NSWritingDirection, remaining remainingRect: UnsafeMutablePointer<NSRect>?) -> NSRect {
        guard characterIndex < limit else {
            return .zero
        }
        return super.lineFragmentRect(forProposedRect: proposedRect, at: characterIndex, writingDirection: writingDirection, remaining: remainingRect)
    }
}

nonisolated final class PageLayoutManager: NSLayoutManager {
    var isPaper = false

    override func setExtraLineFragmentRect(_ fragmentRect: NSRect, usedRect: NSRect, textContainer container: NSTextContainer) {}

    struct Paragraph {
        let decoration: BlockDecoration
        let glyphs: NSRange
        let isStart: Bool
    }

    func paragraphs(in glyphs: NSRange) -> [Paragraph] {
        guard let textStorage else {
            return []
        }
        let characters = characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        let string = textStorage.string as NSString
        var result: [Paragraph] = []
        var cursor = characters.location
        while cursor < NSMaxRange(characters) {
            let paragraph = string.paragraphRange(for: NSRange(location: cursor, length: 0))
            if let decoration = textStorage.attribute(.blockDecoration, at: paragraph.location, effectiveRange: nil) as? BlockDecoration {
                let visible = NSIntersectionRange(paragraph, characters)
                result.append(Paragraph(
                    decoration: decoration,
                    glyphs: glyphRange(forCharacterRange: visible, actualCharacterRange: nil),
                    isStart: visible.location == paragraph.location
                ))
            }
            cursor = max(NSMaxRange(paragraph), cursor + 1)
        }
        return result
    }

    func enumeratePlaceholders(in glyphs: NSRange, _ body: (NSRange) -> Void) {
        let characters = characterRange(forGlyphRange: glyphs, actualGlyphRange: nil)
        textStorage?.enumerateAttribute(.inlineStyle, in: characters) { value, range, _ in
            if (value as? InlineStyleBox)?.style.isPlaceholder == true {
                body(glyphRange(forCharacterRange: range, actualCharacterRange: nil))
            }
        }
    }

    override func drawBackground(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        for paragraph in paragraphs(in: glyphsToShow) where paragraph.decoration.kind == .quote {
            drawQuoteBar(paragraph.glyphs, at: origin)
        }
        if !isPaper {
            enumeratePlaceholders(in: glyphsToShow) { drawPlaceholder($0, at: origin) }
        }
        super.drawBackground(forGlyphRange: glyphsToShow, at: origin)
    }

    func drawQuoteBar(_ glyphs: NSRange, at origin: NSPoint) {
        guard glyphs.length > 0, let container = textContainer(forGlyphAt: glyphs.location, effectiveRange: nil) else {
            return
        }
        var frame = NSRect.null
        enumerateLineFragments(forGlyphRange: glyphs) { _, used, other, _, _ in
            if other === container {
                frame = frame.union(used)
            }
        }
        guard !frame.isNull else {
            return
        }
        let indent = (textStorage?.attribute(.paragraphStyle, at: characterIndexForGlyph(at: glyphs.location), effectiveRange: nil) as? NSParagraphStyle)?.headIndent ?? CGFloat(BlockRenderer.step)
        let bar = NSRect(x: origin.x + indent - BlockRenderer.step + 2, y: origin.y + frame.minY + 3, width: 2.5, height: frame.height - 1.5)
        Palette.quoteBar.setFill()
        NSBezierPath(roundedRect: bar, xRadius: 1.25, yRadius: 1.25).fill()
    }

    func drawPlaceholder(_ glyphs: NSRange, at origin: NSPoint) {
        guard glyphs.length > 0 else {
            return
        }
        Palette.placeholderFill.setFill()
        enumerateLineFragments(forGlyphRange: glyphs) { _, _, container, line, _ in
            let part = NSIntersectionRange(line, glyphs)
            let rect = self.boundingRect(forGlyphRange: part, in: container).offsetBy(dx: origin.x, dy: origin.y)
            NSBezierPath(roundedRect: rect.insetBy(dx: -1.5, dy: 0.5), xRadius: 3, yRadius: 3).fill()
        }
    }

    override func drawGlyphs(forGlyphRange glyphsToShow: NSRange, at origin: NSPoint) {
        for paragraph in paragraphs(in: glyphsToShow) where paragraph.decoration.kind.isList && paragraph.isStart {
            drawMarker(paragraph, at: origin)
        }
        guard isPaper else {
            super.drawGlyphs(forGlyphRange: glyphsToShow, at: origin)
            return
        }
        var cursor = glyphsToShow.location
        enumeratePlaceholders(in: glyphsToShow) { hidden in
            if hidden.location > cursor {
                super.drawGlyphs(forGlyphRange: NSRange(location: cursor, length: hidden.location - cursor), at: origin)
            }
            cursor = NSMaxRange(hidden)
        }
        if cursor < NSMaxRange(glyphsToShow) {
            super.drawGlyphs(forGlyphRange: NSRange(location: cursor, length: NSMaxRange(glyphsToShow) - cursor), at: origin)
        }
    }

    static let checkboxSize = 9.5

    func markerFrame(forGlyphAt glyph: Int, at origin: NSPoint) -> NSRect {
        let line = lineFragmentUsedRect(forGlyphAt: glyph, effectiveRange: nil)
        let fragment = lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil)
        let height = TextKind.body.lineHeight
        let baseline = fragment.minY + location(forGlyphAt: glyph).y
        return NSRect(x: origin.x + line.minX - BlockRenderer.step, y: origin.y + baseline - height + 3.4, width: BlockRenderer.step, height: height)
    }

    func drawMarker(_ paragraph: Paragraph, at origin: NSPoint) {
        let glyph = paragraph.glyphs.location
        let frame = markerFrame(forGlyphAt: glyph, at: origin)
        let decoration = paragraph.decoration
        switch decoration.kind {
        case .bullet:
            drawBullet(decoration.level, in: frame)
        case .numbered:
            drawNumber(decoration.label ?? "", glyph: glyph, in: frame, at: origin)
        default:
            drawCheckbox(decoration.isChecked, in: frame)
        }
    }

    func drawBullet(_ level: Int, in frame: NSRect) {
        Palette.text.set()
        let center = NSPoint(x: frame.minX + 7, y: frame.midY + 0.6)
        switch level {
        case 0:
            NSBezierPath(ovalIn: NSRect(x: center.x - 2, y: center.y - 2, width: 4, height: 4)).fill()
        case 1:
            let ring = NSBezierPath(ovalIn: NSRect(x: center.x - 1.9, y: center.y - 1.9, width: 3.8, height: 3.8))
            ring.lineWidth = 0.8
            ring.stroke()
        case 2:
            NSRect(x: center.x - 1.7, y: center.y - 1.7, width: 3.4, height: 3.4).fill()
        default:
            NSRect(x: center.x - 2.5, y: center.y - 0.4, width: 5, height: 0.8).fill()
        }
    }

    func drawNumber(_ label: String, glyph: Int, in frame: NSRect, at origin: NSPoint) {
        let character = characterIndexForGlyph(at: glyph)
        guard let font = textStorage?.attribute(.font, at: character, effectiveRange: nil) as? NSFont else {
            return
        }
        let plain = NSFont(name: font.familyName.flatMap { DocumentFont(rawValue: $0) }.map { TextFace(font: $0, size: font.pointSize).name } ?? font.fontName, size: font.pointSize) ?? font
        let text = NSAttributedString(string: label, attributes: [.font: plain, .foregroundColor: Palette.text])
        let width = text.size().width
        let baseline = origin.y + lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY + location(forGlyphAt: glyph).y
        let x = min(frame.minX + 2, frame.maxX - width - 3)
        text.draw(with: NSRect(x: x, y: baseline, width: 0, height: 0), options: [])
    }

    static func checkboxFrame(in frame: NSRect) -> NSRect {
        NSRect(x: frame.minX + 2, y: frame.midY + 0.4 - checkboxSize / 2, width: checkboxSize, height: checkboxSize)
    }

    func drawCheckbox(_ isChecked: Bool, in frame: NSRect) {
        let box = Self.checkboxFrame(in: frame)
        let shape = NSBezierPath(roundedRect: box.insetBy(dx: 0.45, dy: 0.45), xRadius: 2.4, yRadius: 2.4)
        guard isChecked else {
            shape.lineWidth = 0.9
            Palette.marker.setStroke()
            shape.stroke()
            return
        }
        Palette.accent.set()
        shape.fill()
        shape.stroke()
        let tick = NSBezierPath()
        tick.move(to: NSPoint(x: box.minX + 2.5, y: box.midY + 0.2))
        tick.line(to: NSPoint(x: box.minX + 4.2, y: box.midY + 2))
        tick.line(to: NSPoint(x: box.minX + 7.2, y: box.midY - 1.9))
        tick.lineWidth = 1.2
        tick.lineCapStyle = .round
        tick.lineJoinStyle = .round
        Palette.onAccent.setStroke()
        tick.stroke()
    }
}
