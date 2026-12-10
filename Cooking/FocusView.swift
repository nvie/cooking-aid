import CookingCore
import SwiftUI

/// The steps going on right now, large, each with its countdown; and what comes next.
struct FocusView: View {
    let session: CookSession
    let layout: CookLayout

    /// Ties a step's card to its pane, so the one grows into the other.
    @Namespace private var cardToPane

    private var recipe: Recipe { session.recipe }
    private var metrics: CookMetrics { layout.metrics }

    var body: some View {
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
    /// height, scaled down to fit when several steps run at once.
    @ViewBuilder
    private var panes: some View {
        let now = recipe.steps(at: session.elapsed)
        if layout.isPhone {
            panes(now, size: nil)
        } else {
            GeometryReader { geo in
                let count = CGFloat(max(1, now.count))
                let each = (geo.size.height - metrics.paneGap * (count - 1)) / count
                panes(now, size: CGSize(width: geo.size.width, height: max(0, each)))
            }
        }
    }

    /// Each pane gets `size`, or if nil, the room it needs.
    private func panes(_ now: [Step], size: CGSize?) -> some View {
        let e = session.elapsed
        return VStack(spacing: metrics.paneGap) {
            ForEach(now, id: \.self) { step in
                StepPane(step: step, recipe: recipe, elapsed: e, metrics: metrics, size: size)
                    .matchedGeometryEffect(id: step.id, in: cardToPane)
                    // Out as if the page scrolls on, under the header.
                    .transition(.asymmetric(insertion: .takeover, removal: .move(edge: .top).combined(with: .opacity)))
                    // Over the panes it replaces.
                    .zIndex(step.startSeconds)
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

/// One step going on now: its lane, what to do, how long still, and how far along.
private struct StepPane: View {
    let step: Step
    let recipe: Recipe
    let elapsed: TimeInterval
    let metrics: CookMetrics
    /// The room it has, or nil to take what it needs.
    let size: CGSize?

    private var color: Color { recipe.colors.color(step.kind.tone) }
    /// Below 1 when the pane has less room than at full size.
    private var scale: CGFloat { size.map { min(1, $0.height / metrics.stepPaneHeight) } ?? 1 }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(color)
                .scaleEffect(x: step.progress(at: elapsed), anchor: .leading)
                .frame(height: metrics.progressBar)
            if let size {
                // Laid out for its full size and shrunk along while growing out of its card, so its
                // text doesn't wrap differently on the way.
                GeometryReader { geo in
                    content
                        .frame(width: size.width, height: max(0, size.height - metrics.progressBar), alignment: .topLeading)
                        .scaleEffect(size.width > 0 ? geo.size.width / size.width : 1, anchor: .topLeading)
                }
            } else {
                content
            }
        }
        .pane(cornerRadius: metrics.cornerRadius, dashed: step.kind.isWarmUp ? color : nil)
    }

    private var content: some View {
        HStack(alignment: .top, spacing: metrics.stepSpacing * scale) {
            VStack(alignment: .leading, spacing: metrics.stepSpacing / 2 * scale) {
                Text("\(recipe.laneName(of: step).uppercased()) · \(step.kind.isWarmUp ? "OPWARMEN" : "NU")")
                    .font(metrics.stepLabel)
                    .tracking(1.2)
                    .foregroundStyle(color)
                Text(step.title)
                    .font(.system(size: metrics.stepTitle * scale, weight: .bold))
                    .tracking(metrics.stepTitleTracking)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                if !step.detail.isEmpty {
                    Text(step.detail)
                        .font(metrics.stepDetail)
                        .foregroundStyle(.secondary)
                        .lineLimit(scale < 1 ? 1 : nil)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 0) {
                Text("nog").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Text(clock(step.remaining(at: elapsed)))
                    .timer(size: metrics.countdown * scale)
                    .tracking(metrics.countdownTracking * scale)
                    .foregroundStyle(color)
                    .pulsing(step.endsSoon(at: elapsed))
            }
            .fixedSize()
        }
        .padding(metrics.stepPadding.scaled(by: scale))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

// MARK: - Next

/// What comes next, and before it what's on now and what came earlier: scroll back to see those,
/// tap any to jump there. Beside the panes (iPad on its side), a column: the next two as cards, a
/// few more as rows, now and earlier above. Under them (iPad upright), a strip of three cards, the
/// earlier ones to the left. On an iPhone, only what comes next.
private struct NextSteps: View {
    let session: CookSession
    let layout: CookLayout
    let cardToPane: Namespace.ID

    private static let next = "next"

    var body: some View {
        let e = session.elapsed
        let done = session.recipe.orderedSteps.filter { $0.phase(at: e) == .done }
        let now = session.recipe.orderedSteps.filter { $0.phase(at: e) == .now }
        let upcoming = session.recipe.upcomingSteps(after: e)
        switch layout {
        case .landscape: column(done: done, now: now, upcoming: upcoming)
        case .portrait: strip(done: done, now: now, upcoming: upcoming)
        case .phone: next(upcoming)
        }
    }

    /// Done, now and next, top to bottom, resting on next.
    private func column(done: [Step], now: [Step], upcoming: [Step]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !done.isEmpty {
                        SectionLabel("Klaar").padding(.leading, 4)
                        ForEach(done, id: \.self) { NextItem(session: session, step: $0, isCard: false).transition(.late) }
                    }
                    if !now.isEmpty {
                        SectionLabel("Nu").padding(.leading, 4)
                        ForEach(now, id: \.self) { NextItem(session: session, step: $0, isCard: false).transition(.late) }
                    }
                    // Exactly the panel's height and last, so the panel rests on it: the earlier
                    // steps are above, out of view until scrolled to.
                    next(upcoming)
                        .containerRelativeFrame(.vertical, alignment: .top)
                        .id(Self.next)
                }
            }
            .scrollIndicators(.hidden)
            .resting(on: Self.next, at: .bottom, proxy: proxy, after: session.lastMove)
        }
    }

    /// Done, now and next, left to right, three cards wide, resting on next.
    private func strip(done: [Step], now: [Step], upcoming: [Step]) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 14) {
                    if !done.isEmpty {
                        stripSection("Klaar") {
                            ForEach(done, id: \.self) { stripCard($0).transition(.late) }
                        }
                    }
                    if !now.isEmpty {
                        stripSection("Nu") {
                            ForEach(now, id: \.self) { stripCard($0).transition(.late) }
                        }
                    }
                    // Exactly the strip's width and last, so the strip rests on it.
                    stripSection("Hierna") {
                        // By step, so a step moving on slides over rather than its slot changing text.
                        ForEach(upcoming.prefix(3), id: \.self) { stripCard($0).growing(into: $0, in: cardToPane) }
                        // Three wide even when fewer are left, so nothing moves as the clock runs.
                        ForEach(min(3, upcoming.count)..<3, id: \.self) { _ in
                            Color.clear.containerRelativeFrame(.horizontal, count: 3, spacing: 14)
                        }
                    }
                    .id(Self.next)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .scrollIndicators(.hidden)
            .resting(on: Self.next, at: .trailing, proxy: proxy, after: session.lastMove)
        }
    }

    /// Cards under a label that stays in view as they scroll by.
    private func stripSection(_ label: String, @ViewBuilder cards: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel(label).padding(.horizontal, 4).sticky(within: "section")
            HStack(spacing: 14, content: cards)
        }
        .coordinateSpace(.named("section"))
    }

