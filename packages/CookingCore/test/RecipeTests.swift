import CookingCore
import Foundation
import Testing

private let exampleURL = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent() // test
    .deletingLastPathComponent() // CookingCore
    .deletingLastPathComponent() // packages
    .deletingLastPathComponent() // repo root
    .appendingPathComponent("skill/kooktimer/example.json")

private let id = "b7e3c9a2-4f1d-4c8e-9a6b-2d5f8e1c3a70"

/// A minimal recipe, with `steps` spliced in as JSON.
private func json(version: Int = 2, id: String = id, language: String = "nl", lanes: String = #"[{"id":"pan","name":"Pan","icon":"pan"}]"#, steps: String) -> String {
    #"{"version":\#(version),"id":"\#(id)","language":"\#(language)","title":"Test","lanes":\#(lanes),"steps":\#(steps)}"#
}

/// A step in version 2, titled by its id.
private func step(_ id: String, lane: String = "pan", _ start: Double, _ end: Double, after: [String] = [], duration: String = "estimate") -> String {
    let after = after.map { "\"\($0)\"" }.joined(separator: ",")
    return #"{"id":"\#(id)","lane":"\#(lane)","kind":"cook","start":\#(start),"end":\#(end),"title":"\#(id)","after":[\#(after)],"duration":"\#(duration)"}"#
}

private func reason(_ text: String) -> String? {
    do {
        _ = try Recipe.parse(text)
        return nil
    } catch {
        return error.description
    }
}

@Test func theSkillsExampleParses() throws {
    let recipe = try Recipe.parse(String(contentsOf: exampleURL, encoding: .utf8))
    #expect(recipe.id == "b7e3c9a2-4f1d-4c8e-9a6b-2d5f8e1c3a70")
    #expect(recipe.language == "nl")
    #expect(recipe.title == "Gebakken gnocchi met chorizo")
    #expect(recipe.lanes.map(\.icon) == [.board, .airfryer, .pan, .plate])
    #expect(recipe.steps.count == 15)
    #expect(recipe.totalMinutes == 33)
    #expect(recipe.palette?.band.light == HexColor(red: 0x1F, green: 0x3A, blue: 0x2B))
}

