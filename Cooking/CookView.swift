import CookingCore
import SwiftUI

/// The kooktimer: clock and controls, the lane timeline with its red playhead, what to do now and
/// next, and the ingredients and steps.
struct CookView: View {
    @State private var session: CookSession
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    @State private var viewSize = CGSize.zero
    @State private var topHeight: CGFloat = 0
    @State private var laneHeight: CGFloat = 44
    @State private var stepsPosition = ScrollPosition(idType: Int.self)
    @State private var ingredientsPosition = ScrollPosition()
    @State private var compactTab = CompactTab.steps

    private enum CompactTab { case steps, ingredients }

    /// On an iPad, ingredients and steps fill the rest of the screen and the timeline's lanes give
    /// way to keep them at least this tall. The page itself never scrolls there.
    private static let minimumListHeight: CGFloat = 240
    /// On an iPhone the page scrolls, and the lists get a fixed height.
    private static let compactListHeight: CGFloat = 460

    init(recipe: Recipe) {
        _session = State(initialValue: CookSession(recipe: recipe))
    }

    private var recipe: Recipe { session.recipe }
    private var colors: Palette { recipe.colors }
    private var wide: Bool { sizeClass == .regular }
    private var margin: CGFloat { wide ? 24 : 14 }
    /// An iPad on its side: height is scarce, so now and next move down next to the lists.
    private var landscape: Bool { wide && viewSize.width > viewSize.height }

    /// The lanes take whatever height the lists don't need: 36 to 72 pt each. The top minus its
    /// lanes doesn't depend on the lane height, so this settles in one pass.
    private func fitLanes() {
        guard wide, topHeight > 0 else {
            laneHeight = 44
            return
        }
        let lanes = CGFloat(recipe.lanes.count)
        let rest = topHeight - lanes * laneHeight
        let room = viewSize.height - 14 - margin - Self.minimumListHeight - rest
        laneHeight = min(72, max(36, (room / lanes).rounded(.down)))
    }

    var body: some View {
        Group {
            if wide {
                page
            } else {
                ScrollView { page }
            }
        }
        .background(Color(.systemGroupedBackground))
        .onGeometryChange(for: CGSize.self, of: \.size) { size in
            viewSize = size
            fitLanes()
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .onAppear { session.start() }
        .onDisappear { session.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { session.start() } else { session.stop() }
        }
    }

    private var page: some View {
        VStack(spacing: 14) {
            VStack(spacing: 0) {
                header
                VStack(spacing: 14) {
                    LaneChart(session: session, compact: !wide, showsHint: wide && !landscape, laneHeight: laneHeight)
                    if !landscape { pair(nowCard, nextCard, ratio: 1.4) }
                }
                .padding(.horizontal, margin)
                .padding(.top, 18)
                .frame(maxWidth: 1100)
            }
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height in
                topHeight = height
                fitLanes()
            }
            lists
                .frame(maxHeight: wide ? .infinity : Self.compactListHeight)
                .padding(.horizontal, margin)
                .padding(.bottom, margin)
                .frame(maxWidth: 1100)
        }
    }

    // MARK: Header

    /// Title and clock side by side on an iPad; on an iPhone the clock gets its own line.
    private var header: some View {
        VStack(alignment: .leading, spacing: wide && !landscape ? 16 : 12) {
            if wide {
                HStack(alignment: .bottom, spacing: 16) {
                    titles
                    Spacer(minLength: 0)
                    bigClock
                }
                HStack(spacing: 10) {
                    controls
                    Spacer(minLength: 0)
                    etaText
                }
            } else {
                titles
                HStack(alignment: .lastTextBaseline) {
                    bigClock
                    Spacer(minLength: 0)
                    etaText
                }
                controls
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, wide ? 24 : 14)
        .padding(.vertical, landscape ? 14 : 20)
        .frame(maxWidth: 1100)
        .frame(maxWidth: .infinity)
        // The band runs up behind the status and navigation bars.
        .background(Color(colors.band).ignoresSafeArea(edges: .top))
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(recipe.title)
                .font(.system(size: landscape ? 28 : wide ? 34 : 24, weight: .bold, design: .rounded))
            if !recipe.subtitle.isEmpty {
                Text(recipe.subtitle).font(.subheadline).foregroundStyle(.white.opacity(0.7))
            }
        }
    }

