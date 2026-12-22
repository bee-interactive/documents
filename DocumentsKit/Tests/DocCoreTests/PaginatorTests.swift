import Testing
@testable import DocCore

struct PaginatorTests {
    func paragraph(_ lines: Int, height: Double = 10, before: Double = 0, _ flow: BlockMetrics.Flow = .paragraph) -> BlockMetrics {
        BlockMetrics(flow, lines: (0..<lines).map { LineMetrics(length: 1, before: $0 == 0 ? before : 0, height: height) })
    }

    func starts(_ blocks: [BlockMetrics], height: Double = 100) -> [[Int]] {
        Paginator.pages(blocks, height: height).map { [$0.block, $0.line] }
    }

    @Test func shortDocumentsHoldOnOnePage() {
        #expect(starts([]) == [[0, 0]])
        #expect(starts([paragraph(10)]) == [[0, 0]])
        #expect(paragraph(3).length == 3)
    }

    @Test func longParagraphsFlowAcrossPages() {
        #expect(starts([paragraph(25)]) == [[0, 0], [0, 10], [0, 20]])
    }

    @Test func noLineIsLeftAloneAtTheTop() {
        #expect(starts([paragraph(11)]) == [[0, 0], [0, 9]])
        #expect(starts([paragraph(21)]) == [[0, 0], [0, 10], [0, 19]])
    }

    @Test func noLineIsLeftAloneAtTheBottom() {
        #expect(starts([paragraph(9), paragraph(4)]) == [[0, 0], [1, 0]])
        #expect(starts([paragraph(8), paragraph(3)]) == [[0, 0], [1, 0]])
        #expect(starts([paragraph(8), paragraph(4)]) == [[0, 0], [1, 2]])
    }

    @Test func headingsStayWithTheNextParagraph() {
        #expect(starts([paragraph(8), paragraph(1, .heading), paragraph(1, .heading), paragraph(3)]) == [[0, 0], [1, 0]])
        #expect(starts([paragraph(9), paragraph(2, .heading), paragraph(1)]) == [[0, 0], [1, 0]])
        #expect(starts([paragraph(8), paragraph(1, .heading), paragraph(1)]) == [[0, 0]])
    }

    @Test func aPageOfHeadingsStillMovesForward() {
        let headings = Array(repeating: paragraph(1, .heading), count: 25)
        #expect(starts(headings) == [[0, 0], [10, 0], [20, 0]])
    }

    @Test func rowsStayWholeAndTheHeaderIsNeverAlone() {
        #expect(starts([paragraph(7), paragraph(3, height: 20, .rows)]) == [[0, 0], [1, 0]])
        #expect(starts([paragraph(5), paragraph(4, height: 20, .rows)]) == [[0, 0], [1, 2]])
    }

    @Test func anImageTooTallForTheRestMovesToTheNextPage() {
        #expect(starts([paragraph(5), paragraph(1, height: 60, .object), paragraph(2)]) == [[0, 0], [1, 0]])
        #expect(starts([paragraph(1, height: 900, .object), paragraph(1)]) == [[0, 0], [1, 0]])
    }

    @Test func pageBreaksStartANewPage() {
        let pause = paragraph(1, .pageBreak)
        #expect(starts([paragraph(1), pause, paragraph(1)]) == [[0, 0], [2, 0]])
        #expect(starts([pause, pause, paragraph(1)]) == [[0, 0], [1, 0], [2, 0]])
        #expect(starts([paragraph(1), pause]) == [[0, 0]])
    }

    @Test func theSpaceBeforeIsIgnoredAtTheTopOfAPage() {
        #expect(starts([paragraph(10), paragraph(10, before: 30)]) == [[0, 0], [1, 0]])
        #expect(starts([paragraph(5), paragraph(5, before: 1)]) == [[0, 0], [1, 3]])
    }

    @Test func pagesAlwaysAdvance() {
        var random = SeededGenerator(state: 4)
        for _ in 0..<200 {
            let flows: [BlockMetrics.Flow] = [.paragraph, .heading, .rows, .object, .pageBreak]
            let blocks = (0..<30).map { _ -> BlockMetrics in
                let flow = flows.randomElement(using: &random)!
                let single = flow == .object || flow == .pageBreak
                return paragraph(single ? 1 : Int.random(in: 1...14, using: &random), height: Double.random(in: 5...60, using: &random), flow)
            }
            let pages = Paginator.pages(blocks, height: 100)
            #expect(zip(pages, pages.dropFirst()).allSatisfy { $0 < $1 })
            #expect(pages.count < 400)
        }
    }
}
