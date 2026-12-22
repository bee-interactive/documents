import AppKit
import DocCore
import DocStore
import Observation

protocol DocumentEditing: AnyObject {
    var isComposing: Bool { get }
    func commitEditing()
    func focusText()
    func modelChanged()
    func selectionChanged()
    func typingStyleChanged()
    func revealSelection()
    func selectionFrame() -> CGRect?
    func zoom(_ change: ZoomChange)
}

enum ZoomChange {
    case larger
    case smaller
    case reset
}

final class TypingSession {
    let block: BlockID
    let edit: DocumentEdit
    var last: Date

    init(block: BlockID, edit: DocumentEdit, at date: Date) {
        self.block = block
        self.edit = edit
        last = date
    }
}

@Observable
final class DocumentController: Identifiable {
    static let typingPause: TimeInterval = 3

    let engine: DocumentEngine
    let search = SearchModel()
    var selection = DocumentRange(DocumentPosition(block: 0, offset: 0))
    var pendingStyle: InlineStyle?
    private(set) var revision = 0
    var pageCount = 1
    var currentPage = 1
    var wordCount = 0
    var linkRequest = 0
    @ObservationIgnored let undoManager = UndoManager()
    @ObservationIgnored weak var editor: (any DocumentEditing)?
    @ObservationIgnored var onChange: ((DocumentController) -> Void)?
    @ObservationIgnored var images: ImageLibrary
    @ObservationIgnored var history: HistoryRecorder?
    @ObservationIgnored var smartTypography: () -> Bool = { true }
    @ObservationIgnored var typing: TypingSession?
    @ObservationIgnored var lastTyping = Date.distantPast
    @ObservationIgnored var waiting: TextDocument?
    @ObservationIgnored var waitingTask: Task<Void, Never>?
    @ObservationIgnored var scrollOrigin: CGPoint?
    @ObservationIgnored var undoneImages: Set<ImageID> = []
    @ObservationIgnored private var summary: (revision: Int, title: String, preview: String)?
    @ObservationIgnored private var searchable: (revision: Int, text: String)?
    @ObservationIgnored var counter = WordCounter()

    init(document: TextDocument, node: UUID = DeviceIdentity.node, images: ImageLibrary = ImageLibrary()) {
        engine = DocumentEngine(document: document, clock: HybridLogicalClock(node: node))
        self.images = images
        undoManager.groupsByEvent = false
        wordCount = counter.count(engine)
    }

    var id: DocumentID {
        engine.document.id
    }

    var document: TextDocument {
        waiting.map { engine.document.merged(with: $0) } ?? engine.document
    }

    var summaries: (title: String, preview: String) {
        let current = revision
        if let summary, summary.revision == current {
            return (summary.title, summary.preview)
        }
        let contents = engine.contents
        let source = TextDocument.titleSource(in: contents)
        let title = engine.document.title.value ?? source?.title ?? ""
        let skipped = source.map { $0.title == title ? $0.index : -1 } ?? -1
        var pieces: [String] = []
        var length = 0
        for (index, content) in contents.enumerated() where index != skipped && length < 140 {
            let text = content.readableText.split(whereSeparator: \.isWhitespace).joined(separator: " ")
            if !text.isEmpty {
                pieces.append(text)
                length += text.count
            }
        }
        let preview = String(pieces.joined(separator: " ").prefix(200))
        summary = (current, title, preview)
        return (title, preview)
    }

    var title: String {
        summaries.title
    }

    var preview: String {
        summaries.preview
    }

    var modified: Date {
        _ = revision
        return engine.document.modified
    }

    var trashedAt: Date? {
        _ = revision
        return engine.document.trashed.value
    }

    var isTrashed: Bool {
        trashedAt != nil
    }

    var format: PageFormat {
        _ = revision
        return engine.document.format.value
    }

    var font: DocumentFont {
        _ = revision
        return engine.document.font.value
    }

    var isBlank: Bool {
        _ = revision
        return engine.order.count == 1 && engine.content(at: 0) == .text(TextBlock())
    }

