import Foundation
@testable import DocCore

func node(_ index: UInt8) -> UUID {
    UUID(uuid: (index, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, index, index, index))
}

func engine(_ contents: [BlockContent] = [], node id: UUID = node(1)) -> DocumentEngine {
    DocumentEngine(document: TextDocument(contents: contents), clock: HybridLogicalClock(node: id, physicalTime: { 1_000 }))
}

func twin(_ engine: DocumentEngine, node id: UUID = node(2), time: Int64 = 2_000) -> DocumentEngine {
    DocumentEngine(document: engine.document, clock: HybridLogicalClock(node: id, physicalTime: { time }))
}

func text(_ content: StyledText, _ kind: TextKind = .body) -> BlockContent {
    .text(TextBlock(kind, content))
}

func at(_ block: Int, _ offset: Int) -> DocumentPosition {
    DocumentPosition(block: block, offset: offset)
}

extension DocumentEngine {
    var texts: [String] {
        contents.map(\.displayText)
    }

    var kinds: [TextKind?] {
        contents.map { $0.textBlock?.kind }
    }
}

let bold = InlineStyle(.bold)
let pixel = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==")!
