import CookingCore
import SwiftUI

/// The steps going on right now, large, each with its countdown; and what comes next.
struct FocusView: View {
    let session: CookSession
    let layout: CookLayout

    private var recipe: Recipe { session.recipe }
    private var metrics: CookMetrics { layout.metrics }

    var body: some View {
        switch layout {
        case .landscape:
            HStack(alignment: .top, spacing: metrics.gap) {
                panes
                NextSteps(session: session, layout: layout).frame(width: 360)
            }
        case .portrait:
            VStack(spacing: metrics.paneGap) {
                panes
                NextSteps(session: session, layout: layout)
            }
        case .phone:
            ScrollView {
                VStack(spacing: metrics.paneGap) {
                    panes
                    NextSteps(session: session, layout: layout)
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
            panes(now, scale: 1)
        } else {
            GeometryReader { geo in
                let count = CGFloat(max(1, now.count))
                let each = (geo.size.height - metrics.paneGap * (count - 1)) / count
                panes(now, scale: min(1, each / metrics.stepPaneHeight))
            }
        }
    }

    private func panes(_ now: [Step], scale: CGFloat) -> some View {
        let e = session.elapsed
        return VStack(spacing: metrics.paneGap) {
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
            } else {
                ForEach(now, id: \.self) { step in
                    StepPane(step: step, recipe: recipe, elapsed: e, metrics: metrics, scale: scale)
                }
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
    /// Below 1 when the pane has less room than at full size.
    let scale: CGFloat

    var body: some View {
        let color = recipe.colors.color(step.kind.tone)
        VStack(spacing: 0) {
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
            GeometryReader { geo in
                Rectangle().fill(Color(.tertiarySystemFill))
                    .overlay(alignment: .leading) {
                        Rectangle().fill(color).frame(width: geo.size.width * step.progress(at: elapsed))
                    }
            }
            .frame(height: metrics.progressBar)
        }
        .pane(cornerRadius: metrics.cornerRadius, dashed: step.kind.isWarmUp ? color : nil)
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

    private static let next = "next"

    var body: some View {
        let e = session.elapsed
        let earlier = session.recipe.orderedSteps.filter { $0.startSeconds <= e }
        let upcoming = session.recipe.upcomingSteps(after: e)
        switch layout {
        case .landscape: column(earlier: earlier, upcoming: upcoming, at: e)
        case .portrait: strip(earlier: earlier, upcoming: upcoming)
        case .phone: next(upcoming)
        }
    }

    /// Earlier, now and next, top to bottom, resting on next.
    private func column(earlier: [Step], upcoming: [Step], at e: TimeInterval) -> some View {
        let done = earlier.filter { $0.phase(at: e) == .done }
        let now = earlier.filter { $0.phase(at: e) == .now }
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !done.isEmpty {
                        SectionLabel("Eerder").padding(.leading, 4)
                        ForEach(done, id: \.self) { NextRow(session: session, step: $0) }
                    }
                    if !now.isEmpty {
                        SectionLabel("Nu").padding(.leading, 4)
                        ForEach(now, id: \.self) { NextRow(session: session, step: $0) }
                    }
                    // Exactly the panel's height and last, so the panel rests on it: the earlier
                    // steps are above, out of view until scrolled to.
                    next(upcoming)
                        .containerRelativeFrame(.vertical, alignment: .top)
                        .id(Self.next)
                }
            }
            .scrollIndicators(.hidden)
            .resting(at: .bottom, on: Self.next, anchor: .top, proxy: proxy, after: session.lastMove)
        }
    }

    /// Earlier and next, left to right, three cards wide, resting on next.
    private func strip(earlier: [Step], upcoming: [Step]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionLabel("Hierna").padding(.leading, 4)
            ScrollViewReader { proxy in
                ScrollView(.horizontal) {
                    // By step, so a step moving on slides over rather than its slot changing text.
                    HStack(spacing: 14) {
                        ForEach(earlier + upcoming.prefix(3), id: \.self) { step in
                            NextCard(session: session, step: step)
                                .containerRelativeFrame(.horizontal, count: 3, spacing: 14)
                        }
                        // Three wide even when fewer are left, so nothing moves as the clock runs.
                        ForEach(min(3, upcoming.count)..<3, id: \.self) { _ in
                            Color.clear.containerRelativeFrame(.horizontal, count: 3, spacing: 14)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .scrollIndicators(.hidden)
                .resting(at: .trailing, on: upcoming.first, anchor: .leading, proxy: proxy, after: session.lastMove)
            }
        }
    }

    /// Under HIERNA: the next two as cards, a few more as rows. One list by step, so a step moving
    /// up from a row to a card stays the same view.
    private func next(_ upcoming: [Step]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel("Hierna").padding(.leading, 4)
            ForEach(Array(upcoming.prefix(2 + layout.metrics.laterCount).enumerated()), id: \.element) { i, step in
                if i < 2 {
                    NextCard(session: session, step: step).fixedSize(horizontal: false, vertical: true)
                } else {
                    NextRow(session: session, step: step)
                }
            }
        }
    }
}

private struct NextCard: View {
    let session: CookSession
    let step: Step

    var body: some View {
        let e = session.elapsed
        let color = session.recipe.colors.color(step.kind.tone)
        let soon = step.startsSoon(at: e)
        Button { session.jump(to: step) } label: {
            HStack(spacing: 14) {
                // Only what's still to come counts down; the rest would only make it busier.
                if step.phase(at: e) == .upcoming {
                    Text(clock(step.startsIn(at: e)))
                        .timer(size: 24)
                        .foregroundStyle(soon ? color : .secondary)
                        .pulsing(soon)
                        .frame(width: 72, alignment: .leading)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(step.title).font(.headline)
                    Text("\(session.recipe.laneName(of: step)) · \(duration(step.durationSeconds))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .pane(cornerRadius: 22, dashed: step.kind.isWarmUp ? color : nil)
            .fadedWhenDone(step, at: e)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct NextRow: View {
    let session: CookSession
    let step: Step

    var body: some View {
        Button { session.jump(to: step) } label: {
            HStack(spacing: 14) {
                Text(step.title)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.secondary)
            .fadedWhenDone(step, at: session.elapsed)
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private extension View {
    /// Fainter once `step` is done, so what's past reads as past.
    func fadedWhenDone(_ step: Step, at seconds: TimeInterval) -> some View {
        opacity(step.phase(at: seconds) == .done ? 0.55 : 1)
    }

    /// A scroll view that rests on what comes next: there from the start at `edge`, kept there as
    /// its content changes, and scrolled back to `target` whenever the clock is moved by hand.
    func resting(at edge: UnitPoint, on target: AnyHashable?, anchor: UnitPoint, proxy: ScrollViewProxy,
                 after move: ClockMove?) -> some View {
        defaultScrollAnchor(edge, for: .initialOffset)
            .defaultScrollAnchor(edge, for: .sizeChanges)
            .onChange(of: move) {
                guard let target else { return }
                withAnimation(.clock) { proxy.scrollTo(target, anchor: anchor) }
            }
    }
}

extension EdgeInsets {
    func scaled(by factor: CGFloat) -> EdgeInsets {
        EdgeInsets(top: top * factor, leading: leading * factor, bottom: bottom * factor, trailing: trailing * factor)
    }
}
