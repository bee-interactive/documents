import Foundation
import Testing
@testable import DocCore

struct OrderKeyTests {
    let here = OrderKey.salt(for: UUID(uuidString: "00000000-0000-0000-0000-000000010203")!)
    let there = OrderKey.salt(for: UUID(uuidString: "00000000-0000-0000-0000-000000040506")!)

    @Test func betweenStaysStrictlyInside() {
        var lower = "4"
        for _ in 0..<200 {
            let middle = OrderKey.between(lower, "5")
            #expect(lower < middle)
            #expect(middle < "5")
            lower = middle
        }
        #expect(OrderKey.between(nil, "1") < "1")
        #expect(OrderKey.between("z", nil) > "z")
    }

    @Test func appendingKeepsKeysShort() {
        let keys = OrderKey.keys(after: nil, before: nil, count: 5_000, salt: here)
        #expect(keys == keys.sorted())
        #expect(Set(keys).count == 5_000)
        #expect(keys.allSatisfy { $0.count == 8 })
    }

    @Test func typingInTheMiddleKeepsKeysShort() {
        let around = OrderKey.keys(after: nil, before: nil, count: 2, salt: here)
        let inside = OrderKey.keys(after: around[0], before: around[1], count: 1_000, salt: here)
        #expect(inside == inside.sorted())
        #expect(inside.allSatisfy { $0 > around[0] && $0 < around[1] && $0.count == 16 })
    }

    @Test func twoMacsWritingInTheSamePlaceDoNotInterleave() {
        let around = OrderKey.keys(after: nil, before: nil, count: 2, salt: here)
        let mine = OrderKey.keys(after: around[0], before: around[1], count: 20, salt: here)
        let theirs = OrderKey.keys(after: around[0], before: around[1], count: 20, salt: there)
        let isMine = (mine + theirs).sorted().map { mine.contains($0) }
        #expect(zip(isMine, isMine.dropFirst()).filter { $0 != $1 }.count == 1)
        #expect(Set(mine).isDisjoint(with: theirs))
    }

    @Test func insertingBeforeEverythingAlwaysFindsRoom() {
        var first = OrderKey.keys(after: nil, before: nil, count: 1, salt: here)[0]
        for _ in 0..<100 {
            let next = OrderKey.next(after: nil, before: first, salt: here)
            #expect(next < first)
            first = next
        }
    }

    @Test func aFullCounterNestsInstead() {
        let last = here + "zzzzV"
        let next = OrderKey.next(after: last, before: nil, salt: here)
        #expect(next > last)
        #expect(next.hasPrefix(last))
    }
}
