import Foundation
import Synchronization

public typealias RecipeID = String

/// A recipe as kept on this device: its JSON exactly as imported, never encoded again, so one this
/// app version can't read stays as it is. Plus what syncing it needs.
public struct StoredRecipe: Codable, Hashable, Sendable, Identifiable {
    public var id: RecipeID
    /// The recipe's JSON, as imported.
    public var text: String
    /// When it was last imported or deleted, on any device: the later change wins.
    public var changedAt: Date
    /// A tombstone: a deletion syncs like an import, so the later of the two wins.
    public var deleted: Bool
    /// Tells this change from every other one, so a save the server acknowledges is known to be
    /// this one, whatever happened to its date on the way.
    var revision: String
    /// CloudKit's system fields (with the change tag) of the record as last seen. nil: the server
    /// doesn't know it (never synced, or another account).
    var systemFields: Data?
    /// Changed here and not saved to the server yet.
    var unsent: Bool
}

/// A recipe as it is on the server.
struct RemoteRecipe: Sendable {
    var id: RecipeID
    var text: String
    var changedAt: Date
    var deleted: Bool
    var revision: String
    var systemFields: Data
}

/// The recipes on this device, one file each, and the rules for merging in another device's.
///
/// Merge rules:
///
/// 1. Of two changes to a recipe (an import or a deletion), the later one wins. Recipes are never
///    edited, only imported again: a revision keeps its recipe's id, so the later import is the
///    newer revision.
/// 2. A tie goes to the server's, so every device ends up agreeing.
/// 3. A change made here that wins is sent again, over the server's; one that loses is gone.
/// 4. A recipe removed from the server (not tombstoned) is sent again if it was changed here and
///    not sent yet; otherwise it's removed here too.
/// 5. Signing in to iCloud, or switching accounts, sends every recipe here to that account, to be
///    merged by these rules with what it has.
public final class RecipeStore: Sendable {
    private struct State {
        var recipes: [RecipeID: StoredRecipe]
        var watchers: [UUID: AsyncStream<[StoredRecipe]>.Continuation] = [:]
    }

    private static let fileExtension = "recipe"
    private let folder: URL
    private let syncStateFile: URL
    private let state: Mutex<State>

    /// Opens the store in `folder`, creating it if needed.
    public init(folder: URL) throws {
        self.folder = folder
        syncStateFile = folder.appending(path: "sync-state")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var recipes: [RecipeID: StoredRecipe] = [:]
        for url in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        where url.pathExtension == Self.fileExtension {
            let recipe = try JSONDecoder().decode(StoredRecipe.self, from: Data(contentsOf: url))
            recipes[recipe.id] = recipe
        }
        state = Mutex(State(recipes: recipes))
    }

    // MARK: - For the app

    /// Every recipe that isn't deleted, the most recently changed first.
    public func recipes() -> [StoredRecipe] {
        state.withLock { Self.live($0.recipes) }
    }

    /// The recipe with this id, unless it's deleted.
    public func recipe(_ id: RecipeID) -> StoredRecipe? {
        state.withLock { $0.recipes[id].flatMap { $0.deleted ? nil : $0 } }
    }

    /// `recipes()` after every change, from this device or merged in from another.
    public func updates() -> AsyncStream<[StoredRecipe]> {
        let (stream, continuation) = AsyncStream.makeStream(of: [StoredRecipe].self, bufferingPolicy: .bufferingNewest(1))
        let key = UUID()
        state.withLock { $0.watchers[key] = continuation }
        continuation.onTermination = { [weak self] _ in self?.state.withLock { _ = $0.watchers.removeValue(forKey: key) } }
        return stream
    }

    /// Imports `text` as recipe `id`, replacing the one with that id.
    public func save(id: RecipeID, text: String, at date: Date) throws {
        try change(id) { old in
            StoredRecipe(id: id, text: text, changedAt: date, deleted: false, revision: UUID().uuidString,
                         systemFields: old?.systemFields, unsent: true)
        }
    }

