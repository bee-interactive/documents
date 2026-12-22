import DocCore
import Foundation

extension DocumentController {
    var activeStyle: InlineStyle {
        _ = revision
        if let pendingStyle {
            return pendingStyle
        }
        let range = engine.clamped(selection)
        guard !range.isEmpty else {
            return engine.typingStyle(at: range.start)
        }
        let styles = engine.inlineStyles(in: range)
        guard let first = styles.first else {
            return .plain
        }
        return styles.dropFirst().reduce(first.withoutPlaceholder) { common, style in
            InlineStyle(
                common.traits.intersection(style.traits),
                color: common.color == style.color ? common.color : nil,
                highlight: common.highlight == style.highlight ? common.highlight : nil,
                link: common.link == style.link ? common.link : nil
            )
        }
    }

    var activeBlock: BlockContent {
        _ = revision
        return engine.content(at: engine.clamped(selection).start.block)
    }

    var activeKind: TextKind? {
        activeBlock.textBlock?.kind
    }

    var activeAlignment: ParagraphAlignment? {
        switch activeBlock {
        case let .text(block): block.alignment
        case let .table(table): table[table.cell(at: selection.start.offset).position].alignment
        case let .image(image): image.alignment
        case .divider, .pageBreak: nil
        }
    }

    var activeTable: (index: Int, table: TableBlock, position: CellPosition)? {
        let start = engine.clamped(selection).start
        guard case let .table(table) = activeBlock else {
            return nil
        }
        return (start.block, table, table.cell(at: start.offset).position)
    }

    var selectedImage: (index: Int, image: ImageBlock)? {
        guard selection.start.block == selection.end.block, !selection.isEmpty, case let .image(image) = activeBlock else {
            return nil
        }
        return (selection.start.block, image)
    }

    var paragraphRange: DocumentRange {
        let range = engine.clamped(selection)
        guard range.end.offset == 0, range.end.block > range.start.block else {
            return range
        }
        return DocumentRange(range.start, DocumentPosition(block: range.end.block - 1, offset: engine.content(at: range.end.block - 1).displayLength))
    }

    func updateStyle(_ change: (inout InlineStyle) -> Void) {
        guard !isTrashed else {
            return
        }
        editor?.commitEditing()
        guard !selection.isEmpty else {
            var style = activeStyle
            change(&style)
            pendingStyle = style
            editor?.typingStyleChanged()
            return
        }
        let range = selection
        perform("Mise en forme") {
            engine.format(range, change)
            return range
        }
    }

    func toggle(_ trait: InlineTraits) {
        let isOn = activeStyle.traits.contains(trait)
        updateStyle { style in
            if isOn {
                style.traits.subtract(trait)
            } else {
                style.traits.formUnion(trait)
            }
        }
    }

    func setTextColor(_ color: TextColor?) {
        updateStyle { $0.color = color }
    }

    func setHighlight(_ color: TextColor?) {
        updateStyle { $0.highlight = color }
    }

    func align(_ alignment: ParagraphAlignment) {
        let range = paragraphRange
        perform("Alignement") {
            engine.align(range, alignment)
            return selection
        }
    }

    func setKind(_ kind: TextKind) {
        let range = paragraphRange
        perform("Style de paragraphe") {
            engine.updateTextBlocks(range) { $0.become(kind) }
            return selection
        }
    }

    func toggleList(_ kind: TextKind) {
        setKind(activeKind == kind ? .body : kind)
    }

    @discardableResult
    func changeLevel(by step: Int) -> Bool {
        let range = paragraphRange
        let blocks = range.blocks.compactMap { engine.content(at: $0).textBlock }
        guard !blocks.isEmpty, blocks.allSatisfy(\.kind.isList) else {
            return false
        }
        perform("Niveau de liste") {
            engine.updateTextBlocks(range) { $0.level = min(max($0.level + step, 0), TextKind.maximumLevel) }
            return selection
        }
        return true
    }

    func toggleCheckboxes() {
        let range = paragraphRange
        perform("Case à cocher") {
            engine.updateTextBlocks(range) { block in
                if block.kind == .checkbox {
                    block.isChecked.toggle()
                }
            }
            return selection
        }
    }

    func toggleCheckbox(at index: Int) {
        perform("Case à cocher") {
            engine.updateTextBlocks(DocumentRange(DocumentPosition(block: index, offset: 0))) { $0.isChecked.toggle() }
            return selection
        }
    }

