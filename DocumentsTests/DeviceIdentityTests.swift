import Foundation
import Testing

@MainActor
struct DeviceIdentityTests {
    let suite = "device-identity-\(UUID().uuidString)"

    @Test func theIdentityStaysOnItsMac() throws {
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let node = DeviceIdentity.node(in: defaults, host: "bureau")
        #expect(DeviceIdentity.node(in: defaults, host: "bureau") == node)
        let copy = DeviceIdentity.node(in: defaults, host: "portable")
        #expect(copy != node)
        #expect(DeviceIdentity.node(in: defaults, host: "portable") == copy)
    }

    @Test func anUnreadableIdentityIsReplaced() throws {
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set("bureau", forKey: "deviceHost")
        defaults.set("illisible", forKey: "deviceNode")
        let node = DeviceIdentity.node(in: defaults, host: "bureau")
        #expect(defaults.string(forKey: "deviceNode") == node.uuidString)
    }

    @Test func theHostIsStableAndKnown() {
        #expect(DeviceIdentity.host == DeviceIdentity.host)
        #expect(DeviceIdentity.host != "00000000-0000-0000-0000-000000000000")
    }
}
