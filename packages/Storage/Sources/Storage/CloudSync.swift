import CloudKit
import Foundation
import os

private let logger = Logger(subsystem: "com.nvie.cooking", category: "sync")

/// Keeps a `RecipeStore` in sync with the user's iCloud: one record per recipe in their private
/// database. CKSyncEngine does the scheduling, batching, pushes and retries; this tells it which
/// recipes changed, maps them to and from records, and hands what comes back to the store's merge
/// rules.
///
/// Without iCloud (signed out, full, switched off) nothing is sent and nothing is lost: recipes
/// stay to be sent until it's back.
public actor CloudSync: CKSyncEngineDelegate {
    private static let recordType = "Recipe"
    private static let zoneID = CKRecordZone.ID(zoneName: "Recipes")

    private let store: RecipeStore
    private let container: CKContainer
    private var engine: CKSyncEngine?
    private var watchingStore: Task<Void, Never>?

    /// Syncs `store` with the private database of the iCloud container `containerID`.
    public init(store: RecipeStore, containerID: String) {
        self.store = store
        container = CKContainer(identifier: containerID)
    }

    /// Starts syncing, from where it left off the last time the app ran.
    public func start() throws {
        guard engine == nil else { return }
        let state = try store.loadSyncState().map { try JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0) }
        let engine = CKSyncEngine(CKSyncEngine.Configuration(database: container.privateCloudDatabase, stateSerialization: state, delegate: self))
        self.engine = engine
        if state == nil { engine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))]) }
        logger.info("Started with \(state == nil ? "fresh" : "restored", privacy: .public) state")

        // Whatever has something to send, now and after every change to the store, is queued. The
        // engine's own queue may not have been stored before the app was killed; the store's is.
        enqueue(store.unsent())
        let updates = store.updates(), store = store
        watchingStore = Task { [weak self] in
            for await _ in updates { await self?.enqueue(store.unsent()) }
        }
    }

    /// Fetches and sends right now, instead of when the engine next gets to it.
    public func syncNow() async {
        guard let engine else { return }
        do {
            try await engine.fetchChanges()
            try await engine.sendChanges()
        } catch {
            logger.error("Syncing now failed: \(error)")
        }
    }

    private func enqueue(_ ids: [RecipeID]) {
        guard let engine, !ids.isEmpty else { return }
        engine.state.add(pendingRecordZoneChanges: ids.map { .saveRecord(Self.recordID($0)) })
    }

    // MARK: - CKSyncEngineDelegate

    public func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        do {
            switch event {
            case .stateUpdate(let update):
                try store.saveSyncState(JSONEncoder().encode(update.stateSerialization))

            case .accountChange(let change):
                try handleAccountChange(change, syncEngine)

            case .fetchedDatabaseChanges(let changes):
                for deletion in changes.deletions where deletion.zoneID == Self.zoneID {
                    logger.notice("The zone was deleted on the server (\(String(describing: deletion.reason), privacy: .public)): uploading everything")
                    syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
                    enqueue(try store.prepareForFullUpload())
                }

            case .fetchedRecordZoneChanges(let changes):
                try handleFetched(changes)

            case .sentDatabaseChanges(let sent):
                for failure in sent.failedZoneSaves {
                    logger.error("Saving the zone failed: \(failure.error)")
                }

            case .sentRecordZoneChanges(let sent):
                try handleSent(sent, syncEngine)

            case .willFetchChanges, .willFetchRecordZoneChanges, .didFetchRecordZoneChanges, .didFetchChanges, .willSendChanges, .didSendChanges:
                break

            @unknown default:
                logger.notice("Unknown sync event: \(String(describing: event), privacy: .public)")
            }
        } catch {
            logger.fault("Handling \(String(describing: event), privacy: .public) failed: \(error)")
        }
    }

    public func nextRecordZoneChangeBatch(_ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine) async
        -> CKSyncEngine.RecordZoneChangeBatch? {
        let pending = syncEngine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        guard !pending.isEmpty else { return nil }
        let store = store
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: pending) { recordID in
            guard let recipe = store.stored(recordID.recordName) else {
                syncEngine.state.remove(pendingRecordZoneChanges: [.saveRecord(recordID)])
                return nil
            }
            return Self.record(for: recipe)
        }
    }

    // MARK: - Events

    private func handleAccountChange(_ change: CKSyncEngine.Event.AccountChange, _ syncEngine: CKSyncEngine) throws {
        switch change.changeType {
        case .signIn, .switchAccounts:
            // The recipes on this device always stay: all of them go to this account.
            syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
            let ids = try store.prepareForFullUpload()
            enqueue(ids)
            logger.notice("Signed in to iCloud: uploading \(ids.count) recipes")
        case .signOut:
            logger.notice("Signed out of iCloud: the recipes stay on this device, syncing is paused")
        @unknown default:
            logger.notice("Unknown account change: \(String(describing: change), privacy: .public)")
        }
    }

    private func handleFetched(_ changes: CKSyncEngine.Event.FetchedRecordZoneChanges) throws {
        var toSend: [RecipeID] = []
        for modification in changes.modifications {
            guard let remote = Self.remoteRecipe(from: modification.record) else {
                logger.error("Unreadable record \(modification.record.recordID.recordName, privacy: .public)")
                continue
            }
            if try store.merge(remote) { toSend.append(remote.id) }
        }
        for deletion in changes.deletions {
            let id = deletion.recordID.recordName
            if try store.applyServerDeletion(of: id) { toSend.append(id) }
        }
        enqueue(toSend)
    }

    private func handleSent(_ sent: CKSyncEngine.Event.SentRecordZoneChanges, _ syncEngine: CKSyncEngine) throws {
        var toSend: [RecipeID] = []
        // The zone is gone from the server: not just the records whose saves failed, but every
        // recipe has to go up again, once.
        if sent.failedRecordSaves.contains(where: { $0.error.code == .zoneNotFound }) {
            logger.notice("The zone is gone from the server: uploading everything")
            syncEngine.state.add(pendingDatabaseChanges: [.saveZone(CKRecordZone(zoneID: Self.zoneID))])
            toSend += try store.prepareForFullUpload()
        }
        for record in sent.savedRecords {
            guard let saved = Self.remoteRecipe(from: record) else { continue }
            if try store.markSaved(saved) { toSend.append(saved.id) }
        }
        for failure in sent.failedRecordSaves {
            let id = failure.record.recordID.recordName
            switch failure.error.code {
            case .serverRecordChanged:
                guard let serverRecord = failure.error.serverRecord, let remote = Self.remoteRecipe(from: serverRecord) else {
                    logger.error("The server's record of \(id, privacy: .public) changed, but it didn't come with a readable one")
                    continue
                }
                if try store.merge(remote) { toSend.append(id) }

            case .zoneNotFound:
                // Handled above, for everything at once.
                break

            case .unknownItem:
                try store.forgetServer(for: id)
                toSend.append(id)

            case .networkFailure, .networkUnavailable, .zoneBusy, .serviceUnavailable, .notAuthenticated, .operationCancelled, .requestRateLimited:
                // The engine retries these by itself.
                break

            default:
                logger.error("Saving \(id, privacy: .public) failed: \(failure.error)")
            }
        }
        enqueue(toSend)
        if !toSend.isEmpty {
            // A recipe whose save failed stays in the engine's queue, so queueing it again does
            // nothing and schedules no send. So ask for a send, once this event has been handled.
            // Detached: a child of this callback still counts as inside it, and CKSyncEngine traps
            // when a call from there calls back into it.
            Task.detached {
                do { try await syncEngine.sendChanges() } catch { logger.error("Sending again failed: \(error)") }
            }
        }
    }

    // MARK: - Records

    private static func recordID(_ id: RecipeID) -> CKRecord.ID { CKRecord.ID(recordName: id, zoneID: zoneID) }

    /// The record to save `recipe` with: the one the server knows, if it knows the recipe.
    private static func record(for recipe: StoredRecipe) -> CKRecord {
        let record = recipe.systemFields.flatMap { known(recipe.id, $0) } ?? CKRecord(recordType: recordType, recordID: recordID(recipe.id))
        record["text"] = recipe.text
        record["changedAt"] = recipe.changedAt
        record["deleted"] = recipe.deleted
        record["revision"] = recipe.revision
        return record
    }

    private static func remoteRecipe(from record: CKRecord) -> RemoteRecipe? {
        guard record.recordType == recordType,
              let text = record["text"] as? String,
              let changedAt = record["changedAt"] as? Date,
              let deleted = record["deleted"] as? Bool,
              let revision = record["revision"] as? String
        else { return nil }
        return RemoteRecipe(id: record.recordID.recordName, text: text, changedAt: changedAt, deleted: deleted, revision: revision,
                            systemFields: record.systemFields)
    }
}

private extension CKRecord {
    /// Its system fields (with the change tag), archived: what a later save of the record needs.
    var systemFields: Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }
}

/// The record of recipe `id` as the server last had it, from its archived system fields. If they
/// don't unarchive, nil: the recipe is then saved as if new, which the server answers with its own
/// version to merge.
private func known(_ id: RecipeID, _ systemFields: Data) -> CKRecord? {
    do {
        let coder = try NSKeyedUnarchiver(forReadingFrom: systemFields)
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        guard let record = CKRecord(coder: coder) else {
            logger.error("The stored system fields of \(id, privacy: .public) hold no record")
            return nil
        }
        return record
    } catch {
        logger.error("Unarchiving the stored system fields of \(id, privacy: .public) failed: \(error)")
        return nil
    }
}