    func insertBreak() {
        let range = engine.clamped(selection)
        if activeBlock.isObject, range.start.block == range.end.block, !range.isEmpty {
            perform("Nouveau paragraphe") {
                engine.insert([.text(TextBlock())], at: range.start.block + 1)
                return DocumentRange(DocumentPosition(block: range.start.block + 1, offset: 0))
            }
            return
        }
        perform("Nouveau paragraphe") {
            let start = range.isEmpty ? range.start : engine.delete(range)
            return DocumentRange(engine.split(at: start))
        }
    }

    func insertLineBreak() {
        insertText(StyledText.lineBreak)
    }

    func insertText(_ text: String) {
        let range = selection
        let style = activeStyle.withoutPlaceholder
        perform("Saisie") {
            guard text.contains(where: { $0.isNewline && String($0) != StyledText.lineBreak }) else {
                return DocumentRange(engine.replace(range, with: StyledText(text, style: style)))
            }
            let start = range.isEmpty ? range.start : engine.delete(range)
            return DocumentRange(engine.insert(PlainText.blocks(from: text), at: start))
        }
    }

    func openParagraph() {
        let start = engine.clamped(selection).start
        let index = start.block + (start.offset == 0 ? 0 : 1)
        perform("Nouveau paragraphe") {
            engine.insert([.text(TextBlock())], at: index)
            return DocumentRange(DocumentPosition(block: index, offset: 0))
        }
    }

    func appendParagraph() {
        guard engine.content(at: engine.order.count - 1).textBlock == nil else {
            return
        }
        perform("Nouveau paragraphe") {
            DocumentRange(engine.paragraph(after: engine.order.count - 1))
        }
    }

    func move(_ range: DocumentRange, to position: DocumentPosition) {
        guard position < range.start || position > range.end else {
            return
        }
        perform("Déplacement") {
            let blocks = engine.fragment(range)
            let target = engine.anchor(DocumentRange(position))
            let isBefore = position < range.start
            if !isBefore, position.block == range.end.block, range.start.block == range.end.block {
                engine.delete(range)
                let shifted = DocumentPosition(block: position.block, offset: position.offset - (range.end.offset - range.start.offset))
                return DocumentRange(engine.insert(blocks, at: shifted))
            }
            guard !isBefore else {
                let source = engine.anchor(range)
                engine.delete(engine.resolve(source))
                return DocumentRange(engine.insert(blocks, at: engine.resolve(target).start))
            }
            let end = engine.anchor(DocumentRange(engine.insert(blocks, at: position)))
            engine.delete(range)
            return engine.resolve(end)
        }
    }

    func deleteText(_ range: DocumentRange) {
        let caret = selection.start
        perform("Suppression") {
            if range.end.offset == 0, range.end.block == range.start.block + 1, range.start.offset == engine.content(at: range.start.block).displayLength {
                let neighbour = caret.block == range.end.block ? range.start.block : range.end.block
                if engine.content(at: neighbour).isObject {
                    engine.remove(neighbour..<neighbour + 1)
                    return DocumentRange(DocumentPosition(block: neighbour < caret.block ? caret.block - 1 : caret.block, offset: caret.offset))
                }
                let isEmpty = engine.content(at: caret.block) == .text(TextBlock())
                if engine.content(at: neighbour).tableBlock != nil, isEmpty, engine.order.count > caret.block + 1 {
                    engine.remove(caret.block..<caret.block + 1)
                    return DocumentRange(neighbour < caret.block ? range.start : DocumentPosition(block: caret.block, offset: 0))
                }
                if engine.content(at: neighbour).tableBlock != nil {
                    return DocumentRange(neighbour < caret.block ? range.start : range.end)
                }
            }
            return DocumentRange(engine.delete(range))
        }
    }

    func deleteBackwardAtStart() -> Bool {
        let caret = engine.clamped(selection).start
        guard selection.isEmpty, caret.offset == 0, case let .text(block) = engine.content(at: caret.block) else {
            return false
        }
        if block.kind.isList, block.level > 0 {
            return changeLevel(by: -1)
        }
        if block.kind.isList || block.kind == .quote || (block.kind != .body && block.content.isEmpty) {
            setKind(.body)
            return true
        }
        return caret.block == 0
    }

    func handleTab(backward: Bool) -> Bool {
        if let active = activeTable {
            moveCell(from: active.position, in: active.table, at: active.index, backward: backward)
            return true
        }
        if changeLevel(by: backward ? -1 : 1) {
            return true
        }
        return selectPlaceholder(backward: backward) || backward
    }

