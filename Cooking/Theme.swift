import CookingCore
import SwiftUI
import UIKit

extension Color {
    /// The playhead and the play button. Nothing else is this red.
    static let playhead = Color(red: 0xE1 / 255, green: 0x1D / 255, blue: 0x2A / 255)

    nonisolated init(_ hex: HexColor) {
        self.init(red: Double(hex.red) / 255, green: Double(hex.green) / 255, blue: Double(hex.blue) / 255)
    }

    /// Light or dark, as the view's colour scheme asks. SwiftUI resolves it off the main thread.
    nonisolated init(_ pair: ColorPair) {
        let light = UIColor(Color(pair.light)), dark = UIColor(Color(pair.dark))
        self.init(UIColor { @Sendable traits in traits.userInterfaceStyle == .dark ? dark : light })
    }
}

extension Palette {
    /// For recipes that bring no palette of their own: the gnocchi's greens and oranges.
    static let standard = Palette(
        band: ColorPair(light: HexColor("#1f3a2b")!, dark: HexColor("#0d1a12")!),
        prep: ColorPair(light: HexColor("#4a7d25")!, dark: HexColor("#9bcf6e")!),
        water: ColorPair(light: HexColor("#1f6fa8")!, dark: HexColor("#7db9e6")!),
        heat: ColorPair(light: HexColor("#c4561a")!, dark: HexColor("#f08a55")!),
        serve: ColorPair(light: HexColor("#6b6b63")!, dark: HexColor("#b4b2a8")!)
    )

    func color(_ tone: Tone) -> Color { Color(self[tone]) }
    func tint(_ tone: Tone) -> Color { Color(self[tone]).opacity(0.16) }
}

extension Recipe {
    var colors: Palette { palette ?? .standard }
}

extension Lane.Icon {
    var systemImage: String {
        switch self {
        case .board: "carrot"
        case .pot: "cooktop"
        case .pan: "frying.pan"
        case .wok: "flame"
        case .airfryer: "fan"
        case .oven: "oven"
        case .microwave: "microwave"
        case .kettle: "drop.degreesign"
        case .sink: "sink"
        case .bowl: "basket"
        case .plate: "fork.knife"
        }
    }
}

extension View {
    /// The running clock and the countdowns: thin digits like the Clock app's timers, a little
    /// heavier when small so they still read at arm's length. Every digit is as wide as the next,
    /// so nothing moves as they count, and a new time replaces the old at once, never fading.
    func timer(size: CGFloat) -> some View {
        font(.system(size: size, weight: size >= 60 ? .thin : .light).monospacedDigit())
            .contentTransition(.identity)
    }
}

extension Playback {
    /// When it'll be ready, or that it's paused.
    func status(total: TimeInterval) -> String {
        guard let finishes = finishes(total: total) else { return "Gepauzeerd" }
        return "Klaar om \(finishes.formatted(date: .omitted, time: .shortened))"
    }
}

/// `m:ss`, the way the clock and the step times read.
func clock(_ seconds: TimeInterval) -> String {
    let s = max(0, Int(seconds.rounded()))
    return "\(s / 60):" + String(format: "%02d", s % 60)
}
