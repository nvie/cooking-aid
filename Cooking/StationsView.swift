import CookingCore
import SwiftUI

/// One column per lane: what it's doing now with a countdown ring, or when it starts, and what
/// comes after on it.
struct StationsView: View {
    let session: CookSession
    let layout: CookLayout

    private var metrics: CookMetrics { layout.metrics }

    var body: some View {
        let recipe = session.recipe, e = session.elapsed
        let stations = recipe.lanes.map { recipe.station($0, at: e) }
        switch layout {
        case .landscape:
            HStack(spacing: metrics.stationGap) {
                ForEach(stations, id: \.lane.id) { column($0, e) }
            }
        case .portrait:
            // Two by two, the rows sharing the height.
            GeometryReader { geo in
                let rows = CGFloat((stations.count + 1) / 2)
                grid(stations, e, rowHeight: (geo.size.height - metrics.stationGap * (rows - 1)) / rows)
            }
        case .phone:
            ScrollView {
                grid(stations, e, rowHeight: 290)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func grid(_ stations: [Station], _ e: TimeInterval, rowHeight: CGFloat) -> some View {
        let column = GridItem(.flexible(), spacing: metrics.stationGap)
        return LazyVGrid(columns: [column, column], spacing: metrics.stationGap) {
            ForEach(stations, id: \.lane.id) { self.column($0, e).frame(height: rowHeight) }
        }
    }

    private func column(_ station: Station, _ e: TimeInterval) -> some View {
        StationColumn(station: station, recipe: session.recipe, elapsed: e, layout: layout) { session.seek(to: $0) }
    }
}

private struct StationColumn: View {
    let station: Station
    let recipe: Recipe
    let elapsed: TimeInterval
    let layout: CookLayout
    let seek: (TimeInterval) -> Void

    private var metrics: CookMetrics { layout.metrics }

    var body: some View {
        let current = station.current, next = station.upcoming.first
        let soon = current == nil && next?.startsSoon(at: elapsed) == true
        let color = current.map { recipe.colors.color($0.kind.tone) }
        VStack(alignment: .leading, spacing: metrics.stationSpacing) {
            header(current: current, next: next, soon: soon)
            if let current, let color {
                Ring(step: current, elapsed: elapsed, color: color, diameter: metrics.ring)
                    .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 6) {
                    Text(current.title).font(.system(size: metrics.stationTitle, weight: .heavy)).lineLimit(3)
                    if !current.detail.isEmpty {
                        Text(current.detail)
                            .font(metrics.stationDetail)
                            .foregroundStyle(.secondary)
                            .lineLimit(metrics.stationDetailLines)
                    }
                }
            } else if let next {
                VStack(spacing: 6) {
                    Text("begint over").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    Text(clock(next.startsIn(at: elapsed)))
                        .font(.system(size: metrics.startsIn, weight: .heavy).monospacedDigit())
                        .foregroundStyle(soon ? recipe.colors.color(next.kind.tone) : .secondary)
                        .pulsing(soon)
                    Text(next.title).font(metrics.stationNext).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: metrics.stationDone))
                        .foregroundStyle(recipe.colors.color(.prep))
                    Text("Klaar").font(.title3.weight(.bold)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Spacer(minLength: 0)
            later(current: current)
        }
        .padding(metrics.stationPadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .pane(cornerRadius: metrics.stationCornerRadius, dashed: current?.kind.isWarmUp == true ? color : nil,
              faint: current == nil && !soon)
    }

    private func header(current: Step?, next: Step?, soon: Bool) -> some View {
        let (tag, foreground, background): (String, Color, Color) =
            if let current {
                (current.kind.isWarmUp ? "OPWARMEN" : "BEZIG", recipe.colors.color(current.kind.tone), recipe.colors.tint(current.kind.tone))
            } else if let next, soon {
                ("ZO METEEN", .white, recipe.colors.color(next.kind.tone))
            } else if next != nil {
                ("STRAKS", .secondary, Color(.tertiarySystemFill))
            } else {
                ("KLAAR", recipe.colors.color(.prep), recipe.colors.tint(.prep))
            }
        return HStack(spacing: 8) {
            Image(systemName: station.lane.icon.systemImage)
            // An iPhone's columns are too narrow for the name; the icon says which lane it is.
            if !layout.isPhone { Text(station.lane.name).lineLimit(1) }
            Spacer(minLength: 4)
            Text(tag)
                .font(.caption2.weight(.bold))
                .tracking(0.8)
                .foregroundStyle(foreground)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(background, in: .capsule)
                .pulsing(soon)
                .fixedSize()
        }
        .font(.headline)
        .foregroundStyle(current != nil || soon ? .primary : .secondary)
    }

    /// What comes after on this lane (tap to jump there); or, once it's done, what it did.
    @ViewBuilder
    private func later(current: Step?) -> some View {
        let after = Array((current == nil ? station.upcoming.dropFirst() : station.upcoming[...]).prefix(metrics.laterCount))
        if !after.isEmpty || station.isDone {
            VStack(alignment: .leading, spacing: 2) {
                Divider().padding(.bottom, 6)
                ForEach(after, id: \.self) { step in
                    Button { seek(step.startSeconds) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("over \(clock(step.startsIn(at: elapsed)))")
                                .fontWeight(.semibold)
                                .monospacedDigit()
                                .foregroundStyle(.tertiary)
                            Text(step.title).lineLimit(1)
                        }
                        .font(metrics.later)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
                if station.isDone {
                    ForEach(station.done, id: \.self) { step in
                        Text(step.title).strikethrough().font(metrics.later).foregroundStyle(.tertiary).lineLimit(1)
                    }
                }
            }
        }
    }
}

/// How much of the step is left, as a ring that runs down, with the countdown inside.
private struct Ring: View {
    let step: Step
    let elapsed: TimeInterval
    let color: Color
    let diameter: CGFloat

    var body: some View {
        let line = diameter * 14 / 190
        ZStack {
            Circle().stroke(Color(.tertiarySystemFill), lineWidth: line)
            Circle()
                .trim(from: 0, to: 1 - step.progress(at: elapsed))
                .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(clock(step.remaining(at: elapsed)))
                    .font(.system(size: diameter * 0.25, weight: .heavy).monospacedDigit())
                    .foregroundStyle(color)
                    .pulsing(step.endsSoon(at: elapsed))
                Text("nog").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .padding(line / 2)
        .frame(width: diameter, height: diameter)
    }
}
