import SceneKit
import AppKit
import simd
import Forge
import GameCore

/// Little films between the rounds, played on the map itself. `Game` shows the
/// captions; this moves the actors, on its own clock.
final class Theatre {
    private unowned let world: World
    private let props = SCNNode()
    private(set) var actors: [Creature] = []
    private var cues: [(at: Float, act: () -> Void)] = []
    private var motions: [(node: SCNNode, start: Float, life: Float, step: (SCNNode, Float) -> Void)] = []
    private var time: Float = 0
    private var sound: (Effect) -> Void = { _ in }

    init(_ world: World) { self.world = world; world.scene.rootNode.addChildNode(props) }

    // MARK: The clock

    func update(_ dt: Float) {
        time += dt
        while let i = cues.firstIndex(where: { $0.at <= time }) { cues.remove(at: i).act() }
        for i in motions.indices.reversed() where time >= motions[i].start {
            let m = motions[i], t = min(1, (time - m.start) / m.life)
            m.node.isHidden = false; m.step(m.node, t)
            if t >= 1 { motions.remove(at: i) }
        }
        actors.forEach { $0.update(dt) }
    }

    /// Everything back in its box, everybody back on the square.
    func finish() {
        cues = []; motions = []; actors = []
        borrowed?.removeFromParentNode(); borrowed = nil
        props.childNodes.forEach { $0.removeFromParentNode() }
        world.quake = 0
        world.lonelyPip(false)
        world.settlers.forEach { $0.root.isHidden = false }
        world.gather()
    }

