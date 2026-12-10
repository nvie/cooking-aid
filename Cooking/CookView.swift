import CookingCore
import SwiftUI

/// The screen's shape, from the room it gets.
enum CookLayout {
    /// An iPad on its side: everything side by side.
    case landscape
    /// An iPad upright: the panes above what comes next.
    case portrait
    /// An iPhone, or an iPad window as narrow as one: the page scrolls above a fixed timeline.
    case phone

    var isPhone: Bool { self == .phone }

    /// Every size on the cook screen that differs between layouts.
    var metrics: CookMetrics {
        switch self {
        case .landscape: .landscape
        case .portrait: .portrait
        case .phone: .phone
        }
    }
}

/// The sizes of the cook screen in one layout, so the views hold no per-device numbers.
struct CookMetrics {
    // The page.
    var gap: CGFloat
    var page: EdgeInsets
    var title: Font
    var clock: CGFloat
    var clockTotal: CGFloat
    var cornerRadius: CGFloat
    // The footer.
    var playButton: CGFloat
    var footer: EdgeInsets
    var timelineRow: CGFloat
    var timelineLabel: CGFloat
    // What's going on.
    var paneGap: CGFloat
    var stepPadding: EdgeInsets
    var stepSpacing: CGFloat
    var stepLabel: Font
    var stepTimerLabel: Font = .subheadline.weight(.semibold)
    var stepTitle: CGFloat
    var stepTitleTracking: CGFloat
    var stepTitleLines = 2
    var stepDetail: Font
    /// In a low pane: the detail beside the title rather than under it, and just the timer.
    var stepIsRow = false
    var countdown: CGFloat
    var countdownTracking: CGFloat
    var progressBar: CGFloat
    var finished: CGFloat
    /// How many of the steps to come show as cards, and after those, as rows.
    var cardCount: Int
    var laterCount: Int

    static let landscape = CookMetrics(
        gap: 24, page: EdgeInsets(top: 12, leading: 28, bottom: 20, trailing: 28), title: .title3.weight(.bold),
        clock: 40, clockTotal: 17, cornerRadius: 28,
        playButton: 76, footer: EdgeInsets(top: 22, leading: 28, bottom: 22, trailing: 28), timelineRow: 26, timelineLabel: 118,
        paneGap: 20, stepPadding: EdgeInsets(top: 20, leading: 32, bottom: 28, trailing: 32), stepSpacing: 24,
        stepLabel: .subheadline.weight(.bold), stepTitle: 52, stepTitleTracking: -1.5, stepDetail: .title3,
        countdown: 100, countdownTracking: -2, progressBar: 7, finished: 64, cardCount: 2, laterCount: 3
    )

    static let portrait: CookMetrics = {
        var metrics = CookMetrics.landscape
        metrics.stepTitle = 46
        metrics.countdown = 88
        metrics.cardCount = 3
        metrics.laterCount = 0
        return metrics
    }()

    static let phone = CookMetrics(
        gap: 14, page: EdgeInsets(top: 4, leading: 14, bottom: 6, trailing: 14), title: .headline,
        clock: 30, clockTotal: 14, cornerRadius: 22,
        playButton: 56, footer: EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 14), timelineRow: 20, timelineLabel: 20,
        paneGap: 14, stepPadding: EdgeInsets(top: 16, leading: 18, bottom: 16, trailing: 18), stepSpacing: 12,
        stepLabel: .caption.weight(.bold), stepTitle: 26, stepTitleTracking: -0.5, stepDetail: .body,
        countdown: 44, countdownTracking: -0.5, progressBar: 5, finished: 34, cardCount: 2, laterCount: 2
    )

    /// The gap between this many panes sharing the height: closer together from four on.
    func paneGap(count: Int) -> CGFloat {
        paneGap * min(1, 3 / CGFloat(max(1, count)))
    }

    /// With a step's pane made to fit `height`, as when several share an iPad's height. Everything
    /// in it gets smaller except the detail, to stay readable.
    func fitted(toPaneHeight height: CGFloat) -> CookMetrics {
        let scale = min(1, height / 250)
        var fitted = self
        fitted.cornerRadius = min(cornerRadius, height * 0.28)
        fitted.progressBar = min(progressBar, height * 0.07)
        fitted.stepLabel = stepLabel.scaled(by: max(0.85, scale))
        fitted.stepTimerLabel = stepTimerLabel.scaled(by: max(0.85, scale))
        fitted.stepTitleTracking = stepTitleTracking * scale
        fitted.countdownTracking = countdownTracking * scale
        fitted.stepSpacing = stepSpacing * scale
        fitted.stepPadding = EdgeInsets(
            top: stepPadding.top * scale, leading: max(20, stepPadding.leading * scale),
            bottom: stepPadding.bottom * scale, trailing: max(20, stepPadding.trailing * scale)
        )
        fitted.stepTitle = stepTitle * scale
        fitted.countdown = countdown * scale
        if height < 180 {
            // Tight, so a detail of two lines fits.
            fitted.stepTitle = max(28, height * 0.22)
            fitted.stepTitleLines = 1
            fitted.stepSpacing = 4
            fitted.stepPadding.top = height * 0.06
            fitted.stepPadding.bottom = height * 0.06
        }
        if height < 125 {
            fitted.stepIsRow = true
            fitted.stepTitle = min(26, max(20, height * 0.34))
            fitted.countdown = min(48, height * 0.5)
            fitted.stepSpacing = 16
            fitted.stepPadding.top = 0
            fitted.stepPadding.bottom = 0
        }
        return fitted
    }
}

