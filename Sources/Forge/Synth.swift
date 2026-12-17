import Foundation

/// Stereo audio, made from nothing but arithmetic.
public struct Sound: Sendable {
    public static let rate: Float = 44_100
    public var left: [Float]
    public var right: [Float]
    public init(seconds: Float) {
        let n = max(1, Int(seconds * Self.rate))
        left = [Float](repeating: 0, count: n); right = left
    }
    public var count: Int { left.count }
    public var peak: Float { max(left.reduce(0) { max($0, abs($1)) }, right.reduce(0) { max($0, abs($1)) }) }
    public var loudness: Float { // RMS
        let sum = left.reduce(Float(0)) { $0 + $1 * $1 } + right.reduce(Float(0)) { $0 + $1 * $1 }
        return (sum / Float(2 * count)).squareRoot()
    }
    public mutating func scale(_ g: Float) { for i in left.indices { left[i] *= g; right[i] *= g } }
    /// Gentle saturation, then exactly `level` at the loudest point.
    public mutating func finish(level: Float = 0.89, drive: Float = 1.2) {
        let p = max(1e-6, peak)
        for i in left.indices { left[i] = tanhf(left[i] / p * drive); right[i] = tanhf(right[i] / p * drive) }
        scale(level / max(1e-6, peak))
    }
}

public enum Instrument: Sendable {
    case marimba, uke, flute, glock, pad, bass, upright, accordion, clarinet, brass, musicBox, choir
    case kick, snare, brush, hat, shaker, clap, conga, tom, crash
}

/// A tape to play notes onto, with a shared room to ring in.
public struct Tape {
    var dry: Sound
    var wet: [Float]
    private var dice: UInt32 = 0x9E37_79B9

    public init(seconds: Float) { dry = Sound(seconds: seconds); wet = [Float](repeating: 0, count: dry.count) }

    private mutating func noise() -> Float {
        dice ^= dice << 13; dice ^= dice >> 17; dice ^= dice << 5
        return Float(dice) / Float(UInt32.max) * 2 - 1
    }

    public static func pitch(_ midi: Float) -> Float { 440 * powf(2, (midi - 69) / 12) }

