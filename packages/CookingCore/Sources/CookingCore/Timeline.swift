import Foundation

extension Step {
    /// When it starts, in seconds from the start of the recipe: to the whole second, the clock's
    /// own granularity, so a step at 0.1 minutes starts at exactly 6 seconds.
    public var startSeconds: TimeInterval { (start * 60).rounded() }
    public var endSeconds: TimeInterval { (end * 60).rounded() }
    public var durationSeconds: TimeInterval { endSeconds - startSeconds }

    /// Where the step is at this moment. It's on from its start up to, not including, its end.
    public func phase(at seconds: TimeInterval) -> StepPhase {
        seconds < startSeconds ? .upcoming : seconds < endSeconds ? .now : .done
    }

    /// Seconds until it starts; negative once it has.
    public func startsIn(at seconds: TimeInterval) -> TimeInterval { startSeconds - seconds }

    /// Seconds until it ends; negative once it has.
    public func remaining(at seconds: TimeInterval) -> TimeInterval { endSeconds - seconds }

    /// How far along it is, from 0 (not started) up to 1 (done).
    public func progress(at seconds: TimeInterval) -> Double {
        min(max((seconds - startSeconds) / durationSeconds, 0), 1)
    }

    /// Within this many seconds of starting, a step counts down to it; before that, the minutes do.
    public static let countdown: TimeInterval = 60
    /// Within this many seconds of starting, a step draws the eye.
    public static let soon: TimeInterval = 20
    /// Within this many seconds of ending, a step's countdown draws the eye.
    public static let ending: TimeInterval = 10

    public func countsDown(at seconds: TimeInterval) -> Bool {
        phase(at: seconds) == .upcoming && startsIn(at: seconds) <= Self.countdown
    }

    public func startsSoon(at seconds: TimeInterval) -> Bool {
        phase(at: seconds) == .upcoming && startsIn(at: seconds) <= Self.soon
    }

    public func endsSoon(at seconds: TimeInterval) -> Bool {
        phase(at: seconds) == .now && remaining(at: seconds) <= Self.ending
    }
}

/// Where a step is at one moment.
public enum StepPhase: Sendable {
    case upcoming, now, done
}

extension Recipe {
    public var totalSeconds: TimeInterval { steps.map(\.endSeconds).max() ?? 0 }

    /// Every step, by start, those starting together in lane order.
    public var orderedSteps: [Step] {
        inLaneOrder(steps).sorted { $0.startSeconds < $1.startSeconds }
    }

    /// The steps going on at this moment, in lane order.
    public func steps(at seconds: TimeInterval) -> [Step] {
        inLaneOrder(steps.filter { $0.phase(at: seconds) == .now })
    }

    /// The steps that start after this moment: the soonest first, those starting together in lane
    /// order.
    public func upcomingSteps(after seconds: TimeInterval) -> [Step] {
        orderedSteps.filter { $0.startSeconds > seconds }
    }

    /// Whether a step starts in (from, to]: time to beep when the clock moves from one to the other.
    public func stepStarts(after from: TimeInterval, upTo to: TimeInterval) -> Bool {
        steps.contains { from < $0.startSeconds && $0.startSeconds <= to }
    }

    /// What lane `lane` is doing at this moment.
    public func station(_ lane: Lane, at seconds: TimeInterval) -> Station {
        var station = Station(lane: lane, current: nil, upcoming: [], done: [])
        for step in orderedSteps where step.lane == lane.id {
            switch step.phase(at: seconds) {
            case .upcoming: station.upcoming.append(step)
            case .now: station.current = step
            case .done: station.done.append(step)
            }
        }
        return station
    }

    /// Every moment a step starts or ends, in order: where scrubbing snaps to.
    public var snapPoints: [SnapPoint] {
        let ordered = orderedSteps
        return Set(steps.flatMap { [$0.startSeconds, $0.endSeconds] }).sorted().map { seconds in
            SnapPoint(seconds: seconds,
                      starting: ordered.filter { $0.startSeconds == seconds },
                      ending: ordered.filter { $0.endSeconds == seconds })
        }
    }

    /// The snap point nearest to `seconds`, if one is within `reach` seconds of it.
    public func snap(_ seconds: TimeInterval, within reach: TimeInterval) -> SnapPoint? {
        snapPoints.filter { abs($0.seconds - seconds) <= reach }.min { abs($0.seconds - seconds) < abs($1.seconds - seconds) }
    }

    /// Lane by lane; on each lane, in the order given.
    private func inLaneOrder(_ some: [Step]) -> [Step] {
        lanes.flatMap { lane in some.filter { $0.lane == lane.id } }
    }
}

/// A moment where steps start or end, by start, those starting together in lane order.
public struct SnapPoint: Equatable, Sendable {
    public var seconds: TimeInterval
    public var starting: [Step]
    public var ending: [Step]
}

/// A lane at one moment: the step on it, if any, and the ones still to come and already done.
public struct Station: Equatable, Sendable {
    public var lane: Lane
    public var current: Step?
    /// Soonest first.
    public var upcoming: [Step]
    public var done: [Step]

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
