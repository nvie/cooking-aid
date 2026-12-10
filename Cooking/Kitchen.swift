import CookingCore
import Foundation
import Observation
import UIKit

/// The recipe being cooked on this device, at most one at a time: its clock, stored as it changes,
/// with a beep at every step start, whichever screen shows. The screen stays on while the clock
/// runs, like a kitchen timer.
@Observable
final class Kitchen {
    let library: RecipeLibrary
    /// The moment everything on screen is drawn for. Ticks four times a second.
    private(set) var now = Date()

    private struct Session: Codable {
        let recipeID: Recipe.ID
        var playback: Playback
        /// When the clock was last started, paused or moved by hand, or reached the end.
        var touchedAt: Date
    }

    /// A clock that's been standing still this long is forgotten: the recipe starts over.
    private static let forgetsAfter: TimeInterval = 6 * 60 * 60

    private var session: Session? {
        didSet {
            // Encoding Strings, Bools, Dates and Doubles can't fail.
            UserDefaults.standard.set(session.map { try! JSONEncoder().encode($0) }, forKey: Self.key)
        }
    }
    /// Where the clock was at the last tick: the steps that started since then beep. Nil at launch:
    /// what passed while the app wasn't running doesn't beep.
    @ObservationIgnored private var lastElapsed: TimeInterval?
    @ObservationIgnored private let beeper = Beeper()
    @ObservationIgnored private var ticker: Task<Void, Never>?

    private static let key = "cooking"

    init(library: RecipeLibrary) {
        self.library = library
        session = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Session.self, from: $0) }
    }

    /// The clock of `recipe`, if that's the one being cooked or the last one that was.
    func playback(of recipe: Recipe) -> Playback? {
        session?.recipeID == recipe.id ? session?.playback : nil
    }

    /// The clock of `recipe` while it's being cooked: running or paused, not finished.
    func unfinished(_ recipe: Recipe) -> Playback? {
        playback(of: recipe).flatMap { $0.isFinished(total: recipe.totalSeconds) ? nil : $0 }
    }

    /// The recipe whose clock runs.
    var running: Recipe? {
        guard let session, session.playback.isRunning else { return nil }
        return library.entry(session.recipeID)?.recipe
    }

    /// Cooks `recipe` with its clock at `playback`, instead of any other recipe.
    func cook(_ recipe: Recipe, _ playback: Playback) {
        now = .now
        session = Session(recipeID: recipe.id, playback: playback, touchedAt: now)
        // Steps the clock was moved past don't beep.
        lastElapsed = elapsed(playback, in: recipe)
    }

    /// Seconds into the recipe, in whole seconds, so every time on screen changes at the same instant.
    func elapsed(_ playback: Playback, in recipe: Recipe) -> TimeInterval {
        playback.elapsed(at: now, total: recipe.totalSeconds).rounded(.down)
    }

    /// Ticks until `stop()`: while the app is in front.
    func start() {
        guard ticker == nil else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                self?.tick()
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
    }

    func stop() {
        ticker?.cancel()
        ticker = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }

    private func tick() {
        now = .now
        advance()
        forget()
        UIApplication.shared.isIdleTimerDisabled = running != nil
    }

    /// Beeps for what the running clock passed since the last tick, and stops it at the end.
    private func advance() {
        guard let recipe = running, var playback = playback(of: recipe) else { return }
        let e = elapsed(playback, in: recipe)
        let finishes = playback.finishes(total: recipe.totalSeconds)
        let finished = playback.stopIfFinished(at: now, total: recipe.totalSeconds)
        if finished, let finishes {
            session = Session(recipeID: recipe.id, playback: playback, touchedAt: finishes)
        }
        if let lastElapsed, finished || recipe.stepStarts(after: lastElapsed, upTo: e) { beeper.beep() }
        lastElapsed = e
    }

    /// Ends the session when its recipe is deleted, or wasn't touched in a while.
    private func forget() {
        guard let session else { return }
        let isStale = !session.playback.isRunning && now.timeIntervalSince(session.touchedAt) > Self.forgetsAfter
        if isStale || library.entry(session.recipeID) == nil { self.session = nil }
    }
}
