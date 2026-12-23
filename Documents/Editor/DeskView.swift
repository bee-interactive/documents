import AppKit
import DocCore

enum PageNumber {
    static let size = 9.0

    static func text(_ number: Int) -> NSAttributedString {
        NSAttributedString(string: "\(number)", attributes: [.font: TextFace(font: .helveticaNeue, size: size).resolved, .foregroundColor: Palette.pageNumber])
    }

    static func origin(_ text: NSAttributedString, in format: PageFormat) -> NSPoint {
        NSPoint(x: format.size.width - PageFormat.margin - text.size().width, y: format.size.height - PageFormat.margin / 2 - text.size().height / 2)
    }

    static func draw(_ number: Int, in format: PageFormat) {
        let text = text(number)
        text.draw(at: origin(text, in: format))
    }
}

final class PageNumberView: NSView {
    var number = 1 {
        didSet {
            needsDisplay = true
        }
    }

    override var isFlipped: Bool {
        true
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        nil
    }

    override func draw(_ dirtyRect: NSRect) {
        let text = PageNumber.text(number)
        text.draw(at: NSPoint(x: bounds.maxX - text.size().width, y: bounds.midY - text.size().height / 2))
    }
}

final class PageView: NSView {
    let text: PageTextView
    let number = PageNumberView()

    init(text: PageTextView) {
        self.text = text
        super.init(frame: .zero)
        wantsLayer = true
        layerContentsRedrawPolicy = .onSetNeedsDisplay
        clipsToBounds = false
        addSubview(text)
        addSubview(number)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    override var isFlipped: Bool {
        true
    }

    override var wantsUpdateLayer: Bool {
        true
    }

    override func updateLayer() {
        guard let layer else {
            return
        }
        layer.backgroundColor = Palette.pageBackground.cgColor
        layer.borderColor = Palette.pageBorder.cgColor
        layer.borderWidth = 1
        layer.shadowColor = Palette.pageShadow.cgColor
        layer.shadowOpacity = 1
        layer.shadowRadius = 5
        layer.shadowOffset = CGSize(width: 0, height: 2)
        layer.shadowPath = CGPath(rect: bounds, transform: nil)
    }

    func place(_ index: Int, of count: Int, format: PageFormat, inset: Double, gap: Double) {
        let next = NSRect(x: inset, y: gap + Double(index) * (format.size.height + gap), width: format.size.width, height: format.size.height)
        if frame != next {
            frame = next
            text.frame = bounds
            number.frame = NSRect(x: format.size.width - PageFormat.margin - 60, y: format.size.height - PageFormat.margin * 0.75, width: 60, height: PageFormat.margin / 2)
            needsDisplay = true
        }
        number.isHidden = count < 2
        if number.number != index + 1 {
            number.number = index + 1
        }
        setAccessibilityLabel(String(localized: "Page \(index + 1) sur \(count)"))
    }
}

final class DeskView: NSView {
    override var isFlipped: Bool {
        true
    }
}

final class CenteringClipView: NSClipView {
    override func constrainBoundsRect(_ proposedBounds: NSRect) -> NSRect {
        var rect = super.constrainBoundsRect(proposedBounds)
        if let documentView, documentView.frame.width < rect.width {
            rect.origin.x = (documentView.frame.width - rect.width) / 2
        }
        return rect
    }
}

final class DeskScrollView: NSScrollView {
    static let zoomRange = 0.5...2.0
    static let zoomStep = 0.1

    var chosenZoom: Double?
    var onScroll: (() -> Void)?
    var onWindow: (() -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        contentView = CenteringClipView()
        backgroundColor = Palette.deskBackground
        drawsBackground = true
        hasVerticalScroller = true
        hasHorizontalScroller = true
        autohidesScrollers = true
        scrollerStyle = .overlay
        automaticallyAdjustsContentInsets = false
        allowsMagnification = true
        minMagnification = Self.zoomRange.lowerBound
        maxMagnification = Self.zoomRange.upperBound
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(boundsChanged), name: NSView.boundsDidChangeNotification, object: contentView)
        NotificationCenter.default.addObserver(self, selector: #selector(pinched), name: NSScrollView.didEndLiveMagnifyNotification, object: self)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError()
    }

    @objc func boundsChanged() {
        onScroll?()
    }

    @objc func pinched() {
        chosenZoom = magnification
    }

    static func fittingZoom(page: Double, available: Double) -> Double {
        guard page > 0, available > 0 else {
            return 1
        }
        return max(min(1, available / page), zoomRange.lowerBound)
    }

    static func stepped(_ zoom: Double, up: Bool) -> Double {
        let steps = zoom / zoomStep
        let next = up ? (steps + 0.01).rounded(.down) + 1 : (steps - 0.01).rounded(.up) - 1
        return min(max(next * zoomStep, zoomRange.lowerBound), zoomRange.upperBound)
    }

    func fit() {
        guard chosenZoom == nil, let documentView else {
            return
        }
        let zoom = Self.fittingZoom(page: documentView.frame.width, available: frame.width)
        if abs(magnification - zoom) > 0.0001 {
            magnification = zoom
        }
    }

    func zoom(up: Bool) {
        let zoom = Self.stepped(magnification, up: up)
        chosenZoom = zoom
        apply(zoom)
    }

    func resetZoom() {
        chosenZoom = nil
        apply(Self.fittingZoom(page: documentView.map { Double($0.frame.width) } ?? 0, available: frame.width))
    }

    func apply(_ zoom: Double) {
        let visible = contentView.bounds
        setMagnification(zoom, centeredAt: NSPoint(x: visible.midX, y: visible.minY < 1 ? 0 : visible.midY))
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        fit()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.shift, .numericPad, .capsLock]) == .command,
              let key = event.charactersIgnoringModifiers, key == "=" || key == "+" else {
            return super.performKeyEquivalent(with: event)
        }
        zoom(up: true)
        return true
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil {
            onWindow?()
        }
    }
}
