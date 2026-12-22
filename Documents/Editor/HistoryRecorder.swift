import DocCore
import DocStore
import Foundation

final class HistoryRecorder {
    let store: HistoryStore
    let id: DocumentID
    private(set) lazy var latest = store.versions(of: id).first?.date
    private var lastAgent: Date?
    var now: () -> Date = { Date() }

    init(store: HistoryStore, id: DocumentID) {
        self.store = store
        self.id = id
    }

    func snapshotIfDue(of document: TextDocument) -> TextDocument? {
        lastAgent = nil
        guard latest.map({ now().timeIntervalSince($0) >= HistoryStore.interval }) ?? true else {
            return nil
        }
        latest = now()
        return Self.isWorthKeeping(document) ? document : nil
    }

    func saveBeforeAgent(_ document: TextDocument) {
        let date = now()
        let isDue = lastAgent.map { date.timeIntervalSince($0) >= HistoryStore.interval } ?? true
        lastAgent = date
        if isDue, Self.isWorthKeeping(document) {
            save(document, reason: .assistant)
        }
    }

    static func isWorthKeeping(_ document: TextDocument) -> Bool {
        document.contents.contains { !$0.readableText.isEmpty || $0.textBlock == nil }
    }

    func save(_ document: TextDocument, reason: HistoryVersion.Reason) {
        let date = now()
        if reason == .writing {
            latest = date
        }
        _ = try? store.add(document, reason: reason, date: date)
    }

    var versions: [HistoryVersion] {
        store.versions(of: id)
    }
}
