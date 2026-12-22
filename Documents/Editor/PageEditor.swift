import AppKit
import DocCore
import SwiftUI

enum ContextTarget: Equatable {
    case text
    case misspelling(NSRange, [String])
    case table
    case image
    case object
}

final class PageEditor: NSObject, DocumentEditing {
    static let gap = 20.0

    let controller: DocumentController
    let layout: PageLayout
    let scroll = DeskScrollView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
    let desk = DeskView()
    let handles = ImageHandles()
    private(set) var pages: [PageView] = []
    var onContextMenu: ((CGPoint, ContextTarget) -> Void)?
    var onImport: (([URL]) -> Bool)?
    var onLetter: ((LetterTemplate) -> Void)? {
        didSet {
            refreshHint()
        }
    }
    private var hint: NSHostingView<BlankHint>?
    private var isApplying = false
    private var isTyping = false
    private var beforeTyping: DocumentRange?
    private var showsMatches = false
    private var isFocusPending = true
    var takesFocus = true
    private(set) lazy var rotors = PageRotors(editor: self)

    init(controller: DocumentController) {
        self.controller = controller
        layout = PageLayout { [images = controller.images] in images.image(for: $0) }
        super.init()
        scroll.documentView = desk
        scroll.onScroll = { [weak self] in self?.scrolled() }
        scroll.onWindow = { [weak self] in self?.appeared() }
        handles.onResize = { [weak self] width in
            guard let controller = self?.controller, let selected = controller.selectedImage else {
                return
            }
            controller.resizeImage(at: selected.index, toWidth: width)
        }
        controller.images.onLoad = { [weak self] ids in
            self?.imagesArrived(ids)
        }
        modelChanged()
        if let origin = controller.scrollOrigin {
            scrollTo(origin.y)
        }
    }

    var format: PageFormat {
        layout.format
    }

    var active: PageTextView {
        let focused = scroll.window?.firstResponder as? PageTextView
        return pages.first { $0.text === focused }?.text ?? pages[page(of: controller.selection.start)].text
    }

    func page(of position: DocumentPosition) -> Int {
        min(layout.page(at: layout.location(of: position)), pages.count - 1)
    }

    var isAtEnd: Bool {
        let end = controller.selection.end
        return controller.selection.isEmpty && end.block == layout.blocks.count - 1 && layout.blocks[end.block].content.isObject
    }

    func hasReachedEnd(from before: DocumentRange) -> Bool {
        let after = controller.selection
        guard after != before, !isAtEnd else {
            return true
        }
        guard before.isEmpty, before.start.block == layout.blocks.count - 1, let table = controller.engine.content(at: before.start.block).tableBlock else {
            return false
        }
        let (start, end) = (table.cell(at: before.start.offset).position, table.cell(at: after.start.offset).position)
        guard start == end else {
            return end.row <= start.row
        }
        let (old, new) = (layout.frame(of: layout.characters(in: before)), layout.frame(of: layout.characters(in: after)))
        return new.page == old.page && new.rect.minY <= old.rect.minY
    }

    func appeared() {
        scroll.fit()
        guard isFocusPending, takesFocus else {
            return
        }
        isFocusPending = false
        focusText()
    }

    func close() {
        NotificationCenter.default.removeObserver(scroll)
        hint?.removeFromSuperview()
        pages.forEach { $0.text.editor = nil }
    }

    func focusText() {
        guard let window = scroll.window else {
            return
        }
        window.makeFirstResponder(pages[page(of: controller.selection.start)].text)
    }

    func syncPages() {
        while pages.count > layout.containers.count {
            let page = pages.removeLast()
            if scroll.window?.firstResponder === page.text {
                scroll.window?.makeFirstResponder(pages.last?.text)
            }
            page.text.editor = nil
            page.removeFromSuperview()
        }
        let size = NSRect(x: 0, y: 0, width: format.size.width, height: format.size.height)
        while pages.count < layout.containers.count {
            let text = PageTextView(frame: size, textContainer: layout.containers[pages.count])
            text.configure()
            text.editor = self
            let page = PageView(text: text)
            pages.append(page)
            desk.addSubview(page)
        }
        for (index, page) in pages.enumerated() {
            page.place(index, of: pages.count, format: format, inset: Self.gap, gap: Self.gap)
        }
        let next = NSSize(width: format.size.width + Self.gap * 2, height: Double(pages.count) * (format.size.height + Self.gap) + Self.gap)
        if desk.frame.size != next {
            desk.setFrameSize(next)
            scroll.fit()
        }
        pages[0].text.isEditable = !controller.isTrashed
    }

