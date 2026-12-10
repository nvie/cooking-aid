import CookingCore
import SwiftUI

/// The whole recipe, a row per lane, with the red playhead. Dragging over it moves the clock, and
/// near a step's start or end the playhead sticks to it, for winding back while cooking.
struct ScrubTimeline: View {
    let session: CookSession
    let layout: CookLayout

    @State private var scrub = Scrub.idle

    private enum Scrub {
        case idle
        /// Dragging, between snap points.
        case free
        /// Dragging, the playhead stuck to a step's start or end.
        case snapped(SnapPoint)

        var snapPoint: SnapPoint? {
            if case .snapped(let point) = self { point } else { nil }
        }
    }

    /// Within this many points of a step's start or end, the playhead sticks to it.
    private static let snapReach: CGFloat = 10
    private static let axisHeight: CGFloat = 18
    private var rowHeight: CGFloat { layout.metrics.timelineRow }
    private var barHeight: CGFloat { rowHeight - 6 }

    private var recipe: Recipe { session.recipe }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(recipe.lanes) { lane in
                    Group {
                        // An iPhone has no room for lane names.
                        if layout.isPhone {
                            Image(systemName: lane.icon.systemImage)
                        } else {
                            Text(lane.name).lineLimit(1)
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(height: rowHeight)
                }
            }
            .frame(width: layout.isPhone ? 20 : 92, alignment: .leading)
            GeometryReader { geo in
                tracks(width: geo.size.width)
            }
            .frame(height: CGFloat(recipe.lanes.count) * rowHeight + Self.axisHeight)
        }
    }

    private func tracks(width: CGFloat) -> some View {
        let total = session.total, e = session.elapsed
        let x = { (seconds: TimeInterval) in CGFloat(seconds / total) * width }
        let lanesHeight = CGFloat(recipe.lanes.count) * rowHeight
        let tick = TimelineScale.tickInterval(pointsPerMinute: width / recipe.totalMinutes)
        return ZStack(alignment: .topLeading) {
            ForEach(Array(recipe.lanes.enumerated()), id: \.element.id) { row, lane in
                ForEach(recipe.steps.filter { $0.lane == lane.id }, id: \.self) { step in
                    bar(step, step.phase(at: e))
                        .frame(width: max(2, x(step.durationSeconds) - 2), height: barHeight)
                        .offset(x: x(step.startSeconds), y: CGFloat(row) * rowHeight + 3)
                }
            }
            ForEach(Array(stride(from: 0, through: Int(recipe.totalMinutes), by: tick)), id: \.self) { m in
                Text("\(m)")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.tertiary)
                    .fixedSize()
                    .position(x: x(Double(m) * 60), y: lanesHeight + Self.axisHeight / 2 + 2)
            }
            Capsule().fill(Color.playhead)
                .frame(width: 3, height: lanesHeight + 10)
                .offset(x: x(e) - 1.5, y: -6)
            Circle().fill(Color.playhead)
                .frame(width: 14, height: 14)
                .offset(x: x(e) - 7, y: -13)
            if let label = scrubLabel(e) {
                Text(label)
                    .font(.footnote.weight(.bold).monospacedDigit())
                    .foregroundStyle(Color(.systemBackground))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.primary, in: .rect(cornerRadius: 10))
                    .fixedSize()
                    .position(x: x(e), y: -36)
            }
        }
        .frame(width: width, alignment: .topLeading)
        .contentShape(.rect)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    let seconds = min(max(0, drag.location.x / width), 1) * total
                    // Under the finger, never animated towards it.
                    var instant = Transaction()
                    instant.disablesAnimations = true
                    withTransaction(instant) {
                        if let point = recipe.snap(seconds, within: Self.snapReach / width * total) {
                            session.seek(to: point.seconds)
                            scrub = .snapped(point)
                        } else {
                            session.seek(to: seconds.rounded())
                            scrub = .free
                        }
                    }
                }
                .onEnded { _ in scrub = .idle }
        )
        .sensoryFeedback(.selection, trigger: scrub.snapPoint?.seconds) { _, new in new != nil }
    }

    @ViewBuilder
    private func bar(_ step: Step, _ phase: StepPhase) -> some View {
        let color = recipe.colors.color(step.kind.tone), shape = RoundedRectangle(cornerRadius: 5)
        if step.kind.isWarmUp {
            shape.strokeBorder(color, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .opacity(Self.opacity(phase))
        } else {
            shape.fill(color)
                .opacity(Self.opacity(phase))
                .overlay {
                    if step.duration == .fixed { durationLabel(step, phase) }
                }
        }
    }

    /// How long the step takes, as far as its bar has room for it.
    private func durationLabel(_ step: Step, _ phase: StepPhase) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(duration(step.durationSeconds)).padding(.horizontal, 3)
            Text(duration(step.durationSeconds, compact: true)).padding(.horizontal, 1)
            // Without a unit it reads as minutes, so never for seconds.
            if step.durationSeconds >= 60 {
                Text(minutes(step.durationSeconds)).padding(.horizontal, 1)
            }
            Color.clear
        }
        .font(.system(size: barHeight * 0.6, weight: .semibold).monospacedDigit())
        .lineLimit(1)
        .foregroundStyle(labelColor(step, phase))
    }

    /// Reads on a bar at `opacity(phase)`: on a faded bar, a deeper shade of its own colour (a
    /// lighter one in dark mode).
    private func labelColor(_ step: Step, _ phase: StepPhase) -> Color {
        let shade = recipe.colors.color(step.kind.tone).mix(with: .primary, by: 0.5)
        return switch phase {
        case .upcoming: shade
        case .now: Color(.systemBackground)
        case .done: shade.opacity(0.7)
        }
    }

    private static func opacity(_ phase: StepPhase) -> Double {
        switch phase {
        case .upcoming: 0.55
        case .now: 1
        case .done: 0.28
        }
    }

    /// While dragging: the time; at a snap point instead, which step starts there (and how long it
    /// takes) or ends there.
    private func scrubLabel(_ e: TimeInterval) -> String? {
        switch scrub {
        case .idle: nil
        case .free: clock(e)
        case .snapped(let point):
            if let starting = point.starting.first {
                "\(starting.title) · \(duration(starting.durationSeconds))"
            } else if let ending = point.ending.first {
                "Einde \(ending.title.lowercased())"
            } else {
                clock(e)
            }
        }
    }
}
