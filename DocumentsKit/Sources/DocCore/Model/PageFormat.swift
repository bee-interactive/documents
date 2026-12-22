import Foundation

public enum Millimeters {
    public static func points(_ value: Double) -> Double {
        value / 25.4 * 72
    }
}

public struct PageSize: Hashable, Sendable {
    public let width: Double
    public let height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }
}

public enum PageFormat: String, Codable, Sendable, CaseIterable {
    case a4
    case a5
    case letter

    public static let margin = Millimeters.points(25)

    public var size: PageSize {
        switch self {
        case .a4: PageSize(width: Millimeters.points(210), height: Millimeters.points(297))
        case .a5: PageSize(width: Millimeters.points(148), height: Millimeters.points(210))
        case .letter: PageSize(width: 612, height: 792)
        }
    }

    public var contentWidth: Double {
        size.width - Self.margin * 2
    }

    public var contentHeight: Double {
        size.height - Self.margin * 2
    }

    public static func nearest(width: Double, height: Double) -> PageFormat {
        let short = min(width, height)
        let long = max(width, height)
        func distance(_ format: PageFormat) -> Double {
            abs(format.size.width - short) + abs(format.size.height - long)
        }
        return allCases.min { distance($0) < distance($1) } ?? .a4
    }
}

public enum DocumentFont: String, Codable, Sendable, CaseIterable {
    case helveticaNeue = "Helvetica Neue"
    case avenirNext = "Avenir Next"
    case georgia = "Georgia"
    case timesNewRoman = "Times New Roman"

    public static func named(_ name: String) -> DocumentFont? {
        let wanted = name.lowercased()
        return allCases.first { $0.rawValue.lowercased() == wanted }
            ?? allCases.first { wanted.hasPrefix($0.rawValue.lowercased()) }
    }
}
