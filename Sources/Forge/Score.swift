import Foundation

/// The music of Velia. One small tune, the Hum, returns in every piece.
///
/// Melodies are written as `degree/length`, in steps of the scale (8 is the
/// octave, 0 is a rest, # raises a note) and in eighth notes.
public enum Score: String, CaseIterable, Sendable {
    case title, day, market, harvest, night, finale

    public var beatsPerMinute: Float {
        switch self { case .title: 88; case .day: 112; case .market: 132; case .harvest: 120; case .night: 72; case .finale: 104 }
    }

    private static let major: [Float] = [0, 2, 4, 5, 7, 9, 11], minor: [Float] = [0, 2, 3, 5, 7, 8, 10]

    /// The Hum.
    private static let hum = "5/2 8/2 9/1 10/2 9/1 | 8/2 6/1 5/5 | 6/2 8/2 9/1 11/2 10/1 | 9/6 0/2"
    private static let humAnswer = "5/2 8/2 9/1 10/2 12/1 | 13/2 12/1 10/5 | 11/2 10/2 9/1 8/2 7/1 | 8/6 0/2"

    private struct Player {
        var tape: Tape
        let eighth: Float, root: Float, scale: [Float], swing: Float

        func pitch(_ degree: Int, octave: Int = 0) -> Float {
            let d = degree - 1, n = scale.count
            let o = Int((Float(d) / Float(n)).rounded(.down))
            return root + Float(12 * (o + octave)) + scale[d - o * n]
        }
        func time(_ e: Float) -> Float {
            let whole = e.rounded(.down)
            let late: Float = Int(whole) % 2 == 1 ? swing : 0
            return (e + late) * eighth
        }
        mutating func sing(_ text: String, _ who: Instrument, from bar: Int, octave: Int = 0, gain: Float, pan: Float = 0, room: Float = 0.3, short: Float = 0.92) {
            var e = Float(bar * 8)
            for token in text.split(separator: " ") where token != "|" {
                let parts = token.split(separator: "/")
                let sharp = parts[0].hasSuffix("#")
                let degree = Int(parts[0].filter { $0 != "#" })!, length = Float(parts[1])!
                if degree != 0 {
                    let accent: Float = Int(e) % 8 == 0 ? 1.08 : 0.96
                    tape.play(who, at: time(e), midi: pitch(degree, octave: octave) + (sharp ? 1 : 0), length: length * eighth * short, gain: gain * accent, pan: pan, room: room)
                }
                e += length
            }
        }
        mutating func chord(_ degree: Int, _ who: Instrument, at e: Float, length: Float, gain: Float, octave: Int = 0, spread: Float = 0.3, room: Float = 0.3, notes: [Int] = [0, 2, 4], strum: Float = 0) {
            for (i, n) in notes.enumerated() {
                tape.play(who, at: time(e) + Float(i) * strum, midi: pitch(degree + n, octave: octave), length: length * eighth, gain: gain,
                          pan: notes.count > 1 ? (Float(i) / Float(notes.count - 1) * 2 - 1) * spread : 0, room: room)
            }
        }
        mutating func hit(_ who: Instrument, _ pattern: String, bar: Int, gain: Float, midi: Float = 50, pan: Float = 0, room: Float = 0.08) {
            // One character per eighth: x loud, o soft, anything else silent.
            for (i, c) in pattern.enumerated() where c == "x" || c == "o" {
                tape.play(who, at: time(Float(bar * 8) + Float(i) * 8 / Float(pattern.count)), midi: midi, length: 0.05, gain: c == "x" ? gain : gain * 0.5, pan: pan, room: room)
            }
        }
    }

    /// Bars in the piece.
    var bars: Int { switch self { case .title: 24; case .day: 32; case .market: 24; case .harvest: 16; case .night: 16; case .finale: 24 } }
    public var seconds: Float { Float(bars) * 8 * 30 / beatsPerMinute }

