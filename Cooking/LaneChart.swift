import CookingCore
import SwiftUI

/// The timeline: a row per lane with its steps as bars, and the red playhead running across.
///
/// Zoomed in, every bar is wide enough to tap and the timeline scrolls sideways, following the
/// playhead (kept a quarter from the left) unless scrolled by hand in the last 6 seconds. The
/// overview fits the whole recipe on screen. The choice is remembered per recipe.
struct LaneChart: View {
    let session: CookSession
    let compact: Bool
    /// The line explaining how to use it. Left out where height or width is scarce.
    let showsHint: Bool
    /// How tall a lane is: more room in portrait makes the timeline bigger.
    let laneHeight: CGFloat

    @State private var zoomedIn: Bool
    @State private var position = ScrollPosition(edge: .leading)
    @State private var viewport: CGFloat = 0
    @State private var userScrolledUntil = Date.distantPast

    private static let laneSpacing: CGFloat = 8
    private static let inset: CGFloat = 16

    init(session: CookSession, compact: Bool, showsHint: Bool, laneHeight: CGFloat = 44) {
        self.session = session
        self.compact = compact
        self.showsHint = showsHint
        self.laneHeight = laneHeight
        _zoomedIn = State(initialValue: UserDefaults.standard.string(forKey: Self.zoomKey(session.recipe.id)) != "out")
    }

    private static func zoomKey(_ id: String) -> String { "zoom-\(id)" }

    private var recipe: Recipe { session.recipe }
    private var pointsPerMinute: Double {
        TimelineScale.pointsPerMinute(available: max(1, viewport - Self.inset), recipe: recipe, zoomedIn: zoomedIn)
    }
    private var contentWidth: CGFloat { max(viewport - Self.inset, pointsPerMinute * recipe.totalMinutes) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                labels
                ScrollView(.horizontal) {
                    VStack(alignment: .leading, spacing: 6) {
                        tracks
                        axis
                    }
                    .padding(.top, 14)
                    .padding(.horizontal, Self.inset / 2)
                }
                .scrollIndicators(.hidden)
                .scrollPosition($position)
                .onScrollPhaseChange { _, phase in
                    if phase == .interacting || phase == .decelerating { userScrolledUntil = .now + 6 }
                }
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { viewport = $0 }
            }
            HStack(alignment: .top, spacing: 12) {
                if showsHint {
                    Text("Tik op de tijdlijn of op een stap om te springen. Veeg om vooruit te kijken; de tijdlijn volgt de rode lijn weer na een paar seconden. Gestippeld = opwarmen.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Button {
                    withAnimation(.smooth) { zoomedIn.toggle() }
                    UserDefaults.standard.set(zoomedIn ? "in" : "out", forKey: Self.zoomKey(recipe.id))
                    userScrolledUntil = .distantPast
                } label: {
                    Label(zoomedIn ? "Overzicht" : "Inzoomen", systemImage: zoomedIn ? "minus.magnifyingglass" : "plus.magnifyingglass")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
            }
        }
        .onChange(of: session.now) { follow() }
        .onChange(of: session.playback) { userScrolledUntil = .distantPast }
    }

    private var labels: some View {
        VStack(alignment: .leading, spacing: Self.laneSpacing) {
            ForEach(recipe.lanes) { lane in
                HStack(spacing: 6) {
                    Image(systemName: lane.icon.systemImage).frame(width: 22)
                    if !compact { Text(lane.name).lineLimit(1) }
                }
                .font(laneHeight >= 56 ? .subheadline.weight(.medium) : .footnote.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(height: laneHeight)
            }
        }
        .padding(.top, 14)
        .frame(width: compact ? 30 : 120, alignment: .leading)
    }

    private var tracks: some View {
        let ppm = pointsPerMinute, minute = session.elapsed / 60, colors = recipe.colors
        let lanesHeight = CGFloat(recipe.lanes.count) * (laneHeight + Self.laneSpacing) - Self.laneSpacing
        return VStack(spacing: Self.laneSpacing) {
            ForEach(recipe.lanes) { lane in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(.secondarySystemGroupedBackground))
                        .strokeBorder(Color(.separator).opacity(0.5))
                    ForEach(Array(recipe.steps.enumerated().filter { $0.element.lane == lane.id }), id: \.offset) { _, step in
                        Bar(step: step, colors: colors, large: laneHeight >= 56, isDone: minute >= step.end, isNow: step.start <= minute && minute < step.end)
                            .frame(width: step.duration * ppm, height: laneHeight - 8)
                            .offset(x: step.start * ppm)
                    }
                }
                .frame(width: contentWidth, height: laneHeight)
            }
        }
        .overlay(alignment: .topLeading) {
            Playhead()
                .frame(width: 17, height: lanesHeight + 16)
                .offset(x: session.elapsed / 60 * ppm - 8.5, y: -10)
                .allowsHitTesting(false)
        }
        .contentShape(.rect)
        .onTapGesture { location in session.seek(to: location.x / ppm * 60) }
    }

    private var axis: some View {
        let ppm = pointsPerMinute
        let step = TimelineScale.tickInterval(pointsPerMinute: ppm)
        let ticks = Array(stride(from: 0, through: Int(recipe.totalMinutes), by: step))
        return ZStack(alignment: .leading) {
            ForEach(ticks, id: \.self) { m in
                Text("\(m)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 40)
                    .offset(x: Double(m) * ppm - 20)
            }
        }
        .frame(width: contentWidth, height: 18, alignment: .leading)
    }

    private func follow() {
        guard Date.now >= userScrolledUntil, contentWidth + Self.inset > viewport else { return }
        let x = session.elapsed / 60 * pointsPerMinute
        let target = min(max(0, x - viewport * 0.25), contentWidth + Self.inset - viewport)
        position.scrollTo(x: target)
    }
}

private struct Bar: View {
    let step: Step
    let colors: Palette
    let large: Bool
    let isDone: Bool
    let isNow: Bool

    var body: some View {
        let tone = step.kind.tone, shape = RoundedRectangle(cornerRadius: 7)
        Text(step.label)
            .font(large ? .subheadline.weight(.semibold) : .caption.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 3)
            .foregroundStyle(colors.color(tone))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(step.kind.isWarmUp ? .clear : colors.tint(tone), in: shape)
            .overlay {
                if step.kind.isWarmUp {
                    shape.strokeBorder(colors.color(tone), style: StrokeStyle(lineWidth: 1.5, dash: [5, 3]))
                } else {
                    shape.strokeBorder(colors.color(tone), lineWidth: 1)
                }
            }
            .overlay { if isNow { shape.stroke(.primary, lineWidth: 2) } }
            .opacity(isDone ? 0.38 : 1)
    }
}

private struct Playhead: View {
    var body: some View {
        VStack(spacing: 0) {
            Path { p in
                p.move(to: .zero)
                p.addLine(to: CGPoint(x: 17, y: 0))
                p.addLine(to: CGPoint(x: 8.5, y: 10))
                p.closeSubpath()
            }
            .fill(Color.playhead)
            .frame(width: 17, height: 10)
            Rectangle().fill(Color.playhead).frame(width: 3)
        }
    }
}