    private func stripCard(_ step: Step) -> some View {
        NextItem(session: session, step: step, isCard: true)
            .containerRelativeFrame(.horizontal, count: 3, spacing: 14)
    }

    /// Under HIERNA: the next two as cards, a few more as rows. One list by step, so a step moving
    /// up from a row turns into a card on its way.
    private func next(_ upcoming: [Step]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel("Hierna").padding(.leading, 4)
            ForEach(Array(upcoming.prefix(2 + layout.metrics.laterCount).enumerated()), id: \.element) { i, step in
                NextItem(session: session, step: step, isCard: i < 2)
                    .fixedSize(horizontal: false, vertical: true)
                    .growing(into: step, in: cardToPane)
            }
        }
    }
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
        Button { session.jump(to: step) } label: {
            HStack(spacing: 14) {
                // Only what's still to come says when; the rest would only make it busier.
                if isCard && step.phase(at: e) == .upcoming {
                    startBadge(step.startsIn(at: e), soon: soon)
                        .pulsing(soon)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(step.title)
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
            .fadedWhenDone(step, at: e)
            .contentShape(.rect)
            // Moves as one while turning from a row into a card.
            .geometryGroup()
        }
        .buttonStyle(.plain)
    }

    /// When it starts: roughly, in minutes, so as not to draw the eye, and counting down only in the
    /// last minute. Every badge is as wide as the next, so the titles line up.
    private func startBadge(_ seconds: TimeInterval, soon: Bool) -> some View {
        let colors = session.recipe.colors
        return VStack(spacing: 0) {
            Text("over").font(.caption)
            Text(seconds > 60 ? "\(Int((seconds / 60).rounded())) min" : clock(seconds))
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

private extension AnyTransition {
    /// Between a card and the pane it grows into: fast, so neither is see-through on the way.
    static let takeover = AnyTransition.opacity.animation(.easeOut(duration: 0.1))

    /// For what appears before HIERNA: only once that's back in place, so it's not seen passing.
    static let late = AnyTransition.asymmetric(insertion: .opacity.animation(.default.delay(0.5)), removal: .takeover)
}

private extension View {
    /// Grows into the pane of `step` once that's on.
    func growing(into step: Step, in cardToPane: Namespace.ID) -> some View {
        matchedGeometryEffect(id: step.id, in: cardToPane)
            .transition(.asymmetric(insertion: .opacity, removal: .takeover))
    }

    /// Fainter once `step` is done, so what's past reads as past.
    func fadedWhenDone(_ step: Step, at seconds: TimeInterval) -> some View {
        opacity(step.phase(at: seconds) == .done ? 0.55 : 1)
    }

    /// Stays at the left edge of a horizontal scroll view while the view around it named `section`
    /// scrolls by, then fades as that pushes it out.
    func sticky(within section: String) -> some View {
        visualEffect { content, proxy in
            let hidden = max(0, -proxy.frame(in: .scrollView(axis: .horizontal)).minX)
            let sectionEnd = proxy.bounds(of: .named(section))?.maxX ?? .infinity
            return content
                .offset(x: min(hidden, max(0, sectionEnd - proxy.size.width)))
                .opacity(min(1, max(0, (sectionEnd - hidden) / proxy.size.width)))
        }
    }

    /// A scroll view that rests on `target`, the last thing in it: there from the start, kept there
    /// as its content changes, and scrolled back there whenever the clock is moved by hand.
    func resting(on target: some Hashable, at edge: UnitPoint, proxy: ScrollViewProxy, after move: ClockMove?) -> some View {
        defaultScrollAnchor(edge, for: .initialOffset)
            .defaultScrollAnchor(edge, for: .sizeChanges)
            .onChange(of: move) {
                withAnimation(.clock) { proxy.scrollTo(target, anchor: edge) }
            }
    }
}

extension EdgeInsets {
    func scaled(by factor: CGFloat) -> EdgeInsets {
        EdgeInsets(top: top * factor, leading: leading * factor, bottom: bottom * factor, trailing: trailing * factor)
    }
}
