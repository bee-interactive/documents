import AppKit

nonisolated final class HairlineBlock: NSTextTableBlock {
    static func edges(of frame: NSRect, width: Double) -> [NSRect] {
        [
            NSRect(x: frame.minX - width, y: frame.minY - width, width: frame.width + width, height: width),
            NSRect(x: frame.minX - width, y: frame.maxY - width, width: frame.width + width, height: width),
            NSRect(x: frame.minX - width, y: frame.minY - width, width: width, height: frame.height + width),
            NSRect(x: frame.maxX - width, y: frame.minY - width, width: width, height: frame.height + width),
        ]
    }

    override func drawBackground(withFrame frameRect: NSRect, in controlView: NSView?, characterRange charRange: NSRange, layoutManager: NSLayoutManager) {
        if let backgroundColor {
            backgroundColor.setFill()
            frameRect.fill()
        }
        Palette.tableBorder.setFill()
        for edge in Self.edges(of: frameRect, width: BlockRenderer.cellBorder) {
            edge.fill()
        }
    }
}