    public func render() -> Sound {
        let eighth = 30 / beatsPerMinute
        let (root, scale, swing): (Float, [Float], Float) = switch self {
        case .title: (62, Self.major, 0.10); case .day: (67, Self.major, 0.16); case .market: (57, Self.minor, 0.20)
        case .harvest: (65, Self.major, 0.14); case .night: (62, Self.major, 0); case .finale: (60, Self.major, 0.06)
        }
        var p = Player(tape: Tape(seconds: seconds + 3.5), eighth: eighth, root: root, scale: scale, swing: swing)
        switch self {
        case .title: title(&p)
        case .day: day(&p)
        case .market: market(&p)
        case .harvest: harvest(&p)
        case .night: night(&p)
        case .finale: finale(&p)
        }
        var out = p.tape.develop(loop: seconds, size: self == .night || self == .title ? 1.35 : 1)
        out.finish(level: 0.85, drive: 1.35)
        return out
    }

    private func title(_ p: inout Player) {
        let chords = [1, 6, 4, 5, 1, 6, 5, 1, 1, 3, 4, 5, 6, 4, 5, 5, 1, 6, 4, 5, 4, 5, 1, 1]
        for (bar, c) in chords.enumerated() {
            let e = Float(bar * 8)
            p.chord(c, .pad, at: e, length: 7.6, gain: 0.15, octave: -1, spread: 0.7, room: 0.5)
            p.tape.play(.bass, at: p.time(e), midi: p.pitch(c, octave: -2), length: eighth(p) * 3.2, gain: 0.42)
            p.tape.play(.bass, at: p.time(e + 5), midi: p.pitch(c + 4, octave: -3), length: eighth(p) * 1.5, gain: 0.30)
            for (i, n) in [0, 2, 4, 7, 4, 2, 4, 2].enumerated() { p.tape.play(.uke, at: p.time(e + Float(i)), midi: p.pitch(c + n), length: 0.5, gain: 0.20, pan: i % 2 == 0 ? -0.4 : 0.4, room: 0.3) }
            if bar >= 4 { p.hit(.shaker, "o.xo.oxo", bar: bar, gain: 0.10, pan: 0.5); p.hit(.kick, "x....x..", bar: bar, gain: 0.30) }
            if bar >= 8 { p.hit(.clap, "....x...", bar: bar, gain: 0.16, pan: -0.2, room: 0.4) }
        }
        p.sing(Self.hum, .glock, from: 0, octave: 1, gain: 0.17, pan: 0.15, room: 0.6)
        p.sing(Self.humAnswer, .flute, from: 4, gain: 0.26, pan: -0.1, room: 0.5)
        p.sing("10/3 9/1 8/2 10/2 | 7/3 8/1 9/4 | 8/3 6/1 8/2 11/2 | 9/6 0/2 | 10/3 9/1 8/2 13/2 | 11/3 10/1 8/4 | 9/2 7/2 9/2 11/2 | 12/6 0/2", .flute, from: 8, gain: 0.26, room: 0.5)
        p.sing("0/4 5/2 8/2 | 0/4 5/2 7/2 | 0/4 6/2 8/2 | 0/4 7/2 9/2", .marimba, from: 8, gain: 0.22, pan: 0.4)
        p.sing(Self.hum, .flute, from: 16, gain: 0.27, pan: -0.1, room: 0.5)
        p.sing(Self.hum, .glock, from: 16, octave: 1, gain: 0.12, pan: 0.3, room: 0.6)
        p.sing("11/2 10/2 9/1 8/2 6/1 | 7/2 9/2 11/1 9/2 7/1 | 8/8 | 0/8", .flute, from: 20, gain: 0.27, pan: -0.1, room: 0.5)
    }
    private func eighth(_ p: Player) -> Float { p.eighth }

