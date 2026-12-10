import CookingCore
import SwiftUI

/// The steps going on right now, large, each with its countdown; and what comes next.
struct NowAndNext: View {
    let session: CookSession
    let layout: CookLayout

    /// Ties a step's card to its pane, so the one grows into the other.
    @Namespace private var cardToPane
    /// Where the clock was before it last changed: where the steps now on come from.
    @State private var previously: TimeInterval = 0

    private var recipe: Recipe { session.recipe }
    private var metrics: CookMetrics { layout.metrics }

    var body: some View {
        content.onChange(of: session.elapsed, initial: true) { _, elapsed in previously = elapsed }
    }

    @ViewBuilder
    private var content: some View {
        switch layout {
        case .landscape:
            HStack(alignment: .top, spacing: metrics.gap) {
                panes.zIndex(1)
                NextSteps(session: session, layout: layout, cardToPane: cardToPane).frame(width: 360)
            }
        case .portrait:
            VStack(spacing: metrics.paneGap) {
                panes.zIndex(1)
                NextSteps(session: session, layout: layout, cardToPane: cardToPane)
            }
        case .phone:
            ScrollView {
                VStack(spacing: metrics.paneGap) {
                    panes.zIndex(1)
                    NextSteps(session: session, layout: layout, cardToPane: cardToPane)
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    /// On an iPhone the page scrolls, so the panes take what they need. On an iPad they share the
    /// height, smaller the more steps run at once.
    @ViewBuilder
    private var panes: some View {
        let now = recipe.steps(at: session.elapsed)
        if layout.isPhone {
            panes(now, gap: metrics.paneGap, size: nil, step: .phone)
        } else {
            GeometryReader { geo in
                let room = geo.size.height, count = CGFloat(max(1, now.count))
                // Closer together from four on.
                let gap = metrics.paneGap * min(1, 3 / count)
                let height = max(1, (room - gap * (count - 1)) / count)
                // A pane alone has more room, but its text is no larger than with two.
                let heightOfTwo = (room - metrics.paneGap) / 2
                panes(now, gap: gap, size: CGSize(width: max(1, geo.size.width), height: height), step: .fitting(min(height, heightOfTwo)))
            }
        }
    }

    /// Each pane gets `size`, or if nil, the room it needs.
    private func panes(_ now: [Step], gap: CGFloat, size: CGSize?, step stepMetrics: StepMetrics) -> some View {
        let e = session.elapsed
        return VStack(spacing: gap) {
            ForEach(now) { step in
                StepPane(step: step, recipe: recipe, elapsed: e, metrics: stepMetrics, size: size)
                    .growing(outOf: step, in: cardToPane, transition: PaneTransition(step: step, session: session, layout: layout, previously: previously))
            }
            if e >= session.total {
                VStack(spacing: 10) {
                    Text("Eet smakelijk").font(.system(size: metrics.finished, weight: .bold))
                    Text("Alles is klaar.").font(.title3).opacity(0.75)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(minHeight: layout.isPhone ? 220 : nil)
                .background(Color(recipe.colors.band), in: .rect(cornerRadius: metrics.cornerRadius))
            } else if now.isEmpty, let next = recipe.upcomingSteps(after: e).first {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel("Even niets te doen")
                    Text("\(next.title) over \(clock(next.startsIn(at: e)))").font(.title.weight(.bold))
                }
                .padding(28)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .pane(cornerRadius: metrics.cornerRadius)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: layout.isPhone ? nil : .infinity)
    }
}

/// The sizes of a step's pane. The detail is as big in every one on an iPad, to stay readable from
/// a distance: with less room, everything else gives way.
private struct StepMetrics {
    enum Arrangement {
        /// The detail under the title.
        case stacked(lineSpacing: CGFloat)
        /// The detail beside the title, which is as wide in every pane, so the details line up.
        case row(titleWidth: CGFloat)
    }

    var arrangement: Arrangement
    var padding: EdgeInsets
    var spacing: CGFloat
    var title: CGFloat
    var titleTracking: CGFloat
    var titleLines: Int
    var detail: Font
    var countdown: CGFloat
    var countdownTracking: CGFloat
    var progressBar: CGFloat
    var cornerRadius: CGFloat

    /// The largest that fits an iPad's pane of this height.
    static func fitting(_ height: CGFloat) -> StepMetrics {
        switch height {
        case 180...: .large
        case 110...: .medium
        case 75...: .row
        default: .lowRow
        }
    }

    static let large = StepMetrics(
        arrangement: .stacked(lineSpacing: 10), padding: EdgeInsets(top: 17, leading: 27, bottom: 23, trailing: 27), spacing: 20,
        title: 44, titleTracking: -1.3, titleLines: 2, detail: .title3,
        countdown: 86, countdownTracking: -1.7, progressBar: 7, cornerRadius: 28
    )

    /// Tight, so a detail of two lines fits.
    static let medium = StepMetrics(
        arrangement: .stacked(lineSpacing: 2), padding: EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20), spacing: 12,
        title: 30, titleTracking: -0.8, titleLines: 1, detail: .title3,
        countdown: 54, countdownTracking: -1, progressBar: 7, cornerRadius: 28
    )

    static let row = StepMetrics(
        arrangement: .row(titleWidth: 230), padding: EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20), spacing: 16,
        title: 25, titleTracking: -0.6, titleLines: 2, detail: .title3,
        countdown: 44, countdownTracking: -0.8, progressBar: 5, cornerRadius: 22
    )

    static let lowRow = StepMetrics(
        arrangement: .row(titleWidth: 230), padding: EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20), spacing: 16,
        title: 20, titleTracking: -0.4, titleLines: 2, detail: .title3,
        countdown: 32, countdownTracking: -0.4, progressBar: 4, cornerRadius: 16
    )

    static let phone = StepMetrics(
        arrangement: .stacked(lineSpacing: 6), padding: EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18), spacing: 12,
        title: 26, titleTracking: -0.5, titleLines: 2, detail: .body,
        countdown: 44, countdownTracking: -0.5, progressBar: 5, cornerRadius: 22
    )
}

/// One step going on now: its lane's icon, what to do, how long still, and how far along.
private struct StepPane: View {
    let step: Step
    let recipe: Recipe
    let elapsed: TimeInterval
    let metrics: StepMetrics
    /// The room it has, or nil to take what it needs (on an iPhone, where cards are as wide as panes).
    let size: CGSize?

