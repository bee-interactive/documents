import Foundation

public struct BlockState: Hashable, Sendable {
    public var order: String?
    public var content: BlockContent?

    public init(order: String?, content: BlockContent?) {
        self.order = order
        self.content = content
    }
}

public struct DocumentEdit: Sendable {
    public internal(set) var blocks: [BlockID: BlockState] = [:]
    public internal(set) var title: String??
    public internal(set) var format: PageFormat?
    public internal(set) var font: DocumentFont?

    public init() {}

    public var isEmpty: Bool {
        blocks.isEmpty && title == nil && format == nil && font == nil
    }

    public var images: Set<ImageID> {
        Set(blocks.values.compactMap { $0.content?.imageBlock?.image })
    }
}

extension DocumentEngine {
    @discardableResult
    public func record(_ body: () -> Void) -> DocumentEdit {
        guard recording == nil else {
            body()
            return DocumentEdit()
        }
        recording = DocumentEdit()
        body()
        let edit = recording ?? DocumentEdit()
        recording = nil
        return edit.withoutNoOps(in: document)
    }

    @discardableResult
    public func revert(_ edit: DocumentEdit) -> DocumentEdit {
        record {
            if let title = edit.title {
                setTitle(title)
            }
            if let format = edit.format {
                setFormat(format)
            }
            if let font = edit.font {
                setFont(font)
            }
            apply(edit.blocks)
        }
    }

    func apply(_ states: [BlockID: BlockState]) {
        guard !states.isEmpty else {
            return
        }
        let stamp = clock.tick()
        for (id, state) in states {
            let current = document.blocks[id]
            if state.content != current.flatMap(\.content.value) {
                write(state.content, id: id, stamp: stamp)
            }
            if let order = state.order, order != current?.order.value {
                remember(id)
                document.blocks[id]?.order = Register(order, stamp: stamp)
            }
        }
        reorder()
        touch()
    }
}

extension DocumentEdit {
    func withoutNoOps(in document: TextDocument) -> DocumentEdit {
        var edit = self
        edit.blocks = blocks.filter { id, state in
            let block = document.blocks[id]
            return state.content != block.flatMap(\.content.value) || (state.content != nil && state.order != block?.order.value)
        }
        if let title, title == document.title.value {
            edit.title = nil
        }
        if format == document.format.value {
            edit.format = nil
        }
        if font == document.font.value {
            edit.font = nil
        }
        return edit
    }
}