    func moveCell(from position: CellPosition, in table: TableBlock, at index: Int, backward: Bool) {
        let cell = position.row * table.columnCount + position.column + (backward ? -1 : 1)
        guard cell >= 0 else {
            return
        }
        let target = CellPosition(row: cell / table.columnCount, column: cell % table.columnCount)
        guard target.row < table.rowCount else {
            editTable("Nouvelle ligne", selecting: target) { $0.insertRow(at: table.rowCount) }
            return
        }
        select(cellRange(target, in: table, at: index))
    }

    func cellRange(_ position: CellPosition, in table: TableBlock, at index: Int) -> DocumentRange {
        let start = table.offset(of: position)
        return DocumentRange(block: index, start..<start + table[position].content.count)
    }

    func editTable(_ name: String, selecting target: CellPosition, _ change: (inout TableBlock) -> Void) {
        guard let active = activeTable else {
            return
        }
        perform(name) {
            var table = active.table
            change(&table)
            engine.setContent(.table(table), at: active.index)
            let position = CellPosition(row: min(max(target.row, 0), table.rowCount - 1), column: min(max(target.column, 0), table.columnCount - 1))
            return cellRange(position, in: table, at: active.index)
        }
    }

    func insertRow(below: Bool) {
        guard let position = activeTable?.position else {
            return
        }
        let row = position.row + (below ? 1 : 0)
        editTable("Nouvelle ligne", selecting: CellPosition(row: row, column: position.column)) { $0.insertRow(at: row) }
    }

    func insertColumn(right: Bool) {
        guard let position = activeTable?.position else {
            return
        }
        let column = position.column + (right ? 1 : 0)
        editTable("Nouvelle colonne", selecting: CellPosition(row: position.row, column: column)) { $0.insertColumn(at: column) }
    }

    func deleteRow() {
        guard let active = activeTable else {
            return
        }
        guard active.table.rowCount > 1 else {
            deleteBlock(active.index)
            return
        }
        editTable("Suppression de ligne", selecting: active.position) { $0.deleteRow(at: active.position.row) }
    }

    func deleteColumn() {
        guard let active = activeTable else {
            return
        }
        guard active.table.columnCount > 1 else {
            deleteBlock(active.index)
            return
        }
        editTable("Suppression de colonne", selecting: active.position) { $0.deleteColumn(at: active.position.column) }
    }

    func deleteBlock(_ index: Int) {
        perform("Suppression") {
            engine.remove(index..<index + 1)
            return DocumentRange(DocumentPosition(block: index, offset: 0))
        }
    }

    func insertObject(_ content: BlockContent, name: String) {
        let range = selection
        perform(name) {
            let start = range.isEmpty ? range.start : engine.delete(range)
            return DocumentRange(engine.insertObject(content, at: start))
        }
    }

    func insertTable(rows: Int = 3, columns: Int = 3) {
        insertObject(.table(TableBlock(rowCount: rows, columnCount: columns)), name: "Tableau")
    }

    func insertDivider() {
        insertObject(.divider, name: "Séparateur")
    }

    func insertPageBreak() {
        insertObject(.pageBreak, name: "Saut de page")
    }

    @discardableResult
    func insertImages(_ files: [(data: Data, name: String)]) -> Bool {
        let blocks = files.compactMap { images.block(for: $0.data, name: $0.name, in: format) }
        for block in blocks {
            insertObject(.image(block), name: "Image")
        }
        return !blocks.isEmpty
    }

    func resizeImage(at index: Int, toWidth width: Double) {
        guard case let .image(image) = engine.content(at: index) else {
            return
        }
        perform("Taille de l’image") {
            engine.setContent(.image(image.resized(toWidth: width, limit: format.contentWidth, ceiling: format.contentHeight)), at: index)
            return selection
        }
    }

    func scaleImage(by factor: Double) {
        guard let selected = selectedImage else {
            return
        }
        resizeImage(at: selected.index, toWidth: selected.image.width * factor)
    }

    func setImageName(_ name: String, at index: Int) {
        guard case var .image(image) = engine.content(at: index) else {
            return
        }
        image.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        perform("Description de l’image") {
            engine.setContent(.image(image), at: index)
            return selection
        }
    }