    func matches(_ query: String) -> Bool {
        let wanted = query.trimmingCharacters(in: .whitespacesAndNewlines).searchable
        guard !wanted.isEmpty else {
            return true
        }
        let current = revision
        if searchable?.revision != current {
            let body = engine.contents.map(\.readableText).joined(separator: "\n")
            searchable = (current, (title + "\n" + body).searchable)
        }
        return searchable?.text.contains(wanted) ?? false
    }

    var usedImages: Set<ImageID> {
        document.images.union(undoneImages)
    }

    func changed(by edit: DocumentEdit) {
        undoneImages.formUnion(edit.images)
        revision += 1
        wordCount = counter.count(engine)
        search.refresh(self)
        onChange?(self)
    }

    func endTyping() {
        typing = nil
    }

    func perform(_ name: String, _ body: () -> DocumentRange?) {
        guard !isTrashed else {
            return
        }
        editor?.commitEditing()
        endTyping()
        let before = selection
        let snapshot = history?.snapshotIfDue(of: engine.document)
        var target: DocumentRange?
        let edit = engine.record { target = body() }
        if let target {
            selection = engine.clamped(target)
        } else {
            selection = engine.clamped(selection)
        }
        pendingStyle = nil
        guard !edit.isEmpty else {
            editor?.selectionChanged()
            return
        }
        if let snapshot {
            history?.save(snapshot, reason: .writing)
        }
        changed(by: edit)
        register(edit, name: name, restoring: before)
        editor?.modelChanged()
        editor?.revealSelection()
    }

    func performForAgent(_ body: () -> Void) {
        editor?.commitEditing()
        endTyping()
        let before = selection
        let anchored = engine.anchor(selection)
        let original = engine.document
        let edit = engine.record(body)
        selection = engine.resolve(anchored)
        guard !edit.isEmpty else {
            return
        }
        pendingStyle = nil
        history?.saveBeforeAgent(original)
        changed(by: edit)
        register(edit, name: "Assistant", restoring: before)
        editor?.modelChanged()
    }

    func undo() {
        editor?.commitEditing()
        if undoManager.canUndo {
            undoManager.undo()
        }
    }

    func redo() {
        editor?.commitEditing()
        if undoManager.canRedo {
            undoManager.redo()
        }
    }

    func register(_ edit: DocumentEdit, name: String, restoring: DocumentRange) {
        let current = selection
        let grouped = !undoManager.isUndoing && !undoManager.isRedoing
        if grouped {
            undoManager.beginUndoGrouping()
        }
        undoManager.registerUndo(withTarget: self) { controller in
            MainActor.assumeIsolated {
                controller.revert(edit, name: name, restoring: restoring, then: current)
            }
        }
        undoManager.setActionName(name)
        if grouped {
            undoManager.endUndoGrouping()
        }
    }

    func revert(_ edit: DocumentEdit, name: String, restoring: DocumentRange, then next: DocumentRange) {
        editor?.commitEditing()
        endTyping()
        let inverse = engine.revert(edit)
        selection = engine.clamped(restoring)
        pendingStyle = nil
        changed(by: inverse)
        register(inverse, name: name, restoring: next)
        editor?.modelChanged()
        editor?.revealSelection()
    }

    func typed(_ content: BlockContent, at index: Int, from before: DocumentRange, now: Date = Date()) {
        let snapshot = history?.snapshotIfDue(of: engine.document)
        let edit = engine.record { engine.setContent(content, at: index) }
        guard !edit.isEmpty else {
            return
        }
        if let snapshot {
            history?.save(snapshot, reason: .writing)
        }
        lastTyping = now
        changed(by: edit)
        let block = engine.order[index]
        if let typing, typing.block == block, now.timeIntervalSince(typing.last) < Self.typingPause {
            typing.last = now
            return
        }
        typing = TypingSession(block: block, edit: edit, at: now)
        register(edit, name: "Saisie", restoring: before)
    }

    func select(_ range: DocumentRange) {
        editor?.commitEditing()
        selection = engine.clamped(range)
        pendingStyle = nil
        endTyping()
        editor?.selectionChanged()
        editor?.revealSelection()
    }

    func selectionMoved(to range: DocumentRange, byTyping: Bool) {
        guard range != selection else {
            return
        }
        selection = range
        if !byTyping {
            pendingStyle = nil
            endTyping()
        }
    }

