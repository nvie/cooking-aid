import Foundation

extension Recipe {
    public var totalSeconds: TimeInterval { totalMinutes * 60 }

    /// The steps going on at this moment, in lane order. A step is on from its start up to, not
    /// including, its end.
    public func steps(at seconds: TimeInterval) -> [Step] {
        let minute = seconds / 60
        return inLaneOrder(steps.filter { $0.start <= minute && minute < $0.end })
    }

    /// The steps that start strictly after this moment: the soonest first, and those starting
    /// together in lane order.
    public func upcomingSteps(after seconds: TimeInterval) -> [Step] {
        inLaneOrder(steps.filter { $0.start * 60 > seconds + 1e-6 })
            .enumerated()
            .sorted { ($0.element.start, $0.offset) < ($1.element.start, $1.offset) }
            .map(\.element)
    }

    /// Whether a step starts in (from, to]: time to beep when the clock moves from one to the other.
    public func stepStarts(after from: TimeInterval, upTo to: TimeInterval) -> Bool {
        steps.contains { from < $0.start * 60 && $0.start * 60 <= to }
    }

    /// What lane `lane` is doing at this moment.
    public func station(_ lane: Lane, at seconds: TimeInterval) -> Station {
        let minute = seconds / 60
        let onLane = steps.filter { $0.lane == lane.id }.sorted { $0.start < $1.start }
        return Station(
            lane: lane,
            current: onLane.first { $0.start <= minute && minute < $0.end },
            upcoming: onLane.filter { $0.start > minute },
            done: onLane.filter { $0.end <= minute }
        )
    }

    /// Every step's start and end, in seconds, each once and in order: where scrubbing snaps to.
    public var snapPoints: [TimeInterval] {
        Set(steps.flatMap { [$0.start * 60, $0.end * 60] }).sorted()
    }

    /// The snap point nearest to `seconds`, if one is within `reach` seconds of it.
    public func snap(_ seconds: TimeInterval, within reach: TimeInterval) -> TimeInterval? {
        snapPoints.filter { abs($0 - seconds) <= reach }.min { abs($0 - seconds) < abs($1 - seconds) }
    }

    /// Stable: steps on the same lane keep their order.
    private func inLaneOrder(_ some: [Step]) -> [Step] {
        let order = Dictionary(uniqueKeysWithValues: lanes.enumerated().map { ($0.element.id, $0.offset) })
        return some.enumerated()
            .sorted { (order[$0.element.lane] ?? 0, $0.offset) < (order[$1.element.lane] ?? 0, $1.offset) }
            .map(\.element)
    }
}

/// A lane at one moment: the step on it, if any, and the ones still to come and already done.
public struct Station: Equatable, Sendable {
    public var lane: Lane
    public var current: Step?
    /// Soonest first.
    public var upcoming: [Step]
    public var done: [Step]

    /// Nothing on it now, but something later.
    public var isWaiting: Bool { current == nil && !upcoming.isEmpty }
    /// Nothing on it now or later.
    public var isDone: Bool { current == nil && upcoming.isEmpty }
}

/// The timeline's axis.
public enum TimelineScale {
    /// The least room between two axis labels, in points.
    public static let minimumTickSpacing = 44.0

    /// Minutes between axis ticks: the smallest of 1, 2, 5, 10, 15, 30 or 60 that keeps labels apart.
    public static func tickInterval(pointsPerMinute: Double) -> Int {
        [1, 2, 5, 10, 15, 30, 60].first { Double($0) * pointsPerMinute >= minimumTickSpacing } ?? 60
    }
}
