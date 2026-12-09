import CookingCore
import SwiftUI

/// How the cook screen shows what's going on: the running steps large, or one column per lane.
enum CookMode: String {
    case focus, stations
}

/// The screen's shape, from the room it gets.
enum CookLayout {
    /// An iPad on its side: everything side by side.
    case landscape
    /// An iPad upright: the header on two rows, the panes stacked.
    case portrait
    /// An iPhone, or an iPad window as narrow as one: the page scrolls above a fixed timeline.
    case phone

    var isPhone: Bool { self == .phone }
}

/// The kooktimer: the recipe's clock and the lists behind two buttons at the top, what's going on
/// in the middle (`CookMode`), and the whole recipe as a scrubbable timeline at the bottom.
struct CookView: View {
    @State private var session: CookSession
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    /// Shared by every recipe, so the two can be compared over time.
    @AppStorage("cookMode") private var mode = CookMode.focus
    @State private var panel: Panel?
    @State private var size = CGSize.zero
    @State private var mainHeight: CGFloat = 400

    private enum Panel { case ingredients, steps }

    init(recipe: Recipe) {
        _session = State(initialValue: CookSession(recipe: recipe))
    }

    private var recipe: Recipe { session.recipe }

    private var layout: CookLayout {
        if sizeClass == .compact { .phone } else if size.width > size.height { .landscape } else { .portrait }
    }

    var body: some View {
        VStack(spacing: layout.isPhone ? 14 : 24) {
            header
            Group {
                switch mode {
                case .focus: FocusView(session: session, layout: layout)
                case .stations: StationsView(session: session, layout: layout)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { mainHeight = $0 }
            footer
        }
        .padding(.horizontal, layout.isPhone ? 14 : 28)
        .padding(.top, layout.isPhone ? 4 : 12)
        .padding(.bottom, layout.isPhone ? 6 : 20)
        .background(Color(.systemGroupedBackground))
        .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
        // The header has its own back button.
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { session.start() }
        .onDisappear { session.stop() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { session.start() } else { session.stop() }
        }
    }

    // MARK: Header

    @ViewBuilder
    private var header: some View {
        switch layout {
        case .landscape:
            HStack(spacing: 12) {
                backButton
                titles
                Spacer(minLength: 8)
                modePicker
                panelButtons
                clockView.padding(.leading, 8)
            }
        case .portrait, .phone:
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    backButton
                    titles
                    Spacer(minLength: 8)
                    clockView
                }
                HStack(spacing: 10) {
                    modePicker
                    Spacer(minLength: 0)
                    panelButtons
                }
            }
        }
    }