    private var color: Color { recipe.colors.color(step.kind.tone) }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(color)
                .scaleEffect(x: step.progress(at: elapsed), anchor: .leading)
                .frame(height: metrics.progressBar)
            if let size {
                // Always laid out at full size, and scaled while growing out of its card, so its text
                // doesn't wrap differently on the way.
                GeometryReader { geo in
                    content
                        .frame(width: size.width, height: max(0, size.height - metrics.progressBar))
                        .scaleEffect(geo.size.width / size.width, anchor: .topLeading)
                }
            } else {
                // As tall as its text, cut off while growing out of its card.
                content
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 0, alignment: .top)
            }
        }
        .pane(cornerRadius: metrics.cornerRadius, dashed: step.kind.isWarmUp ? color : nil)
    }

    @ViewBuilder
    private var content: some View {
        switch metrics.arrangement {
        case .stacked(let lineSpacing):
            HStack(alignment: .top, spacing: metrics.spacing) {
                VStack(alignment: .leading, spacing: lineSpacing) {
                    title(alignment: .firstTextBaseline)
                    detail
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 0) {
                    Text("nog").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    countdown
                }
                .fixedSize()
            }
            .padding(metrics.padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        case .row(let titleWidth):
            HStack(spacing: metrics.spacing) {
                title(alignment: .center).frame(width: titleWidth, alignment: .leading)
                detail
                Spacer(minLength: 0)
                // As wide for `9:59` as for `10:00`, so the detail doesn't wrap differently as it runs down.
                ZStack(alignment: .trailing) {
                    Text(clock(59 * 60)).timer(size: metrics.countdown).tracking(metrics.countdownTracking).hidden()
                    countdown
                }
                .fixedSize()
            }
            .padding(metrics.padding)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private func title(alignment: VerticalAlignment) -> some View {
        HStack(alignment: alignment, spacing: metrics.title * 0.3) {
            if let lane = recipe.lane(of: step) {
                Image(systemName: lane.icon.systemImage)
                    .font(.system(size: metrics.title * 0.75, weight: .medium))
                    .foregroundStyle(color)
                    // As wide for every icon, so the titles line up across panes.
                    .frame(width: metrics.title * 1.1)
                    .accessibilityLabel(lane.name)
            }
            Text(step.title)
                .font(.system(size: metrics.title, weight: .semibold))
                .tracking(metrics.titleTracking)
                .lineLimit(metrics.titleLines)
                .minimumScaleFactor(0.7)
        }
    }

    @ViewBuilder
    private var detail: some View {
        if !step.detail.isEmpty {
            Text(step.detail)
                .font(metrics.detail)
                .foregroundStyle(.secondary)
                .layoutPriority(1)
        }
    }

    private var countdown: some View {
        Text(clock(step.remaining(at: elapsed)))
            .timer(size: metrics.countdown)
            .tracking(metrics.countdownTracking)
            .foregroundStyle(color)
            .pulsing(step.endsSoon(at: elapsed))
    }
}

// MARK: - Next

private extension CookLayout {
    /// Of the steps to come, the ones that show.
    func shown(_ upcoming: [Step]) -> ArraySlice<Step> {
        upcoming.prefix(metrics.cardCount + metrics.laterCount)
    }
}

/// What comes next, and before it what's on now and what came earlier: scroll back to see those,
/// tap any to jump there. Beside the panes (iPad on its side), a column: the next two as cards, a
/// few more as rows, now and earlier above. Under them (iPad upright), a strip of three cards, the
/// earlier ones to the left. On an iPhone, only what comes next.
private struct NextSteps: View {
    let session: CookSession
    let layout: CookLayout
    let cardToPane: Namespace.ID

    private static let stripSpacing: CGFloat = 14
    private var cardCount: Int { layout.metrics.cardCount }

    var body: some View {
        let e = session.elapsed
        let earlier = [("Klaar", StepPhase.done), ("Nu", .now)].compactMap { label, phase in
            let steps = session.recipe.orderedSteps.filter { $0.phase(at: e) == phase }
            return steps.isEmpty ? nil : StepGroup(label: label, steps: steps)
        }
        let upcoming = session.recipe.upcomingSteps(after: e)
        switch layout {
        case .landscape: column(earlier: earlier, upcoming: upcoming)
        case .portrait: strip(earlier: earlier, upcoming: upcoming)
        case .phone: next(upcoming)
        }
    }

    /// Done, now and next, top to bottom, resting on next.
    private func column(earlier: [StepGroup], upcoming: [Step]) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(earlier) { group in
                    SectionLabel(group.label).padding(.leading, 4)
                    ForEach(group.steps) { NextItem(session: session, step: $0, isCard: false).transition(.late) }
                }
                // Exactly the panel's height and last, so the panel rests on it: the earlier
                // steps are above, out of view until scrolled to.
                next(upcoming)
                    .containerRelativeFrame(.vertical, alignment: .top)
            }
        }
        .scrollIndicators(.hidden)
        .modifier(RestingAtEnd(axis: .vertical, move: session.lastMove))
    }

    /// Done, now and next, left to right, three cards wide, resting on next.
    private func strip(earlier: [StepGroup], upcoming: [Step]) -> some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: Self.stripSpacing) {
                ForEach(earlier) { group in
                    stripSection(group.label) {
                        ForEach(group.steps) { stripCard($0).transition(.late) }
                    }
                }
                // Exactly the strip's width and last, so the strip rests on it.
                stripSection("Hierna") {
                    // By step, so a step moving on slides over rather than its slot changing text.
                    ForEach(layout.shown(upcoming)) { stripCard($0).growing(into: $0, in: cardToPane) }
                    // As wide even when fewer are left, so nothing moves as the clock runs.
                    ForEach(min(cardCount, upcoming.count)..<cardCount, id: \.self) { _ in
                        stripSlot(Color.clear)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .scrollIndicators(.hidden)
        .modifier(RestingAtEnd(axis: .horizontal, move: session.lastMove))
    }

    /// Cards under a label that stays in view as they scroll by, and fades as they push it out.
    private func stripSection(_ label: String, @ViewBuilder cards: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(label)
                .padding(.horizontal, 4)
                .visualEffect { content, proxy in
                    let hidden = max(0, -proxy.frame(in: .scrollView(axis: .horizontal)).minX)
                    let sectionEnd = proxy.bounds(of: .named("section"))?.maxX ?? .infinity
                    return content
                        .offset(x: min(hidden, max(0, sectionEnd - proxy.size.width)))
                        .opacity(min(1, max(0, (sectionEnd - hidden) / proxy.size.width)))
                }
            HStack(spacing: Self.stripSpacing, content: cards)
        }
        .coordinateSpace(.named("section"))
    }

    private func stripCard(_ step: Step) -> some View {
        stripSlot(NextItem(session: session, step: step, isCard: true))
    }

    /// As wide as a card in the strip.
    private func stripSlot(_ content: some View) -> some View {
        content.containerRelativeFrame(.horizontal, count: cardCount, spacing: Self.stripSpacing)
    }

    /// Under HIERNA: the next two as cards, a few more as rows. One list by step, so a step moving
    /// up from a row turns into a card on its way.
    private func next(_ upcoming: [Step]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel("Hierna").padding(.leading, 4)
            ForEach(Array(layout.shown(upcoming).enumerated()), id: \.element.id) { i, step in
                NextItem(session: session, step: step, isCard: i < cardCount)
                    .fixedSize(horizontal: false, vertical: true)
                    .growing(into: step, in: cardToPane)
            }
        }
    }
}

