import Foundation

/// Where the playhead of a recipe is: running from a moment in wall-clock time, or paused.
/// Stored while a recipe is being cooked, so its clock survives closing the app.
public struct Playback: Codable, Equatable, Sendable {
    public private(set) var isRunning: Bool
    /// When the clock was last started, paused or moved by hand, or reached the end.
    public private(set) var movedAt: Date
    /// Seconds into the recipe at `movedAt`.
    public private(set) var offset: TimeInterval

    public init() {
        isRunning = false
        movedAt = .distantPast
        offset = 0
    }

    /// Seconds into the recipe, never past its end.
    public func elapsed(at now: Date, total: TimeInterval) -> TimeInterval {
        min(total, isRunning ? offset + now.timeIntervalSince(movedAt) : offset)
    }

    /// When the clock reaches the end, if it keeps running; nil while it's paused.
    public func finishes(total: TimeInterval) -> Date? {
        isRunning ? movedAt.addingTimeInterval(total - offset) : nil
    }

    /// Whether the clock stopped at the end.
    public func isFinished(total: TimeInterval) -> Bool {
        !isRunning && offset >= total
    }

    /// A clock that's been standing still this long is stale: its recipe starts over.
    public static let staleAfter: TimeInterval = 6 * 60 * 60

    public func isStale(at now: Date) -> Bool {
        !isRunning && now.timeIntervalSince(movedAt) > Self.staleAfter
    }

    /// Start, pause or resume. Starting when finished starts over.
    public mutating func toggle(at now: Date, total: TimeInterval) {
        if isRunning {
            offset = elapsed(at: now, total: total)
            isRunning = false
        } else {
            if offset >= total { offset = 0 }
            isRunning = true
        }
        movedAt = now
    }

    public mutating func seek(to seconds: TimeInterval, at now: Date, total: TimeInterval) {
        offset = min(max(0, seconds), total)
        movedAt = now
    }

    /// Stops the clock once it reached the end. Returns whether it just did.
    public mutating func stopIfFinished(at now: Date, total: TimeInterval) -> Bool {
        guard let end = finishes(total: total), now >= end else { return false }
        movedAt = end
        offset = total
        isRunning = false
        return true
    }
}
