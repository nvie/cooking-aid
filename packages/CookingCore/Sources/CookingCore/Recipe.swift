import Foundation

/// A recipe as a timeline: lanes (workstations) with steps on them, in minutes from the start.
///
/// This is the "R" value the kooktimer skill produces, as JSON. Its format is described in
/// `skill/kooktimer/SKILL.md`; `skill/kooktimer/example.json` is a complete example.
public struct Recipe: Hashable, Sendable, Identifiable {
    /// The format version this app reads and writes (the `version` key). Older ones are migrated
    /// up on reading (`migrations`); newer ones aren't read.
    ///
    /// Anything new in what's stored raises it, an optional key too: an app that doesn't know a key
    /// drops it when it writes the recipe again, and a newer version is the only thing that keeps
    /// that app from reading it.
    public static let formatVersion = 2

    /// The format version the last TestFlight build reads and writes: what the recipes on devices
    /// running it are in. `formatVersion` runs ahead of it on `main` and on branches, so a dev build
    /// can tell a recipe TestFlight still reads from one it no longer would. Shipping a TestFlight
    /// build raises it to `formatVersion` first (README, "Shipping a TestFlight build"); it's never
    /// newer than `formatVersion` (`scripts/check-format-version`).
    public static let lastTestFlightVersion = 1

    /// A random UUID, lowercase. Importing a recipe with an existing id replaces that recipe, so a
    /// revision of a recipe keeps its id.
    public var id: String
    /// The language the recipe is written in, as a BCP 47 tag like `nl` or `en-GB`.
    public var language: String
    public var title: String
    public var subtitle: String
    /// What to get out before starting (shown before the first step).
    public var setup: String
    /// The recipe's own colours. Without one, the app uses its default palette.
    public var palette: Palette?
    public var lanes: [Lane]
    public var ingredients: [Ingredient]
    public var notes: [String]
    public var steps: [Step]

    public init(
        id: String, language: String, title: String, subtitle: String = "", setup: String = "", palette: Palette? = nil,
        lanes: [Lane], ingredients: [Ingredient] = [], notes: [String] = [], steps: [Step]
    ) {
        self.id = id
        self.language = language
        self.title = title
        self.subtitle = subtitle
        self.setup = setup
        self.palette = palette
        self.lanes = lanes
        self.ingredients = ingredients
        self.notes = notes
        self.steps = steps
    }

    /// Where the last step ends.
    public var totalMinutes: Double { steps.map(\.end).max() ?? 0 }

    /// The lane `step` is on. Validated recipes have every step on one of their lanes.
    public func lane(of step: Step) -> Lane? {
        lanes.first { $0.id == step.lane }
    }

    /// The name of the lane `step` is on, or the lane's id if it's not one of the recipe's.
    public func laneName(of step: Step) -> String {
        lane(of: step)?.name ?? step.lane
    }
}

public struct Lane: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var icon: Icon

    public init(id: String, name: String, icon: Icon) {
        self.id = id
        self.name = name
        self.icon = icon
    }

    /// What a lane is drawn with. A fixed list, so every icon looks right in the app.
    public enum Icon: String, Codable, CaseIterable, Sendable {
        case board, pot, pan, wok, airfryer, oven, microwave, kettle, sink, bowl, plate
    }
}

public struct Ingredient: Codable, Equatable, Hashable, Sendable {
    public var name: String
    public var amount: String

    public init(name: String, amount: String) {
        self.name = name
        self.amount = amount
    }
}

public struct Step: Equatable, Hashable, Sendable, Identifiable {
    /// A short key, unique within the recipe, in lowercase letters, digits and dashes
    /// (`uien-fruiten`). Other steps' `after` refer to it.
    public var id: String
    public var lane: String
    public var kind: Kind
    /// Minutes from the start of the recipe.
    public var start: Double
    public var end: Double
    /// Short text on the timeline bar. Empty when the bar is too short for text.
    public var label: String
    public var title: String
    /// The full instruction, with amounts.
    public var detail: String
    /// The steps on other lanes that must be done before this one starts (a step always waits for
    /// the one before it on its own lane). Every one of them ends at or before this one's `start`.
    public var after: [String]
    /// Whether the recipe fixes how long it takes, or it's an estimate that may run over.
    public var duration: Duration

