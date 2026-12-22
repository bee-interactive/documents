import Foundation

public struct TableCell: Hashable, Codable, Sendable {
    public var content: StyledText
    public var alignment: ParagraphAlignment

    public init(_ content: StyledText = "", alignment: ParagraphAlignment = .left) {
        self.content = content
        self.alignment = alignment
    }

    enum CodingKeys: String, CodingKey {
        case content = "c", alignment = "a"
    }
}

public struct CellPosition: Hashable, Sendable {
    public var row: Int
    public var column: Int

    public init(row: Int, column: Int) {
        self.row = row
        self.column = column
    }
}

public struct TableBlock: Hashable, Codable, Sendable {
    public private(set) var widths: [Double]
    public private(set) var rows: [[TableCell]]

    public init(rows: [[TableCell]], widths: [Double]? = nil) {
        let count = max(1, rows.map(\.count).max() ?? 1)
        let filled = rows.map { $0 + Array(repeating: TableCell(), count: count - $0.count) }
        self.rows = filled.isEmpty ? [Array(repeating: TableCell(), count: count)] : filled
        self.widths = Self.normalized(widths ?? [], count: count)
    }

    public init(rowCount: Int, columnCount: Int) {
        self.init(rows: Array(repeating: Array(repeating: TableCell(), count: max(columnCount, 1)), count: max(rowCount, 1)))
    }

    enum CodingKeys: String, CodingKey {
        case widths = "w", rows = "r"
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        try self.init(rows: container.decode([[TableCell]].self, forKey: .rows), widths: container.decode([Double].self, forKey: .widths))
    }

    static func normalized(_ widths: [Double], count: Int) -> [Double] {
        let total = widths.reduce(0, +)
        guard widths.count == count, total > 0, widths.allSatisfy({ $0 > 0 }) else {
            return Array(repeating: 1 / Double(count), count: count)
        }
        guard abs(total - 1) > 0.000_001 else {
            return widths
        }
        return widths.map { $0 / total }
    }

    public var rowCount: Int {
        rows.count
    }

    public var columnCount: Int {
        widths.count
    }

    public var displayText: String {
        rows.flatMap { $0.map(\.content.text) }.joined(separator: "\n")
    }

    public var displayLength: Int {
        rows.reduce(0) { $0 + $1.reduce(0) { $0 + $1.content.count + 1 } } - 1
    }

    public subscript(position: CellPosition) -> TableCell {
        get { rows[position.row][position.column] }
        set { rows[position.row][position.column] = newValue }
    }

    public func contains(_ position: CellPosition) -> Bool {
        rows.indices.contains(position.row) && widths.indices.contains(position.column)
    }

    public func cell(at offset: Int) -> (position: CellPosition, offset: Int) {
        var start = 0
        for (row, cells) in rows.enumerated() {
            for (column, cell) in cells.enumerated() {
                let length = cell.content.count
                if offset <= start + length {
                    return (CellPosition(row: row, column: column), max(offset - start, 0))
                }
                start += length + 1
            }
        }
        let last = CellPosition(row: rowCount - 1, column: columnCount - 1)
        return (last, self[last].content.count)
    }

    public func offset(of position: CellPosition) -> Int {
        var start = 0
        for (row, cells) in rows.enumerated() {
            for (column, cell) in cells.enumerated() {
                if row == position.row, column == position.column {
                    return start
                }
                start += cell.content.count + 1
            }
        }
        return max(start - 1, 0)
    }

    public func cells(in range: Range<Int>) -> [(position: CellPosition, range: Range<Int>)] {
        var start = 0
        var found: [(position: CellPosition, range: Range<Int>)] = []
        for (row, cells) in rows.enumerated() {
            for (column, cell) in cells.enumerated() {
                let end = start + cell.content.count
                if start <= range.upperBound, end >= range.lowerBound {
                    let inner = max(range.lowerBound, start) - start..<min(range.upperBound, end) - start
                    found.append((CellPosition(row: row, column: column), inner))
                }
                start = end + 1
            }
        }
        return found
    }

    public mutating func insertRow(at index: Int) {
        let model = rows[min(max(index - 1, 0), rowCount - 1)]
        let row = model.map { TableCell("", alignment: $0.alignment) }
        rows.insert(row, at: min(max(index, 0), rowCount))
    }

    public mutating func insertColumn(at index: Int) {
        let index = min(max(index, 0), columnCount)
        for row in rows.indices {
            rows[row].insert(TableCell(), at: index)
        }
        let share = 1 / Double(widths.count + 1)
        var next = widths.map { $0 * (1 - share) }
        next.insert(share, at: index)
        widths = Self.normalized(next, count: next.count)
    }

    public mutating func deleteRow(at index: Int) {
        guard rowCount > 1, rows.indices.contains(index) else {
            return
        }
        rows.remove(at: index)
    }

    public mutating func deleteColumn(at index: Int) {
        guard columnCount > 1, widths.indices.contains(index) else {
            return
        }
        for row in rows.indices {
            rows[row].remove(at: index)
        }
        widths.remove(at: index)
        widths = Self.normalized(widths, count: widths.count)
    }

    public mutating func setWidths(_ widths: [Double]) {
        self.widths = Self.normalized(widths, count: columnCount)
    }

    public var withPlainHeader: TableBlock {
        var table = self
        for column in widths.indices {
            table.rows[0][column].content.restyle(0..<Int.max) { $0.traits.remove(.bold) }
        }
        return table
    }
}