    private var bigClock: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(clock(session.elapsed))
                .font(.system(size: landscape ? 64 : wide ? 84 : 52, weight: .semibold, design: .rounded).monospacedDigit())
            Text("/ \(clock(session.total))")
                .font(.system(size: landscape ? 22 : wide ? 26 : 18, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(0.7))
        }
        .lineLimit(1)
        .fixedSize()
    }

    private var etaText: some View {
        Text(eta).font(.subheadline).foregroundStyle(.white.opacity(0.7)).lineLimit(1)
    }

    /// Words on an iPad, icons on an iPhone.
    @ViewBuilder
    private var controls: some View {
        if wide {
            controlButtons.labelStyle(.titleOnly)
        } else {
            controlButtons.labelStyle(.iconOnly)
        }
    }

    private var controlButtons: some View {
        let e = session.elapsed, total = session.total
        let label = session.isRunning ? "Pauze" : e >= total ? "Klaar" : e > 0 ? "Verder" : "Start"
        return HStack(spacing: 10) {
            Button(action: session.togglePlay) {
                Label(label, systemImage: session.isRunning ? "pause.fill" : "play.fill")
                    .labelStyle(.titleAndIcon)
                    .frame(minWidth: 110)
            }
            .buttonStyle(BandButton(filled: true))
            Button { session.skip(-30) } label: {
                Label("−30s", systemImage: "gobackward.30")
            }
            .buttonStyle(BandButton())
            Button { session.skip(30) } label: {
                Label("+30s", systemImage: "goforward.30")
            }
            .buttonStyle(BandButton())
            Button(action: session.reset) {
                Label("Opnieuw", systemImage: "arrow.counterclockwise")
            }
            .buttonStyle(BandButton())
        }
    }

    private var eta: String {
        let e = session.elapsed, total = session.total
        if session.isRunning {
            let done = session.now.addingTimeInterval(total - e)
            return "Klaar om \(done.formatted(date: .omitted, time: .shortened))"
        }
        return e >= total ? "Eet smakelijk" : e > 0 ? "Gepauzeerd" : "Druk op start"
    }

    // MARK: Now and next

    private var nowCard: some View {
        let e = session.elapsed
        let now = recipe.steps(at: e)
        return Card(title: "Nu bezig") {
            if now.isEmpty {
                TaskRow(
                    title: e >= session.total ? "Eet smakelijk" : "Klaarzetten",
                    detail: e >= session.total ? "Alles is klaar." : recipe.setup
                )
            } else {
                ForEach(Array(now.enumerated()), id: \.offset) { i, step in
                    if i > 0 { Divider() }
                    TaskRow(step: step, colors: colors, trailing: "nog \(clock(step.end * 60 - e))")
                }
            }
        }
    }

    private var nextCard: some View {
        let e = session.elapsed
        let next = recipe.nextStart(after: e)
        return Card(title: "Hierna") {
            Text(next.map { clock($0 - e) } ?? (e >= session.total ? "—" : clock(session.total - e)))
                .font(.system(size: 40, weight: .semibold, design: .rounded).monospacedDigit())
            if let next {
                ForEach(Array(recipe.steps(startingAt: next).enumerated()), id: \.offset) { _, step in
                    TaskRow(step: step, colors: colors)
                }
            } else if e < session.total {
                Text("Tot alles op tafel staat.").foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Ingredients and steps

    /// Side by side on an iPad, one at a time on an iPhone. Each list scrolls on its own. An iPad on
    /// its side gets now and next as a column next to them.
    @ViewBuilder
    private var lists: some View {
        if landscape {
            HStack(alignment: .top, spacing: 14) {
                ScrollView {
                    VStack(spacing: 14) { nowCard; nextCard }
                }
                .scrollBounceBehavior(.basedOnSize)
                .clipShape(.rect(cornerRadius: 16))
                    .containerRelativeFrame(.horizontal) { w, _ in (w - 2 * margin - 28) * 0.36 }
                ingredientsCard
                    .containerRelativeFrame(.horizontal) { w, _ in (w - 2 * margin - 28) * 0.26 }
                stepsCard
            }
        } else if wide {
            HStack(alignment: .top, spacing: 14) {
                ingredientsCard.containerRelativeFrame(.horizontal) { w, _ in (w - 2 * margin - 14) / 2.6 }
                stepsCard
            }
        } else {
            VStack(spacing: 10) {
                Picker("Toon", selection: $compactTab) {
                    Text("Stappen").tag(CompactTab.steps)
                    Text("Ingrediënten").tag(CompactTab.ingredients)
                }
                .pickerStyle(.segmented)
                switch compactTab {
                case .steps: stepsCard
                case .ingredients: ingredientsCard
                }
            }
        }
    }

    private var ingredientsCard: some View {
        Card(title: "Ingrediënten", scrollPosition: $ingredientsPosition) {
            ForEach(Array(recipe.ingredients.enumerated()), id: \.offset) { i, ingredient in
                if i > 0 { Divider() }
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(ingredient.amount).fontWeight(.semibold).frame(minWidth: 80, alignment: .leading)
                    Text(ingredient.name)
                    Spacer(minLength: 0)
                }
                .font(.subheadline)
                .padding(.vertical, 4)
            }
            ForEach(recipe.notes, id: \.self) { note in
                Text(note).font(.footnote).foregroundStyle(.secondary).padding(.top, 8)
            }
        }
    }

    /// The first step that isn't done: the steps list keeps it in view.
    private var currentStep: Int? {
        let minute = session.elapsed / 60
        return recipe.steps.firstIndex { minute < $0.end }
    }

    private var stepsCard: some View {
        let minute = session.elapsed / 60
        return Card(title: "Stappen", scrollPosition: $stepsPosition) {
            ForEach(Array(recipe.steps.enumerated()), id: \.offset) { i, step in
                if i > 0 { Divider() }
                let isNow = step.start <= minute && minute < step.end
                Button { session.seek(to: step.start * 60) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text("\(clock(step.start * 60))–\(clock(step.end * 60))")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 96, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(step.title).fontWeight(.semibold)
                            if !step.detail.isEmpty { Text(step.detail).foregroundStyle(.secondary) }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 8)
                    .padding(.horizontal, 8)
                    .background(isNow ? colors.tint(step.kind.tone) : .clear, in: .rect(cornerRadius: 8))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .opacity(minute >= step.end ? 0.45 : 1)
                .id(i)
            }
        }
        .onAppear { if let i = currentStep { stepsPosition.scrollTo(id: i, anchor: .top) } }
        .onChange(of: currentStep) { _, i in
            if let i { withAnimation { stepsPosition.scrollTo(id: i, anchor: .top) } }
        }
    }

    /// Side by side on an iPad, stacked on an iPhone.
    @ViewBuilder
    private func pair(_ a: some View, _ b: some View, ratio: Double) -> some View {
        if wide {
            HStack(alignment: .top, spacing: 14) {
                a.containerRelativeFrame(.horizontal) { w, _ in (w - 14) * ratio / (1 + ratio) }
                b
            }
        } else {
            VStack(spacing: 14) { a; b }
        }
    }
}

// MARK: - Pieces

private struct BandButton: ButtonStyle {
    var filled = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fontWeight(.semibold)
            .padding(.horizontal, 18)
            .frame(minHeight: 48)
            .background(filled ? Color.playhead : .clear, in: .capsule)
            .overlay { Capsule().strokeBorder(filled ? Color.playhead : .white.opacity(0.35)) }
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

private struct Card<Content: View>: View {
    let title: String
    /// With one, the card fills the height it's given and scrolls its content under a fixed title.
    var scrollPosition: Binding<ScrollPosition>?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            if let scrollPosition {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) { content }
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollPosition(scrollPosition)
                .frame(maxHeight: .infinity)
            } else {
                content
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 16))
    }
}

private struct TaskRow: View {
    var title: String
    var detail: String
    var dot: Color?
    var trailing: String?

    init(title: String, detail: String) {
        self.title = title
        self.detail = detail
    }

    init(step: Step, colors: Palette, trailing: String? = nil) {
        title = step.title
        detail = step.detail
        dot = colors.color(step.kind.tone)
        self.trailing = trailing
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let dot {
                Circle().fill(dot).frame(width: 12, height: 12).padding(.top, 8)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 21, weight: .semibold, design: .rounded))
                if !detail.isEmpty { Text(detail).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
            if let trailing {
                Text(trailing).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary).padding(.top, 4)
            }
        }
        .padding(.vertical, 6)
    }
}