    public init(
        id: String, lane: String, kind: Kind, start: Double, end: Double, label: String = "", title: String, detail: String = "",
        after: [String] = [], duration: Duration = .estimate
    ) {
        self.id = id
        self.lane = lane
        self.kind = kind
        self.start = start
        self.end = end
        self.label = label
        self.title = title
        self.detail = detail
        self.after = after
        self.duration = duration
    }

    public enum Duration: String, Codable, CaseIterable, Sendable {
        /// Set by the recipe: pasta for 10 minutes, the oven for 25. It never runs over.
        case fixed
        /// A guess: cutting, frying until golden, heating up. It takes as long as it takes.
        case estimate
    }

    public enum Kind: String, Codable, CaseIterable, Sendable {
        /// Cutting and other mise en place.
        case prep
        /// An oven, pan or airfryer heating up.
        case preheat
        /// Water coming to the boil.
        case bringToBoil
        /// Cooking in boiling water.
        case boil
        /// Frying, baking, roasting.
        case cook
        /// Assembling and serving.
        case serve

        /// Which of the palette's colours the step is drawn in.
        public var tone: Tone {
            switch self {
            case .prep: .prep
            case .preheat, .cook: .heat
            case .bringToBoil, .boil: .water
            case .serve: .serve
            }
        }

        /// Waiting for something to warm up: drawn dashed.
        public var isWarmUp: Bool { self == .preheat || self == .bringToBoil }
    }
}

public enum Tone: String, CaseIterable, Sendable {
    case prep, water, heat, serve
}

public struct Palette: Codable, Hashable, Sendable {
    /// The header band behind the title and the clock.
    public var band: ColorPair
    public var prep: ColorPair
    public var water: ColorPair
    public var heat: ColorPair
    public var serve: ColorPair

    public init(band: ColorPair, prep: ColorPair, water: ColorPair, heat: ColorPair, serve: ColorPair) {
        self.band = band
        self.prep = prep
        self.water = water
        self.heat = heat
        self.serve = serve
    }

    public subscript(tone: Tone) -> ColorPair {
        switch tone {
        case .prep: prep
        case .water: water
        case .heat: heat
        case .serve: serve
        }
    }
}

public struct ColorPair: Codable, Hashable, Sendable {
    public var light: HexColor
    public var dark: HexColor

    public init(light: HexColor, dark: HexColor) {
        self.light = light
        self.dark = dark
    }
}

/// An sRGB colour, written as `#rrggbb`.
public struct HexColor: Codable, Hashable, Sendable, CustomStringConvertible {
    public var red: UInt8
    public var green: UInt8
    public var blue: UInt8

    public init(red: UInt8, green: UInt8, blue: UInt8) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public init?(_ string: String) {
        guard string.count == 7, string.first == "#", let value = UInt32(string.dropFirst(), radix: 16) else { return nil }
        self.init(red: UInt8(value >> 16 & 0xFF), green: UInt8(value >> 8 & 0xFF), blue: UInt8(value & 0xFF))
    }

    public var description: String { String(format: "#%02x%02x%02x", red, green, blue) }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let string = try container.decode(String.self)
        guard let color = HexColor(string) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "\"\(string)\" is not a #rrggbb colour")
        }
        self = color
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(description)
    }
}

// MARK: - Coding