    func modelChanged() {
        let anchor = visibleAnchor()
        let engine = controller.engine
        isApplying = true
        layout.update(ids: engine.order, contents: engine.contents, format: engine.document.format.value, font: engine.document.font.value)
        syncPages()
        applySelection()
        isApplying = false
        restore(anchor)
        refreshOverlays()
    }

    func selectionChanged() {
        applySelection()
        refreshOverlays()
    }

    func applySelection() {
        let wasApplying = isApplying
        isApplying = true
        let range = layout.characters(in: controller.selection)
        if pages[0].text.selectedRange() != range {
            pages[0].text.setSelectedRange(range)
        }
        isApplying = wasApplying
        followSelection()
    }

    func followSelection() {
        guard let focused = scroll.window?.firstResponder as? PageTextView, focused.editor === self else {
            return
        }
        let target = pages[page(of: controller.selection.start)].text
        if target !== focused {
            scroll.window?.makeFirstResponder(target)
        }
    }

    func typingStyleChanged() {
        let location = layout.location(of: controller.selection.start)
        active.typingAttributes = layout.typingAttributes(controller.activeStyle, at: location)
    }

    func refreshOverlays() {
        refreshMatches()
        refreshHandles()
        refreshHint()
        updateStatus()
    }

    func refreshHint() {
        guard controller.isBlank, !controller.isTrashed, layout.storage.length == 1, let onLetter else {
            hint?.removeFromSuperview()
            hint = nil
            return
        }
        guard hint == nil else {
            return
        }
        let view = NSHostingView(rootView: BlankHint(open: onLetter))
        view.frame = NSRect(x: PageFormat.margin, y: PageFormat.margin, width: format.contentWidth, height: 130)
        pages[0].addSubview(view)
        hint = view
    }

