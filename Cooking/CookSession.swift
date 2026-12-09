import CookingCore
import Foundation
import Observation
import UIKit

/// A move of the clock by hand.
struct ClockMove: Equatable {
    enum Kind { case drag, jump }

    /// Tells this move from the one before, even when it's the same.
    let id: Int
    let kind: Kind
}

/// A recipe being cooked: its clock, stored as it changes, with a beep at every step start.
@Observable
final class CookSession {
    let recipe: Recipe
    private(set) var playback: Playback
    /// The moment everything on screen is drawn for. Ticks four times a second.
    private(set) var now = Date()
    /// The last time the clock was moved by hand. The page follows it back to what comes next, and
    /// the clock counts through a jump.
    private(set) var lastMove: ClockMove?

    @ObservationIgnored private var lastElapsed: TimeInterval
    @ObservationIgnored private let beeper = Beeper()
    @ObservationIgnored private var ticker: Task<Void, Never>?

    init(recipe: Recipe) {
        self.recipe = recipe
        let stored = Playback.stored(for: recipe.id)
        playback = stored
        lastElapsed = stored.elapsed(at: .now, total: recipe.totalSeconds)
    }

    var total: TimeInterval { recipe.totalSeconds }
    /// In whole seconds, so every time on screen changes at the same instant.
    var elapsed: TimeInterval { playback.elapsed(at: now, total: total).rounded(.down) }
    var isRunning: Bool { playback.isRunning }

    func start() {
        guard ticker == nil else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        keepScreenOn()
    }

    func stop() {
        ticker?.cancel()
        ticker = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }

    func togglePlay() { change { $0.toggle(at: now, total: total) } }
    /// Moves the clock, as dragging the playhead does.
    func seek(to seconds: TimeInterval) { move(to: seconds, .drag) }

    /// Moves the clock to the start of a step that was tapped.
    func jump(to step: Step) { move(to: step.startSeconds, .jump) }

    private func move(to seconds: TimeInterval, _ kind: ClockMove.Kind) {
        lastMove = ClockMove(id: (lastMove?.id ?? 0) + 1, kind: kind)
        change { $0.seek(to: seconds, at: now, total: total) }
    }

    func skip(_ seconds: TimeInterval) { seek(to: elapsed + seconds) }
    func reset() { change { $0.reset() } }

    private func change(_ edit: (inout Playback) -> Void) {
        now = .now
        edit(&playback)
        lastElapsed = elapsed
        playback.store(for: recipe.id)
        keepScreenOn()
    }

    private func tick() {
        now = .now
        if playback.stopIfFinished(at: now, total: total) {
            playback.store(for: recipe.id)
            beeper.beep()
            keepScreenOn()
        }
        let e = elapsed
        if playback.isRunning, recipe.stepStarts(after: lastElapsed, upTo: e) { beeper.beep() }
        lastElapsed = e
    }

    /// The screen stays on while the clock runs, like a kitchen timer.
    private func keepScreenOn() {
        UIApplication.shared.isIdleTimerDisabled = playback.isRunning
    }
}