    private func day(_ p: inout Player) {
        let a = [1, 4, 1, 5, 1, 4, 5, 1], b = [6, 4, 1, 5, 6, 4, 5, 5]
        for (bar, c) in (a + a + b + a).enumerated() {
            let e = Float(bar * 8)
            for (i, n) in [0, 4, 0, 4].enumerated() { p.tape.play(.bass, at: p.time(e + Float(i * 2)), midi: p.pitch(n == 0 ? c : c + 4, octave: n == 0 ? -2 : -3), length: p.eighth * 1.3, gain: 0.30) }
            for i in [1, 3, 5, 7] { p.chord(c, .uke, at: e + Float(i), length: 0.7, gain: 0.17, spread: 0.45, notes: [0, 2, 4, 7], strum: 0.010) }
            p.hit(.kick, "x...x...", bar: bar, gain: 0.34)
            p.hit(.clap, bar % 4 == 3 ? "..x...xo" : "..x...x.", bar: bar, gain: 0.17, pan: 0.1, room: 0.25)
            p.hit(.shaker, "oxoxoxox", bar: bar, gain: 0.09, pan: -0.5)
            if bar >= 8 { p.hit(.conga, "x..o.xo.", bar: bar, gain: 0.16, midi: 55, pan: 0.5) }
            if bar >= 16 && bar < 24 { p.chord(c, .pad, at: e, length: 7.6, gain: 0.09, octave: -1, spread: 0.7) }
        }
        let tune = "5/1 5/1 8/1 5/1 10/2 9/1 8/1 | 6/2 8/1 6/1 4/2 0/2 | 5/1 5/1 8/1 9/1 10/2 12/2 | 9/4 0/4 | 5/1 5/1 8/1 5/1 10/2 9/1 8/1 | 6/1 8/1 11/1 10/1 8/2 6/2 | 7/2 9/1 7/1 5/2 7/2 | 8/4 0/4"
        p.sing(tune, .marimba, from: 0, gain: 0.34, pan: -0.15)
        p.sing(tune, .marimba, from: 8, gain: 0.28, pan: -0.15)
        p.sing("0/4 12/1 10/1 8/2 | 0/4 13/1 11/1 8/2 | 0/4 12/1 10/1 8/2 | 0/2 9/1 11/1 12/4 | 0/4 12/1 10/1 8/2 | 0/4 13/1 11/1 8/2 | 0/8 | 0/2 12/1 14/1 15/4", .flute, from: 8, gain: 0.19, pan: 0.3)
        // The Hum wanders through the middle.
        p.sing("13/2 12/2 10/1 8/2 10/1 | 11/2 10/1 8/5 | 10/2 12/2 10/1 8/2 5/1 | 9/6 0/2 | 13/2 12/2 10/1 8/2 10/1 | 11/2 13/1 11/5 | 9/2 11/2 9/1 7/2 5/1 | 7/4 9/2 11/2", .flute, from: 16, gain: 0.24, room: 0.4)
        p.sing("8/1 10/1 13/1 10/1 8/1 10/1 13/1 10/1 | 8/1 11/1 13/1 11/1 8/1 11/1 13/1 11/1 | 8/1 10/1 12/1 10/1 8/1 10/1 12/1 10/1 | 7/1 9/1 12/1 9/1 7/1 9/1 12/1 9/1", .glock, from: 16, gain: 0.07, pan: 0.5)
        p.sing(tune, .marimba, from: 24, gain: 0.34, pan: -0.15)
        p.sing(tune, .glock, from: 24, octave: 1, gain: 0.07, pan: 0.35)
    }

