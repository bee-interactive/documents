import DocCore
import Foundation
import Observation

@Observable
final class SearchModel {
    var isShown = false
    var query = ""
    var replacement = ""
    var focusRequest = 0
    private(set) var matches: [DocumentRange] = []
    private(set) var index: Int?

    func refresh(_ controller: DocumentController) {
        guard isShown else {
            matches = []
            index = nil
            return
        }
        matches = controller.engine.matches(query)
        index = matches.firstIndex(of: controller.selection)
    }

    var label: String {
        guard !query.isEmpty else {
            return ""
        }
        guard !matches.isEmpty else {
            return String(localized: "Aucun")
        }
        return index.map { String(localized: "\($0 + 1) sur \(matches.count)") } ?? "\(matches.count)"
    }

    func highlight(_ index: Int?) {
        self.index = index
    }
}

extension DocumentController {
    func openSearch() {
        search.isShown = true
        search.focusRequest += 1
        let range = selection
        if !range.isEmpty, range.start.block == range.end.block {
            let text = engine.content(at: range.start.block).displayText as NSString
            search.query = text.substring(with: NSRange(engine.offsets(in: range, at: range.start.block)))
        }
        refreshSearch()
    }

    func closeSearch() {
        search.isShown = false
        refreshSearch()
        editor?.focusText()
    }

    func refreshSearch() {
        search.refresh(self)
        editor?.selectionChanged()
    }

    func findNext(backward: Bool = false) {
        let matches = search.matches
        guard !matches.isEmpty else {
            return
        }
        let target: Int
        if backward {
            target = matches.lastIndex { $0.end <= selection.start && $0 != selection } ?? matches.count - 1
        } else {
            let origin = selection.isEmpty ? selection.start : selection.end
            target = matches.firstIndex { $0.start >= origin } ?? 0
        }
        select(matches[target])
        search.highlight(target)
    }

    func replaceMatch() {
        guard let index = search.index else {
            findNext()
            return
        }
        let range = search.matches[index]
        perform("Remplacement") {
            DocumentRange(replaceKeepingStyle(range))
        }
        findNext()
    }

    func replaceAll() {
        let matches = search.matches
        guard !matches.isEmpty else {
            return
        }
        perform("Tout remplacer") {
            for range in matches.reversed() {
                _ = replaceKeepingStyle(range)
            }
            return nil
        }
    }

    func replaceKeepingStyle(_ range: DocumentRange) -> DocumentPosition {
        let style = engine.inlineStyles(in: range).first?.withoutPlaceholder ?? .plain
        return engine.replace(range, with: StyledText(search.replacement, style: style))
    }
}
