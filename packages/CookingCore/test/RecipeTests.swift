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
private func json(id: String = id, language: String = "nl", lanes: String = #"[{"id":"pan","name":"Pan","icon":"pan"}]"#, steps: String) -> String {
    #"{"version":1,"id":"\#(id)","language":"\#(language)","title":"Test","lanes":\#(lanes),"steps":\#(steps)}"#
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
    let recipe = try Recipe.parse(json(steps: #"[{"lane":"pan","kind":"cook","start":0,"end":1.5,"title":"Bak"}]"#))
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
    #expect(reason(#"{"version":2}"#) == "Unsupported recipe format version 2 (this app reads version 1).")
}

@Test func namesWhereTheShapeIsWrong() {
    #expect(reason(json(steps: #"[{"lane":"pan","kind":"cook","start":0,"end":1}]"#)) == #"Missing "title" in steps[0]."#)
    #expect(reason(json(steps: #"[{"lane":"pan","kind":"fry","start":0,"end":1,"title":"x"}]"#))?.hasPrefix("Invalid value at steps[0].kind") == true)
    #expect(reason(json(lanes: #"[{"id":"pan","name":"Pan","icon":"spoon"}]"#, steps: "[]"))?.hasPrefix("Invalid value at lanes[0].icon") == true)
}

@Test func theIdIsALowercaseUUID() {
    let steps = #"[{"lane":"pan","kind":"cook","start":0,"end":1,"title":"x"}]"#
    #expect(reason(json(id: "gnocchi-chorizo", steps: steps))?.hasPrefix(#"id "gnocchi-chorizo" must be a lowercase UUID"#) == true)
    #expect(reason(json(id: id.uppercased(), steps: steps)) != nil)
    #expect(reason(json(steps: steps)) == nil)
}

@Test func theLanguageIsALanguageTag() {
    let steps = #"[{"lane":"pan","kind":"cook","start":0,"end":1,"title":"x"}]"#
    #expect(reason(json(language: "en-GB", steps: steps)) == nil)
    #expect(reason(json(language: "zh-Hant", steps: steps)) == nil)
    #expect(reason(json(language: "Dutch", steps: steps)) == #"language "Dutch" must be a language code, like "nl" or "en-GB"."#)
    #expect(reason(json(language: "NL", steps: steps)) != nil)
    #expect(reason(json(language: "", steps: steps)) != nil)
    #expect(reason(#"{"version":1,"id":"\#(id)","title":"Test","lanes":[],"steps":[]}"#) == #"Missing "language"."#)
}

@Test func stepsMustBeOnALaneAndMoveForward() {
    #expect(reason(json(steps: #"[{"lane":"wok","kind":"cook","start":0,"end":1,"title":"x"}]"#)) == #"Step 1 ("x") is on lane "wok", which doesn't exist."#)
    #expect(reason(json(steps: #"[{"lane":"pan","kind":"cook","start":2,"end":2,"title":"x"}]"#)) == #"Step 1 ("x") must end after it starts."#)
    #expect(reason(json(steps: #"[{"lane":"pan","kind":"cook","start":-1,"end":2,"title":"x"}]"#)) == #"Step 1 ("x") must start at 0 minutes or later."#)
    #expect(reason(json(steps: "[]")) == "There are no steps.")
}

@Test func stepsOnALaneDontOverlap() {
    let overlapping = #"[{"lane":"pan","kind":"cook","start":3,"end":6,"title":"b"},{"lane":"pan","kind":"cook","start":0,"end":3.5,"title":"a"}]"#
    #expect(reason(json(steps: overlapping)) == #""a" and "b" overlap on lane "pan"."#)
    let touching = #"[{"lane":"pan","kind":"cook","start":0,"end":3,"title":"a"},{"lane":"pan","kind":"cook","start":3,"end":6,"title":"b"}]"#
    #expect(reason(json(steps: touching)) == nil)
}

@Test func laneIdsAreUnique() {
    let lanes = #"[{"id":"pan","name":"A","icon":"pan"},{"id":"pan","name":"B","icon":"wok"}]"#
    #expect(reason(json(lanes: lanes, steps: #"[{"lane":"pan","kind":"cook","start":0,"end":1,"title":"x"}]"#)) == #"Lane id "pan" is used twice."#)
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
