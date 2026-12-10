import CookingCore
import Foundation
import Observation
import Storage

/// A stored recipe as the list shows it: one to cook, or why it can't be read.
struct LibraryEntry: Identifiable {
    let id: RecipeID
    /// Its JSON, exactly as imported.
    let text: String
    let content: Content
    /// What the list calls it: its title, also when it can't be read, if its JSON has one.
    let title: String
    /// The format version it's stored in (`Recipe.storedVersion(of:)`); nil if it has none.
    let storedVersion: Int?

    enum Content {
        case recipe(Recipe)
        /// Written in a newer format version than this app reads.
        case needsNewerApp(version: Int)
        /// Doesn't read, for any other reason: a bug, never normal use.
        case unreadable(RecipeError)
    }

    init(_ stored: StoredRecipe) {
        id = stored.id
        text = stored.text
        storedVersion = Recipe.storedVersion(of: stored.text)
        do throws(RecipeError) {
            let recipe = try Recipe.parse(stored.text)
            content = .recipe(recipe)
            title = recipe.title
        } catch {
            if case .unsupportedVersion(let version) = error, version > Recipe.formatVersion {
                content = .needsNewerApp(version: version)
            } else {
                content = .unreadable(error)
            }
            title = Self.peekTitle(stored.text) ?? stored.id
        }
    }

    var recipe: Recipe? {
        if case .recipe(let recipe) = content { recipe } else { nil }
    }

    private struct Peek: Decodable {
        var title: String?
    }

    /// The `title` of JSON that doesn't read as a recipe.
    private static func peekTitle(_ text: String) -> String? {
        guard let peek = try? JSONDecoder().decode(Peek.self, from: Data(text.utf8)), let title = peek.title,
              !title.trimmingCharacters(in: .whitespaces).isEmpty
        else { return nil }
        return title
    }
}

/// Every imported recipe, kept on this device and synced with the user's other devices through
/// iCloud, the most recently imported first.
@Observable
final class RecipeLibrary {
    private(set) var entries: [LibraryEntry] = []
    /// What went wrong last, until it's dismissed.
    private(set) var failure: String?

    private let store: RecipeStore
    private let sync: CloudSync

    /// Where the recipes are kept in the user's iCloud.
    private static let containerID = "iCloud.com.nvie.cooking"

    init() throws {
        let support = URL.applicationSupportDirectory
        store = try RecipeStore(folder: support.appending(path: "Library", directoryHint: .isDirectory))
        try Self.adoptLoose(from: support.appending(path: "Recipes", directoryHint: .isDirectory), into: store)
        sync = CloudSync(store: store, containerID: Self.containerID)
        show(store.recipes())
        let store = store, sync = sync
        Task { [weak self] in
            for await recipes in store.updates() { self?.show(recipes) }
        }
        Task { [weak self] in
            do {
                try await sync.start()
            } catch {
                self?.failure = "iCloud-synchronisatie kon niet starten: \(error)"
            }
        }
    }

    func entry(_ id: RecipeID) -> LibraryEntry? {
        entries.first { $0.id == id }
    }

    /// Adds a recipe from its JSON text, replacing the one with the same id, on every device.
    @discardableResult
    func importRecipe(_ text: String) throws(RecipeError) -> Recipe {
        let recipe = try Recipe.parse(text)
        do {
            try store.save(id: recipe.id, text: text.trimmingCharacters(in: .whitespacesAndNewlines), at: .now)
        } catch {
            throw .invalid("Could not save the recipe: \(error.localizedDescription)")
        }
        show(store.recipes())
        return recipe
    }

    /// A copy of `recipe` titled `title`, under a new id, saved in the format version this app
    /// writes right away (a dev build's safe copy): its id, unless that failed.
    func duplicateInThisVersion(_ recipe: Recipe, titled title: String) -> RecipeID? {
        var copy = recipe
        copy.id = UUID().uuidString.lowercased()
        copy.title = title
        do {
            try store.save(id: copy.id, text: copy.json(), at: .now)
        } catch {
            failure = "Kon het recept niet kopiëren: \(error.localizedDescription)"
            return nil
        }
        show(store.recipes())
        return copy.id
    }

    /// Deletes a recipe, on every device.
    func delete(_ id: RecipeID) {
        do {
            try store.delete(id, at: .now)
        } catch {
            failure = "Kon het recept niet verwijderen: \(error.localizedDescription)"
        }
        Playback.forget(id)
        show(store.recipes())
    }

    func dismissFailure() {
        failure = nil
    }

    /// Fetches what other devices did, and sends what this one did, right now.
    func syncNow() {
        let sync = sync
        Task { await sync.syncNow() }
    }

    private func show(_ stored: [StoredRecipe]) {
        let known = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        entries = stored.map { recipe in
            if let entry = known[recipe.id], entry.text == recipe.text { return entry }
            return LibraryEntry(recipe)
        }
    }

    // XXX Remove once every device has run it: the recipes from before the store, one JSON file
    // each, move into it.
    private static func adoptLoose(from folder: URL, into store: RecipeStore) throws {
        let files = FileManager.default
        guard files.fileExists(atPath: folder.path) else { return }
        for url in try files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])
        where url.pathExtension == "json" {
            let id = url.deletingPathExtension().lastPathComponent
            if store.recipe(id) == nil {
                let date = try url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate ?? .now
                try store.save(id: id, text: String(contentsOf: url, encoding: .utf8), at: date)
            }
            try files.removeItem(at: url)
        }
        try files.removeItem(at: folder)
    }
}

extension Playback {
    private static func key(_ id: String) -> String { "playback-\(id)" }

    /// Where this recipe's clock was left.
    static func stored(for id: String) -> Playback {
        guard let data = UserDefaults.standard.data(forKey: key(id)),
              let playback = try? JSONDecoder().decode(Playback.self, from: data)
        else { return Playback() }
        return playback
    }

    func store(for id: String) {
        // Encoding a Bool, a Date and a Double can't fail.
        UserDefaults.standard.set(try! JSONEncoder().encode(self), forKey: Self.key(id))
    }

    static func forget(_ id: String) {
        UserDefaults.standard.removeObject(forKey: key(id))
    }
}
