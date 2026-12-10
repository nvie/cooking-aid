import CookingCore
import Foundation
import Observation

/// A move of the clock by hand.
struct ClockMove: Equatable {
    enum Kind { case drag, jump }

    /// Tells this move from the one before, even when it's the same.
    let id: Int
    let kind: Kind
}

/// A recipe on the cook screen. Pressing play cooks it (`Kitchen`); until then, moving its clock is
/// just looking around, forgotten when the screen closes.
@Observable
final class CookSession {
    let recipe: Recipe
    /// The last time the clock was moved by hand. The page follows it back to what comes next, and
    /// the clock counts through a jump.
    private(set) var lastMove: ClockMove?

    private let kitchen: Kitchen
    /// The clock while the recipe isn't being cooked.
    private var preview = Playback()

    init(recipe: Recipe, kitchen: Kitchen) {
        self.recipe = recipe
        self.kitchen = kitchen
    }

    var playback: Playback {
        kitchen.playback(of: recipe) ?? (preview.isStale(at: kitchen.now) ? Playback() : preview)
    }
    var total: TimeInterval { recipe.totalSeconds }
    var elapsed: TimeInterval { kitchen.elapsed(playback, in: recipe) }
    var isRunning: Bool { playback.isRunning }

    /// The other recipe whose clock is running: pressing play here ends that.
    var other: Recipe? {
        kitchen.running.flatMap { $0.id == recipe.id ? nil : $0 }
    }

    func togglePlay() { change { $0.toggle(at: .now, total: total) } }

    /// Moves the clock, as dragging the playhead does.
    func seek(to seconds: TimeInterval) { move(to: seconds, .drag) }

    /// Moves the clock to the start of a step that was tapped.
    func jump(to step: Step) { move(to: step.startSeconds, .jump) }

    private func move(to seconds: TimeInterval, _ kind: ClockMove.Kind) {
        lastMove = ClockMove(id: (lastMove?.id ?? 0) + 1, kind: kind)
        change { $0.seek(to: seconds, at: .now, total: total) }
    }

    private func change(_ edit: (inout Playback) -> Void) {
        var playback = playback
        edit(&playback)
        if playback.isRunning || kitchen.playback(of: recipe) != nil {
            kitchen.cook(recipe, playback)
        } else {
            preview = playback
        }
    }
}
