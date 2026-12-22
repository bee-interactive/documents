import AppKit
import DocCore

final class PageTextView: NSTextView {
    weak var editor: PageEditor?
    var origin = NSPoint(x: PageFormat.margin, y: PageFormat.margin)

    override var textContainerOrigin: NSPoint {
        origin
    }

    func configure() {
        isRichText = true
        importsGraphics = false
        allowsUndo = false
        drawsBackground = false
        isVerticallyResizable = false
        isHorizontallyResizable = false
        usesFontPanel = false
        usesRuler = false
        usesFindPanel = false
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticLinkDetectionEnabled = false
        isAutomaticDataDetectionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isAutomaticTextCompletionEnabled = false
        isGrammarCheckingEnabled = false
        inlinePredictionType = .no
        writingToolsBehavior = .none
        insertionPointColor = Palette.accent
        selectedTextAttributes = [.backgroundColor: Palette.selectionTint]
        registerForDraggedTypes(readablePasteboardTypes)
    }

    override var undoManager: UndoManager? {
        nil
    }

    override func setSelectedRanges(_ ranges: [NSValue], affinity: NSSelectionAffinity, stillSelecting: Bool) {
        guard let editor else {
            super.setSelectedRanges(ranges, affinity: affinity, stillSelecting: stillSelecting)
            return
        }
        super.setSelectedRanges([NSValue(range: editor.singleRange(ranges.map(\.rangeValue)))], affinity: affinity, stillSelecting: stillSelecting)
        editor.selectionMoved(stillSelecting: stillSelecting)
    }

    override func selectionRange(forProposedRange proposedCharRange: NSRange, granularity: NSSelectionGranularity) -> NSRange {
        let range = super.selectionRange(forProposedRange: proposedCharRange, granularity: granularity)
        guard granularity == .selectByParagraph, range.length > 0, (string as NSString).character(at: NSMaxRange(range) - 1) == 10 else {
            return range
        }
        return NSRange(location: range.location, length: range.length - 1)
    }

    override func shouldChangeText(inRanges affectedRanges: [NSValue], replacementStrings: [String]?) -> Bool {
        guard let editor else {
            return super.shouldChangeText(inRanges: affectedRanges, replacementStrings: replacementStrings)
        }
        return editor.shouldChange(affectedRanges.map(\.rangeValue), replacements: replacementStrings)
            && super.shouldChangeText(inRanges: affectedRanges, replacementStrings: replacementStrings)
    }

    override func didChangeText() {
        super.didChangeText()
        editor?.textChanged(in: self)
    }

    override func insertText(_ string: Any, replacementRange: NSRange) {
        let text = (string as? NSAttributedString)?.string ?? string as? String ?? ""
        editor?.willInsert(in: self)
        super.insertText(text, replacementRange: replacementRange)
        editor?.didInsert(text, in: self)
    }

    override func setMarkedText(_ string: Any, selectedRange: NSRange, replacementRange: NSRange) {
        if !hasMarkedText() {
            editor?.prepareComposition(in: self)
        }
        super.setMarkedText(string, selectedRange: selectedRange, replacementRange: replacementRange)
    }

    override func unmarkText() {
        super.unmarkText()
        editor?.commitNativeEdit()
    }

    override func insertNewline(_ sender: Any?) {
        if NSApp.currentEvent?.modifierFlags.contains(.shift) == true {
            editor?.controller.insertLineBreak()
        } else {
            editor?.controller.insertBreak()
        }
    }

    override func insertParagraphSeparator(_ sender: Any?) {
        editor?.controller.insertBreak()
    }

    override func insertLineBreak(_ sender: Any?) {
        editor?.controller.insertLineBreak()
    }

    override func insertNewlineIgnoringFieldEditor(_ sender: Any?) {
        editor?.controller.insertLineBreak()
    }

    override func insertContainerBreak(_ sender: Any?) {
        editor?.controller.insertPageBreak()
    }

    override func insertTab(_ sender: Any?) {
        guard editor?.controller.handleTab(backward: false) != true else {
            return
        }
        super.insertTab(sender)
    }

