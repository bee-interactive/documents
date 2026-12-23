import Foundation

public enum Numbering {
    public static func numbers(for contents: [BlockContent]) -> [Int?] {
        walk(contents) { block, automatic in
            block.start ?? automatic
        }
    }

    public static func simplified(_ contents: [BlockContent]) -> [BlockContent] {
        var result: [BlockContent] = []
        var redundant: [Bool] = []
        _ = walk(contents) { block, automatic in
            redundant.append(block.start == automatic)
            return block.start ?? automatic
        }
        var next = redundant.makeIterator()
        for content in contents {
            guard case var .text(block) = content, block.kind == .numbered, next.next() == true else {
                result.append(content)
                continue
            }
            block.start = nil
            result.append(.text(block))
        }
        return result
    }

    static func next(after number: Int) -> Int {
        number == .max ? number : number + 1
    }

    static func walk(_ contents: [BlockContent], number: (TextBlock, Int) -> Int) -> [Int?] {
        var counters: [Int?] = Array(repeating: nil, count: TextKind.maximumLevel + 1)
        return contents.map { content in
            guard let block = content.textBlock, block.kind.isList else {
                counters = counters.map { _ in nil }
                return nil
            }
            let level = min(max(block.level, 0), TextKind.maximumLevel)
            for deeper in counters.indices where deeper > level {
                counters[deeper] = nil
            }
            guard block.kind == .numbered else {
                counters[level] = nil
                return nil
            }
            let value = number(block, next(after: counters[level] ?? 0))
            counters[level] = value
            return value
        }
    }

    public static func label(_ number: Int, level: Int) -> String {
        switch level {
        case 1: letters(number) + "."
        case 2: roman(number) + "."
        default: "\(number)."
        }
    }

    static func letters(_ number: Int) -> String {
        var remainder = max(number, 1)
        var result = ""
        while remainder > 0 {
            remainder -= 1
            result = String(UnicodeScalar(UInt8(97 + remainder % 26))) + result
            remainder /= 26
        }
        return result
    }

    static func roman(_ number: Int) -> String {
        guard (1..<4_000).contains(number) else {
            return "\(number)"
        }
        let values = [(1000, "m"), (900, "cm"), (500, "d"), (400, "cd"), (100, "c"), (90, "xc"), (50, "l"), (40, "xl"), (10, "x"), (9, "ix"), (5, "v"), (4, "iv"), (1, "i")]
        var remainder = number
        var result = ""
        for (value, digits) in values {
            while remainder >= value {
                result += digits
                remainder -= value
            }
        }
        return result
    }
}