    func refreshMatches() {
        let search = controller.search
        guard search.isShown || showsMatches else {
            return
        }
        let everything = NSRange(location: 0, length: layout.storage.length)
        layout.manager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: everything)
        showsMatches = search.isShown
        for range in search.matches where search.isShown {
            layout.manager.addTemporaryAttribute(.backgroundColor, value: Palette.matchTint, forCharacterRange: layout.characters(in: range))
        }
    }

    func refreshHandles() {
        guard let selected = controller.selectedImage, !controller.isTrashed else {
            handles.removeFromSuperview()
            return
        }
        let place = layout.frame(of: layout.characters(in: controller.selection))
        let page = pages[place.page]
        handles.frame = page.bounds
        handles.picture = place.rect.offsetBy(dx: page.text.origin.x, dy: page.text.origin.y)
        handles.alignment = selected.image.alignment
        handles.image = controller.images.image(for: selected.image.image)
        let ceiling = min(format.contentWidth, format.contentHeight * selected.image.width / max(selected.image.height, 1))
        handles.limits = min(ImageBlock.minimumWidth, ceiling)...ceiling
        handles.needsDisplay = true
        page.addSubview(handles)
        page.window?.invalidateCursorRects(for: handles)
    }

    func updateStatus() {
        if controller.pageCount != pages.count {
            controller.pageCount = pages.count
        }
        let middle = scroll.documentVisibleRect.midY
        let current = min(max(Int((middle - Self.gap / 2) / (format.size.height + Self.gap)) + 1, 1), pages.count)
        if controller.currentPage != current {
            controller.currentPage = current
        }
    }

    func scrolled() {
        controller.scrollOrigin = scroll.documentVisibleRect.origin
        updateStatus()
    }

    func scrollTo(_ y: Double) {
        let visible = scroll.documentVisibleRect
        let limit = max(desk.frame.height - visible.height, 0)
        scroll.contentView.scroll(to: NSPoint(x: visible.minX, y: min(max(y, 0), limit)))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    struct VisibleAnchor {
        let id: BlockID
        let offset: Int
        let distance: Double
    }

    func visibleAnchor() -> VisibleAnchor? {
        let top = scroll.documentVisibleRect.minY
        guard top > 1, !pages.isEmpty, !layout.blocks.isEmpty else {
            return nil
        }
        let index = min(max(Int((top - Self.gap) / (format.size.height + Self.gap)), 0), pages.count - 1)
        let inside = NSPoint(x: 1, y: max(top - pages[index].frame.minY - PageFormat.margin, 0))
        let glyph = layout.manager.glyphIndex(for: inside, in: layout.containers[index])
        let position = layout.position(at: layout.manager.characterIndexForGlyph(at: glyph))
        return VisibleAnchor(id: layout.blocks[position.block].id, offset: position.offset, distance: y(of: position) - top)
    }

    func y(of position: DocumentPosition) -> Double {
        let place = layout.frame(of: NSRange(location: layout.location(of: position), length: 0))
        return pages[place.page].frame.minY + PageFormat.margin + place.rect.minY
    }

    func restore(_ anchor: VisibleAnchor?) {
        guard let anchor, let index = layout.blocks.firstIndex(where: { $0.id == anchor.id }) else {
            return
        }
        let target = y(of: DocumentPosition(block: index, offset: anchor.offset)) - anchor.distance
        if abs(target - scroll.documentVisibleRect.minY) > 0.5 {
            scrollTo(target)
        }
    }

    func revealSelection() {
        let place = layout.frame(of: NSRange(location: layout.location(of: controller.selection.start), length: 0))
        let page = pages[place.page]
        let rect = NSRect(x: page.frame.minX + PageFormat.margin + place.rect.minX, y: page.frame.minY + PageFormat.margin + place.rect.minY, width: 1, height: place.rect.height)
        desk.scrollToVisible(rect.insetBy(dx: -24, dy: -36))
    }

    func selectionFrame() -> CGRect? {
        guard let content = scroll.window?.contentView else {
            return nil
        }
        let place = layout.frame(of: layout.characters(in: controller.selection))
        let text = pages[place.page].text
        let rect = content.convert(place.rect.offsetBy(dx: text.origin.x, dy: text.origin.y), from: text)
        return CGRect(x: rect.minX, y: content.isFlipped ? rect.minY : content.bounds.height - rect.maxY, width: rect.width, height: rect.height)
    }

    func zoom(_ change: ZoomChange) {
        switch change {
        case .larger: scroll.zoom(up: true)
        case .smaller: scroll.zoom(up: false)
        case .reset: scroll.resetZoom()
        }
    }

    func imagesArrived(_ ids: Set<ImageID>) {
        layout.refresh { content in
            content.imageBlock.map { ids.contains($0.image) } ?? false
        }
        modelChanged()
    }

    var isComposing: Bool {
        pages.contains { $0.text.hasMarkedText() }
    }

    func commitEditing() {
        let view = active
        if view.hasMarkedText() {
            view.inputContext?.discardMarkedText()
            view.unmarkText()
        }
        commitNativeEdit()
    }

    func singleRange(_ ranges: [NSRange]) -> NSRange {
        let limit = max(layout.storage.length - 1, 0)
        let start = min(ranges.map(\.location).min() ?? 0, limit)
        let end = min(ranges.map(NSMaxRange).max() ?? 0, limit)
        return NSRange(location: start, length: max(end - start, 0))
    }

    func selectionMoved(stillSelecting: Bool) {
        guard !isApplying, !isComposing else {
            return
        }
        controller.selectionMoved(to: layout.range(pages[0].text.selectedRange()), byTyping: isTyping)
        guard !stillSelecting else {
            return
        }
        refreshHandles()
        if !isTyping {
            followSelection()
        }
    }

    func shouldChange(_ ranges: [NSRange], replacements: [String]?) -> Bool {
        guard !isApplying, !controller.isTrashed, let replacements, !ranges.isEmpty else {
            return false
        }
        if ranges.count == 1, layout.isNative(ranges[0], replacement: replacements[0]) {
            if beforeTyping == nil {
                beforeTyping = controller.selection
            }
            return true
        }
        let range = layout.range(singleRange(ranges))
        let text = replacements.first ?? ""
        if text.isEmpty {
            controller.deleteText(range)
        } else {
            controller.selection = range
            controller.insertText(text)
        }
        return false
    }

    func textChanged(in view: PageTextView) {
        guard !isApplying, let index = layout.editedBlock else {
            return
        }
        guard !view.hasMarkedText() else {
            layout.remeasure(index)
            syncPages()
            refreshHint()
            return
        }
        commitNativeEdit()
    }

    func commitNativeEdit() {
        guard let edit = layout.takeNativeEdit() else {
            beforeTyping = nil
            return
        }
        let before = beforeTyping ?? controller.selection
        beforeTyping = nil
        layout.finishNativeEdit(at: edit.index, content: edit.content)
        controller.selectionMoved(to: layout.range(pages[0].text.selectedRange()), byTyping: true)
        controller.typed(edit.content, at: edit.index, from: before)
        layout.remeasure(edit.index)
        syncPages()
        refreshOverlays()
    }

    func willInsert(in view: PageTextView) {
        guard !view.hasMarkedText() else {
            return
        }
        isTyping = true
        if controller.selection.isEmpty, let placeholder = controller.placeholder(at: controller.selection.start) {
            controller.selection = placeholder
            applySelection()
        }
        view.typingAttributes = layout.typingAttributes(controller.activeStyle.withoutPlaceholder, at: view.selectedRange().location)
    }

    func didInsert(_ text: String, in view: PageTextView) {
        isTyping = false
        guard !view.hasMarkedText() else {
            return
        }
        commitNativeEdit()
        controller.selectionMoved(to: layout.range(pages[0].text.selectedRange()), byTyping: true)
        controller.pendingStyle = nil
        controller.afterTyping(text)
        followSelection()
    }

    func prepareComposition(in view: PageTextView) {
        guard !controller.isTrashed else {
            return
        }
        if !layout.isNative(view.selectedRange(), replacement: "") {
            if !controller.selection.isEmpty {
                controller.deleteText(controller.selection)
            }
            if controller.activeBlock.isObject {
                controller.openParagraph()
            }
        }
        willInsert(in: view)
        isTyping = false
    }

    func deleteBackward(in view: PageTextView, native: () -> Void) {
        let range = controller.selection
        guard !view.hasMarkedText() else {
            native()
            return
        }
        guard range.isEmpty else {
            deleteRange(range, in: view, native: native)
            return
        }
        let caret = range.start
        if let placeholder = controller.placeholder(at: caret, touching: true), placeholder.start < caret {
            controller.deleteText(placeholder)
            return
        }
        guard !controller.deleteBackwardAtStart() else {
            return
        }
        if caret.offset == 0 {
            guard caret.block > 0 else {
                return
            }
            let previous = DocumentPosition(block: caret.block - 1, offset: controller.engine.content(at: caret.block - 1).displayLength)
            controller.deleteText(DocumentRange(previous, caret))
            return
        }
        guard let active = controller.activeTable else {
            deleteRange(DocumentRange(block: caret.block, caret.offset - 1..<caret.offset), in: view, native: native)
            return
        }
        if active.table.cell(at: caret.offset).offset > 0 {
            native()
        }
    }

    func deleteForward(in view: PageTextView, native: () -> Void) {
        let range = controller.selection
        guard !view.hasMarkedText() else {
            native()
            return
        }
        guard range.isEmpty else {
            deleteRange(range, in: view, native: native)
            return
        }
        let caret = range.start
        if let placeholder = controller.placeholder(at: caret, touching: true), placeholder.end > caret {
            controller.deleteText(placeholder)
            return
        }
        let length = controller.engine.content(at: caret.block).displayLength
        if caret.offset == length {
            if caret.block + 1 < controller.engine.order.count {
                controller.deleteText(DocumentRange(caret, DocumentPosition(block: caret.block + 1, offset: 0)))
            }
            return
        }
        guard let active = controller.activeTable else {
            deleteRange(DocumentRange(block: caret.block, caret.offset..<caret.offset + 1), in: view, native: native)
            return
        }
        let cell = active.table.cell(at: caret.offset)
        if cell.offset < active.table[cell.position].content.count {
            native()
        }
    }

    func deleteRange(_ range: DocumentRange, in view: PageTextView, native: () -> Void) {
        if layout.isNative(layout.characters(in: range), replacement: "") {
            isTyping = true
            native()
            isTyping = false
        } else {
            controller.deleteText(range)
        }
    }

    struct Hit {
        let position: DocumentPosition
        let isOnGlyph: Bool
        let glyph: Int
    }

    func hit(_ point: NSPoint, in view: PageTextView) -> Hit? {
        guard let container = view.textContainer, layout.storage.length > 0 else {
            return nil
        }
        let glyph = layout.manager.glyphIndex(for: point, in: container)
        let rect = layout.manager.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
        let character = layout.manager.characterIndexForGlyph(at: glyph)
        return Hit(position: layout.position(at: character), isOnGlyph: rect.contains(point), glyph: glyph)
    }

    func checkbox(at point: NSPoint, hit: Hit) -> Int? {
        guard layout.blocks[hit.position.block].content.textBlock?.kind == .checkbox else {
            return nil
        }
        let first = layout.manager.glyphIndexForCharacter(at: layout.offsets[hit.position.block])
        let frame = PageLayoutManager.checkboxFrame(in: layout.manager.markerFrame(forGlyphAt: first, at: .zero))
        return frame.insetBy(dx: -3, dy: -3).contains(point) ? hit.position.block : nil
    }

    func link(at hit: Hit) -> URL? {
        guard hit.isOnGlyph else {
            return nil
        }
        let range = DocumentRange(block: hit.position.block, hit.position.offset..<hit.position.offset + 1)
        return controller.engine.inlineStyles(in: range).first?.link.flatMap(URL.init(string:))
    }

    func mouseDown(_ event: NSEvent, in view: PageTextView) -> Bool {
        let point = view.containerPoint(event)
        guard let hit = hit(point, in: view) else {
            return false
        }
        if !controller.isTrashed, let index = checkbox(at: point, hit: hit) {
            controller.toggleCheckbox(at: index)
            return true
        }
        if event.modifierFlags.contains(.command), let url = link(at: hit) {
            NSWorkspace.shared.open(url)
            return true
        }
        if layout.blocks[hit.position.block].content.isObject, hit.isOnGlyph, !event.modifierFlags.contains(.shift) {
            commitEditing()
            scroll.window?.makeFirstResponder(view)
            controller.select(DocumentRange(block: hit.position.block, 0..<1))
            return true
        }
        if hit.position.block == layout.blocks.count - 1, !hit.isOnGlyph, !controller.isTrashed, controller.engine.content(at: hit.position.block).textBlock == nil {
            let bottom = layout.manager.usedRect(for: layout.containers[pages.count - 1]).maxY
            if point.y > bottom {
                scroll.window?.makeFirstResponder(view)
                controller.appendParagraph()
                return true
            }
        }
        return false
    }

    func mouseUp(clicks: Int, isExtending: Bool) {
        guard clicks == 1, !isExtending, controller.selection.isEmpty, let placeholder = controller.placeholder(at: controller.selection.start, touching: true) else {
            return
        }
        controller.select(placeholder)
    }

    func cursor(for event: NSEvent, in view: PageTextView) -> NSCursor? {
        let point = view.containerPoint(event)
        guard let hit = hit(point, in: view) else {
            return nil
        }
        if checkbox(at: point, hit: hit) != nil {
            return .pointingHand
        }
        if event.modifierFlags.contains(.command), link(at: hit) != nil {
            return .pointingHand
        }
        return layout.blocks[hit.position.block].content.isObject && hit.isOnGlyph ? .arrow : nil
    }

    func openContextMenu(_ event: NSEvent, in view: PageTextView) {
        guard let content = view.window?.contentView else {
            return
        }
        commitEditing()
        let location = content.convert(event.locationInWindow, from: nil)
        let point = CGPoint(x: location.x, y: content.isFlipped ? location.y : content.bounds.height - location.y)
        let target = contextTarget(at: view.containerPoint(event), in: view)
        onContextMenu?(point, target)
    }

    func contextTarget(at point: NSPoint, in view: PageTextView) -> ContextTarget {
        scroll.window?.makeFirstResponder(view)
        guard let hit = hit(point, in: view) else {
            return .text
        }
        let content = controller.engine.content(at: hit.position.block)
        let selected = controller.selection
        let isInside = !selected.isEmpty && hit.position >= selected.start && hit.position < selected.end
        if content.isObject {
            controller.select(DocumentRange(block: hit.position.block, 0..<1))
            return content.imageBlock == nil ? .object : .image
        }
        let character = layout.location(of: hit.position)
        if let word = misspelling(at: character) {
            controller.select(layout.range(word.range))
            return .misspelling(word.range, word.guesses)
        }
        if !isInside {
            if let placeholder = controller.placeholder(at: hit.position, touching: true) {
                controller.select(placeholder)
            } else {
                controller.select(DocumentRange(hit.position))
            }
        }
        return content.tableBlock == nil ? .text : .table
    }

    func misspelling(at character: Int) -> (range: NSRange, guesses: [String])? {
        guard pages[0].text.isContinuousSpellCheckingEnabled, character < layout.storage.length else {
            return nil
        }
        let string = layout.storage.string as NSString
        let paragraph = string.paragraphRange(for: NSRange(location: character, length: 0))
        let text = string.substring(with: paragraph)
        let checker = NSSpellChecker.shared
        var cursor = 0
        while cursor < paragraph.length {
            let range = checker.checkSpelling(of: text, startingAt: cursor, language: nil, wrap: false, inSpellDocumentWithTag: pages[0].text.spellCheckerDocumentTag, wordCount: nil)
            guard range.length > 0 else {
                return nil
            }
            let found = NSRange(location: paragraph.location + range.location, length: range.length)
            if NSLocationInRange(character, found) {
                let guesses = checker.guesses(forWordRange: range, in: text, language: nil, inSpellDocumentWithTag: pages[0].text.spellCheckerDocumentTag) ?? []
                return (found, Array(guesses.prefix(5)))
            }
            cursor = NSMaxRange(range)
        }
        return nil
    }

    func learn(_ range: NSRange) {
        let word = (layout.storage.string as NSString).substring(with: range)
        NSSpellChecker.shared.learnWord(word)
        recheck()
    }

    func ignore(_ range: NSRange) {
        let word = (layout.storage.string as NSString).substring(with: range)
        NSSpellChecker.shared.ignoreWord(word, inSpellDocumentWithTag: pages[0].text.spellCheckerDocumentTag)
        recheck()
    }

    func recheck() {
        layout.manager.removeTemporaryAttribute(.spellingState, forCharacterRange: NSRange(location: 0, length: layout.storage.length))
        pages[0].text.isContinuousSpellCheckingEnabled = false
        pages[0].text.isContinuousSpellCheckingEnabled = true
    }

    func replaceMisspelling(_ range: NSRange, with word: String) {
        let target = layout.range(range)
        controller.perform("Correction") {
            let style = controller.engine.inlineStyles(in: target).first ?? .plain
            return DocumentRange(controller.engine.replace(target, with: StyledText(word, style: style)))
        }
    }

    func drop(_ info: any NSDraggingInfo, in view: PageTextView) -> Bool {
        let pasteboard = info.draggingPasteboard
        let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        if !urls.isEmpty, onImport?(urls) == true {
            return true
        }
        guard !controller.isTrashed else {
            return false
        }
        let location = view.convert(info.draggingLocation, from: nil)
        let position = layout.position(at: min(view.characterIndexForInsertion(at: location), layout.storage.length - 1))
        let source = info.draggingSource as? PageTextView
        scroll.window?.makeFirstResponder(view)
        if source?.editor === self, info.draggingSourceOperationMask.contains(.move) {
            controller.move(controller.selection, to: position)
            return true
        }
        controller.select(DocumentRange(position))
        controller.paste(from: pasteboard)
        return true
    }
}
