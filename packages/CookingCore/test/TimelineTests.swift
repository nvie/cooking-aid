import CookingCore
import Foundation
import Testing

private let board = Lane(id: "board", name: "Snijplank", icon: .board)
private let pan = Lane(id: "pan", name: "Pan", icon: .pan)

/// The pan's steps come first in the list, but the board is the first lane.
private let recipe = Recipe(
    id: "b7e3c9a2-4f1d-4c8e-9a6b-2d5f8e1c3a70",
    language: "nl",
    title: "Test",
    lanes: [board, pan],
    steps: [
        Step(lane: "pan", kind: .preheat, start: 1, end: 2, title: "Opwarmen"),
        Step(lane: "pan", kind: .cook, start: 2, end: 9.5, title: "Bakken"),
        Step(lane: "board", kind: .prep, start: 0, end: 2, title: "Snijden"),
        Step(lane: "board", kind: .prep, start: 2, end: 3, title: "Raspen"),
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
    #expect(recipe.steps(at: 120).map(\.title) == ["Raspen", "Bakken"])
    #expect(recipe.steps(at: 600).map(\.title) == [])
}

@Test func upcomingStepsAreSoonestFirstThenInLaneOrder() {
    #expect(recipe.upcomingSteps(after: 0).map(\.title) == ["Opwarmen", "Raspen", "Bakken", "Serveren"])
    #expect(recipe.upcomingSteps(after: 60).map(\.title) == ["Raspen", "Bakken", "Serveren"])
    #expect(recipe.upcomingSteps(after: 570).map(\.title) == [])
}

@Test func beepsWhenTheClockPassesAStart() {
    #expect(recipe.stepStarts(after: 59.75, upTo: 60))
    #expect(!recipe.stepStarts(after: 60, upTo: 60.25))
    #expect(!recipe.stepStarts(after: 61, upTo: 119))
    // A jump forward over a start beeps once too.
    #expect(recipe.stepStarts(after: 100, upTo: 200))
}

@Test func aStationIsBusyWaitingOrDone() {
    let busy = recipe.station(board, at: 30)
    #expect(busy.current?.title == "Snijden")
    #expect(busy.upcoming.map(\.title) == ["Raspen", "Serveren"])
    #expect(busy.done == [])

    let waiting = recipe.station(pan, at: 30)
    #expect(waiting.current == nil)
    #expect(waiting.isWaiting)
    #expect(waiting.upcoming.map(\.title) == ["Opwarmen", "Bakken"])

    let done = recipe.station(pan, at: 580)
    #expect(done.isDone)
    #expect(done.done.map(\.title) == ["Opwarmen", "Bakken"])
}

@Test func scrubbingSnapsToStartsAndEnds() {
    #expect(recipe.snapPoints == [0, 60, 120, 180, 570, 600])
    #expect(recipe.snap(65, within: 10) == 60)
    #expect(recipe.snap(75, within: 10) == nil)
    #expect(recipe.snap(595, within: 30) == 600)
}

@Test func ticksStayApart() {
    #expect(TimelineScale.tickInterval(pointsPerMinute: 44) == 1)
    #expect(TimelineScale.tickInterval(pointsPerMinute: 30) == 2)
    #expect(TimelineScale.tickInterval(pointsPerMinute: 10) == 5)
    #expect(TimelineScale.tickInterval(pointsPerMinute: 0.1) == 60)
}
