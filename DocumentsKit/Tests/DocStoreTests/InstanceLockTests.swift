import Foundation
import Testing
@testable import DocStore

struct InstanceLockTests {
    let url = FileManager.default.temporaryDirectory.appending(path: "documents-lock-\(UUID().uuidString)/instance.lock")

    @Test func aSecondInstanceWaitsForTheFirst() async {
        var first: InstanceLock? = InstanceLock(url: url)
        #expect(first?.acquire() == true)
        #expect(first?.hasSuccessor == false)
        let second = InstanceLock(url: url)
        let waiting = Task.detached { second.acquire(timeout: .seconds(20)) }
        while first?.hasSuccessor == false {
            try? await Task.sleep(for: .milliseconds(5))
        }
        first = nil
        #expect(await waiting.value)
        #expect(!second.hasSuccessor)
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    @Test func waitingHasALimit() {
        let first = InstanceLock(url: url)
        first.acquire()
        let second = InstanceLock(url: url)
        #expect(!second.acquire(timeout: .milliseconds(50)))
        #expect(!first.hasSuccessor)
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    @Test func theLockSitsBesideTheDocuments() {
        #expect(InstanceLock.standardURL.path.hasSuffix("Application Support/Documents/instance.lock"))
    }
}
