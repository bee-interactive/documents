import Foundation
import Testing
@testable import DocCore

struct BlockTests {
    @Test func everyBlockRoundTrips() throws {
        let blocks: [BlockContent] = [
            text("Simple"),
            .text(TextBlock(.numbered, "Riche", alignment: .right, indent: 12, spaceBefore: 4, level: 2, isChecked: true, start: 3, isSubject: true)),
            .table(TableBlock(rows: [[TableCell("a"), TableCell("b", alignment: .center)]], widths: [1, 3])),
            .image(ImageBlock(image: ImageID(), width: 100, height: 50, alignment: .center, name: "Photo")),
            .divider,
            .pageBreak,
        ]
        let data = try JSONEncoder().encode(blocks)
        #expect(try JSONDecoder().decode([BlockContent].self, from: data) == blocks)
    }

    @Test func lengthsMatchTheDisplayedText() {
        let table = TableBlock(rows: [[TableCell("Été"), TableCell("👩‍👧")], [TableCell(), TableCell("x")]])
        for content in [text("Bonjour"), .table(table), .divider, .pageBreak, .image(ImageBlock(image: ImageID(), width: 1, height: 1))] {
            #expect(content.displayLength == content.displayText.utf16.count)
        }
        #expect(BlockContent.table(table).readableText == "Été 👩‍👧\nx")
        #expect(BlockContent.divider.readableText.isEmpty)
        #expect(text("À " + .placeholder("Nom")).readableText == "À ")
    }

    @Test func changingKindResetsWhatNoLongerApplies() {
        var block = TextBlock(.checkbox, "x", level: 2, isChecked: true)
        block.become(.checkbox)
        #expect(block.isChecked)
        block.become(.bullet)
        #expect(block.level == 2)
        #expect(!block.isChecked)
        block.become(.body)
        #expect(block.level == 0)
        block.indent = 40
        block.become(.numbered)
        #expect(block.indent == 0)
    }

    @Test func imagesKeepTheirProportions() {
        let image = ImageBlock(image: ImageID(), width: 400, height: 200)
        #expect(image.fitting(width: 200, height: 900).height == 100)
        #expect(image.fitting(width: 900, height: 100).width == 200)
        #expect(image.fitting(width: 900, height: 900) == image)
        #expect(image.resized(toWidth: 100, limit: 450, ceiling: 700).height == 50)
        #expect(image.resized(toWidth: 1, limit: 450, ceiling: 700).width == ImageBlock.minimumWidth)
        #expect(image.resized(toWidth: 9_000, limit: 450, ceiling: 700).width == 450)
        let empty = ImageBlock(image: ImageID(), width: 0, height: 0)
        #expect(empty.fitting(width: 10, height: 10) == empty)
        #expect(empty.resized(toWidth: 10, limit: 10, ceiling: 10) == empty)
    }

    @Test func contentAccessorsOnlyMatchTheirType() {
        let image = ImageBlock(image: ImageID(), width: 1, height: 1)
        #expect(BlockContent.image(image).imageBlock == image)
        #expect(BlockContent.divider.imageBlock == nil)
        #expect(BlockContent.divider.tableBlock == nil)
        #expect(BlockContent.divider.isObject)
        #expect(!text("a").isObject)
    }
}

struct TableBlockTests {
    let table = TableBlock(rows: [[TableCell("ab"), TableCell("c")], [TableCell(""), TableCell("def")]])

    @Test func offsetsAndCellsAgree() {
        #expect(table.displayText == "ab\nc\n\ndef")
        for row in 0..<2 {
            for column in 0..<2 {
                let position = CellPosition(row: row, column: column)
                #expect(table.cell(at: table.offset(of: position)).position == position)
            }
        }
        #expect(table.cell(at: 2).offset == 2)
        #expect(table.cell(at: 900).offset == 3)
        #expect(table.offset(of: CellPosition(row: 9, column: 9)) == table.displayLength)
        #expect(table.cells(in: 1..<4).map(\.range) == [1..<2, 0..<1])
    }

    @Test func rowsAreCompletedAndWidthsNormalized() {
        let ragged = TableBlock(rows: [[TableCell("a")], [TableCell("b"), TableCell("c")]], widths: [2, 6])
        #expect(ragged.rows.allSatisfy { $0.count == 2 })
        #expect(ragged.widths == [0.25, 0.75])
        #expect(TableBlock(rows: []).rowCount == 1)
        #expect(TableBlock(rows: ragged.rows, widths: [0, -1]).widths == [0.5, 0.5])
        #expect(TableBlock(rowCount: 0, columnCount: 0).columnCount == 1)
    }

    @Test func rowsAndColumnsCanBeAddedAndRemoved() {
        var table = table
        table[CellPosition(row: 1, column: 1)].alignment = .right
        table.insertRow(at: 2)
        #expect(table.rowCount == 3)
        #expect(table[CellPosition(row: 2, column: 1)].alignment == .right)
        table.insertColumn(at: 0)
        #expect(table.columnCount == 3)
        #expect(abs(table.widths.reduce(0, +) - 1) < 0.000_1)
        #expect(table[CellPosition(row: 0, column: 1)].content == "ab")
        table.deleteColumn(at: 0)
        table.deleteRow(at: 2)
        #expect(table.rows.map { $0.map(\.content) } == self.table.rows.map { $0.map(\.content) })
        table.setWidths([3, 1])
        #expect(table.widths == [0.75, 0.25])
        table.deleteRow(at: 9)
        table.deleteRow(at: 0)
        table.deleteRow(at: 0)
        table.deleteColumn(at: 0)
        table.deleteColumn(at: 0)
        #expect(table.rowCount == 1)
        #expect(table.columnCount == 1)
        #expect(table.contains(CellPosition(row: 0, column: 0)))
        #expect(!table.contains(CellPosition(row: 0, column: 1)))
    }
}

struct PageFormatTests {
    @Test func a4HasTwentyFiveMillimeterMargins() {
        #expect(abs(PageFormat.a4.size.width - 595.28) < 0.01)
        #expect(abs(PageFormat.a4.size.height - 841.89) < 0.01)
        #expect(abs(PageFormat.margin - 70.866) < 0.001)
        #expect(abs(PageFormat.a4.contentWidth - 453.54) < 0.01)
        #expect(abs(PageFormat.a4.contentHeight - 700.16) < 0.01)
    }

    @Test func foreignSizesFindTheNearestFormat() {
        #expect(PageFormat.nearest(width: 612, height: 792) == .letter)
        #expect(PageFormat.nearest(width: 842, height: 595) == .a4)
        #expect(PageFormat.nearest(width: 420, height: 590) == .a5)
    }

    @Test func fontsAreFoundByName() {
        #expect(DocumentFont.named("georgia") == .georgia)
        #expect(DocumentFont.named("Times New Roman PSMT") == .timesNewRoman)
        #expect(DocumentFont.named("Calibri") == nil)
    }
}
