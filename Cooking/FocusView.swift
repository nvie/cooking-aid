import CookingCore
import SwiftUI

/// The steps going on right now, large, each with its countdown; and what comes next.
struct FocusView: View {
    let session: CookSession
    let layout: CookLayout

    private var recipe: Recipe { session.recipe }

    var body: some View {
        let e = session.elapsed
        switch layout {
        case .landscape:
            HStack(alignment: .top, spacing: 24) {
                panes(e)
                NextList(session: session, compact: false)
                    .frame(width: 360)
            }
        case .portrait:
            VStack(spacing: 20) {
                panes(e)
                NextStrip(session: session)
            }
        case .phone:
            ScrollView {
                VStack(spacing: 14) {
                    panes(e)
                    NextList(session: session, compact: true)
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func panes(_ e: TimeInterval) -> some View {
        let now = recipe.steps(at: e)
        return VStack(spacing: layout.isPhone ? 14 : 20) {
            if e >= session.total {
                VStack(spacing: 10) {
                    Text("Eet smakelijk").font(.system(size: layout.isPhone ? 34 : 64, weight: .heavy))
                    Text("Alles is klaar.").font(.title3).opacity(0.75)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .frame(minHeight: layout.isPhone ? 220 : nil)
                .background(Color(recipe.colors.band), in: .rect(cornerRadius: 28))
            } else if now.isEmpty, let next = recipe.upcomingSteps(after: e).first {
                VStack(alignment: .leading, spacing: 8) {
                    Text("EVEN NIETS TE DOEN").font(.subheadline.weight(.bold)).tracking(1.2).foregroundStyle(.secondary)
                    Text("\(next.title) over \(clock(next.start * 60 - e))").font(.title.weight(.bold))
                }
                .padding(28)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .pane(cornerRadius: 28)
            } else {
                ForEach(now, id: \.self) { step in
                    StepPane(step: step, recipe: recipe, elapsed: e, layout: layout)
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
    let layout: CookLayout

    var body: some View {
        let color = recipe.colors.color(step.kind.tone)
        let remaining = step.end * 60 - elapsed
        let progress = (elapsed - step.start * 60) / (step.duration * 60)
        let phone = layout.isPhone
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: phone ? 12 : 24) {
                VStack(alignment: .leading, spacing: phone ? 6 : 12) {
                    Text("\(recipe.laneName(of: step).uppercased()) · \(step.kind.isWarmUp ? "OPWARMEN" : "NU")")
                        .font((phone ? Font.caption : .subheadline).weight(.bold))
                        .tracking(1.2)
                        .foregroundStyle(color)
                    Text(step.title)
                        .font(.system(size: phone ? 26 : layout == .portrait ? 46 : 52, weight: .heavy))
                        .tracking(phone ? -0.5 : -1.5)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    if !step.detail.isEmpty {
                        Text(step.detail)
                            .font(phone ? .body : .title3)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 0) {
                    Text("nog").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    Text(clock(remaining))
                        .font(.system(size: phone ? 44 : layout == .portrait ? 88 : 100, weight: .bold).monospacedDigit())
                        .tracking(phone ? -1 : -4)
                        .foregroundStyle(color)
                        .pulsing(remaining <= 10)
                }
                .fixedSize()
            }
            .padding(.horizontal, phone ? 18 : 32)
            .padding(.top, phone ? 16 : 28)
            .padding(.bottom, phone ? 16 : 20)
            .frame(maxWidth: .infinity, maxHeight: phone ? nil : .infinity, alignment: .topLeading)
            GeometryReader { geo in
                Rectangle().fill(Color(.tertiarySystemFill))
                    .overlay(alignment: .leading) {
                        Rectangle().fill(color).frame(width: geo.size.width * min(max(progress, 0), 1))
                    }
            }
            .frame(height: phone ? 6 : 10)
        }
        .pane(cornerRadius: phone ? 22 : 28, dashed: step.kind.isWarmUp ? color : nil)
    }
}

// MARK: - Next

/// What comes next: the first two as cards, a few more as rows. Tapping one jumps there.
private struct NextList: View {
    let session: CookSession
    let compact: Bool

    var body: some View {
        let e = session.elapsed
        let upcoming = session.recipe.upcomingSteps(after: e)
        VStack(alignment: .leading, spacing: 12) {
            Text("HIERNA").font(.subheadline.weight(.bold)).tracking(1.2).foregroundStyle(.secondary).padding(.leading, 4)
            ForEach(upcoming.prefix(2), id: \.self) { step in
                NextCard(session: session, step: step)
            }
            ForEach(upcoming.dropFirst(2).prefix(compact ? 2 : 3), id: \.self) { step in
                Button { session.seek(to: step.start * 60) } label: {
                    HStack(spacing: 14) {
                        Text(clock(step.start * 60 - e)).fontWeight(.semibold).monospacedDigit().frame(width: 70, alignment: .leading)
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
            if !compact { Spacer(minLength: 0) }
        }
    }
}

/// An iPad upright: the next few side by side under the panes.
private struct NextStrip: View {
    let session: CookSession

    var body: some View {
        let upcoming = session.recipe.upcomingSteps(after: session.elapsed)
        VStack(alignment: .leading, spacing: 10) {
            Text("HIERNA").font(.subheadline.weight(.bold)).tracking(1.2).foregroundStyle(.secondary).padding(.leading, 4)
            HStack(spacing: 14) {
                ForEach(upcoming.prefix(3), id: \.self) { step in
                    NextCard(session: session, step: step)
                }
                ForEach(0..<max(0, 3 - upcoming.prefix(3).count), id: \.self) { _ in
                    Color.clear.frame(maxWidth: .infinity)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct NextCard: View {
    let session: CookSession
    let step: Step

    var body: some View {
        let e = session.elapsed
        let color = session.recipe.colors.color(step.kind.tone)
        let soon = step.start * 60 - e <= 15
        Button { session.seek(to: step.start * 60) } label: {
            HStack(spacing: 14) {
                Text(clock(step.start * 60 - e))
                    .font(.title2.weight(.bold).monospacedDigit())
                    .foregroundStyle(soon ? color : .secondary)
                    .pulsing(soon)
                    .frame(width: 72, alignment: .leading)
                VStack(alignment: .leading, spacing: 3) {
                    Text(step.title).font(.headline)
                    Text("\(session.recipe.laneName(of: step)) · \(duration(step.duration))")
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