/// The kooktimer: the recipe's clock and the lists behind two buttons at the top, what's going on
/// in the middle, and the whole recipe as a scrubbable timeline at the bottom.
struct CookView: View {
    @State private var session: CookSession
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dismiss) private var dismiss
    @State private var panel: Panel?
    @State private var size = CGSize.zero
    @State private var mainHeight: CGFloat = 400

    private enum Panel { case ingredients, steps }

    init(recipe: Recipe, kitchen: Kitchen) {
        _session = State(initialValue: CookSession(recipe: recipe, kitchen: kitchen))
    }

    private var recipe: Recipe { session.recipe }
    private var metrics: CookMetrics { layout.metrics }

    private var layout: CookLayout {
        if sizeClass == .compact { .phone } else if size.width > size.height { .landscape } else { .portrait }
    }

    var body: some View {
        VStack(spacing: metrics.gap) {
            header
            NowAndNext(session: session, layout: layout)
                // Exactly the room between header and footer, whatever is in it: never pushes them aside.
                .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                .clipped()
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { mainHeight = $0 }
            footer
        }
        .padding(metrics.page)
        .animation(.clock, value: session.elapsed)
        .background(Color(.systemGroupedBackground))
        .onGeometryChange(for: CGSize.self, of: \.size) { size = $0 }
        // The header has its own back button.
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Header

    @ViewBuilder
    private var header: some View {
        switch layout {
        case .landscape, .portrait:
            HStack(spacing: 12) {
                backButton
                titles
                Spacer(minLength: 8)
                panelButtons
                clockView.padding(.leading, 8)
            }
        case .phone:
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    backButton
                    titles
                    Spacer(minLength: 8)
                    clockView
                }
                panelButtons.frame(maxWidth: .infinity, alignment: .trailing)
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
                .font(metrics.title)
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
    }

    /// Before starting, what to get out; then when it'll be ready.
    private var subtitle: String {
        let e = session.elapsed
        if e >= session.total { return "Eet smakelijk" }
        if e == 0 && !session.isRunning { return recipe.setup.isEmpty ? recipe.subtitle : recipe.setup }
        return session.playback.status(total: session.total)
    }

    /// As wide as the longest time it shows, so nothing next to it moves as the clock runs.
    private var clockView: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            ZStack(alignment: .trailing) {
                Text(clock(session.total)).hidden()
                CountingClock(seconds: session.elapsed, lastMove: session.lastMove)
            }
            .timer(size: metrics.clock)
            Text("/ \(clock(session.total))")
                .font(.system(size: metrics.clockTotal, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .fixedSize()
    }

    private var panelButtons: some View {
        HStack(spacing: 10) {
            panelButton(.ingredients, title: "Ingrediënten", systemImage: "basket")
            panelButton(.steps, title: "Alle stappen", systemImage: "list.number")
        }
        .fixedSize()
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
                case .steps: StepsList(session: session).animation(.clock, value: session.elapsed)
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
        HStack(spacing: metrics.gap) {
            PlayButton(session: session, size: metrics.playButton)
            ScrubTimeline(session: session, layout: layout)
        }
        .padding(metrics.footer)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: metrics.cornerRadius))
    }
}

extension Animation {
    /// Whatever the clock does, a tick or a jump, is shown moving: steps slide in and out, the
    /// playhead and progress glide. Applied on the cook screen (and its popovers, which aren't part
    /// of it) for every change of the clock. Three things opt out: dragging the playhead, to stay
    /// under the finger; the timers, whose digits change in place (`timer(size:)`); and the clock
    /// at the top, which counts through a jump instead (`CountingClock`).
    static let clock = Animation.snappy(duration: clockDuration)
    static let clockDuration: TimeInterval = 0.5
}

/// Red, like the playhead.
private struct PlayButton: View {
    let session: CookSession
    let size: CGFloat
    /// Whether it asks before ending the recipe that's running.
    @State private var asks = false

    var body: some View {
        Button {
            if session.other != nil { asks = true } else { session.togglePlay() }
        } label: {
            Image(systemName: session.isRunning ? "pause.fill" : "play.fill")
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(Color.playhead, in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(session.isRunning ? "Pauze" : "Start")
        .confirmationDialog("Stoppen met het andere recept?", isPresented: $asks, titleVisibility: .visible, presenting: session.other) { _ in
            Button("Stop, en start dit recept", role: .destructive, action: session.togglePlay)
            Button("Annuleer", role: .cancel) {}
        } message: { other in
            Text("De timer van \(other.title) loopt nog.")
        }
    }
}

// MARK: - Panes

/// The small caps above a group: HIERNA, EVEN NIETS TE DOEN.
struct SectionLabel: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text.uppercased()).font(.subheadline.weight(.bold)).tracking(1.2).foregroundStyle(.secondary)
    }
}

extension View {
    /// A white card, like every pane on the cook screen. A warm-up's has a dashed border, like its
    /// bar on the timeline.
    func pane(cornerRadius: CGFloat, dashed color: Color? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius)
        return background(Color(.secondarySystemGroupedBackground), in: shape)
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

/// A length of time: `30 s`, `2 min`, `7,5 min`.
func duration(_ seconds: TimeInterval) -> String { durationSpellings(seconds)[0] }

/// The ways to write a length of time, longest first: `7,5 min`, `7,5m`, `7,5`; or `30 s`, `30s`.
/// A bare number reads as minutes, so seconds always keep their unit.
func durationSpellings(_ seconds: TimeInterval) -> [String] {
    if seconds < 60 {
        let s = Int(seconds)
        return ["\(s) s", "\(s)s"]
    }
    let m = (seconds / 60).formatted(.number.locale(Locale(identifier: "nl")))
    return ["\(m) min", "\(m)m", m]
}