    func setTitle(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != title else {
            return
        }
        perform("Renommage") {
            engine.setTitle(trimmed.isEmpty ? nil : trimmed)
            return nil
        }
    }

    func setFormat(_ format: PageFormat) {
        perform("Format de page") {
            engine.setFormat(format)
            return nil
        }
    }

    func setFont(_ font: DocumentFont) {
        perform("Police") {
            engine.setFont(font)
            return nil
        }
    }

    func trash(at date: Date) {
        editor?.commitEditing()
        engine.setTrashed(date)
        revision += 1
        onChange?(self)
    }

    func restore() {
        engine.setTrashed(nil)
        revision += 1
        onChange?(self)
    }

    @discardableResult
    func absorb(_ remote: TextDocument, now: Date = Date(), immediately: Bool = false) -> Bool {
        let incoming = waiting?.merged(with: remote) ?? remote
        guard immediately || !mustWait(for: incoming, now: now) else {
            waiting = incoming
            scheduleAbsorption()
            return true
        }
        waiting = nil
        waitingTask?.cancel()
        waitingTask = nil
        let anchored = engine.anchor(selection)
        let before = engine.document
        let outcome = engine.merge(incoming)
        if !outcome.lostHere.isEmpty {
            history?.save(before, reason: .conflict)
        }
        if !outcome.lostThere.isEmpty {
            history?.save(incoming, reason: .conflict)
        }
        guard outcome.changed else {
            return false
        }
        endTyping()
        selection = engine.resolve(anchored)
        revision += 1
        wordCount = counter.count(engine)
        search.refresh(self)
        editor?.modelChanged()
        return true
    }

    func mustWait(for remote: TextDocument, now: Date) -> Bool {
        guard let editor else {
            return false
        }
        if editor.isComposing {
            return true
        }
        guard now.timeIntervalSince(lastTyping) < Self.typingPause else {
            return false
        }
        let id = engine.order[min(selection.start.block, engine.order.count - 1)]
        guard let mine = engine.document.blocks[id], let theirs = remote.blocks[id] else {
            return false
        }
        return mine.merged(with: theirs).content.value != mine.content.value
    }

    func scheduleAbsorption() {
        waitingTask?.cancel()
        waitingTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, let self, let waiting else {
                return
            }
            absorb(waiting)
        }
    }

    func restoreVersion(_ version: TextDocument) {
        history?.save(engine.document, reason: .restoration)
        perform("Restauration") {
            engine.replaceContents(with: version.contents)
            engine.setTitle(version.title.value)
            engine.setFormat(version.format.value)
            engine.setFont(version.font.value)
            return DocumentRange(DocumentPosition(block: 0, offset: 0))
        }
    }
}

struct WordCounter {
    private var counts: [BlockID: (content: BlockContent, count: Int)] = [:]

    mutating func count(_ engine: DocumentEngine) -> Int {
        var next: [BlockID: (content: BlockContent, count: Int)] = [:]
        next.reserveCapacity(engine.order.count)
        var total = 0
        for id in engine.order {
            let content = engine.content(of: id)
            let entry = counts[id].flatMap { $0.content == content ? $0 : nil } ?? (content: content, count: content.readableText.wordCount)
            next[id] = entry
            total += entry.count
        }
        counts = next
        return total
    }
}

enum DeviceIdentity {
    static let node = node(in: .standard, host: host)

    static var host: String {
        var bytes = [UInt8](repeating: 0, count: 16)
        var timeout = timespec(tv_sec: 1, tv_nsec: 0)
        gethostuuid(&bytes, &timeout)
        return NSUUID(uuidBytes: bytes).uuidString
    }

    static func node(in defaults: UserDefaults, host: String) -> UUID {
        if defaults.string(forKey: "deviceHost") == host, let stored = defaults.string(forKey: "deviceNode").flatMap(UUID.init(uuidString:)) {
            return stored
        }
        let node = UUID()
        defaults.set(host, forKey: "deviceHost")
        defaults.set(node.uuidString, forKey: "deviceNode")
        return node
    }
}
