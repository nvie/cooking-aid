import CookingCore

/// What only a dev build (the Debug configuration: Cooking Dev, `com.nvie.cooking.dev`) shows, to
/// protect recipes while a branch changes the format. Its texts are for the developer: English
/// only, never translated.
enum DevBuild {
    #if DEBUG
    static let isOn = true
    #else
    static let isOn = false
    #endif

    /// A recipe that doesn't read here, in versions: its format version, and if that's newer than
    /// this app reads, the newest it does ("v3 > v2"); just its own when it can't be read ("v2").
    /// Nil outside a dev build, or for a recipe without a version.
    static func versions(of entry: LibraryEntry) -> String? {
        guard isOn, let stored = entry.storedVersion else { return nil }
        return stored > Recipe.formatVersion ? "v\(stored) > v\(Recipe.formatVersion)" : "v\(stored)"
    }

    /// The library's label: the newest format version this build reads, and while that's ahead of
    /// the last TestFlight build, its too ("reads v2 · TestFlight v1"). Nil outside a dev build.
    static var versionLabel: String? {
        guard isOn else { return nil }
        let reads = "reads v\(Recipe.formatVersion)"
        return Recipe.formatVersion == Recipe.lastTestFlightVersion ? reads : "\(reads) · TestFlight v\(Recipe.lastTestFlightVersion)"
    }

    /// What a safe copy of a recipe titled `title` is called: "[dev v2] <its title>", the version
    /// it's saved in.
    static func copyTitle(of title: String) -> String { "[dev v\(Recipe.formatVersion)] \(title)" }

    /// Whether opening `entry` here asks first: changed here, it would no longer read in the last
    /// TestFlight build (`Recipe.writingLeavesTestFlight`).
    static func asksBeforeOpening(_ entry: LibraryEntry) -> Bool {
        guard isOn, case .recipe = entry.content, let stored = entry.storedVersion else { return false }
        return Recipe.writingLeavesTestFlight(stored: stored)
    }
}