@Test func optionalFieldsDefaultToEmpty() throws {
    let recipe = try Recipe.parse(json(steps: #"[{"id":"bak","lane":"pan","kind":"cook","start":0,"end":1.5,"title":"Bak","after":[],"duration":"estimate"}]"#))
    #expect(recipe.subtitle == "")
    #expect(recipe.setup == "")
    #expect(recipe.palette == nil)
    #expect(recipe.ingredients == [])
    #expect(recipe.notes == [])
    #expect(recipe.steps[0].label == "")
    #expect(recipe.steps[0].detail == "")
}

@Test func roundTripsThroughJSON() throws {
    let recipe = try Recipe.parse(String(contentsOf: exampleURL, encoding: .utf8))
    #expect(try Recipe.parse(recipe.json()) == recipe)
}

@Test func rejectsWhatIsNotARecipe() {
    #expect(reason("hello") == "This is not a recipe (no JSON found).")
    #expect(reason("{nope") == "This is not valid JSON.")
    #expect(reason(#"{"id":"x"}"#) == #"Missing "version"."#)
    #expect(reason(#"{"version":3}"#) == "Unsupported recipe format version 3 (this app reads up to version 2).")
}

@Test func namesWhereTheShapeIsWrong() {
    #expect(reason(json(steps: #"[{"id":"s","lane":"pan","kind":"cook","start":0,"end":1,"after":[],"duration":"estimate"}]"#)) == #"Missing "title" in steps[0]."#)
    #expect(reason(json(steps: #"[{"id":"x","lane":"pan","kind":"fry","start":0,"end":1,"title":"x","after":[],"duration":"estimate"}]"#))?.hasPrefix("Invalid value at steps[0].kind") == true)
    #expect(reason(json(lanes: #"[{"id":"pan","name":"Pan","icon":"spoon"}]"#, steps: "[]"))?.hasPrefix("Invalid value at lanes[0].icon") == true)
}

@Test func theIdIsALowercaseUUID() {
    let steps = #"[{"id":"x","lane":"pan","kind":"cook","start":0,"end":1,"title":"x","after":[],"duration":"estimate"}]"#
    #expect(reason(json(id: "gnocchi-chorizo", steps: steps))?.hasPrefix(#"id "gnocchi-chorizo" must be a lowercase UUID"#) == true)
    #expect(reason(json(id: id.uppercased(), steps: steps)) != nil)
    #expect(reason(json(steps: steps)) == nil)
}

@Test func theLanguageIsALanguageTag() {
    let steps = #"[{"id":"x","lane":"pan","kind":"cook","start":0,"end":1,"title":"x","after":[],"duration":"estimate"}]"#
    #expect(reason(json(language: "en-GB", steps: steps)) == nil)
    #expect(reason(json(language: "zh-Hant", steps: steps)) == nil)
    #expect(reason(json(language: "Dutch", steps: steps)) == #"language "Dutch" must be a language code, like "nl" or "en-GB"."#)
    #expect(reason(json(language: "NL", steps: steps)) != nil)
    #expect(reason(json(language: "", steps: steps)) != nil)
    #expect(reason(#"{"version":2,"id":"\#(id)","title":"Test","lanes":[],"steps":[]}"#) == #"Missing "language"."#)
}

@Test func stepsMustBeOnALaneAndMoveForward() {
    #expect(reason(json(steps: #"[{"id":"x","lane":"wok","kind":"cook","start":0,"end":1,"title":"x","after":[],"duration":"estimate"}]"#)) == #"Step 1 ("x") is on lane "wok", which doesn't exist."#)
    #expect(reason(json(steps: #"[{"id":"x","lane":"pan","kind":"cook","start":2,"end":2,"title":"x","after":[],"duration":"estimate"}]"#)) == #"Step 1 ("x") must end after it starts."#)
    #expect(reason(json(steps: #"[{"id":"x","lane":"pan","kind":"cook","start":-1,"end":2,"title":"x","after":[],"duration":"estimate"}]"#)) == #"Step 1 ("x") must start at 0 minutes or later."#)
    #expect(reason(json(steps: "[]")) == "There are no steps.")
}

@Test func stepsOnALaneDontOverlap() {
    let overlapping = #"[{"id":"b","lane":"pan","kind":"cook","start":3,"end":6,"title":"b","after":[],"duration":"estimate"},{"id":"a","lane":"pan","kind":"cook","start":0,"end":3.5,"title":"a","after":[],"duration":"estimate"}]"#
    #expect(reason(json(steps: overlapping)) == #""a" and "b" overlap on lane "pan"."#)
    let touching = #"[{"id":"a","lane":"pan","kind":"cook","start":0,"end":3,"title":"a","after":[],"duration":"estimate"},{"id":"b","lane":"pan","kind":"cook","start":3,"end":6,"title":"b","after":[],"duration":"estimate"}]"#
    #expect(reason(json(steps: touching)) == nil)
}

@Test func laneIdsAreUnique() {
    let lanes = #"[{"id":"pan","name":"A","icon":"pan"},{"id":"pan","name":"B","icon":"wok"}]"#
    #expect(reason(json(lanes: lanes, steps: #"[{"id":"x","lane":"pan","kind":"cook","start":0,"end":1,"title":"x","after":[],"duration":"estimate"}]"#)) == #"Lane id "pan" is used twice."#)
}

@Test func coloursAreHexTriplets() {
    #expect(HexColor("#1f3a2b") == HexColor(red: 0x1F, green: 0x3A, blue: 0x2B))
    #expect(HexColor("1f3a2b") == nil)
    #expect(HexColor("#fff") == nil)
    #expect(HexColor("#1f3a2g") == nil)
    #expect(HexColor(red: 0x1F, green: 0x3A, blue: 0x2B).description == "#1f3a2b")
}

@Test func kindsMapToTones() {
    #expect(Step.Kind.prep.tone == .prep)
    #expect(Step.Kind.preheat.tone == .heat)
    #expect(Step.Kind.cook.tone == .heat)
    #expect(Step.Kind.bringToBoil.tone == .water)
    #expect(Step.Kind.boil.tone == .water)
    #expect(Step.Kind.serve.tone == .serve)
    #expect(Step.Kind.allCases.filter(\.isWarmUp) == [.preheat, .bringToBoil])
}

@Test func stepIDsAreUniqueSlugs() {
    #expect(reason(json(steps: "[\(step("uien-fruiten", 0, 1))]")) == nil)
    #expect(reason(json(steps: "[\(step("Uien", 0, 1))]")) == #"Step 1 ("Uien") has id "Uien": use lowercase letters, digits and dashes, like "uien-fruiten"."#)
    #expect(reason(json(steps: "[\(step("a--b", 0, 1))]")) != nil)
    #expect(reason(json(steps: "[\(step("-a", 0, 1))]")) != nil)
    #expect(reason(json(steps: "[\(step("a", 0, 1)),\(step("a", 1, 2))]")) == #"Step id "a" is used twice."#)
}

@Test func aStepIsAfterStepsThatEndBeforeItStarts() {
    let lanes = #"[{"id":"pan","name":"Pan","icon":"pan"},{"id":"pot","name":"Pot","icon":"pot"}]"#
    let pasta = step("pasta", lane: "pot", 0, 10)
    #expect(reason(json(lanes: lanes, steps: "[\(pasta),\(step("serveren", 10, 12, after: ["pasta"]))]")) == nil)
    #expect(reason(json(lanes: lanes, steps: "[\(pasta),\(step("serveren", 9, 12, after: ["pasta"]))]"))
        == #""serveren" is after "pasta", but starts before it ends."#)
    #expect(reason(json(lanes: lanes, steps: "[\(pasta),\(step("serveren", 10, 12, after: ["saus"]))]"))
        == #""serveren" is after "saus", which isn't a step."#)
    #expect(reason(json(lanes: lanes, steps: "[\(pasta),\(step("serveren", 10, 12, after: ["pasta", "pasta"]))]"))
        == #""serveren" names a step in after twice."#)
    #expect(reason(json(steps: "[\(step("a", 0, 1, after: ["a"]))]")) == #""a" is after itself."#)
}

@Test func aDurationIsFixedOrAnEstimate() throws {
    let recipe = try Recipe.parse(json(steps: "[\(step("a", 0, 1, duration: "fixed"))]"))
    #expect(recipe.steps[0].duration == .fixed)
    #expect(reason(json(steps: "[\(step("a", 0, 1, duration: "guess"))]"))?.hasPrefix("Invalid value at steps[0].duration") == true)
}

// MARK: - Migrations

@Test func version1StepsGetIDsAfterAndDurations() throws {
    let v1 = json(version: 1, lanes: #"[{"id":"pan","name":"Pan","icon":"pan"},{"id":"pot","name":"Pot","icon":"pot"}]"#, steps: """
        [{"lane":"pan","kind":"cook","start":0,"end":5,"title":"Uiën fruiten"},
         {"lane":"pot","kind":"boil","start":0,"end":10,"title":"Pasta koken"},
         {"lane":"pan","kind":"cook","start":5,"end":8,"title":"Uiën fruiten!"},
         {"lane":"pan","kind":"serve","start":10,"end":12,"title":"…"}]
        """)
    let recipe = try Recipe.parse(v1)
    #expect(recipe.steps.map(\.id) == ["uien-fruiten", "pasta-koken", "uien-fruiten-2", "stap"])
    #expect(recipe.steps.map(\.duration) == [.estimate, .fixed, .estimate, .estimate])
    #expect(recipe.steps.allSatisfy { $0.after.isEmpty })
    #expect(recipe.json().contains(#""version" : 2"#))
}

@Test func storedVersionIsReadWithoutReadingTheRest() {
    #expect(Recipe.storedVersion(of: #"{"version":1,"nonsense":true}"#) == 1)
    #expect(Recipe.storedVersion(of: #"{"title":"x"}"#) == nil)
    #expect(Recipe.storedVersion(of: "not json") == nil)
}

@Test func theFormatVersionIs2() {
    #expect(Recipe.formatVersion == 2)
}

/// The last TestFlight build reads up to version 1; never past this app's own.
@Test func theLastTestFlightVersionIs1() {
    #expect(Recipe.lastTestFlightVersion == 1)
    #expect(Recipe.lastTestFlightVersion <= Recipe.formatVersion)
}

/// Writing a version 1 recipe here leaves the last TestFlight build behind; a version 2 one already is.
@Test func writingAVersion1RecipeLeavesTestFlight() {
    #expect(Recipe.writingLeavesTestFlight(stored: 1))
    #expect(!Recipe.writingLeavesTestFlight(stored: 2))
}