    public mutating func play(_ kind: Instrument, at start: Float, midi: Float = 60, length: Float = 0.3,
                              gain: Float = 0.5, pan: Float = 0, room: Float = 0.2) {
        let rate = Sound.rate
        let first = Int(start * rate)
        guard first < dry.count, first >= 0 else { return }
        let f = Self.pitch(midi)
        let tail: Float = switch kind {
        case .pad, .choir: 0.9; case .glock, .musicBox: 1.6; case .uke: 0.9; case .marimba: 0.7; case .crash: 1.8
        case .flute, .clarinet, .brass, .accordion: 0.14; case .bass, .upright: 0.12; default: 0.35 }
        let total = min(dry.count - first, Int((length + tail) * rate))
        let gl = gain * sqrtf(0.5 * (1 - pan)), gr = gain * sqrtf(0.5 * (1 + pan))
        let dt = 1 / rate

        @inline(__always) func put(_ me: inout Tape, _ i: Int, _ v: Float) {
            me.dry.left[first + i] += v * gl; me.dry.right[first + i] += v * gr; me.wet[first + i] += v * gain * room
        }
        func hold(_ t: Float, attack: Float, release: Float) -> Float {
            let a = min(1, t / attack)
            return t < length ? a : a * max(0, 1 - (t - length) / release)
        }

        switch kind {
        case .marimba:
            for i in 0..<total {
                let t = Float(i) * dt
                let v = sinf(2 * .pi * f * t) * expf(-t * 7) + 0.35 * sinf(2 * .pi * f * 3.93 * t) * expf(-t * 22) + 0.12 * sinf(2 * .pi * f * 9.5 * t) * expf(-t * 60)
                put(&self, i, v * min(1, t / 0.002))
            }
        case .glock, .musicBox:
            let decay: Float = kind == .glock ? 3.2 : 4.5
            for i in 0..<total {
                let t = Float(i) * dt
                let v = sinf(2 * .pi * f * t) * expf(-t * decay) + 0.45 * sinf(2 * .pi * f * 2.76 * t) * expf(-t * decay * 2.2) + 0.2 * sinf(2 * .pi * f * 5.4 * t) * expf(-t * 16)
                put(&self, i, v * 0.7 * min(1, t / 0.001))
            }
        case .uke, .upright:
            // Plucked string.
            // The averaging filter adds half a sample; an allpass tunes the rest.
            let wanted = rate / f - 0.5, period = max(8, Int(wanted - 0.2)), damp: Float = kind == .uke ? 0.4965 : 0.4985
            let rest = wanted - Float(period), tune = (1 - rest) / (1 + rest)
            var x1: Float = 0, y1: Float = 0
            var line = [Float](repeating: 0, count: period), low: Float = 0
            for k in 0..<period { let n = noise(); low += (n - low) * (kind == .uke ? 0.55 : 0.16); line[k] = low }
            var at = 0, smooth: Float = 0
            for i in 0..<total {
                let next = (at + 1) % period
                let v = line[at]
                let x = (line[at] + line[next]) * damp, y = tune * x + x1 - tune * y1
                x1 = x; y1 = y
                line[at] = y
                at = next
                let t = Float(i) * dt
                let off: Float = t > length ? expf(-(t - length) * 18) : 1
                smooth += (v - smooth) * 0.7
                put(&self, i, (kind == .upright ? v * 2.2 + 0.5 * sinf(2 * .pi * f * t) * expf(-t * 3) : smooth * 1.3) * off)
            }
        case .flute:
            var breath: Float = 0
            for i in 0..<total {
                let t = Float(i) * dt
                let vib = 1 + 0.0045 * sinf(2 * .pi * 5.2 * t) * min(1, t * 2.5)
                let w = 2 * Float.pi * f * t * 1 + (vib - 1) * 60
                breath += (noise() - breath) * 0.25
                let v = sinf(w) + 0.22 * sinf(2 * w) + 0.07 * sinf(3 * w) + breath * 0.10
                put(&self, i, v * 0.62 * hold(t, attack: 0.05, release: 0.12))
            }
        case .clarinet:
            for i in 0..<total {
                let t = Float(i) * dt, w = 2 * Float.pi * f * t + 0.25 * sinf(2 * .pi * 5 * t) * min(1, t * 2)
                let v = sinf(w) + 0.42 * sinf(3 * w) + 0.20 * sinf(5 * w) + 0.08 * sinf(7 * w)
                put(&self, i, v * 0.48 * hold(t, attack: 0.025, release: 0.07))
            }
        case .accordion, .pad, .brass, .choir:
            let spread: [Float] = kind == .accordion ? [0, 0.14] : kind == .brass ? [0, 0.07] : [-0.09, 0, 0.1]
            var phase = spread.map { _ in (noise() + 1) / 2 }
            let step = spread.map { Self.pitch(midi + $0) * dt }
            var a: Float = 0, b: Float = 0
            let attack: Float = kind == .pad ? 0.30 : kind == .choir ? 0.22 : kind == .brass ? 0.04 : 0.02
            let release: Float = kind == .pad || kind == .choir ? 0.85 : 0.1
            for i in 0..<total {
                let t = Float(i) * dt
                var v: Float = 0
                for k in phase.indices { phase[k] += step[k]; if phase[k] >= 1 { phase[k] -= 1 }; v += phase[k] * 2 - 1 }
                v /= Float(phase.count)
                let open: Float = switch kind {
                case .brass: 900 + 2600 * min(1, t / 0.07) * expf(-t * 1.5); case .pad: 900 + 350 * sinf(t * 0.8)
                case .choir: 700 + 250 * sinf(2 * .pi * 4.6 * t) * 0.3; default: 2300 }
                let k = min(0.9, 2 * .pi * open * dt)
                a += (v - a) * k; b += (a - b) * k
                put(&self, i, b * (kind == .brass ? 1.1 : 0.95) * hold(t, attack: attack, release: release))
            }
        case .bass:
            for i in 0..<total {
                let t = Float(i) * dt, w = 2 * Float.pi * f * t
                let v = sinf(w) + 0.35 * sinf(2 * w) * expf(-t * 6) + 0.15 * sinf(3 * w) * expf(-t * 12)
                put(&self, i, tanhf(v * 1.3) * 0.8 * hold(t, attack: 0.006, release: 0.08) * expf(-t * 1.2))
            }
        case .kick:
            for i in 0..<total { let t = Float(i) * dt; put(&self, i, sinf(2 * .pi * (48 * t + 3.2 * (1 - expf(-t * 38)))) * expf(-t * 11)) }
        case .tom, .conga:
            let base: Float = kind == .tom ? f : f * 1.0
            for i in 0..<total { let t = Float(i) * dt; put(&self, i, sinf(2 * .pi * (base * t + 1.1 * (1 - expf(-t * 30)))) * expf(-t * (kind == .tom ? 8 : 15)) + noise() * 0.12 * expf(-t * 90)) }
        case .snare, .brush, .clap:
            var low: Float = 0
            for i in 0..<total {
                let t = Float(i) * dt, n = noise()
                low += (n - low) * 0.30
                let high = n - low
                let v: Float
                switch kind {
                case .snare: v = high * expf(-t * 18) * 0.7 + sinf(2 * .pi * 185 * t) * expf(-t * 26) * 0.6
                case .brush: v = high * 0.5 * min(1, t / 0.012) * expf(-t * 22)
                default:
                    let burst = expf(-fmodf(t, 0.011) * 190) * (t < 0.033 ? 1 : 0) + (t >= 0.033 ? expf(-(t - 0.033) * 22) : 0)
                    v = low * 1.6 * burst
                }
                put(&self, i, v)
            }
        case .hat, .shaker, .crash:
            var low: Float = 0
            let decay: Float = kind == .hat ? 55 : kind == .shaker ? 34 : 2.6
            for i in 0..<total {
                let t = Float(i) * dt, n = noise()
                low += (n - low) * 0.62
                put(&self, i, (n - low) * expf(-t * decay) * (kind == .shaker ? min(1, t / 0.018) : 1) * 0.6)
            }
        }
    }