    /// Deletes recipe `id`, on every device.
    public func delete(_ id: RecipeID, at date: Date) throws {
        try change(id) { old in
            guard var recipe = old else { return nil }
            recipe.deleted = true
            recipe.changedAt = date
            recipe.revision = UUID().uuidString
            recipe.unsent = true
            return recipe
        }
    }

    // MARK: - For syncing

    /// Including deleted ones: a tombstone is sent like any other change.
    func stored(_ id: RecipeID) -> StoredRecipe? {
        state.withLock { $0.recipes[id] }
    }

    /// What was changed here and not sent yet.
    func unsent() -> [RecipeID] {
        state.withLock { $0.recipes.values.filter(\.unsent).map(\.id) }
    }

    /// Merges in the server's version (rules 1 to 3). Returns whether to send this device's again.
    func merge(_ remote: RemoteRecipe) throws -> Bool {
        var sendAgain = false
        try change(remote.id) { local in
            guard var local, local.unsent, local.revision != remote.revision, local.changedAt > remote.changedAt else {
                return StoredRecipe(adopting: remote)
            }
            local.systemFields = remote.systemFields
            sendAgain = true
            return local
        }
        return sendAgain
    }

    /// The server saved `saved`. Returns whether to send again: changed here meanwhile.
    func markSaved(_ saved: RemoteRecipe) throws -> Bool {
        var sendAgain = false
        try change(saved.id) { local in
            guard var local else { return nil }
            local.systemFields = saved.systemFields
            if local.revision == saved.revision { local.unsent = false } else { sendAgain = local.unsent }
            return local
        }
        return sendAgain
    }

    /// The server no longer has recipe `id` at all (rule 4). Returns whether to send it again.
    func applyServerDeletion(of id: RecipeID) throws -> Bool {
        var sendAgain = false
        try change(id) { local in
            guard var local, local.unsent else { return nil }
            local.systemFields = nil
            sendAgain = true
            return local
        }
        return sendAgain
    }

    /// Forgets the server's record of recipe `id`, so it's sent as a new one.
    func forgetServer(for id: RecipeID) throws {
        try change(id) { local in
            guard var local else { return nil }
            local.systemFields = nil
            return local
        }
    }

    /// Every recipe here, tombstones too, to be sent to an account that may never have seen them
    /// (rule 5). Returns their ids.
    func prepareForFullUpload() throws -> [RecipeID] {
        let ids = state.withLock { Array($0.recipes.keys) }
        for id in ids {
            try change(id) { local in
                guard var local else { return nil }
                local.systemFields = nil
                local.unsent = true
                return local
            }
        }
        return ids
    }

    func loadSyncState() throws -> Data? {
        guard FileManager.default.fileExists(atPath: syncStateFile.path) else { return nil }
        return try Data(contentsOf: syncStateFile)
    }

    func saveSyncState(_ data: Data) throws {
        try data.write(to: syncStateFile, options: .atomic)
    }

    // MARK: - Files

    /// Replaces recipe `id` by what `transform` makes of it (nil: removed), on disk first, then
    /// tells the watchers.
    private func change(_ id: RecipeID, _ transform: (StoredRecipe?) throws -> StoredRecipe?) throws {
        try state.withLock { state in
            let old = state.recipes[id]
            let new = try transform(old)
            guard new != old else { return }
            let file = folder.appending(path: "\(id).\(Self.fileExtension)")
            if let new {
                try JSONEncoder().encode(new).write(to: file, options: .atomic)
            } else {
                try FileManager.default.removeItem(at: file)
            }
            state.recipes[id] = new
            let live = Self.live(state.recipes)
            for watcher in state.watchers.values { watcher.yield(live) }
        }
    }

    private static func live(_ recipes: [RecipeID: StoredRecipe]) -> [StoredRecipe] {
        recipes.values.filter { !$0.deleted }.sorted { ($0.changedAt, $0.id) > ($1.changedAt, $1.id) }
    }
}

extension StoredRecipe {
    /// The server's version, wholesale: nothing left to send.
    init(adopting remote: RemoteRecipe) {
        self.init(id: remote.id, text: remote.text, changedAt: remote.changedAt, deleted: remote.deleted,
                  revision: remote.revision, systemFields: remote.systemFields, unsent: false)
    }
}
