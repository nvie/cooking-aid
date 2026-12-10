import Foundation

extension Recipe {
    /// Each migration turns one format version's JSON into the next version's, by the version it
    /// starts from.
    private static let migrations: [Int: @Sendable (Data) throws -> Data] = [
        1: stepsWithIDsAndDurations,
    ]

    /// Version 1 → 2: every step gets an `id`, `after` and `duration`. The id is made from its
    /// title (`Uien fruiten` → `uien-fruiten`, a second one `uien-fruiten-2`); it's after nothing
    /// on other lanes; boiling is fixed, and everything else an estimate.
    private static func stepsWithIDsAndDurations(_ json: Data) throws -> Data {
        try migrating(json, to: 2) { document in
            // Anything but a list of objects fails to decode after this, as before.
            guard let steps = document["steps"] as? [[String: Any]] else { return }
            var taken = Set<String>()
            document["steps"] = steps.map { step in
                var step = step
                let base = stepID(from: step["title"] as? String ?? "")
                var id = base, n = 1
                while taken.contains(id) {
                    n += 1
                    id = "\(base)-\(n)"
                }
                taken.insert(id)
                step["id"] = id
                step["after"] = [String]()
                step["duration"] = step["kind"] as? String == Step.Kind.boil.rawValue ? Step.Duration.fixed.rawValue : Step.Duration.estimate.rawValue
                return step
            }
        }
    }

    /// Lowercase letters and digits of `title`, in words joined by dashes; accents dropped.
    /// `"stap"` when nothing is left.
    static func stepID(from title: String) -> String {
        let plain = title.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
        let words = plain.split { !($0.isASCII && ($0.isLetter || $0.isNumber)) }
        return words.isEmpty ? "stap" : words.joined(separator: "-").lowercased()
    }

    /// The JSON of a recipe in `formatVersion`: `json` itself, or migrated up from an older version.
    static func migrated(_ json: Data) throws(RecipeError) -> Data {
        try migrated(json, using: migrations)
    }

    /// `migrated(_:)` with these migrations instead of the app's (for testing them).
    static func migrated(_ json: Data, using migrations: [Int: @Sendable (Data) throws -> Data]) throws(RecipeError) -> Data {
        guard let version = storedVersion(of: json) else {
            // Decoding says what's wrong: no version, or no JSON at all.
            return json
        }
        guard version <= formatVersion else { throw .unsupportedVersion(version) }
        var json = json
        for from in max(1, version)..<formatVersion {
            guard let migrate = migrations[from] else {
                throw .invalid("This app can't read format version \(from) (no migration to version \(from + 1)).")
            }
            do {
                json = try migrate(json)
            } catch {
                throw .invalid("Migrating format version \(from) failed: \(error)")
            }
        }
        return json
    }

    /// The format version `json` is stored in, read without reading the rest; nil if it has none.
    public static func storedVersion(of json: Data) -> Int? {
        struct Head: Decodable { var version: Int }
        return try? JSONDecoder().decode(Head.self, from: json).version
    }

    /// `storedVersion(of:)` of a recipe's text.
    public static func storedVersion(of text: String) -> Int? {
        storedVersion(of: Data(text.utf8))
    }

    /// Whether a recipe stored in format version `stored` would no longer be read by the last
    /// TestFlight build once this app writes it: TestFlight reads it now, and this app writes a
    /// newer version.
    public static func writingLeavesTestFlight(stored: Int) -> Bool {
        stored <= lastTestFlightVersion && lastTestFlightVersion < formatVersion
    }

    /// Changes the JSON object in `json` and sets its `version` to `version`.
    private static func migrating(_ json: Data, to version: Int, _ change: (inout [String: Any]) throws -> Void) throws -> Data {
        guard var document = try JSONSerialization.jsonObject(with: json) as? [String: Any] else {
            throw MigrationError.notAnObject
        }
        try change(&document)
        document["version"] = version
        return try JSONSerialization.data(withJSONObject: document, options: [.sortedKeys])
    }

    private enum MigrationError: Error {
        case notAnObject
    }
}
