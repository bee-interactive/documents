import AppKit
import DocStore

enum Relaunch {
    static let lock = InstanceLock(url: InstanceLock.standardURL)

    static func open(_ bundle: URL) {
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        configuration.promptsUserIfNeeded = false
        NSWorkspace.shared.openApplication(at: bundle, configuration: configuration)
    }

    static func handOver(from lock: InstanceLock = lock, timeout: Duration = .seconds(5), open: () -> Void) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        open()
        while !lock.hasSuccessor, ContinuousClock.now < deadline {
            try? await Task.sleep(for: .milliseconds(20))
        }
        return lock.hasSuccessor
    }
}
