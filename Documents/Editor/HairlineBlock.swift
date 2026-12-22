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

    static func snapped(_ edge: NSRect, in context: CGContext) -> NSRect {
        func snap(_ start: CGFloat, _ length: CGFloat) -> (CGFloat, CGFloat) {
            let thickness = max(length.rounded(), 1)
            return ((start + (length - thickness) / 2).rounded(), thickness)
        }
        var device = context.convertToDeviceSpace(edge)
        (device.origin.x, device.size.width) = snap(device.minX, device.width)
        (device.origin.y, device.size.height) = snap(device.minY, device.height)
        return context.convertToUserSpace(device)
    }

    override func drawBackground(withFrame frameRect: NSRect, in controlView: NSView?, characterRange charRange: NSRange, layoutManager: NSLayoutManager) {
        if let backgroundColor {
            backgroundColor.setFill()
            frameRect.fill()
        }
        Palette.tableBorder.setFill()
        let context = controlView == nil ? nil : NSGraphicsContext.current?.cgContext
        for edge in Self.edges(of: frameRect, width: BlockRenderer.cellBorder) {
            (context.map { Self.snapped(edge, in: $0) } ?? edge).fill()
        }
    }
}
