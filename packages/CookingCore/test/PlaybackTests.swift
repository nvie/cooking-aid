import CookingCore
import Foundation
import Testing

private let t0 = Date(timeIntervalSinceReferenceDate: 1000)

@Test func runsWithTheWallClock() {
    var p = Playback()
    #expect(p.elapsed(at: t0, total: 600) == 0)
    p.toggle(at: t0, total: 600)
    #expect(p.isRunning)
    #expect(p.elapsed(at: t0 + 90, total: 600) == 90)
    #expect(p.elapsed(at: t0 + 9999, total: 600) == 600)
}

@Test func pausesAndResumes() {
    var p = Playback()
    p.toggle(at: t0, total: 600)
    p.toggle(at: t0 + 30, total: 600)
    #expect(!p.isRunning)
    #expect(p.elapsed(at: t0 + 500, total: 600) == 30)
    p.toggle(at: t0 + 500, total: 600)
    #expect(p.elapsed(at: t0 + 510, total: 600) == 40)
}

@Test func seeksWithinTheRecipe() {
    var p = Playback()
    p.toggle(at: t0, total: 600)
    p.seek(to: 300, at: t0 + 10, total: 600)
    #expect(p.elapsed(at: t0 + 15, total: 600) == 305)
    p.seek(to: -30, at: t0 + 20, total: 600)
    #expect(p.elapsed(at: t0 + 20, total: 600) == 0)
    p.seek(to: 900, at: t0 + 20, total: 600)
    #expect(p.elapsed(at: t0 + 20, total: 600) == 600)
}

@Test func stopsAtTheEndAndStartsOverAfter() {
    var p = Playback()
    p.toggle(at: t0, total: 600)
    let early = p.stopIfFinished(at: t0 + 599, total: 600)
    #expect(!early)
    let atEnd = p.stopIfFinished(at: t0 + 601, total: 600)
    #expect(atEnd)
    #expect(!p.isRunning)
    let again = p.stopIfFinished(at: t0 + 700, total: 600)
    #expect(!again)
    p.toggle(at: t0 + 700, total: 600)
    #expect(p.elapsed(at: t0 + 700, total: 600) == 0)
}

@Test func knowsWhenItFinishes() {
    var p = Playback()
    #expect(p.finishes(total: 600) == nil)
    p.toggle(at: t0, total: 600)
    #expect(p.finishes(total: 600) == t0 + 600)
    p.seek(to: 300, at: t0 + 10, total: 600)
    #expect(p.finishes(total: 600) == t0 + 310)
    p.toggle(at: t0 + 20, total: 600)
    #expect(p.finishes(total: 600) == nil)
    p.toggle(at: t0 + 100, total: 600)
    #expect(p.finishes(total: 600) == t0 + 390)
}

@Test func isFinishedOnceStoppedAtTheEnd() {
    var p = Playback()
    #expect(!p.isFinished(total: 600))
    p.toggle(at: t0, total: 600)
    #expect(!p.isFinished(total: 600))
    _ = p.stopIfFinished(at: t0 + 601, total: 600)
    #expect(p.isFinished(total: 600))
    p.seek(to: 300, at: t0 + 700, total: 600)
    #expect(!p.isFinished(total: 600))
}

@Test func goesStaleAfterStandingStillForSixHours() {
    var p = Playback()
    p.seek(to: 300, at: t0, total: 600)
    #expect(!p.isStale(at: t0 + 21600))
    #expect(p.isStale(at: t0 + 21601))
    p.toggle(at: t0 + 21601, total: 600)
    #expect(!p.isStale(at: t0 + 99999))
    p.toggle(at: t0 + 21701, total: 600)
    #expect(!p.isStale(at: t0 + 21701 + 21600))
    #expect(p.isStale(at: t0 + 21701 + 21601))
}

@Test func goesStaleSinceTheEndHoweverLateItStops() {
    var p = Playback()
    p.toggle(at: t0, total: 600)
    _ = p.stopIfFinished(at: t0 + 9999, total: 600)
    #expect(!p.isStale(at: t0 + 600 + 21600))
    #expect(p.isStale(at: t0 + 600 + 21601))
}
