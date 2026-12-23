import DocStore
import Foundation
import Testing

@MainActor
struct RelaunchTests {
    @Test
    func theAppQuitsOnlyWhenTheNewOneIsWaiting() async throws {
        let folder = try Folder()
        let url = folder.url.appending(path: "instance.lock")
        let lock = InstanceLock(url: url)
        lock.acquire()
        #expect(await !Relaunch.handOver(from: lock, timeout: .milliseconds(300)) { Relaunch.open(URL(filePath: "/nulle/part/Rien.app")) })
        let successor = InstanceLock(url: url)
        #expect(await Relaunch.handOver(from: lock) {
            Task.detached { successor.acquire(timeout: .milliseconds(400)) }
        })
    }
}
