import Foundation

/// Where the playhead of a recipe is: running from a moment in wall-clock time, or paused.
/// Kept per recipe, so the clock survives closing the app mid-recipe.
public struct Playback: Codable, Equatable, Sendable {
    public private(set) var isRunning: Bool
    /// When the clock last started, if running.
    public private(set) var startedAt: Date
    /// Seconds into the recipe at `startedAt` (or where it is paused).
    public private(set) var offset: TimeInterval

    public init() {
        isRunning = false
        startedAt = .distantPast
        offset = 0
    }

    /// Seconds into the recipe, never past its end.
    public func elapsed(at now: Date, total: TimeInterval) -> TimeInterval {
        min(total, isRunning ? offset + now.timeIntervalSince(startedAt) : offset)
    }

    /// When the clock reaches the end, if it keeps running; nil while it's paused.
    public func finishes(total: TimeInterval) -> Date? {
        isRunning ? startedAt.addingTimeInterval(total - offset) : nil
    }

    /// Whether the clock stopped at the end.
    public func isFinished(total: TimeInterval) -> Bool {
        !isRunning && offset >= total
    }

    /// Start, pause or resume. Starting when finished starts over.
    public mutating func toggle(at now: Date, total: TimeInterval) {
        if isRunning {
            offset = elapsed(at: now, total: total)
            isRunning = false
        } else {
            if offset >= total { offset = 0 }
            startedAt = now
            isRunning = true
        }
    }

    public mutating func seek(to seconds: TimeInterval, at now: Date, total: TimeInterval) {
        offset = min(max(0, seconds), total)
        if isRunning { startedAt = now }
    }

    public mutating func reset() { self = Playback() }

    /// Stops the clock once it reached the end. Returns whether it just did.
    public mutating func stopIfFinished(at now: Date, total: TimeInterval) -> Bool {
        guard isRunning, elapsed(at: now, total: total) >= total else { return false }
        offset = total
        isRunning = false
        return true
    }
}
