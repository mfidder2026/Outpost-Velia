import AVFoundation

/// Tiny synthesized sound effects — generated as PCM/WAV at runtime,
/// so the project ships zero audio assets. Chiptune-ish on purpose.
enum SoundFX {
    private static var players: [String: AVAudioPlayer] = [:]

    static func play(_ name: String) {
        if players[name] == nil {
            players[name] = makePlayer(name)
        }
        players[name]?.play()
    }

    // MARK: Sounds

    private static func makePlayer(_ name: String) -> AVAudioPlayer? {
        guard let data = wavData(name: name) else { return nil }
        let player = try? AVAudioPlayer(data: data)
        player?.volume = 0.45
        player?.prepareToPlay()
        return player
    }

    private static func wavData(name: String) -> Data? {
        var samples: [Float] = []
        switch name {
        case "thud":     // land claimed / ship landing
            samples = tone(95, 0.14, decay: 2.5) + tone(70, 0.10, decay: 3)
        case "blip":     // bids / phase opens
            samples = tone(660, 0.06, type: .square)
        case "chime":    // trade / ledger
            samples = tone(880, 0.08) + tone(1320, 0.10)
        case "alarm":    // global event
            samples = sweep(520, 180, 0.45, type: .saw)
        case "coin":     // saloon / grummle bounty
            samples = tone(1568, 0.05) + tone(2093, 0.14)
        case "fanfare":  // victory
            samples = tone(523, 0.11) + tone(659, 0.11) + tone(784, 0.11) + tone(1047, 0.30)
        case "dirge":    // colony perished
            samples = sweep(220, 90, 0.9, type: .sine)
        case "whoosh":   // ship descent
            samples = sweep(300, 55, 1.3, type: .saw) + sweep(900, 200, 1.1, type: .sine)
        case "hatch":    // ship door opens
            samples = tone(440, 0.05, type: .square) + tone(660, 0.06, type: .square)
                + tone(880, 0.09, type: .square)
        case "chatter":  // alien blabber: a few random blips
            var seed = UInt64(Date().timeIntervalSinceReferenceDate * 1000)
            func blub() -> UInt64 {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return seed ^ (seed >> 33)
            }
            for _ in 0..<5 {
                let freq = 300 + Double(blub() % 600)
                let dur = 0.04 + Double(blub() % 40) / 1000
                samples += tone(freq, dur, type: .square)
                samples += [Float](repeating: 0, count: Int(44100 * 0.03))
            }
        default:
            return nil
        }
        return makeWav(samples)
    }

    // MARK: Synthesis

    private enum WaveType { case sine, square, saw }

    private static func tone(_ frequency: Double, _ duration: Double,
                             decay: Double = 0, type: WaveType = .sine,
                             rate: Double = 44100) -> [Float] {
        let count = Int(rate * duration)
        return (0..<count).map { i in
            let t = Double(i) / rate
            let envelope = decay > 0 ? exp(-decay * t / duration) : 1.0
            let phase = 2 * Double.pi * frequency * t
            let value: Double
            switch type {
            case .sine: value = sin(phase)
            case .square: value = sin(phase) > 0 ? 0.7 : -0.7
            case .saw: value = 2 * (frequency * t - floor(frequency * t + 0.5))
            }
            return Float(value * envelope * 0.8)
        }
    }

    private static func sweep(_ from: Double, _ to: Double, _ duration: Double,
                              type: WaveType = .sine, rate: Double = 44100) -> [Float] {
        let count = Int(rate * duration)
        return (0..<count).map { i in
            let progress = Double(i) / Double(count)
            let frequency = from + (to - from) * progress
            let t = Double(i) / rate
            let envelope = 1 - progress * 0.6
            let value: Double
            switch type {
            case .sine: value = sin(2 * Double.pi * frequency * t)
            case .square: value = sin(2 * Double.pi * frequency * t) > 0 ? 0.6 : -0.6
            case .saw: value = 2 * (frequency * t - floor(frequency * t + 0.5))
            }
            return Float(value * envelope * 0.7)
        }
    }

    static func makeWav(_ samples: [Float], rate: Double = 44100) -> Data {
        var data = Data()
        let pcm = samples.map { Int16(max(-1, min(1, Double($0))) * 32767) }

        func append(_ value: UInt32) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        func append16(_ value: UInt16) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }

        append(0x4646_4945)                          // "RIFF"
        append(UInt32(36 + pcm.count * 2))
        append(0x4556_4157)                          // "WAVE"
        append(0x2074_6d66)                          // "fmt "
        append(16)                                   // fmt chunk size
        append16(1)                                  // PCM
        append16(1)                                  // mono
        append(UInt32(rate))
        append(UInt32(rate * 2))
        append16(2)
        append16(16)
        append(0x6174_6164)                          // "data"
        append(UInt32(pcm.count * 2))
        for sample in pcm {
            append16(UInt16(bitPattern: sample))
        }
        return data
    }
}