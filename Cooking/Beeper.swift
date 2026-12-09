import AVFoundation
import UIKit

/// Two short 880 Hz beeps (and a buzz on an iPhone) when a step starts.
@MainActor
final class Beeper {
    private var player: AVAudioPlayer?
    private let haptics = UINotificationFeedbackGenerator()

    func beep() {
        if player == nil {
            let session = AVAudioSession.sharedInstance()
            // Beep over the silent switch, and over music without stopping it.
            try? session.setCategory(.playback, options: [.mixWithOthers])
            try? session.setActive(true)
            player = try? AVAudioPlayer(data: Self.doubleBeep())
        }
        player?.currentTime = 0
        player?.play()
        haptics.notificationOccurred(.warning)
    }

    /// A WAV of two beeps, made the way the kooktimer page makes them with Web Audio.
    private static func doubleBeep() -> Data {
        let rate = 44_100
        let samples: [Int16] = (0..<Int(Double(rate) * 0.42)).map { i in
            let t = Double(i) / Double(rate)
            let local = t < 0.22 ? t : t - 0.22
            guard local < 0.18 else { return 0 }
            let attack = min(1, local / 0.02)
            let decay = exp(-(max(0, local - 0.02)) * 30)
            return Int16(sin(2 * .pi * 880 * t) * 0.3 * attack * decay * Double(Int16.max))
        }
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        let byteCount = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36) + byteCount)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16)); append(UInt16(1)); append(UInt16(1))
        append(UInt32(rate)); append(UInt32(rate * 2)); append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(byteCount)
        for s in samples { append(s) }
        return data
    }
}
