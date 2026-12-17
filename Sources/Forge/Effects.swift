import Foundation

/// Every knock, jingle and squeak in the game.
public enum Effect: Hashable, Sendable {
    case button, select, error, tick, claim, gong, start
    case buy, install, pickup, sell, mail, trouble
    case trade(Int), bid, deal
    case grummle, caught, harvest(Int), stalled
    case good, bad, fanfare, sadTrombone, contract, star(Int)
    case rocket, thud, rumble, pop, step
    case babble(Int)

    public func render() -> Sound {
        func make(_ seconds: Float, level: Float = 0.8, size: Float = 1, _ draw: (inout Tape) -> Void) -> Sound {
            var t = Tape(seconds: seconds); draw(&t)
            var s = t.develop(size: size); s.finish(level: level, drive: 1.1); return s
        }
        func run(_ t: inout Tape, _ who: Instrument, _ notes: [Float], step: Float, gain: Float = 0.5, length: Float = 0.12, room: Float = 0.3) {
            for (i, n) in notes.enumerated() { t.play(who, at: Float(i) * step, midi: n, length: length, gain: gain, pan: Float(i % 3 - 1) * 0.2, room: room) }
        }
        switch self {
        case .button: return make(0.25, level: 0.35) { $0.play(.marimba, at: 0, midi: 79, length: 0.05, gain: 0.5) }
        case .select: return make(0.5, level: 0.45) { run(&$0, .marimba, [72, 79], step: 0.06) }
        case .error: return make(0.4, level: 0.45) { run(&$0, .clarinet, [52, 47], step: 0.11, length: 0.09, room: 0.1) }
        case .tick: return make(0.12, level: 0.30) { $0.play(.conga, at: 0, midi: 84, gain: 0.5, room: 0.05) }
        case .claim: return make(0.9, level: 0.75) { $0.play(.kick, at: 0, gain: 0.8); run(&$0, .glock, [79, 84, 88], step: 0.055, gain: 0.35) }
        case .gong: return make(1.8, level: 0.6, size: 1.3) { t in for (m, g) in [(Float(48), Float(0.5)), (55.3, 0.3), (63.7, 0.25), (70.2, 0.2)] { t.play(.glock, at: 0, midi: m, length: 1, gain: g, room: 0.7) } }
        case .start: return make(0.9, level: 0.6) { run(&$0, .uke, [67, 71, 74, 79], step: 0.07, length: 0.4) }
        case .buy: return make(0.8, level: 0.6) { $0.play(.clap, at: 0, gain: 0.3); run(&$0, .glock, [88, 93], step: 0.07, gain: 0.4) }
        case .install: return make(0.9, level: 0.75) { $0.play(.kick, at: 0, gain: 0.7); $0.play(.conga, at: 0.09, midi: 62, gain: 0.4); run(&$0, .marimba, [72, 76, 79, 84], step: 0.055, gain: 0.4) }
        case .pickup: return make(0.4, level: 0.5) { run(&$0, .marimba, [79, 74], step: 0.07) }
        case .sell: return make(0.7, level: 0.55) { run(&$0, .glock, [93, 88, 81], step: 0.06, gain: 0.4) }
        case .mail: return make(0.9, level: 0.55) { run(&$0, .glock, [76, 81, 85, 88], step: 0.08, gain: 0.35) }
        case .trouble: return make(0.9, level: 0.5) { run(&$0, .clarinet, [64, 63, 62, 57], step: 0.12, length: 0.1) }
        case .trade(let streak): // climbs with every unit in a row
            let ladder: [Float] = [72, 74, 76, 79, 81, 84, 86, 88, 91, 93, 96, 98]
            let n = ladder[min(ladder.count - 1, max(0, streak - 1))]
            return make(0.7, level: 0.6) { $0.play(.glock, at: 0, midi: n, gain: 0.45); $0.play(.marimba, at: 0, midi: n - 12, gain: 0.4); $0.play(.glock, at: 0.05, midi: n + 7, gain: 0.25) }
        case .bid: return make(0.2, level: 0.28) { $0.play(.uke, at: 0, midi: 74, length: 0.05, gain: 0.5) }
        case .deal: return make(1.1, level: 0.7) { $0.play(.clap, at: 0, gain: 0.5); run(&$0, .brass, [67, 72, 76], step: 0.10, length: 0.16) }
        case .grummle: return make(0.6, level: 0.5) { run(&$0, .clarinet, [50, 57, 53, 60], step: 0.07, length: 0.05) }
        case .caught: return make(1.4, level: 0.75) { run(&$0, .brass, [67, 67, 72, 76, 79], step: 0.09, length: 0.12); $0.play(.crash, at: 0.36, gain: 0.2) }
        case .harvest(let i): return make(0.45, level: 0.5) { $0.play(.marimba, at: 0, midi: 67 + [0, 2, 4, 7, 9, 12, 14, 16][i % 8], gain: 0.5); $0.play(.conga, at: 0, midi: 72, gain: 0.2) }
        case .stalled: return make(0.6, level: 0.45) { run(&$0, .accordion, [55, 50], step: 0.14, length: 0.12) }
        case .good: return make(1.3, level: 0.65) { run(&$0, .flute, [72, 76, 79, 84], step: 0.11, length: 0.14); run(&$0, .glock, [84, 88, 91, 96], step: 0.11, gain: 0.25) }
        case .bad: return make(1.6, level: 0.7) { $0.play(.tom, at: 0, midi: 40, gain: 0.7); $0.play(.tom, at: 0.18, midi: 36, gain: 0.7); run(&$0, .brass, [54, 53, 52], step: 0.22, length: 0.24) }
        case .fanfare: return make(2.4, level: 0.8) { t in
            for (time, notes, length) in [(Float(0), [Float(60), 64, 67], Float(0.12)), (0.16, [60, 64, 67], 0.12), (0.32, [65, 69, 72], 0.28), (0.66, [67, 72, 76], 0.9)] { for (i, n) in notes.enumerated() { t.play(.brass, at: time, midi: n, length: length, gain: 0.33, pan: Float(i) * 0.4 - 0.4, room: 0.4) } }
            t.play(.crash, at: 0.66, gain: 0.3, room: 0.4); t.play(.kick, at: 0.66, gain: 0.6) }
        case .sadTrombone: return make(2.0, level: 0.6) { t in for (i, n) in [Float(58), 57, 56, 55].enumerated() { t.play(.brass, at: Float(i) * 0.32, midi: n, length: i == 3 ? 0.8 : 0.26, gain: 0.45, room: 0.4) } }
        case .contract: return make(1.6, level: 0.7) { run(&$0, .glock, [79, 83, 86, 91, 95], step: 0.07, gain: 0.35); run(&$0, .uke, [67, 71, 74, 79], step: 0.07, length: 0.5) }
        case .star(let i): return make(1.2, level: 0.6) { $0.play(.glock, at: 0, midi: 72 + Float([0, 4, 7, 12, 16][min(4, i)]), gain: 0.5, room: 0.6); $0.play(.crash, at: 0, gain: 0.10) }
        case .rocket:
            var s = Sound(seconds: 5); var low: Float = 0, deep: Float = 0, seed: UInt32 = 77
            for i in 0..<s.count {
                seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5
                let n = Float(seed) / Float(UInt32.max) * 2 - 1, t = Float(i) / Sound.rate
                low += (n - low) * 0.045; deep += (low - deep) * 0.08
                let g = min(1, t / 0.6) * min(1, max(0, (5 - t) / 1.2)), w = 0.8 + 0.2 * sinf(t * 31)
                s.left[i] = (low * 1.2 + deep * 4) * g * w; s.right[i] = (low * 1.1 + deep * 4.2) * g * w
            }
            s.finish(level: 0.6); return s
        case .thud: return make(1.0, level: 0.85, size: 1.3) { $0.play(.kick, at: 0, gain: 1, room: 0.5); $0.play(.tom, at: 0.02, midi: 33, gain: 0.8, room: 0.4); $0.play(.snare, at: 0, gain: 0.2) }
        case .rumble: return make(2.5, level: 0.6, size: 1.4) { t in for i in 0..<16 { t.play(.tom, at: Float(i) * 0.11, midi: 30 + Float(i % 3), gain: 0.2 + 0.5 * sinf(Float(i) / 16 * .pi), room: 0.3) } }
        case .pop: return make(0.2, level: 0.4) { $0.play(.conga, at: 0, midi: 79, gain: 0.5, room: 0.15) }
        case .step: return make(0.10, level: 0.10) { $0.play(.brush, at: 0, gain: 0.4, room: 0.02) }
        case .babble(let who): // a few happy syllables, one voice per species
            let voices: [(Instrument, Float, Float)] = [(.brass, 43, 0.17), (.flute, 81, 0.10), (.clarinet, 48, 0.12), (.accordion, 67, 0.13), (.musicBox, 72, 0.08), (.flute, 74, 0.13), (.marimba, 70, 0.09), (.clarinet, 66, 0.10), (.glock, 78, 0.07)]
            let (tool, base, pace) = voices[who % voices.count]
            return make(0.9, level: 0.5) { t in
                for (i, n) in [Float(0), 4, 2, 7, 5].enumerated() where i < 5 - who % 2 { t.play(tool, at: Float(i) * pace, midi: base + n + Float((who * 3 + i * 5) % 4), length: pace * 0.65, gain: 0.5, pan: Float(i % 2) * 0.2 - 0.1, room: 0.15) }
            }
        }
    }
}