/// Steps that started already, under a label.
private struct StepGroup: Identifiable {
    let label: String
    let steps: [Step]

    var id: String { label }
}

/// A step to jump to, as a card or as a row.
private struct NextItem: View {
    let session: CookSession
    let step: Step
    let isCard: Bool

    var body: some View {
        let e = session.elapsed
        let color = session.recipe.colors.color(step.kind.tone)
        let soon = step.startsSoon(at: e)
        let phase = step.phase(at: e)
        Button { session.jump(to: step) } label: {
            HStack(spacing: 14) {
                // Only what's still to come says when; the rest would only make it busier.
                if isCard && phase == .upcoming {
                    startBadge(at: e, soon: soon)
                        .pulsing(soon)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(step.title)
                        .strikethrough(phase == .done)
                        .font(isCard ? .headline : .body)
                        .foregroundStyle(isCard ? .primary : .secondary)
                    if isCard {
                        Text("\(session.recipe.laneName(of: step)) · \(duration(step.durationSeconds))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, isCard ? 16 : 6)
            .frame(maxWidth: .infinity, maxHeight: isCard ? .infinity : nil, alignment: .leading)
            .background {
                if isCard {
                    Color.clear.pane(cornerRadius: 22, dashed: step.kind.isWarmUp ? color : nil)
                }
            }
            // What's past reads as past.
            .opacity(phase == .done ? 0.55 : 1)
            .contentShape(.rect)
            // Moves as one while turning from a row into a card.
            .geometryGroup()
        }
        .buttonStyle(.plain)
    }

    /// When it starts: roughly, in minutes, so as not to draw the eye, and counting down only in the
    /// last minute. Every badge is as wide as the next, so the titles line up.
    private func startBadge(at e: TimeInterval, soon: Bool) -> some View {
        let colors = session.recipe.colors
        let startsIn = step.startsIn(at: e)
        return VStack(spacing: 0) {
            Text("over").font(.caption)
            Text(step.countsDown(at: e) ? clock(startsIn) : duration((startsIn / 60).rounded() * 60))
                .font(.headline.monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .contentTransition(.identity)
        }
        .foregroundStyle(soon ? colors.color(step.kind.tone) : .secondary)
        .padding(.horizontal, 4)
        .padding(.vertical, 7)
        .frame(width: 72)
        .background(soon ? colors.tint(step.kind.tone) : Color(.quaternarySystemFill), in: .rect(cornerRadius: 12))
    }
}

// MARK: - Transitions

private extension View {
    /// Grows into the pane of `step` once that's on.
    func growing(into step: Step, in cardToPane: Namespace.ID) -> some View {
        matchedGeometryEffect(id: step.id, in: cardToPane)
            .transition(.asymmetric(insertion: .opacity, removal: .takeover))
    }

    /// Grows out of the card of `step`, and shrinks back into it.
    func growing(outOf step: Step, in cardToPane: Namespace.ID, transition: PaneTransition) -> some View {
        matchedGeometryEffect(id: step.id, in: cardToPane)
            .transition(transition)
            .modifier(NewestOnTop())
    }
}

/// A step's pane comes and goes as if the page scrolls along with the clock: done steps are above
/// it, later ones below. Except a step that has a card, which the pane grows out of.
private struct PaneTransition: Transition {
    let step: Step
    let session: CookSession
    let layout: CookLayout
    let previously: TimeInterval

    private enum Place { case above, card, below }

    /// Where the step is at a moment it's not on.
    private func place(at seconds: TimeInterval) -> Place {
        if step.phase(at: seconds) == .done { return .above }
        return layout.shown(session.recipe.upcomingSteps(after: seconds)).contains(step) ? .card : .below
    }

    func body(content: Content, phase: TransitionPhase) -> some View {
        let place = place(at: phase == .didDisappear ? session.elapsed : previously)
        let takesOver = phase != .didDisappear && place == .card
        MoveTransition(edge: place == .above ? .top : .bottom)
            .apply(content: content.animation(takesOver ? .takeover : .clock) { $0.opacity(phase.isIdentity ? 1 : 0) },
                   phase: place == .card ? .identity : phase)
    }
}

/// Over everything that appeared before it.
private struct NewestOnTop: ViewModifier {
    @State private var appearedAt = Date.now.timeIntervalSinceReferenceDate

    func body(content: Content) -> some View {
        content.zIndex(appearedAt)
    }
}

private extension Animation {
    /// Between a card and the pane it grows into: fast, so neither is see-through on the way.
    static let takeover = Animation.easeOut(duration: 0.1)
}

private extension AnyTransition {
    static let takeover = AnyTransition.opacity.animation(.takeover)

    /// For what appears before HIERNA: only once that's back in place, so it's not seen passing.
    static let late = AnyTransition.asymmetric(insertion: .opacity.animation(.clock.delay(Animation.clockDuration)), removal: .takeover)
}

/// A scroll view that rests at its end: there from the start, kept there as its content changes,
/// and scrolled back there whenever the clock is moved by hand.
private struct RestingAtEnd: ViewModifier {
    let axis: Axis
    let move: ClockMove?

    @State private var position = ScrollPosition()

    func body(content: Content) -> some View {
        let anchor: UnitPoint = axis == .vertical ? .bottom : .trailing
        content
            .defaultScrollAnchor(anchor, for: .initialOffset)
            .defaultScrollAnchor(anchor, for: .sizeChanges)
            .scrollPosition($position)
            .onChange(of: move) {
                withAnimation(.clock) { position.scrollTo(edge: axis == .vertical ? .bottom : .trailing) }
            }
    }
}
