import AVFoundation

/// Original menu blips, synthesised at start-up (square waves with a decay envelope), so no
/// audio assets ship. Uses the `.ambient` category like the game: the silent switch mutes them.
@MainActor
final class UISounds {
    enum Cue: CaseIterable {
        case select, confirm, back
        /// (frequency Hz, duration s) steps played back to back.
        var notes: [(Double, Double)] {
            switch self {
            case .select: [(1320, 0.04)]
            case .confirm: [(660, 0.06), (990, 0.06), (1320, 0.09)]
            case .back: [(990, 0.05), (660, 0.08)]
            }
        }
    }

    static let shared = UISounds()

    private var players: [Cue: AVAudioPlayer] = [:]

    private init() {
        for cue in Cue.allCases {
            players[cue] = try? AVAudioPlayer(data: Self.wav(for: cue))
            players[cue]?.volume = 0.35
            players[cue]?.prepareToPlay()
        }
    }

    func play(_ cue: Cue, enabled: Bool) {
        guard enabled, let player = players[cue] else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        player.currentTime = 0
        player.play()
    }

    private static func wav(for cue: Cue) -> Data {
        let rate = 22_050.0
        var samples: [Int16] = []
        for (freq, duration) in cue.notes {
            let count = Int(rate * duration)
            for i in 0..<count {
                let phase = (Double(i) * freq / rate).truncatingRemainder(dividingBy: 1)
                let envelope = 1 - Double(i) / Double(count)
                samples.append(Int16((phase < 0.5 ? 1.0 : -1.0) * envelope * 0.5 * Double(Int16.max)))
            }
        }
        var data = Data()
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        let byteCount = UInt32(samples.count * 2)
        data.append(contentsOf: Array("RIFF".utf8)); put(36 + byteCount)
        data.append(contentsOf: Array("WAVEfmt ".utf8)); put(UInt32(16)); put(UInt16(1)); put(UInt16(1))
        put(UInt32(rate)); put(UInt32(rate) * 2); put(UInt16(2)); put(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); put(byteCount)
        samples.forEach { put($0) }
        return data
    }
}