    override func insertBacktab(_ sender: Any?) {
        _ = editor?.controller.handleTab(backward: true)
    }

    override func deleteBackward(_ sender: Any?) {
        editor?.deleteBackward(in: self) { super.deleteBackward(sender) }
    }

    override func deleteForward(_ sender: Any?) {
        editor?.deleteForward(in: self) { super.deleteForward(sender) }
    }

    override func moveDown(_ sender: Any?) {
        let before = editor?.controller.selection
        super.moveDown(sender)
        if let editor, let before, editor.hasReachedEnd(from: before) {
            editor.controller.appendParagraph()
        }
    }

    override func cancelOperation(_ sender: Any?) {
        if editor?.controller.search.isShown == true {
            editor?.controller.closeSearch()
        }
    }

    override func complete(_ sender: Any?) {}

    override func copy(_ sender: Any?) {
        editor?.controller.copySelection(to: .general)
    }

    override func cut(_ sender: Any?) {
        editor?.controller.cutSelection(to: .general)
    }

    override func delete(_ sender: Any?) {
        guard let controller = editor?.controller, !controller.selection.isEmpty else {
            return
        }
        controller.deleteText(controller.selection)
    }

    override func paste(_ sender: Any?) {
        editor?.controller.paste(from: .general)
    }

    override func pasteAsRichText(_ sender: Any?) {
        editor?.controller.paste(from: .general)
    }

    override func pasteAsPlainText(_ sender: Any?) {
        editor?.controller.paste(from: .general, plain: true)
    }

    override func changeFont(_ sender: Any?) {}

    override func changeColor(_ sender: Any?) {}

    override func changeAttributes(_ sender: Any?) {}

    override var writablePasteboardTypes: [NSPasteboard.PasteboardType] {
        [DocumentController.pasteboardType, .string, .html, .rtf]
    }

    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] {
        [DocumentController.pasteboardType, .fileURL, .html, .rtf, .string] + DocumentController.imageTypes
    }

    override func writeSelection(to pboard: NSPasteboard, types: [NSPasteboard.PasteboardType]) -> Bool {
        editor?.controller.copySelection(to: pboard)
        return editor != nil
    }

    override func readSelection(from pboard: NSPasteboard) -> Bool {
        editor?.controller.paste(from: pboard)
        return editor != nil
    }

    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        super.draggingExited(sender)
        return editor?.drop(sender, in: self) ?? false
    }

    override func validateUserInterfaceItem(_ item: any NSValidatedUserInterfaceItem) -> Bool {
        guard let controller = editor?.controller else {
            return super.validateUserInterfaceItem(item)
        }
        switch item.action {
        case #selector(copy(_:)):
            return !controller.selection.isEmpty
        case #selector(cut(_:)), #selector(delete(_:)):
            return !controller.selection.isEmpty && !controller.isTrashed
        case #selector(paste(_:)), #selector(pasteAsRichText(_:)):
            return !controller.isTrashed && NSPasteboard.general.availableType(from: readablePasteboardTypes) != nil
        case #selector(pasteAsPlainText(_:)):
            return !controller.isTrashed && NSPasteboard.general.availableType(from: [.string]) != nil
        default:
            return super.validateUserInterfaceItem(item)
        }
    }

    override func mouseDown(with event: NSEvent) {
        guard editor?.mouseDown(event, in: self) != true else {
            return
        }
        super.mouseDown(with: event)
        editor?.mouseUp(clicks: event.clickCount, isExtending: event.modifierFlags.contains(.shift))
    }

    override func mouseMoved(with event: NSEvent) {
        super.mouseMoved(with: event)
        editor?.cursor(for: event, in: self)?.set()
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        editor?.openContextMenu(event, in: self)
        return nil
    }

    func containerPoint(_ event: NSEvent) -> NSPoint {
        let point = convert(event.locationInWindow, from: nil)
        return NSPoint(x: point.x - origin.x, y: point.y - origin.y)
    }
}