    private var backButton: some View {
        Button { dismiss() } label: {
            Image(systemName: "chevron.left")
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .background(Color(.tertiarySystemFill), in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Recepten")
    }

    private var titles: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(recipe.title)
                .font(layout.isPhone ? .headline : .title3.weight(.bold))
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
    }

    /// Before starting, what to get out; then when it'll be ready, and in Stations, what's next.
    private var subtitle: String {
        let e = session.elapsed, total = session.total
        if e >= total { return "Eet smakelijk" }
        if e == 0 && !session.isRunning { return recipe.setup.isEmpty ? recipe.subtitle : recipe.setup }
        var parts: [String] = []
        if mode == .stations, let next = recipe.upcomingSteps(after: e).first {
            parts.append("volgende: \(next.title.lowercased()) (\(recipe.laneName(of: next).lowercased())), over \(clock(next.start * 60 - e))")
        }
        if session.isRunning {
            let done = session.now.addingTimeInterval(total - e)
            parts.append("klaar om \(done.formatted(date: .omitted, time: .shortened))")
        } else {
            parts.append("gepauzeerd")
        }
        let text = parts.joined(separator: " · ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    /// As wide as the longest time it shows, so nothing next to it moves as the clock runs.
    private var clockView: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            ZStack(alignment: .trailing) {
                Text(clock(session.total)).hidden()
                Text(clock(session.elapsed))
            }
            .font(.system(size: layout.isPhone ? 30 : 40, weight: .bold).monospacedDigit())
            Text("/ \(clock(session.total))")
                .font(.system(size: layout.isPhone ? 14 : 17, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .fixedSize()
    }

    private var modePicker: some View {
        Picker("Weergave", selection: $mode) {
            Text("Focus").tag(CookMode.focus)
            Text("Stations").tag(CookMode.stations)
        }
        .pickerStyle(.segmented)
        .fixedSize()
    }

    private var panelButtons: some View {
        HStack(spacing: 10) {
            panelButton(.ingredients, title: "Ingrediënten", systemImage: "basket")
            panelButton(.steps, title: "Alle stappen", systemImage: "list.number")
        }
    }

    /// Opens its list as a popover (a sheet on an iPhone), or closes it when it's showing.
    private func panelButton(_ which: Panel, title: String, systemImage: String) -> some View {
        let isOpen = Binding(get: { panel == which }, set: { open in
            if open { panel = which } else if panel == which { panel = nil }
        })
        return Button { panel = panel == which ? nil : which } label: {
            Group {
                if layout.isPhone {
                    Label(title, systemImage: systemImage).labelStyle(.iconOnly).frame(width: 20)
                } else {
                    Text(title)
                }
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 16)
            .frame(height: 44)
            .foregroundStyle(panel == which ? Color(.systemBackground) : .primary)
            .background(panel == which ? Color.primary : Color(.tertiarySystemFill), in: .capsule)
        }
        .buttonStyle(.plain)
        .popover(isPresented: isOpen, arrowEdge: .top) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.title2.weight(.bold))
                    .padding(.horizontal, 22)
                    .padding(.top, 22)
                    .padding(.bottom, 8)
                switch which {
                case .ingredients: IngredientsList(recipe: recipe)
                case .steps: StepsList(session: session)
                }
            }
            // As tall as the middle of the screen, so the timeline stays in view.
            .frame(width: layout.isPhone ? nil : 420, height: layout.isPhone ? nil : max(360, mainHeight))
            .presentationCompactAdaptation(.sheet)
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
    }

    // MARK: Footer

    private var footer: some View {
        HStack(spacing: layout.isPhone ? 14 : 24) {
            PlayButton(session: session, size: layout.isPhone ? 56 : 76)
            ScrubTimeline(session: session, compact: layout.isPhone)
        }
        .padding(.horizontal, layout.isPhone ? 14 : 28)
        .padding(.vertical, layout.isPhone ? 14 : 22)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: layout.isPhone ? 22 : 28))
    }
}

/// Red, like the playhead.
private struct PlayButton: View {
    let session: CookSession
    let size: CGFloat

    var body: some View {
        Button(action: session.togglePlay) {
            Image(systemName: session.isRunning ? "pause.fill" : "play.fill")
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(Color.playhead, in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(session.isRunning ? "Pauze" : "Start")
    }
}

// MARK: - Panes

extension View {
    /// A white card, like every pane on the cook screen. A warm-up's has a dashed border, like its
    /// bar on the timeline; a lane with nothing to do right now is fainter.
    func pane(cornerRadius: CGFloat, dashed color: Color? = nil, faint: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        return background(Color(.secondarySystemGroupedBackground).opacity(faint ? 0.5 : 1), in: shape)
            .clipShape(shape)
            .overlay {
                if let color {
                    shape.strokeBorder(color.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [7, 5]))
                }
            }
    }

    /// Fades in and out, to draw the eye: a step about to start or end.
    func pulsing(_ active: Bool) -> some View {
        modifier(Pulse(active: active))
    }
}

private struct Pulse: ViewModifier {
    let active: Bool

    func body(content: Content) -> some View {
        if active {
            content.phaseAnimator([1.0, 0.4]) { view, opacity in
                view.opacity(opacity)
            } animation: { _ in
                .easeInOut(duration: 0.5)
            }
        } else {
            content
        }
    }
}

extension Recipe {
    func laneName(of step: Step) -> String {
        lanes.first { $0.id == step.lane }?.name ?? step.lane
    }
}

/// A step's length: `30 s`, `2 min`, `7,5 min`.
func duration(_ minutes: Double) -> String {
    minutes < 1 ? "\(Int((minutes * 60).rounded())) s" : "\(minutes.formatted(.number.locale(Locale(identifier: "nl")))) min"
}
