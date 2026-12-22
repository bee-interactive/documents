import Foundation

public enum OrderKey {
    static let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz".utf8)
    static let radix = alphabet.count
    static let saltWidth = 3
    static let counterWidth = 4
    static let suffix = UInt8(ascii: "V")
    static let zero = alphabet[0]

    public static func salt(for node: UUID) -> String {
        let bytes = node.uuid
        let digits = [bytes.13, bytes.14, bytes.15].map { alphabet[Int($0) % radix] }
        return String(decoding: digits, as: UTF8.self)
    }

    public static func keys(after lower: String?, before upper: String?, count: Int, salt: String) -> [String] {
        var keys: [String] = []
        var last = lower
        for _ in 0..<count {
            let key = next(after: last, before: upper, salt: salt)
            keys.append(key)
            last = key
        }
        return keys
    }

    public static func next(after lower: String?, before upper: String?, salt: String) -> String {
        let candidates: [String?] = if let lower {
            [following(lower, salt: salt), lower + segment(0, salt: salt)]
        } else {
            [upper == nil ? segment(0, salt: salt) : nil]
        }
        for case let candidate? in candidates {
            guard let upper else {
                return candidate
            }
            if candidate < upper {
                return candidate
            }
        }
        return between(lower, upper)
    }

    static func segment(_ index: Int, salt: String) -> String {
        var digits = [UInt8](repeating: zero, count: counterWidth)
        var remainder = index
        for slot in stride(from: counterWidth - 1, through: 0, by: -1) {
            digits[slot] = alphabet[remainder % radix]
            remainder /= radix
        }
        return salt + String(decoding: digits + [suffix], as: UTF8.self)
    }

    static func following(_ key: String, salt: String) -> String? {
        let bytes = Array(key.utf8)
        let width = saltWidth + counterWidth + 1
        guard bytes.count >= width, bytes.last == suffix else {
            return nil
        }
        let tail = bytes.suffix(width)
        guard Array(tail.prefix(saltWidth)) == Array(salt.utf8) else {
            return nil
        }
        let index = tail.dropFirst(saltWidth).dropLast().reduce(0) { $0 * radix + digitValue($1) }
        guard index + 1 < radix * radix * radix * radix else {
            return nil
        }
        return String(decoding: bytes.dropLast(width), as: UTF8.self) + segment(index + 1, salt: salt)
    }

    public static func between(_ lower: String?, _ upper: String?) -> String {
        if let lower, let upper {
            precondition(lower < upper)
        }
        let result = midpoint(Array((lower ?? "").utf8), upper.map { Array($0.utf8) })
        return String(decoding: result, as: UTF8.self)
    }

    static func midpoint(_ lower: [UInt8], _ upper: [UInt8]?) -> [UInt8] {
        if let upper {
            var shared = 0
            while shared < upper.count, (shared < lower.count ? lower[shared] : zero) == upper[shared] {
                shared += 1
            }
            if shared > 0 {
                return Array(upper[0..<shared]) + midpoint(Array(lower.dropFirst(shared)), Array(upper.dropFirst(shared)))
            }
        }
        let lowerDigit = lower.first.map(digitValue) ?? 0
        let upperDigit = upper.map { digitValue($0[0]) } ?? radix
        if upperDigit - lowerDigit > 1 {
            return [alphabet[(lowerDigit + upperDigit + 1) / 2]]
        }
        if let upper, upper.count > 1 {
            return [upper[0]]
        }
        return [alphabet[lowerDigit]] + midpoint(Array(lower.dropFirst()), nil)
    }

    static func digitValue(_ byte: UInt8) -> Int {
        switch byte {
        case UInt8(ascii: "0")...UInt8(ascii: "9"): Int(byte - UInt8(ascii: "0"))
        case UInt8(ascii: "A")...UInt8(ascii: "Z"): Int(byte - UInt8(ascii: "A")) + 10
        case UInt8(ascii: "a")...UInt8(ascii: "z"): Int(byte - UInt8(ascii: "a")) + 36
        default: 0
        }
    }
}
