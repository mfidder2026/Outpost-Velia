import AVFoundation

/// Procedural chiptune music: two looping tracks synthesized at runtime
/// (pulse lead + oom-pah triangle bass + noise percussion), zero audio
/// assets. M toggles mute; phase changes switch tracks.
enum MusicTrack {
    case theme    // colony day: cheerful G-major loop
    case market   // trading floor: tense minor riff
}

enum MusicEngine {
    private static var players: [MusicTrack: AVAudioPlayer] = [:]
    private static var currentTrack: MusicTrack?
    private static var muted = false
    private static let sampleRate: Double = 44100

    // MARK: Public API

    static func play(_ track: MusicTrack) {
        if muted {
            currentTrack = track
            return
        }
        if currentTrack == track, let existing = players[track], existing.isPlaying {
            return
        }
        currentTrack = track
        for (other, player) in players where other != track {
            player.stop()
        }
        guard let player = player(for: track) else { return }
        player.currentTime = 0
        player.play()
    }

    static func stop() {
        currentTrack = nil
        for player in players.values { player.stop() }
    }

    static func setMuted(_ value: Bool) {
        muted = value
        if value {
            for player in players.values { player.stop() }
        } else if let track = currentTrack {
            play(track)
        }
    }

    // MARK: Players

    private static func player(for track: MusicTrack) -> AVAudioPlayer? {
        if let cached = players[track] { return cached }
        let data = renderWav(track)
        guard let player = try? AVAudioPlayer(data: data) else { return nil }
        player.numberOfLoops = -1
        player.volume = track == .theme ? 0.17 : 0.16
        player.prepareToPlay()
        players[track] = player
        return player
    }

    // MARK: Composition data

    private struct Note {
        var start: Double   // beats
        var dur: Double     // beats
        var midi: Int
        var vol: Float
    }

    private static func midiToFreq(_ midi: Int) -> Double {
        440 * pow(2, Double(midi - 69) / 12)
    }

    // MARK: Rendering

    private static func renderWav(_ track: MusicTrack) -> Data {
        let bpm = track == .theme ? 132.0 : 150.0
        let beatSeconds = 60 / bpm
        let bars = track == .theme ? 8 : 4
        let totalBeats = Double(bars * 4)
        let tailSamples = Int(0.3 * sampleRate)
        var samples = [Float](repeating: 0,
                              count: Int(totalBeats * beatSeconds * sampleRate) + tailSamples)

        // Chord progressions (midi triads), each chord lasts one bar.
        let themeProgression = [[55, 59, 62], [50, 54, 57], [52, 55, 59], [48, 52, 55]] // G D Em C
        let marketProgression = [[40, 43, 47], [36, 40, 43], [43, 47, 50], [38, 42, 45]] // Em C G D
        let progression = track == .theme ? themeProgression : marketProgression

        func add(_ note: Note, wave: Wave, duty: Double = 0.25, echo: Double = 0) {
            render(note: note, into: &samples, wave: wave, duty: duty,
                   beatSeconds: beatSeconds, echoBeats: echo)
        }

        for bar in 0..<bars {
            let chord = progression[bar % progression.count]
            let barStart = Double(bar * 4)

            // Bass: oom-pah eighths (root low, chord stab high).
            for eighth in 0..<8 {
                let start = barStart + Double(eighth) * 0.5
                if eighth % 2 == 0 {
                    add(Note(start: start, dur: 0.45, midi: chord[0] - 12, vol: 0.30), wave: .triangle)
                } else {
                    add(Note(start: start, dur: 0.4, midi: chord[1] - 12, vol: 0.20), wave: .triangle)
                }
            }

            // Lead: sixteenth-note arpeggios with an up-down zigzag.
            let pattern = [0, 1, 2, 3, 2, 1]
            for step in 0..<16 {
                let start = barStart + Double(step) * 0.25
                let degree = pattern[step % pattern.count]
                let midi: Int
                switch degree {
                case 0, 3: midi = chord[0] + 12
                case 1, 4: midi = chord[1] + 12
                default: midi = chord[2] + 12
                }
                let vol: Float = step % 4 == 0 ? 0.16 : 0.11
                add(Note(start: start, dur: 0.22, midi: midi, vol: vol),
                    wave: .pulse, duty: 0.25, echo: 0.375)
            }

            // Melodic hook on top (theme only, every 2 bars).
            if track == .theme, bar % 2 == 0 {
                let hook: [Note] = bar % 4 == 0
                    ? [Note(start: barStart, dur: 0.5, midi: 71, vol: 0.26),
                       Note(start: barStart + 0.5, dur: 0.5, midi: 74, vol: 0.26),
                       Note(start: barStart + 1, dur: 1.0, midi: 79, vol: 0.28),
                       Note(start: barStart + 2, dur: 0.5, midi: 74, vol: 0.24),
                       Note(start: barStart + 2.5, dur: 0.5, midi: 71, vol: 0.24),
                       Note(start: barStart + 3, dur: 1.0, midi: 69, vol: 0.26)]
                    : [Note(start: barStart, dur: 0.5, midi: 71, vol: 0.26),
                       Note(start: barStart + 0.5, dur: 0.5, midi: 76, vol: 0.26),
                       Note(start: barStart + 1, dur: 1.0, midi: 79, vol: 0.28),
                       Note(start: barStart + 2, dur: 0.5, midi: 76, vol: 0.24),
                       Note(start: barStart + 2.5, dur: 0.5, midi: 71, vol: 0.24),
                       Note(start: barStart + 3, dur: 1.0, midi: 72, vol: 0.26)]
                for note in hook {
                    add(note, wave: .pulse, duty: 0.5, echo: 0.375)
                }
            }

            // Market stings: a low two-note stab at the top of each bar.
            if track == .market {
                add(Note(start: barStart, dur: 0.2, midi: chord[0], vol: 0.3), wave: .pulse, duty: 0.125)
                add(Note(start: barStart + 0.5, dur: 0.2, midi: chord[0] + 7, vol: 0.24),
                    wave: .pulse, duty: 0.125)
            }

            // Percussion: kick-ish noise on beats, hats on off-beats.
            for beat in 0..<4 {
                let accent: Float = beat == 0 ? 0.22 : 0.13
                renderNoise(at: barStart + Double(beat), length: 0.05,
                            into: &samples, vol: accent, beatSeconds: beatSeconds, low: true)
                renderNoise(at: barStart + Double(beat) + 0.5, length: 0.025,
                            into: &samples, vol: 0.06, beatSeconds: beatSeconds, low: false)
            }
        }

        // Simple echo pass for sparkle (additive, quiet).
        let delaySamples = Int(0.1875 * beatSeconds * sampleRate) // 3/16 beat
        if delaySamples < samples.count {
            let delayed = Array(samples.suffix(samples.count - delaySamples))
            for i in delayed.indices {
                samples[i + delaySamples] += delayed[i] * 0.18
            }
        }

        // Normalize + soft clip.
        let peak = samples.map { abs($0) }.max() ?? 1
        if peak > 0.9 {
            let scale = Float(0.9 / peak)
            for i in samples.indices { samples[i] *= scale }
        }
        return SoundFX.makeWav(samples)
    }

