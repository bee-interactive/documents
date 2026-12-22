import Foundation
import Testing
@testable import DocCore

struct HybridLogicalClockTests {
    @Test func ticksAreMonotonicEvenWhenTheWallClockStalls() {
        var clock = HybridLogicalClock(node: UUID(), physicalTime: { 100 })
        let first = clock.tick()
        let second = clock.tick()
        #expect(first < second)
        #expect(second.wallTime == 100)
        #expect(second.counter == 1)
    }

    @Test func observingAFutureStampKeepsCausality() {
        var local = HybridLogicalClock(node: UUID(), physicalTime: { 100 })
        let remote = Timestamp(wallTime: 500, counter: 3, node: UUID())
        local.observe(remote)
        let next = local.tick()
        #expect(next > remote)
        #expect(next.wallTime == 500)
    }

    @Test func observingAnOlderStampAdvancesTheCounter() {
        var local = HybridLogicalClock(node: UUID(), physicalTime: { 100 })
        _ = local.tick()
        local.observe(Timestamp(wallTime: 100, counter: 7, node: UUID()))
        #expect(local.latest.counter == 8)
        local.observe(Timestamp(wallTime: 50, node: UUID()))
        #expect(local.latest.counter == 9)
    }

    @Test func physicalTimeTakesOverWhenItMovesAhead() {
        var local = HybridLogicalClock(node: UUID(), latest: Timestamp(wallTime: 10, counter: 4, node: UUID()), physicalTime: { 900 })
        local.observe(Timestamp(wallTime: 20, node: UUID()))
        #expect(local.latest.wallTime == 900)
        #expect(local.latest.counter == 0)
    }

    @Test func registersKeepTheLatestWrite() {
        let older = Register("a", stamp: Timestamp(wallTime: 1, node: UUID()))
        let newer = Register("b", stamp: Timestamp(wallTime: 2, node: UUID()))
        #expect(older.merged(with: newer) == newer)
        #expect(newer.merged(with: older) == newer)
    }

    @Test func versionedRegistersTellConcurrentEditsFromSuccessiveOnes() {
        let first = UUID()
        let second = UUID()
        let base = VersionedRegister("base", stamp: Timestamp(wallTime: 1, node: first))
        var here = base
        here.write("ici", stamp: Timestamp(wallTime: 2, node: first))
        var there = base
        there.write("là", stamp: Timestamp(wallTime: 3, node: second))
        #expect(!base.conflicts(with: here))
        #expect(!there.conflicts(with: base))
        #expect(here.conflicts(with: there))
        let merged = here.merged(with: there)
        #expect(merged == there.merged(with: here))
        #expect(merged.value == "là")
        #expect(merged.descends(from: here))
        #expect(!merged.conflicts(with: here))
        #expect(!merged.conflicts(with: there))
        var next = merged
        next.write("après", stamp: Timestamp(wallTime: 4, node: first))
        #expect(next.stamps.count == 2)
        #expect(!next.conflicts(with: there))
    }
}
