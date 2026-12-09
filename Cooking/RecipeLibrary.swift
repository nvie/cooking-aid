import CookingCore
import Foundation
import Observation

/// Every recipe ever imported, one JSON file each, newest import first.
@Observable
final class RecipeLibrary {
    private(set) var recipes: [Recipe] = []
    /// Why a stored recipe could not be read, by file name. Never silently dropped.
    private(set) var unreadable: [String: String] = [:]

    private let folder: URL

    init(folder: URL = URL.applicationSupportDirectory.appending(path: "Recipes", directoryHint: .isDirectory)) {
        self.folder = folder
        load()
    }

    /// Adds a recipe from its JSON text, replacing the one with the same id.
    @discardableResult
    func importRecipe(_ text: String) throws(RecipeError) -> Recipe {
        let recipe = try Recipe.parse(text)
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try recipe.json().write(to: file(for: recipe), atomically: true, encoding: .utf8)
        } catch {
            throw .invalid("Could not save the recipe: \(error.localizedDescription)")
        }
        load()
        return recipe
    }

    func delete(_ recipe: Recipe) {
        do {
            try FileManager.default.removeItem(at: file(for: recipe))
        } catch {
            unreadable[file(for: recipe).lastPathComponent] = "Could not delete: \(error.localizedDescription)"
        }
        Playback.forget(recipe.id)
        load()
    }

    private func file(for recipe: Recipe) -> URL {
        folder.appending(path: "\(recipe.id).json")
    }

    private func load() {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []
        var loaded: [(Date, Recipe)] = []
        var failed: [String: String] = [:]
        for url in files where url.pathExtension == "json" {
            do {
                let text = try String(contentsOf: url, encoding: .utf8)
                let date = try url.resourceValues(forKeys: Set(keys)).contentModificationDate ?? .distantPast
                loaded.append((date, try Recipe.parse(text)))
            } catch {
                failed[url.lastPathComponent] = "\(error)"
            }
        }
        recipes = loaded.sorted { $0.0 > $1.0 }.map(\.1)
        unreadable = failed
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