extension Recipe: Codable {
    private enum CodingKeys: String, CodingKey {
        case version, id, language, title, subtitle, setup, palette, lanes, ingredients, notes, steps
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // `parse` migrates an older version up first, and turns a newer one away.
        let version = try c.decode(Int.self, forKey: .version)
        guard version == Recipe.formatVersion else {
            throw RecipeError.unsupportedVersion(version)
        }
        id = try c.decode(String.self, forKey: .id)
        language = try c.decode(String.self, forKey: .language)
        title = try c.decode(String.self, forKey: .title)
        subtitle = try c.decodeIfPresent(String.self, forKey: .subtitle) ?? ""
        setup = try c.decodeIfPresent(String.self, forKey: .setup) ?? ""
        palette = try c.decodeIfPresent(Palette.self, forKey: .palette)
        lanes = try c.decode([Lane].self, forKey: .lanes)
        ingredients = try c.decodeIfPresent([Ingredient].self, forKey: .ingredients) ?? []
        notes = try c.decodeIfPresent([String].self, forKey: .notes) ?? []
        steps = try c.decode([Step].self, forKey: .steps)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(Recipe.formatVersion, forKey: .version)
        try c.encode(id, forKey: .id)
        try c.encode(language, forKey: .language)
        try c.encode(title, forKey: .title)
        try c.encode(subtitle, forKey: .subtitle)
        try c.encode(setup, forKey: .setup)
        try c.encodeIfPresent(palette, forKey: .palette)
        try c.encode(lanes, forKey: .lanes)
        try c.encode(ingredients, forKey: .ingredients)
        try c.encode(notes, forKey: .notes)
        try c.encode(steps, forKey: .steps)
    }
}

extension Step: Codable {
    private enum CodingKeys: String, CodingKey {
        case id, lane, kind, start, end, label, title, detail, after, duration
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        lane = try c.decode(String.self, forKey: .lane)
        kind = try c.decode(Kind.self, forKey: .kind)
        start = try c.decode(Double.self, forKey: .start)
        end = try c.decode(Double.self, forKey: .end)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        title = try c.decode(String.self, forKey: .title)
        detail = try c.decodeIfPresent(String.self, forKey: .detail) ?? ""
        after = try c.decode([String].self, forKey: .after)
        duration = try c.decode(Duration.self, forKey: .duration)
    }
}

// MARK: - Parsing and validation

public enum RecipeError: Error, Equatable, CustomStringConvertible {
    case notJSON
    case unsupportedVersion(Int)
    case invalid(String)

    public var description: String {
        switch self {
        case .notJSON: "This is not a recipe (no JSON found)."
        case .unsupportedVersion(let v): "Unsupported recipe format version \(v) (this app reads up to version \(Recipe.formatVersion))."
        case .invalid(let reason): reason
        }
    }
}

extension Recipe {
    /// Reads a recipe from its JSON text, and checks that it makes sense as a timeline.
    public static func parse(_ text: String) throws(RecipeError) -> Recipe {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("{"), let data = trimmed.data(using: .utf8) else { throw .notJSON }
        let recipe: Recipe
        do {
            recipe = try JSONDecoder().decode(Recipe.self, from: migrated(data))
        } catch let error as RecipeError {
            throw error
        } catch let error as DecodingError {
            throw .invalid(describe(error))
        } catch {
            throw .notJSON
        }
        try recipe.validate()
        return recipe
    }

