import Foundation

extension Recipe {
    public var totalSeconds: TimeInterval { totalMinutes * 60 }

    /// The steps going on at this moment. A step is on from its start up to, not including, its end.
    public func steps(at seconds: TimeInterval) -> [Step] {
        let minute = seconds / 60
        return steps.filter { $0.start <= minute && minute < $0.end }
    }

    /// When the next step starts, strictly after this moment.
    public func nextStart(after seconds: TimeInterval) -> TimeInterval? {
        steps.map { $0.start * 60 }.filter { $0 > seconds + 1e-6 }.min()
    }

    /// The steps that start at this moment.
    public func steps(startingAt seconds: TimeInterval) -> [Step] {
        steps.filter { abs($0.start * 60 - seconds) < 1e-6 }
    }

    /// Whether a step starts in (from, to]: time to beep when the clock moves from one to the other.
    public func stepStarts(after from: TimeInterval, upTo to: TimeInterval) -> Bool {
        steps.contains { from < $0.start * 60 && $0.start * 60 <= to }
    }

    /// The shortest step, in minutes: what the zoomed-in timeline scales to.
    public var shortestStepMinutes: Double { steps.map(\.duration).min() ?? 1 }
}

/// The timeline's scale.
public enum TimelineScale {
    /// The narrowest a bar gets when zoomed in, in points.
    public static let minimumBarWidth = 22.0
    /// The least room between two axis labels, in points.
    public static let minimumTickSpacing = 44.0

    /// Points per minute for a timeline `available` points wide. Zoomed in, every bar is at least
    /// `minimumBarWidth` wide, so a long recipe with short steps gets wider than the screen.
    public static func pointsPerMinute(available: Double, recipe: Recipe, zoomedIn: Bool) -> Double {
        let fit = available / max(recipe.totalMinutes, 1e-6)
        return zoomedIn ? max(fit, minimumBarWidth / recipe.shortestStepMinutes) : fit
    }

    /// Minutes between axis ticks: the smallest of 1, 2, 5, 10, 15, 30 or 60 that keeps labels apart.
    public static func tickInterval(pointsPerMinute: Double) -> Int {
        [1, 2, 5, 10, 15, 30, 60].first { Double($0) * pointsPerMinute >= minimumTickSpacing } ?? 60
    }
}
