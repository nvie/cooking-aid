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

    private var panes: some View {
        let e = session.elapsed
        let now = recipe.steps(at: e)
        return VStack(spacing: metrics.paneGap) {
            if e >= session.total {
                VStack(spacing: 10) {
                    Text("Eet smakelijk").font(.system(size: metrics.finished, weight: .heavy))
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
                    StepPane(step: step, recipe: recipe, elapsed: e, metrics: metrics)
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

    var body: some View {
        let color = recipe.colors.color(step.kind.tone)
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: metrics.stepSpacing) {
                VStack(alignment: .leading, spacing: metrics.stepSpacing / 2) {
                    Text("\(recipe.laneName(of: step).uppercased()) · \(step.kind.isWarmUp ? "OPWARMEN" : "NU")")
                        .font(metrics.stepLabel)
                        .tracking(1.2)
                        .foregroundStyle(color)
                    Text(step.title)
                        .font(.system(size: metrics.stepTitle, weight: .heavy))
                        .tracking(metrics.stepTitleTracking)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    if !step.detail.isEmpty {
                        Text(step.detail)
                            .font(metrics.stepDetail)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 0) {
                    Text("nog").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    Text(clock(step.remaining(at: elapsed)))
                        .font(.system(size: metrics.countdown, weight: .bold).monospacedDigit())
                        .tracking(metrics.countdownTracking)
                        .foregroundStyle(color)
                        .pulsing(step.endsSoon(at: elapsed))
                }
                .fixedSize()
            }
            .padding(metrics.stepPadding)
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

/// What comes next; tapping one jumps there. Beside the panes: the first two as cards, a few more
/// as rows. Under them (an iPad upright): three cards side by side, each in its place even when
/// fewer are left, so nothing moves as the clock runs.
private struct NextSteps: View {
    let session: CookSession
    let layout: CookLayout

    var body: some View {
        let upcoming = session.recipe.upcomingSteps(after: session.elapsed)
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel("Hierna").padding(.leading, 4)
            switch layout {
            case .portrait:
                HStack(spacing: 14) {
                    ForEach(0..<3, id: \.self) { i in
                        if i < upcoming.count {
                            NextCard(session: session, step: upcoming[i])
                        } else {
                            Color.clear.frame(maxWidth: .infinity)
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            case .landscape, .phone:
                ForEach(upcoming.prefix(2), id: \.self) { step in
                    NextCard(session: session, step: step)
                }
                ForEach(upcoming.dropFirst(2).prefix(layout.metrics.laterCount), id: \.self) { step in
                    NextRow(session: session, step: step)
                }
                Spacer(minLength: 0)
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
        Button { session.seek(to: step.startSeconds) } label: {
            HStack(spacing: 14) {
                Text(clock(step.startsIn(at: e)))
                    .font(.title2.weight(.bold).monospacedDigit())
                    .foregroundStyle(soon ? color : .secondary)
                    .pulsing(soon)
                    .frame(width: 72, alignment: .leading)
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
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

private struct NextRow: View {
    let session: CookSession
    let step: Step

    var body: some View {
        Button { session.seek(to: step.startSeconds) } label: {
            HStack(spacing: 14) {
                Text(clock(step.startsIn(at: session.elapsed)))
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .frame(width: 70, alignment: .leading)
                Text(step.title)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.secondary)
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
