import DocCore
import DocStore
import Foundation

final class HistoryRecorder {
    let store: HistoryStore
    let id: DocumentID
    private(set) var latest: Date?
    var now: () -> Date = { Date() }

    init(store: HistoryStore, id: DocumentID) {
        self.store = store
        self.id = id
        latest = store.versions(of: id).first?.date
    }

    func snapshotIfDue(of document: TextDocument) -> TextDocument? {
        guard latest.map({ now().timeIntervalSince($0) >= HistoryStore.interval }) ?? true else {
            return nil
        }
        latest = now()
        return document.contents.contains { !$0.readableText.isEmpty || $0.textBlock == nil } ? document : nil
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
