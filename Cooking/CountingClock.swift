import SwiftUI

/// The clock as `m:ss`. When `jumps` goes up it counts through every second in between to the new
/// time, fast and slowing down at the end; any other change shows at once.
struct CountingClock: View {
    let seconds: TimeInterval
    /// Goes up for each change the clock counts through.
    let jumps: Int

    /// What the clock shows, animated towards `seconds` while counting.
    @State private var shown: TimeInterval = 0
    @State private var isCounting = false

    private struct Reading: Equatable {
        var seconds: TimeInterval
        var jumps: Int
    }

    var body: some View {
        Counter(seconds: shown)
            .onAppear { shown = seconds }
            .onChange(of: Reading(seconds: seconds, jumps: jumps)) { old, new in
                if new.jumps != old.jumps {
                    isCounting = true
                    // Ease-out cubic: fast at first, slowing down onto the new time.
                    withAnimation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.8)) {
                        shown = new.seconds
                    } completion: {
                        isCounting = false
                    }
                } else if isCounting {
                    // A tick while counting: count on to it, rather than cutting the count short.
                    withAnimation(.easeOut(duration: 0.3)) { shown = new.seconds }
                } else {
                    var instant = Transaction()
                    instant.disablesAnimations = true
                    withTransaction(instant) { shown = new.seconds }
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