    /// Mixes in the room. `loop`: lets the tail ring on over the beginning,
    /// so the music repeats without a seam.
    public func develop(loop: Float? = nil, size: Float = 1) -> Sound {
        var out = dry
        var left = [Float](repeating: 0, count: out.count), right = left
        func comb(_ input: [Float], _ ms: Float, _ feedback: Float, _ out: inout [Float]) {
            let n = max(1, Int(ms * size * Sound.rate / 1000))
            var line = [Float](repeating: 0, count: n), at = 0, low: Float = 0
            for i in input.indices { let v = line[at]; low += (v - low) * 0.55; line[at] = input[i] + low * feedback; at += 1; if at == n { at = 0 }; out[i] += v }
        }
        func allpass(_ x: inout [Float], _ ms: Float) {
            let n = max(1, Int(ms * Sound.rate / 1000))
            var line = [Float](repeating: 0, count: n), at = 0
            for i in x.indices { let d = line[at], v = x[i] + d * 0.5; line[at] = v; x[i] = d - v * 0.5; at += 1; if at == n { at = 0 } }
        }
        for ms in [Float(29.7), 37.1, 41.1, 43.7] { comb(wet, ms, 0.80, &left) }
        for ms in [Float(30.9), 36.3, 42.3, 45.1] { comb(wet, ms, 0.80, &right) }
        allpass(&left, 5.0); allpass(&left, 1.7); allpass(&right, 5.3); allpass(&right, 1.9)
        for i in out.left.indices { out.left[i] += left[i] * 0.34; out.right[i] += right[i] * 0.34 }
        if let loop {
            let n = min(out.count, Int(loop * Sound.rate))
            for i in n..<out.count where i - n < n { out.left[i - n] += out.left[i]; out.right[i - n] += out.right[i] }
            out.left.removeLast(out.count - n); out.right.removeLast(out.right.count - n)
        }
        return out
    }
}