    var linkRange: DocumentRange? {
        let caret = engine.clamped(selection).start
        guard selection.isEmpty else {
            return activeStyle.link == nil ? nil : selection
        }
        let base: Int
        let text: StyledText
        let offset: Int
        switch engine.content(at: caret.block) {
        case let .text(block):
            (base, text, offset) = (0, block.content, caret.offset)
        case let .table(table):
            let cell = table.cell(at: caret.offset)
            (base, text, offset) = (caret.offset - cell.offset, table[cell.position].content, cell.offset)
        case .image, .divider, .pageBreak:
            return nil
        }
        let runs = text.spans.filter { $0.style.link != nil }
        guard let run = runs.first(where: { $0.start <= offset && $0.end >= offset }), let link = run.style.link else {
            return nil
        }
        let linked = runs.filter { $0.style.link == link }
        var start = run.start
        var end = run.end
        while let previous = linked.first(where: { $0.end == start }) {
            start = previous.start
        }
        while let next = linked.first(where: { $0.start == end }) {
            end = next.end
        }
        return DocumentRange(block: caret.block, base + start..<base + end)
    }

    var activeLink: String? {
        _ = revision
        return linkRange.flatMap { engine.inlineStyles(in: $0).first?.link }
    }

    static func normalizedLink(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains(" ") else {
            return nil
        }
        if let scheme = URL(string: trimmed)?.scheme?.lowercased(), ["http", "https", "mailto", "tel"].contains(scheme) {
            return trimmed
        }
        if trimmed.contains("@"), !trimmed.contains("/") {
            return "mailto:" + trimmed
        }
        return trimmed.contains(".") && URL(string: "https://" + trimmed) != nil ? "https://" + trimmed : nil
    }

    @discardableResult
    func setLink(_ text: String) -> Bool {
        guard let link = Self.normalizedLink(text) else {
            return false
        }
        let range = linkRange ?? selection
        perform("Lien") {
            guard range.isEmpty else {
                engine.format(range) { $0.link = link }
                return DocumentRange(range.end)
            }
            return DocumentRange(engine.insert(StyledText(text.trimmingCharacters(in: .whitespacesAndNewlines), style: InlineStyle(link: link)), at: range.start))
        }
        return true
    }

    func removeLink() {
        guard let range = linkRange else {
            return
        }
        perform("Lien") {
            engine.format(range) { $0.link = nil }
            return selection
        }
    }

    func selectPlaceholder(backward: Bool = false) -> Bool {
        let placeholders = engine.placeholders
        guard !placeholders.isEmpty else {
            return false
        }
        let range = engine.clamped(selection)
        let target = backward
            ? placeholders.last { $0.end <= range.start && $0 != range } ?? placeholders[placeholders.count - 1]
            : placeholders.first { $0.start >= range.end && $0 != range } ?? placeholders[0]
        select(target)
        return true
    }

    func placeholder(at position: DocumentPosition, touching: Bool = false) -> DocumentRange? {
        let position = engine.clamped(position)
        return engine.placeholders.first { range in
            range.start.block == position.block && (touching
                ? range.start.offset <= position.offset && range.end.offset >= position.offset
                : range.start.offset < position.offset && range.end.offset > position.offset)
        }
    }

    func afterTyping(_ typed: String) {
        let caret = engine.clamped(selection).start
        guard selection.isEmpty, caret.offset > 0, typed.count == 1 else {
            return
        }
        if case let .text(block) = engine.content(at: caret.block), let match = InputShortcut.match(block, typed: typed, caret: caret.offset) {
            perform("Raccourci") {
                DocumentRange(engine.apply(match.shortcut, length: match.length, at: caret.block))
            }
            return
        }
        guard smartTypography() else {
            return
        }
        let text = engine.content(at: caret.block).displayText as NSString
        let previous = caret.offset > 1 ? text.substring(with: text.rangeOfComposedCharacterSequence(at: caret.offset - 2)).first : nil
        guard let replacement = Typography.replacement(for: typed, after: previous) else {
            return
        }
        let style = engine.typingStyle(at: caret)
        perform("Typographie") {
            DocumentRange(engine.replace(DocumentRange(block: caret.block, caret.offset - 1..<caret.offset), with: StyledText(replacement, style: style)))
        }
    }

    func fill(with letter: Letter) {
        perform("Lettre") {
            engine.replaceContents(with: letter.blocks)
            return DocumentRange(DocumentPosition(block: 0, offset: 0))
        }
        _ = selectPlaceholder()
        editor?.focusText()
    }
}