    /// The JSON text of this recipe, as `parse` reads it.
    public func json() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        // Encoding plain strings, numbers and arrays can't fail.
        let data = try! encoder.encode(self)
        return String(decoding: data, as: UTF8.self)
    }

    /// The rules a timeline must follow, beyond its JSON shape.
    public func validate() throws(RecipeError) {
        if UUID(uuidString: id) == nil || id != id.lowercased() {
            throw .invalid("id \"\(id)\" must be a lowercase UUID, like \"3f2b8c1e-9a4d-4e7b-b6c2-5d8e1f0a7c93\".")
        }
        if !Self.isLanguageTag(language) {
            throw .invalid("language \"\(language)\" must be a language code, like \"nl\" or \"en-GB\".")
        }
        if title.trimmingCharacters(in: .whitespaces).isEmpty { throw .invalid("title is empty.") }
        if lanes.isEmpty { throw .invalid("There are no lanes.") }
        var laneIds = Set<String>()
        for lane in lanes where !laneIds.insert(lane.id).inserted {
            throw .invalid("Lane id \"\(lane.id)\" is used twice.")
        }
        if steps.isEmpty { throw .invalid("There are no steps.") }
        for (i, step) in steps.enumerated() {
            let name = "Step \(i + 1) (\"\(step.title)\")"
            if !laneIds.contains(step.lane) { throw .invalid("\(name) is on lane \"\(step.lane)\", which doesn't exist.") }
            if !step.start.isFinite || !step.end.isFinite || step.start < 0 {
                throw .invalid("\(name) must start at 0 minutes or later.")
            }
            if step.end <= step.start { throw .invalid("\(name) must end after it starts.") }
        }
        var byID: [String: Step] = [:]
        for (i, step) in steps.enumerated() {
            if !Self.isStepID(step.id) {
                throw .invalid("Step \(i + 1) (\"\(step.title)\") has id \"\(step.id)\": use lowercase letters, digits and dashes, like \"uien-fruiten\".")
            }
            if byID.updateValue(step, forKey: step.id) != nil { throw .invalid("Step id \"\(step.id)\" is used twice.") }
        }
        for step in steps {
            for id in step.after {
                guard let before = byID[id] else {
                    throw .invalid("\"\(step.id)\" is after \"\(id)\", which isn't a step.")
                }
                if before.id == step.id { throw .invalid("\"\(step.id)\" is after itself.") }
                if before.end > step.start {
                    throw .invalid("\"\(step.id)\" is after \"\(id)\", but starts before it ends.")
                }
            }
            if Set(step.after).count != step.after.count { throw .invalid("\"\(step.id)\" names a step in after twice.") }
        }
        for lane in lanes {
            let onLane = steps.filter { $0.lane == lane.id }.sorted { $0.start < $1.start }
            for (a, b) in zip(onLane, onLane.dropFirst()) where b.start < a.end {
                throw .invalid("\"\(a.title)\" and \"\(b.title)\" overlap on lane \"\(lane.id)\".")
            }
        }
    }

    /// Lowercase letters and digits, in words joined by single dashes.
    private static func isStepID(_ id: String) -> Bool {
        let words = id.split(separator: "-", omittingEmptySubsequences: false)
        return !id.isEmpty && words.allSatisfy { word in
            !word.isEmpty && word.allSatisfy { $0.isASCII && ($0.isLowercase || $0.isNumber) }
        }
    }

    /// A BCP 47 tag in its common shape: a 2–3 letter lowercase language, then subtags of letters
    /// and digits (`nl`, `en-GB`, `zh-Hant`).
    private static func isLanguageTag(_ tag: String) -> Bool {
        let parts = tag.split(separator: "-", omittingEmptySubsequences: false)
        guard let language = parts.first, (2...3).contains(language.count),
              language.allSatisfy({ $0.isASCII && $0.isLowercase }) else { return false }
        return parts.dropFirst().allSatisfy { part in
            (1...8).contains(part.count) && part.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
        }
    }

    private static func describe(_ error: DecodingError) -> String {
        func path(_ codingPath: [CodingKey]) -> String {
            let parts = codingPath.map { key in key.intValue.map { "[\($0)]" } ?? ".\(key.stringValue)" }
            let joined = parts.joined()
            return joined.hasPrefix(".") ? String(joined.dropFirst()) : joined
        }
        switch error {
        case .keyNotFound(let key, let context):
            let at = path(context.codingPath)
            return "Missing \"\(key.stringValue)\"\(at.isEmpty ? "" : " in \(at)")."
        case .typeMismatch(_, let context), .valueNotFound(_, let context):
            return "Wrong type at \(path(context.codingPath)): \(context.debugDescription)"
        case .dataCorrupted(let context):
            let at = path(context.codingPath)
            return at.isEmpty ? "This is not valid JSON." : "Invalid value at \(at): \(context.debugDescription)"
        @unknown default:
            return "\(error)"
        }
    }
}
