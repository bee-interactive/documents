import Foundation

enum ToolbarGroup: Int, CaseIterable, Comparable {
    case style
    case character
    case alignment
    case lists
    case insertion

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    var width: Double {
        switch self {
        case .style: 126
        case .character: 162
        case .alignment: 102
        case .lists: 30
        case .insertion: 42
        }
    }
}

enum ToolbarLayout {
    static let moreWidth = 28.0
    static let titleWidth = 88.0
    static let margins = 46.0
    static let collapsedSidebarWidth = 146.0

    static func visible(in width: Double, sidebar: Bool) -> [ToolbarGroup] {
        var room = width - margins - titleWidth - moreWidth - (sidebar ? 0 : collapsedSidebarWidth)
        var groups: [ToolbarGroup] = []
        for group in ToolbarGroup.allCases {
            room -= group.width
            guard room >= 0 || group <= .character else {
                break
            }
            groups.append(group)
        }
        return groups
    }

    static func hidden(in width: Double, sidebar: Bool) -> [ToolbarGroup] {
        let visible = visible(in: width, sidebar: sidebar)
        return ToolbarGroup.allCases.filter { !visible.contains($0) }
    }
}
