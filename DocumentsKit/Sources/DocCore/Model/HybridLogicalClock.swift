import Foundation

public struct Timestamp: Hashable, Comparable, Sendable, Codable {
    public let wallTime: Int64
    public let counter: Int32
    public let node: UUID

    public init(wallTime: Int64, counter: Int32 = 0, node: UUID) {
        self.wallTime = wallTime
        self.counter = counter
        self.node = node
    }

    public static let zero = Timestamp(wallTime: 0, node: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)))

    public static func < (lhs: Self, rhs: Self) -> Bool {
        if lhs.wallTime != rhs.wallTime {
            return lhs.wallTime < rhs.wallTime
        }
        if lhs.counter != rhs.counter {
            return lhs.counter < rhs.counter
        }
        return lhs.node < rhs.node
    }
}

public struct HybridLogicalClock: Sendable {
    public let node: UUID
    public private(set) var latest: Timestamp
    let physicalTime: @Sendable () -> Int64

    public init(node: UUID, latest: Timestamp = .zero, physicalTime: @escaping @Sendable () -> Int64 = HybridLogicalClock.systemTime) {
        self.node = node
        self.latest = latest
        self.physicalTime = physicalTime
    }

    public static let systemTime: @Sendable () -> Int64 = {
        Int64((Date().timeIntervalSince1970 * 1000).rounded(.down))
    }

    public mutating func tick() -> Timestamp {
        let physical = physicalTime()
        if physical > latest.wallTime {
            latest = Timestamp(wallTime: physical, node: node)
        } else {
            latest = Timestamp(wallTime: latest.wallTime, counter: latest.counter + 1, node: node)
        }
        return latest
    }

    public mutating func observe(_ remote: Timestamp) {
        let wall = max(physicalTime(), latest.wallTime, remote.wallTime)
        let counter: Int32 = switch (wall == latest.wallTime, wall == remote.wallTime) {
        case (true, true): max(latest.counter, remote.counter) + 1
        case (true, false): latest.counter + 1
        case (false, true): remote.counter + 1
        case (false, false): 0
        }
        latest = Timestamp(wallTime: wall, counter: counter, node: node)
    }
}

public struct Register<Value: Sendable & Codable & Equatable>: Sendable, Codable, Equatable {
    public var value: Value
    public var stamp: Timestamp

    public init(_ value: Value, stamp: Timestamp) {
        self.value = value
        self.stamp = stamp
    }

    public func merged(with other: Self) -> Self {
        other.stamp > stamp ? other : self
    }
}

public struct VersionedRegister<Value: Sendable & Codable & Equatable>: Sendable, Codable, Equatable {
    public private(set) var value: Value
    public private(set) var stamps: [Timestamp]

    public init(_ value: Value, stamp: Timestamp) {
        self.value = value
        stamps = [stamp]
    }

    public var stamp: Timestamp {
        stamps.max() ?? .zero
    }

    public mutating func write(_ value: Value, stamp: Timestamp) {
        self.value = value
        stamps = Self.sorted(stamps.filter { $0.node != stamp.node } + [stamp])
    }

    public func descends(from other: Self) -> Bool {
        let target = other.stamp
        return stamps.contains { $0.node == target.node && $0 >= target }
    }

    public func conflicts(with other: Self) -> Bool {
        value != other.value && !descends(from: other) && !other.descends(from: self)
    }

    public func merged(with other: Self) -> Self {
        var result = other.stamp > stamp ? other : self
        var latest: [UUID: Timestamp] = [:]
        for stamp in stamps + other.stamps {
            latest[stamp.node] = max(latest[stamp.node] ?? stamp, stamp)
        }
        result.stamps = Self.sorted(Array(latest.values))
        return result
    }

    static func sorted(_ stamps: [Timestamp]) -> [Timestamp] {
        stamps.sorted { $0.node < $1.node }
    }
}
