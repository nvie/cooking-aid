import CookingCore
import SwiftUI

/// The timeline: a row per lane with its steps as bars, and the red playhead running across.
///
/// Zoomed in, every bar is wide enough to tap and the timeline scrolls sideways, following the
/// playhead (kept a quarter from the left) unless scrolled by hand in the last 6 seconds. The
/// overview fits the whole recipe on screen. The choice is remembered per recipe.
///
/// Tapping the bars jumps there; dragging over them scrubs, and holding near an edge scrolls the
/// timeline along. The axis below the bars still swipes the timeline without moving the playhead.
/// A side with more timeline beyond it fades out.
struct LaneChart<Accessory: View>: View {
    let session: CookSession
    let compact: Bool
    /// How tall a lane is: more room in portrait makes the timeline bigger.
    let laneHeight: CGFloat
    /// Goes under the timeline, next to the zoom button: the play controls.
    @ViewBuilder let accessory: Accessory

    @State private var zoomedIn: Bool
    @State private var position = ScrollPosition(edge: .leading)
    @State private var viewport: CGFloat = 0
    @State private var scroll = ScrollState()
    @State private var userScrolledUntil = Date.distantPast
    /// Where the finger is while scrubbing, in the tracks' coordinates.
    @State private var scrubX: CGFloat?
    @State private var edgeScroller: Task<Void, Never>?

    private static var laneSpacing: CGFloat { 8 }
    private static var inset: CGFloat { 16 }
    /// Holding the finger this close to an edge while scrubbing scrolls the timeline.
    private static var edgeZone: CGFloat { 64 }
    private static var fadeWidth: CGFloat { 32 }

    private struct ScrollState: Equatable {
        var offset: CGFloat = 0
        var maxOffset: CGFloat = 0
    }

    init(session: CookSession, compact: Bool, laneHeight: CGFloat = 44, @ViewBuilder accessory: () -> Accessory) {
        self.session = session
        self.compact = compact
        self.laneHeight = laneHeight
        self.accessory = accessory()
        _zoomedIn = State(initialValue: UserDefaults.standard.string(forKey: Self.zoomKey(session.recipe.id)) != "out")
    }

    private static func zoomKey(_ id: String) -> String { "zoom-\(id)" }

    private var recipe: Recipe { session.recipe }
    private var pointsPerMinute: Double {
        TimelineScale.pointsPerMinute(available: max(1, viewport - Self.inset), recipe: recipe, zoomedIn: zoomedIn)
    }
    private var contentWidth: CGFloat { max(viewport - Self.inset, pointsPerMinute * recipe.totalMinutes) }
    private var moreBefore: Bool { scroll.offset > 1 }
    private var moreAfter: Bool { scroll.offset < scroll.maxOffset - 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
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
                .onScrollGeometryChange(for: ScrollState.self) { geometry in
                    ScrollState(offset: geometry.contentOffset.x, maxOffset: max(0, geometry.contentSize.width - geometry.containerSize.width))
                } action: { _, new in
                    scroll = new
                }
                .onGeometryChange(for: CGFloat.self, of: \.size.width) { viewport = $0 }
                .mask { edgeFades }
            }
            HStack(spacing: 10) {
                accessory
                Spacer(minLength: 0)
                zoomButton
            }
        }
        .onChange(of: session.now) { follow() }
        .onChange(of: session.playback) { userScrolledUntil = .distantPast }
    }

    private var edgeFades: some View {
        HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing)
                .frame(width: moreBefore ? Self.fadeWidth : 0)
            Rectangle()
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                .frame(width: moreAfter ? Self.fadeWidth : 0)
        }
        .animation(.easeOut(duration: 0.2), value: moreBefore)
        .animation(.easeOut(duration: 0.2), value: moreAfter)
    }

    private var zoomButton: some View {
        Button {
            withAnimation(.smooth) { zoomedIn.toggle() }
            UserDefaults.standard.set(zoomedIn ? "in" : "out", forKey: Self.zoomKey(recipe.id))
            userScrolledUntil = .distantPast
        } label: {
            let label = Label(zoomedIn ? "Overzicht" : "Inzoomen", systemImage: zoomedIn ? "minus.magnifyingglass" : "plus.magnifyingglass")
            Group {
                if compact { label.labelStyle(.iconOnly) } else { label.labelStyle(.titleAndIcon) }
            }
            .font(.subheadline.weight(.semibold))
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
    }

    private var labels: some View {
        VStack(alignment: .leading, spacing: Self.laneSpacing) {
            ForEach(recipe.lanes) { lane in
                HStack(spacing: 6) {
                    Image(systemName: lane.icon.systemImage).frame(width: 22)
                    if !compact { Text(lane.name).lineLimit(1) }
                }
                .font(laneHeight >= 52 ? .subheadline.weight(.medium) : .footnote.weight(.medium))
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
                        Bar(step: step, colors: colors, large: laneHeight >= 52, isDone: minute >= step.end, isNow: step.start <= minute && minute < step.end)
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
        .gesture(scrub)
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

    // MARK: Scrubbing

    private var scrub: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { drag in
                scrubX = drag.location.x
                session.seek(to: drag.location.x / pointsPerMinute * 60)
                if edgeScroller == nil { edgeScroller = Task { await scrollAtEdges() } }
            }
            .onEnded { _ in
                scrubX = nil
                edgeScroller?.cancel()
                edgeScroller = nil
            }
    }

    /// While the finger rests near an edge, scrolls that way (faster closer to the edge) and keeps
    /// the playhead under the finger.
    private func scrollAtEdges() async {
        while !Task.isCancelled, let x = scrubX {
            let inView = x + Self.inset / 2 - scroll.offset
            let depth = inView > viewport - Self.edgeZone ? (inView - (viewport - Self.edgeZone)) / Self.edgeZone
                : inView < Self.edgeZone ? -(Self.edgeZone - inView) / Self.edgeZone
                : 0
            if depth != 0 {
                let target = min(max(0, scroll.offset + 14 * min(1, max(-1, depth))), scroll.maxOffset)
                let moved = target - scroll.offset
                if moved != 0 {
                    position.scrollTo(x: target)
                    scroll.offset = target
                    scrubX = x + moved
                    session.seek(to: (x + moved) / pointsPerMinute * 60)
                }
            }
            try? await Task.sleep(for: .milliseconds(16))
        }
    }

    private func follow() {
        guard scrubX == nil, Date.now >= userScrolledUntil, contentWidth + Self.inset > viewport else { return }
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
