import Foundation

public final class InstanceLock: Sendable {
    let descriptor: Int32

    public init(url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        descriptor = open(url.path(percentEncoded: false), O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
    }

    deinit {
        close(descriptor)
    }

    public static var standardURL: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return support.appending(path: "Documents/instance.lock")
    }

    public var hasSuccessor: Bool {
        lseek(descriptor, 0, SEEK_END) > 0
    }

    @discardableResult
    public func acquire(timeout: Duration = .seconds(5)) -> Bool {
        let deadline = ContinuousClock.now + timeout
        var isHeld = flock(descriptor, LOCK_EX | LOCK_NB) == 0
        if !isHeld {
            pwrite(descriptor, "1", 1, 0)
        }
        while !isHeld, ContinuousClock.now < deadline {
            usleep(20_000)
            isHeld = flock(descriptor, LOCK_EX | LOCK_NB) == 0
        }
        ftruncate(descriptor, 0)
        return isHeld
    }
}
