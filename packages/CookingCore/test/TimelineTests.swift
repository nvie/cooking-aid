import CookingCore
import Foundation
import Testing

private let recipe = Recipe(
    id: "b7e3c9a2-4f1d-4c8e-9a6b-2d5f8e1c3a70",
    language: "nl",
    title: "Test",
    lanes: [Lane(id: "board", name: "Snijplank", icon: .board), Lane(id: "pan", name: "Pan", icon: .pan)],
    steps: [
        Step(lane: "board", kind: .prep, start: 0, end: 2, title: "Snijden"),
        Step(lane: "pan", kind: .preheat, start: 1, end: 2, title: "Opwarmen"),
        Step(lane: "pan", kind: .cook, start: 2, end: 9.5, title: "Bakken"),
        Step(lane: "board", kind: .serve, start: 9.5, end: 10, title: "Serveren"),
    ]
)

@Test func totalIsWhereTheLastStepEnds() {
    #expect(recipe.totalMinutes == 10)
    #expect(recipe.totalSeconds == 600)
}

@Test func aStepIsOnFromItsStartUpToItsEnd() {
    #expect(recipe.steps(at: 0).map(\.title) == ["Snijden"])
    #expect(recipe.steps(at: 60).map(\.title) == ["Snijden", "Opwarmen"])
    #expect(recipe.steps(at: 120).map(\.title) == ["Bakken"])
    #expect(recipe.steps(at: 600).map(\.title) == [])
}

@Test func nextStartIsStrictlyLater() {
    #expect(recipe.nextStart(after: 0) == 60)
    #expect(recipe.nextStart(after: 60) == 120)
    #expect(recipe.nextStart(after: 130) == 570)
    #expect(recipe.nextStart(after: 570) == nil)
    #expect(recipe.steps(startingAt: 570).map(\.title) == ["Serveren"])
}

@Test func beepsWhenTheClockPassesAStart() {
    #expect(recipe.stepStarts(after: 59.75, upTo: 60))
    #expect(!recipe.stepStarts(after: 60, upTo: 60.25))
    #expect(!recipe.stepStarts(after: 61, upTo: 119))
    // A jump forward over a start beeps once too.
    #expect(recipe.stepStarts(after: 100, upTo: 200))
}

@Test func zoomedInEveryBarIsWideEnough() {
    // Shortest step is 0.5 min; 22 pt / 0.5 min = 44 pt/min beats 300 pt / 10 min = 30.
    #expect(TimelineScale.pointsPerMinute(available: 300, recipe: recipe, zoomedIn: true) == 44)
    #expect(TimelineScale.pointsPerMinute(available: 300, recipe: recipe, zoomedIn: false) == 30)
    // A wide screen fits it anyway.
    #expect(TimelineScale.pointsPerMinute(available: 1000, recipe: recipe, zoomedIn: true) == 100)
}

@Test func ticksStayApart() {
    #expect(TimelineScale.tickInterval(pointsPerMinute: 44) == 1)
    #expect(TimelineScale.tickInterval(pointsPerMinute: 30) == 2)
    #expect(TimelineScale.tickInterval(pointsPerMinute: 10) == 5)
    #expect(TimelineScale.tickInterval(pointsPerMinute: 0.1) == 60)
}
