import CloudKit
import Foundation

public final class CloudKitEngine: SyncEngineDriver {
    let engine: CKSyncEngine

    init(database: CKDatabase, state: Data?, delegate: CloudSync) {
        let serialization = state.flatMap { try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0) }
        var configuration = CKSyncEngine.Configuration(database: database, stateSerialization: serialization, delegate: delegate)
        configuration.automaticallySync = true
        engine = CKSyncEngine(configuration)
    }

    public static func factory(container: CKContainer) -> CloudSync.EngineFactory {
        { state, delegate in
            CloudKitEngine(database: container.privateCloudDatabase, state: state, delegate: delegate)
        }
    }

    public func add(saves: [CKRecord.ID], deletes: [CKRecord.ID], zone: Bool) {
        if zone {
            engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: CloudRecords.zoneID))])
        }
        let changes: [CKSyncEngine.PendingRecordZoneChange] = saves.map { .saveRecord($0) } + deletes.map { .deleteRecord($0) }
        if !changes.isEmpty {
            engine.state.add(pendingRecordZoneChanges: changes)
        }
    }

    public func removeSave(_ recordID: CKRecord.ID) {
        engine.state.remove(pendingRecordZoneChanges: [.saveRecord(recordID)])
    }

    public func send() async throws {
        try await engine.sendChanges()
    }

    public func fetch() async throws {
        try await engine.fetchChanges()
    }
}

public struct ContainerAccount: CloudAccount {
    let container: CKContainer

    public init(container: CKContainer) {
        self.container = container
    }

    public func current() async -> AccountState {
        guard let status = try? await container.accountStatus() else {
            return .unavailable
        }
        switch status {
        case .available:
            let user = try? await container.userRecordID()
            return .available(user?.recordName)
        case .noAccount:
            return .signedOut
        default:
            return .unavailable
        }
    }
}

extension CloudSync: CKSyncEngineDelegate {
    func isCurrent(_ syncEngine: CKSyncEngine) -> Bool {
        (engine as? CloudKitEngine)?.engine === syncEngine
    }

    public func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        guard isCurrent(syncEngine) else {
            return
        }
        switch event {
        case let .stateUpdate(update):
            stateChanged(try? JSONEncoder().encode(update.stateSerialization))
        case let .accountChange(change):
            switch change.changeType {
            case let .signIn(user):
                await engineReported(.signIn(user.recordName))
            case .signOut:
                await engineReported(.signOut)
            case let .switchAccounts(_, user):
                await engineReported(.switched(user.recordName))
            @unknown default:
                break
            }
        case let .fetchedDatabaseChanges(changes):
            for deletion in changes.deletions where deletion.zoneID == CloudRecords.zoneID {
                await zoneDeleted(encryptionReset: deletion.reason == .encryptedDataReset)
            }
        case let .fetchedRecordZoneChanges(changes):
            await received(changes.modifications.map(\.record), deletions: changes.deletions.map(\.recordID))
        case let .sentDatabaseChanges(changes):
            if changes.savedZones.contains(where: { $0.zoneID == CloudRecords.zoneID }) {
                zoneSaved()
            }
        case let .sentRecordZoneChanges(changes):
            await sent(
                saved: changes.savedRecords,
                failed: changes.failedRecordSaves.map { ($0.record, $0.error) },
                deleted: changes.deletedRecordIDs,
                failedDeletes: changes.failedRecordDeletes
            )
        default:
            break
        }
    }

    public func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine) async -> CKSyncEngine.RecordZoneChangeBatch? {
        guard isCurrent(syncEngine) else {
            return nil
        }
        let changes = syncEngine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: changes) { recordID in
            await self.record(for: recordID)
        }
    }
}