    // MARK: Synthesis

    private enum Wave { case pulse, triangle }

    private static func render(note: Note, into samples: inout [Float], wave: Wave,
                               duty: Double, beatSeconds: Double, echoBeats: Double) {
        let startSample = Int(note.start * beatSeconds * sampleRate)
        let lengthSamples = Int(note.dur * beatSeconds * sampleRate)
        let frequency = midiToFreq(note.midi)
        var phase = 0.0
        for i in 0..<lengthSamples {
            let index = startSample + i
            guard index >= 0, index < samples.count else { continue }
            phase += frequency / sampleRate
            phase -= floor(phase)
            let position = Double(i) / Double(lengthSamples)
            // Fast attack, exponential-ish decay.
            let envelope = min(1.0, position * 40) * pow(1 - position, 0.7)
            let value: Float
            switch wave {
            case .pulse:
                value = phase < duty ? 1 : -1
            case .triangle:
                value = Float(4 * abs(phase - 0.5) - 1)
            }
            samples[index] += value * Float(envelope) * note.vol
        }
        // Echo copy.
        if echoBeats > 0 {
            let echoStart = startSample + Int(echoBeats * beatSeconds * sampleRate)
            if echoStart < samples.count {
                let echoEnd = min(samples.count, echoStart + lengthSamples)
                for i in echoStart..<echoEnd {
                    let source = i - echoStart + startSample
                    if source >= 0 && source < samples.count {
                        samples[i] += samples[source] * 0.22
                    }
                }
            }
        }
    }

    private static func renderNoise(at beat: Double, length: Double, into samples: inout [Float],
                                    vol: Float, beatSeconds: Double, low: Bool) {
        let startSample = Int(beat * beatSeconds * sampleRate)
        let lengthSamples = Int(length * sampleRate)
        var seed: UInt64 = 0xBEEF
        for i in 0..<lengthSamples {
            let index = startSample + i
            guard index >= 0, index < samples.count else { continue }
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let noise = Float(Int64(bitPattern: seed) >> 40) / Float(1 << 23)
            let position = Double(i) / Double(lengthSamples)
            let envelope = Float(pow(1 - position, low ? 2.0 : 3.0))
            samples[index] += noise * envelope * vol
        }
    }
}