    private func market(_ p: inout Player) {
        // A cheeky bazaar shuffle in a minor key.
        let a = [1, 1, 4, 1, 6, 4, 5, 1], b = [4, 7, 3, 6, 4, 1, 5, 5]
        for (bar, c) in (a + b + a).enumerated() {
            let e = Float(bar * 8)
            for (i, n) in [0, 2, 4, 2].enumerated() { p.tape.play(.upright, at: p.time(e + Float(i * 2)), midi: p.pitch(c + n, octave: -1) - (c == 5 && n == 2 ? -1 : 0), length: p.eighth * 1.5, gain: 0.42) }
            for i in [1, 3, 5, 7] {
                for (k, n) in [0, 2, 4].enumerated() {
                    // Dominant with a raised third, for the spice.
                    let lift: Float = c == 5 && n == 2 ? 1 : 0
                    p.tape.play(.accordion, at: p.time(e + Float(i)), midi: p.pitch(c + n) + lift, length: p.eighth * 0.45, gain: 0.12, pan: Float(k) * 0.3 - 0.3, room: 0.2)
                }
            }
            p.hit(.kick, "x...x...", bar: bar, gain: 0.30)
            p.hit(.brush, "..x...x.", bar: bar, gain: 0.34, pan: 0.1)
            p.hit(.hat, "xoxoxoxo", bar: bar, gain: 0.08, pan: -0.4)
            if bar % 4 == 3 { p.hit(.conga, "....xoxx", bar: bar, gain: 0.22, midi: 60, pan: 0.5) }
        }
        let tune = "8/1 7#/1 8/1 10/1 12/2 10/2 | 8/1 7#/1 8/1 10/1 8/4 | 11/1 10/1 11/1 13/1 11/2 8/2 | 10/1 9/1 8/1 7#/1 8/4 | 13/2 12/1 10/1 8/2 10/2 | 11/2 10/1 8/1 11/2 13/2 | 12/1 11/1 9/1 7#/1 5/2 7#/2 | 8/2 5/2 8/4"
        p.sing(tune, .clarinet, from: 0, gain: 0.26, pan: -0.15, short: 0.7)
        p.sing("11/3 13/1 15/4 | 14/3 12/1 9/4 | 10/3 12/1 14/4 | 13/2 12/2 10/4 | 11/1 11/1 13/1 11/1 15/2 13/2 | 12/1 12/1 10/1 12/1 8/4 | 9/2 11/2 12/2 14#/2 | 12/4 0/4", .accordion, from: 8, gain: 0.22, pan: 0.15, short: 0.85)
        p.sing("0/6 8/1 8/1 | 0/6 9/1 9/1 | 0/6 10/1 10/1 | 0/6 8/1 8/1", .marimba, from: 8, gain: 0.22, pan: -0.4)
        p.sing(tune, .clarinet, from: 16, gain: 0.24, pan: -0.15, short: 0.7)
        p.sing(tune, .marimba, from: 16, octave: 1, gain: 0.14, pan: 0.35, short: 0.7)
    }

    private func harvest(_ p: inout Player) {
        let chords = [1, 5, 4, 1, 4, 1, 5, 5, 1, 5, 4, 1, 4, 5, 1, 1]
        for (bar, c) in chords.enumerated() {
            let e = Float(bar * 8)
            for i in 0..<4 { p.tape.play(.bass, at: p.time(e + Float(i * 2)), midi: p.pitch(i % 2 == 0 ? c : c + 4, octave: i % 2 == 0 ? -2 : -3), length: p.eighth * 1.1, gain: 0.30) }
            for i in [1, 3, 5, 7] { p.chord(c, .uke, at: e + Float(i), length: 0.6, gain: 0.17, spread: 0.5, notes: [0, 2, 4, 7], strum: 0.008) }
            p.hit(.kick, "x...x.x.", bar: bar, gain: 0.34); p.hit(.clap, "..x...x.", bar: bar, gain: 0.22, room: 0.3)
            p.hit(.shaker, "xxxxxxxx", bar: bar, gain: 0.07, pan: 0.5)
        }
        p.sing("10/1 8/1 5/1 8/1 10/2 12/2 | 11/1 9/1 7/1 9/1 12/4 | 13/1 11/1 8/1 11/1 13/2 11/2 | 12/2 10/2 8/4 | 11/1 11/1 13/1 11/1 8/2 11/2 | 10/1 10/1 12/1 10/1 8/2 5/2 | 7/1 8/1 9/1 10/1 11/2 9/2 | 12/6 0/2", .accordion, from: 0, gain: 0.25, pan: -0.1, short: 0.8)
        p.sing("10/1 8/1 5/1 8/1 10/2 12/2 | 11/1 9/1 7/1 9/1 12/4 | 13/1 11/1 8/1 11/1 13/2 11/2 | 12/2 10/2 8/4 | 11/1 13/1 15/1 13/1 11/2 13/2 | 12/1 11/1 9/1 11/1 12/2 14/2 | 15/4 12/2 10/2 | 8/6 0/2", .flute, from: 8, gain: 0.24, pan: 0.1)
        p.sing("8/2 10/2 12/4 | 7/2 9/2 11/4 | 8/2 11/2 13/4 | 8/2 10/2 12/4", .marimba, from: 8, gain: 0.20, pan: 0.4)
    }