    private func cue(_ at: Float, _ act: @escaping () -> Void) { cues.append((at, act)) }
    private func move(_ node: SCNNode, after delay: Float = 0, for life: Float, _ step: @escaping (SCNNode, Float) -> Void) {
        if node.parent == nil { props.addChildNode(node); node.isHidden = delay > 0; step(node, 0) }
        motions.append((node, delay, life, step))
    }
    private func hire(_ c: Creature, at p: SIMD2<Float>, heading: Float = 0, scale: Float) -> Creature {
        c.root.simdScale = V3(repeating: scale); c.root.simdPosition = Terrain3D.ground(p); c.root.simdEulerAngles = V3(0, heading, 0)
        props.addChildNode(c.root); actors.append(c)
        return c
    }
    /// Walks in a straight line, and stops walking when it gets there.
    private func walk(_ c: Creature, from a: SIMD2<Float>, to b: SIMD2<Float>, at start: Float, for life: Float, lift: Float = 0, pace: Float = 1) {
        cue(start) { c.speed = pace }; cue(start + life) { c.speed = 0 }
        move(c.root, after: start, for: life) { n, t in
            n.simdPosition = Terrain3D.ground(a + (b - a) * t) + V3(0, lift, 0)
            n.simdEulerAngles = V3(0, atan2(b.x - a.x, b.y - a.y), 0)
        }
    }
    private func face(_ c: Creature, _ p: SIMD2<Float>, at start: Float) {
        cue(start) { let q = c.root.simdPosition; c.root.simdEulerAngles = V3(0, atan2(p.x - q.x, p.y - q.z), 0) }
    }
    private func say(_ text: String, at p: V3, after delay: Float, life: Float = 1.8, size: Float = 0.5) {
        move(Props.label(text, size: size, ink: 0x1E2A33, plate: 0xF6EEDC), after: delay, for: life) { n, t in
            n.simdPosition = p + V3(0, smooth(min(1, t * 5)) * 0.2, 0); n.opacity = CGFloat(smooth(t * 8) * smooth((1 - t) * 7))
        }
    }
    /// A circle of light that runs outwards over the ground, like a sound.
    private func ripple(at p: SIMD2<Float>, reach: Float, color: UInt32, after delay: Float, life: Float = 2.2) {
        let t = SCNTorus(ringRadius: 1, pipeRadius: 0.022); t.ringSegmentCount = 72; t.materials = [Materials.glow(Paint.ns(color), 1.1)]
        let n = SCNNode(geometry: t); n.castsShadow = false
        let g = Terrain3D.ground(p) + V3(0, 0.16, 0)
        move(n, after: delay, for: life) { n, t in
            let r = 0.3 + reach * (1 - (1 - t) * (1 - t))
            n.simdPosition = g; n.simdScale = V3(r, 1, r); n.opacity = CGFloat(min(1, t * 8) * (1 - t) * 0.85)
        }
    }
    /// A light that breathes out of the ground.
    private func breath(at p: SIMD2<Float>, color: UInt32, width: CGFloat, height: Float, from start: Float, until end: Float, beat: Float) {
        let g = Terrain3D.ground(p), shaft = Vapour.shaft(color, top: width * 1.5, bottom: width, height: CGFloat(height), strength: 0.8)
        move(shaft, after: start, for: end - start) { [weak self] n, t in
            let k = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(((self?.time ?? 0) - start) * 2 * .pi / beat - .pi / 2), 2)
            n.simdPosition = g + V3(0, height / 2, 0); n.opacity = CGFloat(k * smooth(t * 5) * smooth((1 - t) * 8))
        }
    }
    private func shoot(from eye: V3, at target: V3) { world.eye = eye; world.target = target; world.cut() }
    private func glide(_ pace: Float, to eye: V3, at target: V3) { world.glide = pace; world.eye = eye; world.target = target }

    // MARK: - The films

    static func mood(_ scene: Story.Scene) -> Story.Mood {
        switch scene { case .parade, .pulse: .day; case .garden: .golden; case .theft, .song, .keeper: .dusk; case .answer: .aurora }
    }

    /// Sets the stage and returns how many seconds the film lasts.
    func play(_ scene: Story.Scene, _ state: GameState, sound: @escaping (Effect) -> Void) -> Float {
        self.sound = sound
        time = 0; cues = []; motions = []
        world.settlers.forEach { $0.root.isHidden = true; $0.speed = 0; $0.mood = .idle }
        switch scene {
        case .parade: return parade()
        case .theft: return theft()
        case .song: return song()
        case .garden: return garden(state)
        case .pulse: return pulse(state)
        case .keeper: return keeper()
        case .answer: return answer()
        }
    }

    /// Four settlers on the near side of the square.
    private func audience() {
        for (i, c) in world.settlers.enumerated() { world.stand(i, at: SIMD2(Float(i) * 1.1 - 1.65, 4.75 + (i % 2 == 0 ? 0.25 : 0)), heading: .pi); c.root.isHidden = false }
    }

    private func parade() -> Float {
        let length: Float = 10, middle = SIMD2<Float>(0, 1.15), r: Float = 1.95
        audience()
        world.settlers.forEach { $0.mood = .cheer }
        func spot(_ t: Float, _ i: Int) -> (SIMD2<Float>, Float) {
            let a = t * 0.72 - Float(i) * 0.52 + 2.4
            return (middle + SIMD2(sin(a), cos(a)) * r, a + .pi / 2)
        }
        let pip = world.pip
        pip.mood = .talk
        move(pip.root, for: length) { [weak self] n, _ in
            let (p, h) = spot(self?.time ?? 0, 0)
            n.simdPosition = Terrain3D.ground(p) + V3(0, 0.35 + abs(sin((self?.time ?? 0) * 5)) * 0.15, 0); n.simdEulerAngles = V3(0, h, 0)
        }
        for (i, type) in [Resource.grain, .voltite, .ferrite, .lumite, nil].enumerated() {
            let (p, h) = spot(0, i + 1)
            let c = hire(Workshop.coarse(1.4) { Critters.hauler(type, playerID: type == nil ? nil : i % 4, seed: i) }, at: p, heading: h, scale: 0.46)
            c.speed = 0.7; c.mood = .cheer
            move(c.root, for: length) { [weak self] n, _ in
                let now = self?.time ?? 0
                let (q, h) = spot(now, i + 1)
                n.simdPosition = Terrain3D.ground(q)
                // The last one never learned the steps.
                let lost = i == 4 ? smooth((now - 4.5) / 0.5) * smooth((7.5 - now) / 0.5) : 0
                n.simdEulerAngles = V3(0, h + lost * (now - 4.5) * 5, 0)
            }
        }
        for i in 0..<16 { cue(0.4 + Float(i) * 0.6) { [weak self] in self?.sound(i % 4 == 3 ? .pop : .harvest([0, 2, 4, 2, 5, 4, 2, 1][i % 8])) } }
        shoot(from: V3(3.4, 4.6, 10.4), at: V3(0.2, 0.7, 1.4)); glide(0.35, to: V3(-2.6, 3.0, 8.6), at: V3(0, 0.6, 1.5))
        return length
    }

    private func theft() -> Float {
        let gate = SIMD2<Float>(3.95, 3.55), hills = SIMD2<Float>(14, 5.5)
        world.pip.root.isHidden = true
        let umber = hire(Critters.grummle(), at: hills, scale: 0.62)
        walk(umber, from: hills, to: SIMD2(7.4, 4.1), at: 0.2, for: 2.8, pace: 0.6)
        walk(umber, from: SIMD2(7.4, 4.1), to: gate, at: 3.6, for: 2.0, pace: 0.5)
        face(umber, SIMD2(3.95, 1.6), at: 5.7)
        cue(0.3) { [weak self] in self?.sound(.step) }; cue(3.6) { [weak self] in self?.sound(.grummle) }
        // Out comes a drill.
        let loot = Critters.gear(.ferrite); loot.simdScale = V3(repeating: 0.6)
        let shelf = Terrain3D.ground(SIMD2(3.95, 2.9)) + V3(0, 0.3, 0)
        move(loot, after: 6.0, for: 0.6) { n, t in n.simdPosition = mix(shelf, Terrain3D.ground(gate) + V3(0, 1.35, 0.1), smooth(t)); n.simdEulerAngles = V3(0, t * 3, 0.6) }
        cue(6.1) { [weak self] in self?.sound(.pickup) }
        // And round the corner comes a drone with a lamp.
        let pip = world.pip, post = SIMD2<Float>(1.35, 3.5)
        cue(6.6) { pip.root.isHidden = false; pip.mood = .talk }
        walk(pip, from: SIMD2(-1.2, 3.4), to: post, at: 6.6, for: 1.0, lift: 0.35)
        face(umber, post, at: 7.5)
        say("!", at: Terrain3D.ground(post) + V3(0, 1.5, 0), after: 7.7, life: 1.2, size: 0.75)
        cue(7.7) { [weak self] in self?.sound(.alarm) }
        walk(umber, from: gate, to: SIMD2(15, 6.5), at: 8.6, for: 2.6, pace: 1.8)
        move(loot, after: 8.6, for: 2.6) { n, t in n.simdPosition = Terrain3D.ground(gate + (SIMD2(15, 6.5) - gate) * t) + V3(0, 1.35 + abs(sin(t * 24)) * 0.12, 0) }
        cue(8.7) { [weak self] in self?.sound(.caught) }
        cue(9.6) { pip.mood = .sad }
        shoot(from: V3(4.4, 2.5, 10.6), at: V3(6.6, 0.8, 3.4)); glide(0.5, to: V3(3.0, 2.2, 9.6), at: V3(3.7, 0.8, 2.9))
        return 11.6
    }

    private func song() -> Float {
        let middle = SIMD2<Float>(0, 1.15)
        for (i, c) in world.settlers.enumerated() {
            let a = (Float(i) - 1.5) * 0.62 + (i > 1 ? 0.5 : -0.5)
            world.stand(i, at: middle + SIMD2(sin(a), cos(a)) * 2.35, heading: a + .pi); c.root.isHidden = false
            cue(4.5 + Float(i) * 0.6) { c.mood = .talk }
        }
        let pip = world.pip; pip.root.simdPosition = Terrain3D.ground(SIMD2(0, 4.3)) + V3(0, 0.4, 0); pip.root.simdEulerAngles = V3(0, .pi, 0)
        for i in 0..<9 { ripple(at: middle, reach: 7, color: 0xFFC36A, after: 0.6 + Float(i) * 1.2) }
        let tune = [0, 3, 2, 4, 1, 3, 5, 4, 6, 4, 5, 7, 4, 2, 3, 0]
        for (i, note) in tune.enumerated() {
            let at = 1.0 + Float(i) * 0.6
            cue(at) { [weak self] in self?.sound(.harvest(note)) }
            guard i > 5 else { continue }
            let who = world.settlers.isEmpty ? pip.root : world.settlers[i % world.settlers.count].root, from = who.simdPosition + V3(0, 1.5, 0)
            move(Props.label("♪", size: 0.42, ink: 0xFFE2A8, plate: nil), after: at, for: 1.8) { n, t in n.simdPosition = from + V3(sin(t * 5 + Float(i)) * 0.25, t * 1.5, 0); n.opacity = CGFloat(smooth(t * 6) * (1 - t)) }
        }
        cue(0.6) { [weak self] in self?.sound(.rumble) }
        shoot(from: V3(-3.8, 1.9, 9.4), at: V3(0, 0.9, 1.6)); glide(0.3, to: V3(1.8, 3.6, 10.8), at: V3(0, 1.0, 1.2))
        return 11.6
    }

    /// The plot that suits a film best, with nothing tall between it and the camera.
    private func stage(_ state: GameState, _ marks: (Plot) -> Int) -> Plot {
        func clear(_ p: Plot) -> Bool {
            let c = world.plotCentre(p.id)
            return !state.plots.contains { q in let d = world.plotCentre(q.id) - c; return q.terrain == .mountain && abs(d.x) < 5 && d.y > 1 && d.y < 9 }
        }
        return state.plots.filter { $0.hauler != nil }.max { marks($0) + (clear($0) ? 6 : 0) < marks($1) + (clear($1) ? 6 : 0) } ?? state.plots[18]
    }

    private func garden(_ state: GameState) -> Float {
        // The land of a player at this Mac, if there is a hauler on it.
        let plot = stage(state) { p in (p.terrain == .plains ? 4 : p.terrain == .river ? 1 : 0) + (p.owner.map { !state.players[$0].isAI } == true ? 3 : 0) + (p.hauler?.type == .grain ? 2 : p.hauler?.type == .lumite ? -3 : 0) }
        let c = world.plotCentre(plot.id), hauler = world.plotViews[plot.id].hauler
        var k = 0
        for row in 0..<4 { for i in 0..<9 {
            let p = c + SIMD2(Float(i) * 0.52 - 2.08, row < 2 ? 1.25 + Float(row) * 0.55 : -1.55 - Float(row - 2) * 0.5), g = Terrain3D.ground(p), size = 0.85 + Float((i * 5 + row) % 4) * 0.12
            let flower = Props.bloom(row); flower.simdEulerAngles = V3(0, Float(i) * 1.7, 0)
            if (i + row) % 3 == 0 { flower.add(Vapour.glow(0xFFD79A).scaled(0.28), at: V3(0, 0.7, 0)) }
            move(flower, after: 1.2 + Float(k) * 0.12, for: 0.7) { n, t in n.simdPosition = g; let s = size * (smooth(t) + sin(t * .pi) * 0.25); n.simdScale = V3(repeating: max(0.01, s)) }
            if k % 3 == 0 { cue(1.2 + Float(k) * 0.12) { [weak self] in self?.sound(.harvest((k / 3) % 8)) } }
            k += 1
        } }
        cue(2.0) { hauler?.mood = .cheer }
        let away: Float = c.x < 0 ? 1 : -1, ridge = c + SIMD2(away * 3.4, -3.2)
        let umber = hire(Critters.grummle(), at: ridge, heading: atan2(c.x - ridge.x, c.y - ridge.y), scale: 0.7)
        walk(umber, from: ridge, to: ridge + SIMD2(away * 6, -3), at: 8.6, for: 2.4, pace: 0.7)
        cue(8.5) { [weak self] in self?.sound(.grummle) }
        let g = Terrain3D.ground(c)
        shoot(from: g + V3(-away * 1.2, 1.7, 6.4), at: g + V3(0, 0.6, 0.5)); glide(0.32, to: g + V3(-away * 3.6, 3.3, 8.6), at: g + V3(away * 0.9, 0.6, -0.8))
        return 11.0
    }

    private func pulse(_ state: GameState) -> Float {
        let plot = stage(state) { p in p.hauler?.type == .ferrite ? 4 : p.hauler?.type == .lumite ? 3 : 0 }
        let c = world.plotCentre(plot.id), g = Terrain3D.ground(c), view = world.plotViews[plot.id]
        for i in 0..<9 {
            let at = 2.6 + Float(i) * 1.0
            // Two knocks and a rest, as hearts do.
            cue(at) { [weak self] in self?.sound(.thud); self?.world.rumble(0.45); view.hauler?.mood = .sad }
            cue(at + 0.28) { [weak self] in self?.world.rumble(0.25) }
            ripple(at: c, reach: 4.2, color: 0xFF9A5A, after: at, life: 1.3)
        }
        breath(at: c, color: 0xFFA860, width: 0.55, height: 5, from: 2.4, until: 11.6, beat: 1.0)
        for (i, s) in world.settlers.enumerated().prefix(3) {
            let to = c + SIMD2(Float(i) * 1.35 - 1.35, 2.15), from = to + SIMD2(Float(i) - 1, 5)
            world.stand(i, at: from, heading: .pi)
            cue(3.6 + Float(i) * 0.4) { s.root.isHidden = false }
            walk(s, from: from, to: to, at: 3.6 + Float(i) * 0.4, for: 2.0)
            cue(7.5) { s.mood = .talk }
        }
        shoot(from: g + V3(2.2, 2.0, 5.8), at: g + V3(0, 0.6, 0)); glide(0.35, to: g + V3(-1.6, 4.6, 9.8), at: g + V3(0, 0.7, 0.7))
        return 11.8
    }

    private func keeper() -> Float {
        let place = SIMD2<Float>(-9.2, 7.6), left = place - SIMD2(1.15, 0), right = place + SIMD2(1.0, 0)
        let umber = hire(Critters.grummle(), at: right + SIMD2(6, -3), scale: 0.8), pip = world.pip
        pip.root.simdPosition = Terrain3D.ground(left - SIMD2(5, -1)) + V3(0, 0.4, 0)
        let lamp = Vapour.glow(0xFFE2A8, core: true).scaled(0.5); pip.root.add(lamp, at: V3(0, 0.3, 0.6))
        borrowed = lamp
        walk(pip, from: left - SIMD2(5, -1), to: left, at: 0.2, for: 3.0, lift: 0.4)
        walk(umber, from: right + SIMD2(6, -3), to: right, at: 1.0, for: 3.0, pace: 0.6)
        face(pip, right, at: 3.3); face(umber, left, at: 4.1)
        cue(4.2) { [weak self] in pip.mood = .talk; self?.sound(.babble(8)) }
        say("Where do you take it all?", at: Terrain3D.ground(left) + V3(-0.2, 1.65, 0), after: 4.3, life: 2.2, size: 0.42)
        cue(6.5) { [weak self] in pip.mood = .idle; umber.mood = .cheer; self?.sound(.grummle) }
        // It puts a part down, and the ground answers.
        let part = Critters.gear(.voltite); part.simdScale = V3(repeating: 0.55)
        let hand = Terrain3D.ground(right) + V3(-0.3, 1.0, 0.3), ground = Terrain3D.ground(place + SIMD2(0, 0.5)) + V3(0, 0.12, 0)
        move(part, after: 6.8, for: 0.8) { n, t in n.simdPosition = mix(hand, ground, smooth(t)) + V3(0, sin(t * .pi) * 0.4, 0); n.simdEulerAngles = V3(0, t * 2, 0) }
        breath(at: place + SIMD2(0, 0.5), color: 0xFFC27A, width: 1.1, height: 6, from: 7.8, until: 12.4, beat: 1.6)
        for i in 0..<3 { ripple(at: place + SIMD2(0, 0.5), reach: 6, color: 0xFFC27A, after: 7.9 + Float(i) * 1.5); cue(7.9 + Float(i) * 1.5) { [weak self] in self?.sound(i == 0 ? .rumble : .harvest(i * 2)) } }
        let g = Terrain3D.ground(place)
        shoot(from: g + V3(1.8, 1.5, 7.0), at: g + V3(-0.8, 0.8, 0)); glide(0.3, to: g + V3(-0.4, 2.2, 6.6), at: g + V3(0, 0.8, 0))
        return 12.6
    }
    private var borrowed: SCNNode?

    private func answer() -> Float {
        audience()
        world.settlers.forEach { $0.root.simdEulerAngles = .zero }
        for i in 0..<8 {
            let at = 1.0 + Float(i) * 1.25
            ripple(at: SIMD2(0, 1.15), reach: 26, color: i % 2 == 0 ? 0x8FE3D0 : 0xC79BE8, after: at, life: 3.4)
            cue(at) { [weak self] in self?.sound(.harvest([0, 2, 4, 7, 5, 4, 2, 0][i])); self?.world.rumble(0.2) }
        }
        for (i, v) in world.plotViews.enumerated() where i % 3 == 0 { breath(at: v.centre, color: i % 2 == 0 ? 0x8FE3D0 : 0xC79BE8, width: 0.5, height: 7, from: 3.6 + Float(i % 7) * 0.4, until: 11.8, beat: 2.5) }
        cue(3.4) { [weak self] in self?.sound(.rumble) }
        cue(6.5) { [weak self] in self?.world.settlers.forEach { $0.mood = .cheer } }
        shoot(from: V3(-2.4, 2.0, 11.4), at: V3(0, 1.4, 1)); glide(0.32, to: V3(0, 21, 33), at: V3(0, 0.5, 0))
        return 12.0
    }
}
