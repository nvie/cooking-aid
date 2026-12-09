import CookingCore
import SwiftUI

/// The whole recipe, a row per lane, with the red playhead. Dragging over it moves the clock, and
/// near a step's start or end the playhead sticks to it, for winding back while cooking.
struct ScrubTimeline: View {
    let session: CookSession
    /// Icons instead of lane names.
    let compact: Bool

    /// While dragging: the snap point the playhead stuck to, if any.
    @State private var scrubbing: TimeInterval??

    /// Within this many points of a step's start or end, the playhead sticks to it.
    private static let snapReach: CGFloat = 10
    private var rowHeight: CGFloat { compact ? 20 : 26 }
    private static let axisHeight: CGFloat = 18

    private var recipe: Recipe { session.recipe }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(recipe.lanes) { lane in
                    Group {
                        if compact {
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
            .frame(width: compact ? 20 : 92, alignment: .leading)
            GeometryReader { geo in
                tracks(width: geo.size.width)
            }
            .frame(height: CGFloat(recipe.lanes.count) * rowHeight + Self.axisHeight)
        }
    }

    private func tracks(width: CGFloat) -> some View {
        let total = session.total, e = session.elapsed, minute = e / 60
        let x = { (seconds: TimeInterval) in CGFloat(seconds / total) * width }
        let lanesHeight = CGFloat(recipe.lanes.count) * rowHeight
        let tick = TimelineScale.tickInterval(pointsPerMinute: width / recipe.totalMinutes)
        return ZStack(alignment: .topLeading) {
            ForEach(Array(recipe.lanes.enumerated()), id: \.element.id) { row, lane in
                ForEach(recipe.steps.filter { $0.lane == lane.id }, id: \.self) { step in
                    bar(step)
                        .frame(width: max(2, x(step.duration * 60) - 2), height: rowHeight - 6)
                        .opacity(minute >= step.end ? 0.28 : step.start <= minute ? 1 : 0.55)
                        .offset(x: x(step.start * 60), y: CGFloat(row) * rowHeight + 3)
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
            if let snapped = scrubbing {
                Text(scrubLabel(e, snapped: snapped))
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
                    let snapped = recipe.snap(seconds, within: Self.snapReach / width * total)
                    session.seek(to: snapped ?? seconds.rounded())
                    scrubbing = .some(snapped)
                }
                .onEnded { _ in scrubbing = nil }
        )
        .sensoryFeedback(.selection, trigger: scrubbing ?? nil) { _, new in new != nil }
    }

    @ViewBuilder
    private func bar(_ step: Step) -> some View {
        let color = recipe.colors.color(step.kind.tone), shape = RoundedRectangle(cornerRadius: 5)
        if step.kind.isWarmUp {
            shape.strokeBorder(color, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        } else {
            shape.fill(color)
        }
    }

    /// The time, and at a snap point which step starts or ends there.
    private func scrubLabel(_ e: TimeInterval, snapped: TimeInterval?) -> String {
        guard let snapped else { return clock(e) }
        if let starting = recipe.upcomingSteps(after: snapped - 1).first(where: { $0.start * 60 == snapped }) {
            return "\(clock(e)) · \(starting.title)"
        }
        if let ending = recipe.steps.first(where: { $0.end * 60 == snapped }) {
            return "\(clock(e)) · einde \(ending.title.lowercased())"
        }
        return clock(e)
    }
}
