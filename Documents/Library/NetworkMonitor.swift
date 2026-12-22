import Foundation
import Network
import Security

final class NetworkMonitor {
    let monitor = NWPathMonitor()

    func start(_ update: @escaping @MainActor @Sendable (Bool) -> Void) {
        monitor.pathUpdateHandler = { @Sendable path in
            let online = path.status == .satisfied
            Task { @MainActor in
                update(online)
            }
        }
        monitor.start(queue: DispatchQueue(label: "swiss.interactive.documents.network"))
    }

    deinit {
        monitor.cancel()
    }
}

enum CloudEntitlement {
    static let key = "com.apple.developer.icloud-container-identifiers"

    static var isPresent: Bool {
        guard let task = SecTaskCreateFromSelf(nil),
              let value = SecTaskCopyValueForEntitlement(task, key as CFString, nil) as? [String] else {
            return false
        }
        return value.contains("iCloud.swiss.interactive.documents")
    }
}
