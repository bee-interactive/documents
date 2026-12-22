import AppKit

class ObjectCell: NSTextAttachmentCell {
    nonisolated let size: NSSize

    init(size: NSSize) {
        self.size = size
        super.init()
    }

    @available(*, unavailable)
    required init(coder: NSCoder) {
        fatalError()
    }

    nonisolated override func cellSize() -> NSSize {
        size
    }

    nonisolated override func cellBaselineOffset() -> NSPoint {
        .zero
    }

    override func wantsToTrackMouse() -> Bool {
        false
    }

    override func highlight(_ flag: Bool, withFrame cellFrame: NSRect, in controlView: NSView?) {}
}

final class ImageCell: ObjectCell {
    let picture: NSImage?
    let name: String

    init(size: NSSize, image: NSImage?, name: String) {
        picture = image
        self.name = name
        super.init(size: size)
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView?) {
        guard let picture else {
            Palette.tableHeader.setFill()
            cellFrame.fill()
            Palette.tableBorder.setStroke()
            NSBezierPath(rect: cellFrame.insetBy(dx: 0.5, dy: 0.5)).stroke()
            return
        }
        NSGraphicsContext.current?.imageInterpolation = .high
        picture.draw(in: cellFrame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView?, characterIndex charIndex: Int) {
        draw(withFrame: cellFrame, in: controlView)
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView?, characterIndex charIndex: Int, layoutManager: NSLayoutManager) {
        draw(withFrame: cellFrame, in: controlView)
    }
}

class RuleCell: ObjectCell {
    func line(in frame: NSRect) -> NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: frame.minX, y: frame.midY))
        path.line(to: NSPoint(x: frame.maxX, y: frame.midY))
        path.lineWidth = 0.75
        return path
    }

    func isVisible(in layoutManager: NSLayoutManager) -> Bool {
        true
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView?) {
        Palette.rule.setStroke()
        line(in: cellFrame).stroke()
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView?, characterIndex charIndex: Int) {
        draw(withFrame: cellFrame, in: controlView)
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView?, characterIndex charIndex: Int, layoutManager: NSLayoutManager) {
        if isVisible(in: layoutManager) {
            draw(withFrame: cellFrame, in: controlView)
        }
    }
}

final class PageBreakCell: RuleCell {
    override func line(in frame: NSRect) -> NSBezierPath {
        let path = super.line(in: frame)
        path.setLineDash([3, 3], count: 2, phase: 0)
        return path
    }

    override func isVisible(in layoutManager: NSLayoutManager) -> Bool {
        (layoutManager as? PageLayoutManager)?.isPaper != true
    }
}
