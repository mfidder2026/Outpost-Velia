import AVFoundation
import Forge

/// Plays the score and the effects. Everything is synthesized at launch on a
/// background thread; until a piece is ready the game simply stays quiet.
final class Jukebox {
    static let shared = Jukebox()

    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: Double(Sound.rate), channels: 2)!
    private let decks = [AVAudioPlayerNode(), AVAudioPlayerNode()]
    private let speeds = [AVAudioUnitTimePitch(), AVAudioUnitTimePitch()]
    private var voices: [AVAudioPlayerNode] = []
    private var nextVoice = 0
    private var songs: [Score: AVAudioPCMBuffer] = [:]
    private var effects: [Effect: AVAudioPCMBuffer] = [:]
    private var wanted: Score?
    private var playing: Score?
    private var live = 0
    private var levels: [Float] = [0, 0]
    private var duck: Float = 1
    private var running = false
    private let studio = DispatchQueue(label: "velia.studio", qos: .userInitiated)

    var musicVolume: Float = UserDefaults.standard.object(forKey: "music") as? Float ?? 0.6 { didSet { UserDefaults.standard.set(musicVolume, forKey: "music") } }
    var effectVolume: Float = UserDefaults.standard.object(forKey: "effects") as? Float ?? 0.8 { didSet { UserDefaults.standard.set(effectVolume, forKey: "effects") } }

    /// Runs everything but the loudspeaker; `heard` then tells whether there is sound.
    var muted = false
    private(set) var heard: Float = 0

    func start() {
        guard !running else { return }
        if muted {
            engine.mainMixerNode.outputVolume = 0
        }
        for i in 0..<2 {
            engine.attach(decks[i]); engine.attach(speeds[i])
            engine.connect(decks[i], to: speeds[i], format: format)
            engine.connect(speeds[i], to: engine.mainMixerNode, format: format)
            decks[i].volume = 0
        }
        voices = (0..<14).map { _ in AVAudioPlayerNode() }
        for v in voices { engine.attach(v); engine.connect(v, to: engine.mainMixerNode, format: format) }
        if muted {
            for s in speeds { s.installTap(onBus: 0, bufferSize: 4096, format: nil) { [self] b, _ in
                guard let x = b.floatChannelData?[0] else { return }
                var sum: Float = 0
                for i in 0..<Int(b.frameLength) { sum += x[i] * x[i] }
                heard = max(heard, (sum / Float(max(1, b.frameLength))).squareRoot())
            } }
        }
        // macOS stops the engine whenever the output changes: headphones in or
        // out, AirPods, a display with speakers, waking from sleep.
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main) { [weak self] _ in self?.recover() }
        wired = true
        // The loudspeakers can be busy at launch; then `update` keeps trying.
        do { try engine.start(); running = true } catch { NSLog("Velia waits for the loudspeakers: \(error)") }
        studio.async { [self] in
            for song in [Score.title, .night, .day, .market, .harvest, .finale] {
                let b = buffer(song.render())
                DispatchQueue.main.async { self.songs[song] = b; if self.wanted == song { self.change() } }
            }
        }
        DispatchQueue.global(qos: .userInitiated).async { [self] in
            var all: [Effect] = [.button, .select, .error, .tick, .claim, .gong, .start, .buy, .install, .pickup, .sell, .mail, .trouble, .bid, .deal, .grummle, .caught, .stalled, .good, .bad, .fanfare, .sadTrombone, .contract, .rocket, .thud, .rumble, .pop, .step, .alarm, .boom, .swarm, .whoosh, .rain, .fire, .firework, .vacuum, .lost]
            all += (1...12).map { .trade($0) } + (0..<8).map { .harvest($0) } + (0..<5).map { .star($0) } + (0..<9).map { .babble($0) }
            for e in all { let b = buffer(e.render()); DispatchQueue.main.async { self.effects[e] = b } }
        }
    }

    private func buffer(_ s: Sound) -> AVAudioPCMBuffer {
        let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(s.count))!
        b.frameLength = AVAudioFrameCount(s.count)
        s.left.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: s.count) }
        s.right.withUnsafeBufferPointer { b.floatChannelData![1].update(from: $0.baseAddress!, count: s.count) }
        return b
    }

    /// Starts the engine again and picks the music up where the game is.
    private func recover() {
        guard running else { return }
        engine.reset()
        do { try engine.start() } catch { NSLog("Velia lost its sound: \(error)"); return }
        decks.forEach { $0.stop() }
        voices.forEach { $0.stop() }
        playing = nil
        change()
    }

    private var lastCheck: Float = 0
    private var wired = false

    func play(_ e: Effect, volume: Float = 1) {
        if running && !engine.isRunning { recover() }
        guard running, effectVolume > 0.01, let b = effects[e] else { return }
        let v = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        v.stop(); v.volume = volume * effectVolume
        v.scheduleBuffer(b); v.play()
    }

    func music(_ song: Score?) {
        guard wanted != song else { return }
        wanted = song
        change()
    }

    private func change() {
        guard running, playing != wanted else { return }
        guard let wanted else { playing = nil; live = 1 - live; return }
        guard let b = songs[wanted] else { return }
        playing = wanted
        live = 1 - live
        decks[live].stop()
        speeds[live].rate = 1
        decks[live].scheduleBuffer(b, at: nil, options: .loops)
        decks[live].volume = 0; levels[live] = 0
        decks[live].play()
    }

    /// Crossfades, and pushes the tempo when the clock runs out.
    func update(_ dt: Float, rush: Float, quiet: Bool) {
        // Now and then, look whether the sound has been taken away, or was never there.
        lastCheck += dt
        if lastCheck > 1 {
            lastCheck = 0
            if running { if !engine.isRunning { recover() } }
            else if wired, (try? engine.start()) != nil { running = true; playing = nil; change() }
        }
        guard running else { return }
        duck = follow(duck, quiet ? 0.35 : 1, 5, dt)
        for i in 0..<2 {
            let goal: Float = i == live && playing != nil ? 1 : 0
            levels[i] = follow(levels[i], goal, 2.2, dt)
            decks[i].volume = levels[i] * musicVolume * 0.75 * duck
            if goal == 0 && levels[i] < 0.005 && decks[i].isPlaying { decks[i].stop() }
        }
        let rate = 1 + 0.16 * rush
        if abs(speeds[live].rate - rate) > 0.004 { speeds[live].rate = follow(speeds[live].rate, rate, 3, dt) }
    }
}
