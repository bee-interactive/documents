import AppKit
import DocCore

final class ImageHandles: NSView {
    static let reach = 8.0

    var picture: NSRect = .zero
    var alignment = ParagraphAlignment.left
    var limits = 24.0...450.0
    var image: NSImage?
    var onResize: ((Double) -> Void)?
    private var dragged: (left: Bool, origin: Double, width: Double)?

    override var isFlipped: Bool {
        true
    }

    var shown: NSRect {
        guard let dragged else {
            return picture
        }
        let height = picture.height * dragged.width / picture.width
        let x = switch alignment {
        case .left: picture.minX
        case .center: picture.midX - dragged.width / 2
        case .right: picture.maxX - dragged.width
        }
        return NSRect(x: x, y: picture.minY, width: dragged.width, height: height)
    }

    func corners(_ rect: NSRect) -> [NSPoint] {
        [NSPoint(x: rect.minX, y: rect.minY), NSPoint(x: rect.maxX, y: rect.minY), NSPoint(x: rect.minX, y: rect.maxY), NSPoint(x: rect.maxX, y: rect.maxY)]
    }

    func corner(at point: NSPoint) -> NSPoint? {
        corners(picture).first { abs($0.x - point.x) <= Self.reach && abs($0.y - point.y) <= Self.reach }
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        return corner(at: local) == nil ? nil : self
    }

    override func draw(_ dirtyRect: NSRect) {
        let rect = shown
        if dragged != nil {
            image?.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 0.7, respectFlipped: true, hints: nil)
        }
        Palette.accent.setStroke()
        let outline = NSBezierPath(rect: rect)
        outline.lineWidth = 1.5
        outline.stroke()
        for corner in corners(rect) {
            let knob = NSBezierPath(ovalIn: NSRect(x: corner.x - 4, y: corner.y - 4, width: 8, height: 8))
            NSColor.white.setFill()
            knob.fill()
            knob.lineWidth = 1.5
            knob.stroke()
        }
    }

    static func width(from start: Double, delta: Double, left: Bool, alignment: ParagraphAlignment, limits: ClosedRange<Double>) -> Double {
        let outward = left ? -delta : delta
        let proposed = start + outward * (alignment == .center ? 2 : 1)
        return min(max(proposed, limits.lowerBound), limits.upperBound)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard let corner = corner(at: point) else {
            return
        }
        dragged = (corner.x < picture.midX, point.x, picture.width)
    }

    override func mouseDragged(with event: NSEvent) {
        guard var dragged else {
            return
        }
        let point = convert(event.locationInWindow, from: nil)
        dragged.width = Self.width(from: picture.width, delta: point.x - dragged.origin, left: dragged.left, alignment: alignment, limits: limits)
        self.dragged = dragged
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard let dragged else {
            return
        }
        self.dragged = nil
        needsDisplay = true
        if abs(dragged.width - picture.width) > 0.5 {
            onResize?(dragged.width)
        }
    }

    override func resetCursorRects() {
        for (index, corner) in corners(picture).enumerated() {
            let position: NSCursor.FrameResizePosition = [.topLeft, .topRight, .bottomLeft, .bottomRight][index]
            addCursorRect(NSRect(x: corner.x - Self.reach, y: corner.y - Self.reach, width: Self.reach * 2, height: Self.reach * 2), cursor: .frameResize(position: position, directions: .all))
        }
    }
}
