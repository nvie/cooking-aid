import SwiftUI

/// The clock as `m:ss`. After a jump it counts through every second in between to the new time,
/// fast and slowing down at the end; any other change shows at once.
struct CountingClock: View {
    let seconds: TimeInterval
    let lastMove: ClockMove?

    /// What the clock shows, animated towards `seconds` while counting.
    @State private var shown: TimeInterval = 0
    @State private var isCounting = false
    /// The jump counted through last, so each is counted once.
    @State private var counted: Int?

    var body: some View {
        Counter(seconds: shown)
            .onAppear {
                shown = seconds
                counted = lastMove?.id
            }
            .onChange(of: seconds) { _, new in
                if let lastMove, lastMove.kind == .jump, lastMove.id != counted {
                    counted = lastMove.id
                    isCounting = true
                    // Ease-out cubic: fast at first, slowing down onto the new time.
                    withAnimation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.8)) {
                        shown = new
                    } completion: {
                        isCounting = false
                    }
                } else if isCounting {
                    // A tick while counting: count on to it, rather than cutting the count short.
                    withAnimation(.easeOut(duration: 0.3)) { shown = new }
                } else {
                    var instant = Transaction()
                    instant.disablesAnimations = true
                    withTransaction(instant) { shown = new }
                }
            }
    }
}

/// `m:ss` for a time that may be on its way: every whole second it passes shows.
private struct Counter: View, Animatable {
    var seconds: TimeInterval

    var animatableData: TimeInterval {
        get { seconds }
        set { seconds = newValue }
    }

    var body: some View {
        Text(clock(seconds.rounded()))
    }
}
