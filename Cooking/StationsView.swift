import CookingCore
import SwiftUI

/// One column per lane: what it's doing now with a countdown ring, or when it starts, and what
/// comes after on it.
struct StationsView: View {
    let session: CookSession
    let layout: CookLayout

    var body: some View {
        let recipe = session.recipe, e = session.elapsed
        let stations = recipe.lanes.map { recipe.station($0, at: e) }
        switch layout {
        case .landscape:
            HStack(spacing: 16) {
                ForEach(stations, id: \.lane.id) { column($0, e) }
            }
        case .portrait:
            VStack(spacing: 16) {
                ForEach(Array(stride(from: 0, to: stations.count, by: 2)), id: \.self) { i in
                    HStack(spacing: 16) {
                        ForEach(stations[i..<min(i + 2, stations.count)], id: \.lane.id) { column($0, e) }
                        if i + 1 == stations.count { Color.clear.frame(maxWidth: .infinity) }
                    }
                }
            }
        case .phone:
            ScrollView {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible())], spacing: 12) {
                    ForEach(stations, id: \.lane.id) { column($0, e).frame(height: 290) }
                }
            }
            .scrollIndicators(.hidden)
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

    private var phone: Bool { layout.isPhone }

    var body: some View {
        let current = station.current, next = station.upcoming.first
        let soon = current == nil && next.map { $0.start * 60 - elapsed <= 15 } == true
        let color = current.map { recipe.colors.color($0.kind.tone) }
        VStack(alignment: .leading, spacing: phone ? 10 : 16) {
            header(current: current, next: next, soon: soon)
            if let current, let color {
                Ring(step: current, elapsed: elapsed, color: color, diameter: phone ? 104 : layout == .portrait ? 150 : 180)
                    .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 6) {
                    Text(current.title).font(.system(size: phone ? 17 : 24, weight: .heavy)).lineLimit(3)
                    if !current.detail.isEmpty {
                        Text(current.detail).font(phone ? .footnote : .callout).foregroundStyle(.secondary).lineLimit(phone ? 2 : 4)
                    }
                }
            } else if let next {
                let nextColor = recipe.colors.color(next.kind.tone)
                VStack(spacing: 6) {
                    Text("begint over").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    Text(clock(next.start * 60 - elapsed))
                        .font(.system(size: phone ? 30 : 46, weight: .heavy).monospacedDigit())
                        .foregroundStyle(soon ? nextColor : .secondary)
                        .pulsing(soon)
                    Text(next.title).font(phone ? .subheadline.weight(.bold) : .title3.weight(.bold)).multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.circle").font(.system(size: phone ? 36 : 52)).foregroundStyle(recipe.colors.color(.prep))
                    Text("Klaar").font(.title3.weight(.bold)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Spacer(minLength: 0)
            later(current: current)
        }
        .padding(phone ? 14 : 22)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .pane(cornerRadius: phone ? 20 : 26, dashed: current?.kind.isWarmUp == true ? color : nil, faint: current == nil && !soon)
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
            if !phone { Text(station.lane.name).lineLimit(1) }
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
        let after = Array((current == nil ? station.upcoming.dropFirst() : station.upcoming[...]).prefix(phone ? 2 : 3))
        if !after.isEmpty || station.isDone {
            VStack(alignment: .leading, spacing: 2) {
                Divider().padding(.bottom, 6)
                ForEach(after, id: \.self) { step in
                    Button { seek(step.start * 60) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text("over \(clock(step.start * 60 - elapsed))").fontWeight(.semibold).monospacedDigit().foregroundStyle(.tertiary)
                            Text(step.title).lineLimit(1)
                        }
                        .font(phone ? .caption : .subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
                if station.isDone {
                    ForEach(station.done, id: \.self) { step in
                        Text(step.title).strikethrough().font(phone ? .caption : .subheadline).foregroundStyle(.tertiary).lineLimit(1)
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
        let remaining = step.end * 60 - elapsed
        let line = diameter * 14 / 190
        ZStack {
            Circle().stroke(Color(.tertiarySystemFill), lineWidth: line)
            Circle()
                .trim(from: 0, to: remaining / (step.duration * 60))
                .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(clock(remaining))
                    .font(.system(size: diameter * 0.25, weight: .heavy).monospacedDigit())
                    .foregroundStyle(color)
                    .pulsing(remaining <= 10)
                Text("nog").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .padding(line / 2)
        .frame(width: diameter, height: diameter)
    }
}