    private func night(_ p: inout Player) {
        let chords = [1, 6, 4, 1, 4, 6, 2, 5, 1, 3, 4, 1, 4, 5, 1, 1]
        for (bar, c) in chords.enumerated() {
            let e = Float(bar * 8)
            p.chord(c, .pad, at: e, length: 7.8, gain: 0.18, octave: -1, spread: 0.85, room: 0.7, notes: [0, 2, 4, 8])
            p.tape.play(.choir, at: p.time(e), midi: p.pitch(c, octave: -1), length: p.eighth * 7.5, gain: 0.16, pan: 0.2, room: 0.8)
            p.tape.play(.bass, at: p.time(e), midi: p.pitch(c, octave: -2), length: p.eighth * 5, gain: 0.28)
            for (i, n) in [0, 4, 8, 11].enumerated() { p.tape.play(.musicBox, at: p.time(e + Float(i * 2 + 1)), midi: p.pitch(c + n), length: 0.6, gain: 0.07, pan: Float(i) * 0.4 - 0.6, room: 0.8) }
        }
        p.sing(Self.hum, .musicBox, from: 0, octave: 1, gain: 0.22, room: 0.8)
        p.sing(Self.hum, .choir, from: 4, gain: 0.26, pan: -0.2, room: 0.8)
        p.sing(Self.humAnswer, .flute, from: 8, gain: 0.24, pan: 0.1, room: 0.8)
        p.sing("11/2 10/2 8/4 | 9/2 7/2 5/4 | 8/8 | 0/8", .musicBox, from: 12, octave: 1, gain: 0.20, room: 0.8)
    }

    private func finale(_ p: inout Player) {
        let chords = [1, 6, 4, 5, 1, 6, 5, 1, 6, 4, 1, 5, 6, 4, 5, 5, 1, 6, 4, 5, 4, 5, 1, 1]
        for (bar, c) in chords.enumerated() {
            let e = Float(bar * 8)
            p.chord(c, .pad, at: e, length: 7.7, gain: 0.12, octave: -1, spread: 0.8, room: 0.5)
            p.chord(c, .choir, at: e, length: 7.7, gain: 0.09, spread: 0.6, room: 0.6)
            for i in 0..<4 { p.tape.play(.bass, at: p.time(e + Float(i * 2)), midi: p.pitch(c, octave: -2), length: p.eighth * 1.6, gain: 0.36) }
            for (i, n) in [0, 2, 4, 7, 9, 7, 4, 2].enumerated() { p.tape.play(.uke, at: p.time(e + Float(i)), midi: p.pitch(c + n), length: 0.5, gain: 0.13, pan: i % 2 == 0 ? -0.5 : 0.5) }
            p.hit(.kick, "x..xx...", bar: bar, gain: 0.36); p.hit(.snare, "..x...x.", bar: bar, gain: 0.22, room: 0.3); p.hit(.hat, "oxoxoxox", bar: bar, gain: 0.07, pan: 0.4)
            if bar % 8 == 0 { p.tape.play(.crash, at: p.time(e), gain: 0.16, room: 0.4) }
            if bar % 4 == 3 { p.hit(.tom, "....xxxx", bar: bar, gain: 0.24, midi: 45, pan: -0.3) }
        }
        p.sing(Self.hum, .brass, from: 0, gain: 0.30, pan: -0.1, room: 0.4)
        p.sing(Self.humAnswer, .brass, from: 4, gain: 0.30, pan: -0.1, room: 0.4)
        p.sing("13/3 12/1 10/4 | 11/3 10/1 8/4 | 10/2 12/2 15/4 | 14/4 12/4 | 13/3 12/1 10/2 13/2 | 15/3 13/1 11/4 | 9/2 11/2 12/2 14/2 | 14/4 12/4", .flute, from: 8, gain: 0.26, room: 0.5)
        p.sing(Self.hum, .brass, from: 16, gain: 0.32, room: 0.4)
        p.sing(Self.hum, .glock, from: 16, octave: 1, gain: 0.12, pan: 0.3, room: 0.5)
        p.sing("11/2 10/2 9/1 8/2 6/1 | 7/2 9/2 11/1 12/2 14/1 | 15/8 | 0/8", .brass, from: 20, gain: 0.32, room: 0.4)
    }
}
