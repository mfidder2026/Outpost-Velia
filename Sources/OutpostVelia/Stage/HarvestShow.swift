import SceneKit
import AppKit
import simd
import Forge
import GameCore

/// Production, played out on the map: goods pile up on every plot, and now
/// and then the sky falls. `Game` decides what happens when; this makes it
/// visible. Runs on its own clock, so the player can hurry it along.
final class HarvestShow {
    private unowned let world: World
    /// Whatever belongs to the event of the moment; swept away when it ends.
    private let props = SCNNode()
    private let heaps = SCNNode()
    /// The figures over the plots; out of sight when the camera comes close.
    private let figures = SCNNode()
    private var piles: [Int: [(node: SCNNode, type: Resource)]] = [:]
    private var tallies: [Int: (text: String, node: SCNNode)] = [:]
    private var cues: [(at: Float, must: Bool, act: () -> Void)] = []
    private var motions: [(node: SCNNode, start: Float, life: Float, keep: Bool, step: (SCNNode, Float) -> Void)] = []
    private var runaway: Creature?
    private var raider: Creature?
    private(set) var time: Float = 0
    /// True once the damage is plain to see, so the interface may name it.
    private(set) var revealed = false
    private var sunlight: (power: CGFloat, color: Any?, sky: CGFloat)?
    private var sound: (Effect) -> Void = { _ in }

    init(_ world: World) {
        self.world = world
        world.scene.rootNode.addChildNode(props)
        world.scene.rootNode.addChildNode(heaps)
        world.scene.rootNode.addChildNode(figures)
    }

    // MARK: The clock

    func update(_ dt: Float) {
        time += dt
        while let i = cues.firstIndex(where: { $0.at <= time }) { let cue = cues.remove(at: i); cue.act() }
        for i in motions.indices.reversed() where time >= motions[i].start {
            let m = motions[i], t = min(1, (time - m.start) / m.life)
            m.node.isHidden = false
            m.step(m.node, t)
            if t >= 1 { if !m.keep { m.node.removeFromParentNode() }; motions.remove(at: i) }
        }
        runaway?.update(dt)
        raider?.update(dt)
    }

    private func cue(_ at: Float, must: Bool = false, _ act: @escaping () -> Void) { cues.append((time + at, must, act)) }

    /// Moves a node by a script from 0 to 1, starting after `delay`.
    private func move(_ node: SCNNode, after delay: Float = 0, for life: Float, keep: Bool = false, waits: Bool = false, in parent: SCNNode? = nil, _ step: @escaping (SCNNode, Float) -> Void) {
        if node.parent == nil { (parent ?? props).addChildNode(node) }
        if !waits { step(node, 0); node.isHidden = delay > 0 }
        motions.append((node, time + delay, life, keep, step))
    }

    /// Ends the event at once. What really happened still happens.
    func finish() {
        let left = cues.filter(\.must).sorted { $0.at < $1.at }
        cues = []; motions.removeAll { !$0.keep }
        for m in motions { m.node.isHidden = false; m.step(m.node, 1) }
        motions = []
        left.forEach { $0.act() }
        props.childNodes.forEach { $0.removeFromParentNode() }
        runaway = nil; raider = nil; world.quake = 0; figures.isHidden = false
        daylight()
        world.pip.root.simdPosition = Terrain3D.ground(SIMD2(-3.1, 4.0)) + V3(0, 0.3, 0)
        world.pip.mood = .idle
        world.settlers.forEach { $0.mood = .idle }
        world.plotViews.forEach { $0.hauler?.mood = .idle }
    }

    /// Back to an ordinary map.
    func clear() {
        finish()
        for n in heaps.childNodes + figures.childNodes { n.removeFromParentNode() }
        piles = [:]; tallies = [:]; revealed = false
        world.plotViews.forEach { $0.regrow() }
    }

    private func top(_ plot: Int) -> V3 { let v = world.plotViews[plot]; return V3(v.centre.x, v.top, v.centre.y) }

    // MARK: Goods on the land

    /// Where unit `i` of a crop is put down: two neat rows of four.
    private func slot(_ plot: Int, _ i: Int) -> V3 {
        let c = world.plotViews[plot].centre
        let p = c + SIMD2(Float(i % 4) * 1.02 - 1.53, i < 4 ? 1.45 : 0.45)
        return V3(p.x, max(Terrain3D.height(p.x, p.y), Terrain3D.waterLevel + Terrain3D.planet(p)) + 0.52, p.y)
    }

    /// One more unit hops out of the hauler and onto the pile.
    func drop(_ plot: Int, _ type: Resource, _ index: Int) {
        let goods = Props.goods(type), from = top(plot) + V3(0, 0.8, 0), to = slot(plot, index)
        world.plotViews[plot].hauler?.mood = .cheer
        piles[plot, default: []].append((goods, type))
        move(goods, for: 0.34, keep: true, in: heaps) { n, t in
            n.simdPosition = mix(from, to, t) + V3(0, sin(t * .pi) * 1.9, 0)
            n.simdEulerAngles = V3(0.25, t * 6.28, 0)
            let land = t > 0.85 ? 1 + sin((t - 0.85) / 0.15 * .pi) * 0.25 : 0.4 + 0.6 * t
            n.simdScale = V3(1, 1, 1) * 1.75 * land
        }
        tally(plot, "+\(index + 1)", ink: 0x2B2140, plate: Paint.resource(type))
    }

    /// The figure that stays on the plot until the market opens.
    private func tally(_ plot: Int, _ text: String, ink: UInt32, plate: UInt32, size: Float = 1.75) {
        guard tallies[plot]?.text != text else { return }
        let first = tallies[plot] == nil
        tallies[plot]?.node.removeFromParentNode()
        let n = Props.label(text, size: size, ink: ink, plate: plate)
        tallies[plot] = (text, n)
        let p = top(plot) + V3(0, 2.1, -0.9)
        move(n, for: 0.22, keep: true, in: figures) { n, t in n.simdPosition = p; n.simdScale = V3(repeating: first ? max(0.01, t) : 1 + sin(t * .pi) * 0.3) }
    }

    func stall(_ plot: Int) {
        world.plotViews[plot].hauler?.mood = .sad
        tally(plot, "No power", ink: 0xFFFFFF, plate: 0xD6455D, size: 1.25)
    }

    /// The crop is in: say what the event took or gave.
    func close(_ y: RulesEngine.PlotYield) {
        let view = world.plotViews[y.plotID]
        guard !y.stalled else { return }
        view.hauler?.mood = .idle
        let change = y.amount - (y.normal ?? y.amount)
        if y.amount == 0 { view.hauler?.mood = .sad; tally(y.plotID, "0", ink: 0xFFFFFF, plate: 0x6B5F86) }
        if change != 0 { say(change > 0 ? "+\(change) bonus" : "\(-change) lost", at: top(y.plotID) + V3(0, 3.6, -0.9), good: change > 0, life: 1.1) }
    }

    // MARK: Little tricks

    private func say(_ text: String, at p: V3, good: Bool? = nil, size: Float = 1.2, after delay: Float = 0, life: Float = 2.2) {
        let plate: UInt32 = switch good { case .some(true): 0x16A37F; case .some(false): 0xD6455D; case .none: 0xFFF8E6 }
        move(Props.label(text, size: size, ink: good == nil ? 0x2B2140 : 0xFFFFFF, plate: plate), after: delay, for: life) { n, t in
            n.simdPosition = p + V3(0, smooth(min(1, t * 5)) * 0.5, 0)
            n.simdScale = V3(repeating: max(0.01, min(1, t * 9) * min(1, (1 - t) * 9)))
        }
    }

    private static var blobs: [UInt32: SCNGeometry] = [:]
    private func ball(_ color: UInt32, _ strength: CGFloat = 1) -> SCNNode {
        let g = Self.blobs[color] ?? { let g = SCNSphere(radius: 1); g.segmentCount = 18; g.materials = [Materials.glow(Paint.ns(color), strength)]; return g }()
        Self.blobs[color] = g
        let n = SCNNode(geometry: g); n.castsShadow = false
        return n
    }

    /// As `ball`, but shaded: for smoke and dust.
    private func puff(_ color: UInt32) -> SCNNode {
        let g = Self.puffs[color] ?? { let g = SCNSphere(radius: 1); g.segmentCount = 18; let m = Materials.clay(Paint.ns(color), rough: 1, glow: Paint.ns(color)); m.emission.intensity = 0.3; g.materials = [m]; return g }()
        Self.puffs[color] = g
        let n = SCNNode(geometry: g); n.castsShadow = false
        return n
    }
    private static var puffs: [UInt32: SCNGeometry] = [:]

    /// Sparks and lumps flying in every direction, falling back down.
    private func burst(at p: V3, _ colors: [UInt32], count: Int, reach: Float, size: Float, after delay: Float = 0, life: Float = 0.9, up: Float = 0.6, fall: Float = 1) {
        for i in 0..<count {
            let a = Float(i) * 2.399, tilt = (Float(i) + 0.5) / Float(count) * 2 - 1
            let d = V3(cos(a) * sqrt(1 - tilt * tilt), tilt + up, sin(a) * sqrt(1 - tilt * tilt)) * reach * (0.65 + 0.35 * Float(i % 3) / 2)
            move(ball(colors[i % colors.count]), after: delay, for: life) { n, t in
                n.simdPosition = p + d * (1 - (1 - t) * (1 - t)) - V3(0, t * t * reach * fall, 0)
                n.simdScale = V3(repeating: max(0.001, size * (1 - t * t)))
            }
        }
    }

    private func smoke(at p: V3, color: UInt32, size: Float, after delay: Float, rise: Float = 5, life: Float = 1.7) {
        move(puff(color), after: delay, for: life) { n, t in
            n.simdPosition = p + V3(t * 1.3 + sin(t * 5 + p.x) * 0.25, t * rise, -t * 0.6)
            n.simdScale = V3(repeating: max(0.001, size * (0.45 + t * 1.2)))
            n.opacity = CGFloat(0.85 * min(1, (1 - t) * 1.6))
        }
    }

    private func flame(at p: V3, size: Float, from start: Float, until end: Float, phase: Float) {
        for (i, color) in [UInt32(0xFF6A1E), 0xFFB02E, 0xFFF3B0].enumerated() {
            let tongue = Workshop.node("flame", cell: 0.06, finish: "flame\(i)", material: { Materials.glow(Paint.ns(color), 1.05) }) { c in c.limb(V3(0, 0.40, 0), V3(0, 1.45, 0), 0.42, 0.05, V3(1, 1, 1)) }
            tongue.castsShadow = false; tongue.renderingOrder = 10 + i
            let s = size * (1 - Float(i) * 0.27)
            move(tongue, after: start, for: end - start) { [weak self] n, t in
                let c = (self?.time ?? 0) * 11 + phase
                let life = min(1, t * 8) * min(1, (1 - t) * 8)
                n.simdPosition = p + V3(0, 0, Float(i) * 0.30 * size)
                n.simdEulerAngles = V3(0, 0, sin(c * 0.6) * 0.16)
                n.simdScale = V3(1 + 0.08 * cos(c), 1 + 0.22 * sin(c + Float(i) * 0.5), 1) * max(0.001, s * life)
            }
        }
    }

    /// A ragged round spot that follows the ground.
    private func patch(_ at: SIMD2<Float>, _ radius: Float, _ color: UInt32, lift: Float, order: Int) -> SCNNode {
        var mesh = Mesh()
        let around = 36, rings = 6
        for j in 0...rings { for i in 0..<around {
            let a = Float(i) / Float(around) * 2 * .pi, q = at + SIMD2(cos(a), sin(a)) * radius * Float(j) / Float(rings) * (1 + 0.07 * sin(a * 5) + 0.05 * sin(a * 9 + 1))
            mesh.positions.append(V3(q.x, max(Terrain3D.height(q.x, q.y), Terrain3D.waterLevel + Terrain3D.planet(q)) + lift, q.y)); mesh.normals.append(V3(0, 1, 0)); mesh.colors.append(V3(1, 1, 1))
        } }
        for j in 0..<rings { for i in 0..<around { let k = UInt32(j * around + i), r = UInt32(j * around + (i + 1) % around), m = UInt32(around); mesh.indices += [k, r, k + m, r, r + m, k + m] } }
        let m = Materials.clay(Paint.ns(color), rough: 1); m.isDoubleSided = true
        let n = SCNNode(geometry: mesh.geometry(m)); n.castsShadow = false; n.renderingOrder = order
        return n
    }

    /// A soft halo that always faces the camera.
    private func halo(_ color: UInt32, size: CGFloat) -> SCNNode {
        let plane = SCNPlane(width: size, height: size)
        let m = Materials.glow(.white)
        m.diffuse.contents = Canvas.image(256, 256) { c, _ in
            Canvas.gradient(c, [(0, Paint.ns(color, 0.95)), (0.25, Paint.ns(color, 0.45)), (1, Paint.ns(color, 0))], radial: CGPoint(x: 128, y: 128), 128)
        }
        m.blendMode = .add; m.writesToDepthBuffer = false
        plane.materials = [m]
        let n = SCNNode(geometry: plane); n.castsShadow = false
        n.constraints = [SCNBillboardConstraint()]
        return n
    }

    private func light(_ power: CGFloat, sky: CGFloat = 1, color: UInt32? = nil) {
        guard let sun = world.scene.rootNode.childNode(withName: "sun", recursively: false)?.light else { return }
        if sunlight == nil { sunlight = (sun.intensity, sun.color, world.scene.lightingEnvironment.intensity) }
        sun.intensity = sunlight!.power * power
        world.scene.lightingEnvironment.intensity = sunlight!.sky * sky
        if let color { sun.color = Paint.ns(color) }
    }
    private func daylight() {
        guard let before = sunlight, let sun = world.scene.rootNode.childNode(withName: "sun", recursively: false)?.light else { return }
        sun.intensity = before.power; if let c = before.color { sun.color = c }
        world.scene.lightingEnvironment.intensity = before.sky
        sunlight = nil
    }

    // MARK: - Events

    /// Stages an event and returns how many seconds it takes.
    func perform(_ event: GlobalEvent, _ report: RulesEngine.HarvestReport, _ state: GameState, sound: @escaping (Effect) -> Void) -> Float {
        self.sound = sound
        revealed = false
        cues = []
        // Whatever the story, the map is right when it is over.
        func settle(_ at: Float) { cue(at, must: true) { [weak self] in self?.world.sync(state) } }
        func reveal(_ at: Float) { cue(at, must: true) { [weak self] in self?.revealed = true } }
        switch event {
        case .tremors: reveal(2.8); settle(5); return tremors(report)
        case .locustSwarm: settle(0.1); return snackwings(report, state, reveal)
        case .solarFlare: reveal(3.3); settle(0.1); return sunrise(report)
        case .causticShowers: reveal(2.6); settle(0.1); return lemonade(report)
        case .depotFire: reveal(2.6); return fire()
        case .meteorImpact: return meteor(report, state, settle, reveal)
        case .gammaBurst: return escape(report, state, settle, reveal)
        case .raiderShip: return raiders(report, state, reveal)
        }
    }

    private func changed(_ report: RulesEngine.HarvestReport) -> [(plot: Int, by: Int)] {
        report.yields.compactMap { y in let d = y.amount - (y.normal ?? y.amount); return d == 0 ? nil : (y.plotID, d) }
    }

    // MARK: Velia rolls over

    private func tremors(_ report: RulesEngine.HarvestReport) -> Float {
        world.overview()
        for i in 0..<17 {
            cue(0.3 + Float(i) * 0.2) { [weak self] in self?.world.quake = i < 13 ? 1 : 0.4; self?.world.rumble(i < 13 ? 1.5 : 0.6) }
        }
        cue(3.8) { [weak self] in self?.world.quake = 0 }
        for t in [Float(0.2), 1.7] { cue(t) { [weak self] in self?.sound(.rumble) } }
        for (i, v) in world.plotViews.enumerated() where v.hauler != nil {
            v.hauler?.mood = .sad
            let p = top(i), h = v.hauler!.root, home = h.simdPosition
            move(h, after: 0.3, for: 3.4, keep: true, waits: true) { n, t in n.simdPosition = home + V3(0, abs(sin(t * 26 + Float(i))) * 0.55 * sin(t * .pi), 0) }
            for k in 0..<3 { smoke(at: p + V3(sin(Float(i + k) * 2.3) * 1.4, 0.1, cos(Float(i + k) * 2.3) * 1.4), color: 0xE7D2B8, size: 0.55, after: 0.5 + Float(k) * 0.8 + Float(i % 5) * 0.11, rise: 1.6, life: 1.1) }
        }
        for (i, line) in [(SIMD2<Float>(-19.5, -8.2), SIMD2<Float>(-5.4, -10.6)), (SIMD2(-6.2, 12.8), SIMD2(-18.6, 6.2)), (SIMD2(6.6, 8.2), SIMD2(19.4, 13.2)), (SIMD2(8.0, -13.8), SIMD2(19.2, -6.4))].enumerated() { crack(from: line.0, to: line.1, after: 0.5 + Float(i) * 0.35, seed: i) }
        for (plot, by) in changed(report) where by < 0 {
            let p = top(plot)
            cue(2.6) { [weak self] in self?.burst(at: p + V3(0, 0.5, 0), [0xC07A58, 0x8A5A6C, 0xE0A070], count: 14, reach: 2.2, size: 0.22) }
            say("\(by)".replacingOccurrences(of: "-", with: "−"), at: p + V3(0, 2.0, 0), good: false, size: 1.5, after: 2.8, life: 2.7)
        }
        cue(2.6) { [weak self] in self?.sound(.boom) }
        return 5.8
    }

    /// The ground tears open, piece by piece.
    private func crack(from a: SIMD2<Float>, to b: SIMD2<Float>, after delay: Float, seed: Int) {
        var rng = RNG(seed: UInt64(seed + 31))
        func random(_ r: Float) -> Float { Float(rng.next(int: 2001)) / 1000 * r - r }
        let corners = 18, fine = 4, n = corners * fine, along = simd_normalize(b - a), side = SIMD2(-along.y, along.x)
        let bends = (0...corners).map { i -> SIMD2<Float> in a + (b - a) * Float(i) / Float(corners) + side * ((i % 2 == 0 ? 0.5 : -0.5) + random(0.45)) }
        let points = (0...n).map { i -> SIMD2<Float> in let k = min(corners - 1, i / fine), t = Float(i - k * fine) / Float(fine); return bends[k] + (bends[k + 1] - bends[k]) * t }
        for (layer, color, spread, lift) in [(6, UInt32(0xB98050), Float(1.6), Float(0.14)), (7, 0x3A2146, 1, 0.18)] {
            for i in 0..<n {
                func wide(_ k: Int) -> Float { (0.12 + 0.46 * sin(Float(k) / Float(n) * .pi)) * spread }
                var mesh = Mesh()
                for (p, w) in [(points[i], wide(i)), (points[i + 1], wide(i + 1))] { for s in [Float(-1), 1] {
                    let q = p + side * w * s
                    mesh.positions.append(V3(q.x, max(Terrain3D.height(q.x, q.y), Terrain3D.waterLevel + Terrain3D.planet(q)) + lift, q.y)); mesh.normals.append(V3(0, 1, 0)); mesh.colors.append(V3(1, 1, 1))
                } }
                mesh.indices = [0, 1, 2, 1, 3, 2]
                let m = Materials.glow(Paint.ns(color)); m.isDoubleSided = true
                let node = SCNNode(geometry: mesh.geometry(m)); node.castsShadow = false; node.renderingOrder = layer
                let begin = delay + Float(i) / Float(n) * 0.9
                move(node, after: begin, for: 5.6 - begin) { node, t in node.opacity = CGFloat(min(1, (1 - t) * 6)) }
            }
        }
    }

    // MARK: Snackwings

    private func snackwings(_ report: RulesEngine.HarvestReport, _ state: GameState, _ reveal: (Float) -> Void) -> Float {
        let victim = report.victim ?? 0
        let farms = report.yields.filter { $0.resource == .grain && state.plots[$0.plotID].owner == victim && !$0.stalled }
        let stops = farms.isEmpty ? [V3(0, 0.6, 2.4)] : farms.prefix(4).map { top($0.plotID) }
        let pause: Float = stops.count > 2 ? 1.05 : 1.5
        let end = 1.5 + Float(stops.count) * (pause + 0.45)
        // A cloud of them, off the map, then from farm to farm, and away.
        var path: [(Float, V3)] = [(0, V3(26, 15, -24)), (0.5, V3(22, 12, -18))]
        for (i, s) in stops.enumerated() { let t = 1.5 + Float(i) * (pause + 0.45); path.append((t, s + V3(0, 1.7, 0))); path.append((t + pause, s + V3(0, 1.4, 0))) }
        path.append((end + 1.3, V3(-30, 17, -16)))
        func centre(_ t: Float) -> V3 {
            guard let i = path.lastIndex(where: { $0.0 <= t }) else { return path[0].1 }
            guard i + 1 < path.count else { return path.last!.1 }
            return mix(path[i].1, path[i + 1].1, smooth((t - path[i].0) / (path[i + 1].0 - path[i].0)))
        }
        let begin = time, total = end + 1.3
        for i in 0..<80 {
            let a = Float(i) * 2.399, r = 0.5 + 1.9 * sqrt(Float(i) / 80), pace = 3.4 + Float(i % 7) * 0.5, high = Float(i % 9) * 0.26 - 0.9
            let bug = Self.snackwing()
            move(bug, for: total) { [weak self] n, _ in
                let t = (self?.time ?? 0) - begin, spin = a + t * pace * (i % 2 == 0 ? 1 : -1)
                let c = centre(t - Float(i % 10) * 0.035)
                let p = c + V3(sin(spin) * r, high + sin(t * 7 + a) * 0.35, cos(spin) * r)
                n.simdPosition = p; n.simdScale = V3(repeating: 1.45)
                n.simdEulerAngles = V3(sin(t * 11 + a) * 0.3, spin + (i % 2 == 0 ? .pi / 2 : -.pi / 2), sin(t * 60 + a) * 0.35)
            }
        }
        sound(.swarm)
        cue(2.2) { [weak self] in self?.sound(.swarm) }
        if stops.count > 2 { cue(4.2) { [weak self] in self?.sound(.swarm) } }
        // Close enough to see them chew, far enough to see every farm.
        let low = stops.reduce(stops[0]) { simd_min($0, $1) }, high = stops.reduce(stops[0]) { simd_max($0, $1) }
        let middle = (low + high) / 2, wide = max(high.x - low.x, (high.z - low.z) * 1.5)
        world.glide = 2.2
        world.target = middle + V3(0, 0.8, 0.2)
        world.eye = middle + V3(0, 10.5 + wide * 0.78, 11.5 + wide * 0.66)
        for (i, farm) in farms.prefix(4).enumerated() {
            let at = 1.5 + Float(i) * (pause + 0.45), p = stops[i], view = world.plotViews[farm.plotID], eaten = farm.amount < (farm.normal ?? farm.amount)
            cue(at) { view.hauler?.mood = .sad }
            cue(at + pause * 0.7, must: eaten) { [weak self] in
                if eaten { view.graze(); self?.sound(.lost) } else { view.hauler?.mood = .cheer; self?.sound(.good) }
            }
            cue(at + pause * 0.7) { [weak self] in if eaten { self?.burst(at: p + V3(0, 0.6, 0), [0xFFD24A, 0xE0A92C, 0x8FD14F], count: 18, reach: 2.3, size: 0.13) } }
            say(eaten ? "All eaten!" : "Not tasty enough", at: p + V3(0, 3.4, 0), good: !eaten, size: 1.0, after: at + pause * 0.7, life: end + 1.2 - at - pause * 0.7)
        }
        for farm in farms.dropFirst(4) where farm.amount < (farm.normal ?? farm.amount) { cue(end, must: true) { [weak self] in self?.world.plotViews[farm.plotID].graze() } }
        reveal(end - 0.4)
        cue(end + 0.4) { [weak self] in self?.world.overview() }
        return total
    }

    private static func snackwing() -> SCNNode {
        Workshop.node("snackwing", cell: 0.022) { c in
            c.blend = 0.03
            c.egg(V3(0, 0, 0), V3(0.11, 0.10, 0.24), Paint.hex(0x7ED321)); c.ball(V3(0, 0.05, 0.22), 0.11, Paint.hex(0xF8D93A))
            for s in [Float(1), -1] {
                c.ball(V3(0.07 * s, 0.12, 0.28), 0.055, Paint.hex(0x2B2140), blend: 0.005)
                c.egg(V3(0.24 * s, 0.10, -0.04), V3(0.22, 0.028, 0.12), Paint.hex(0xFF7FC2), turn: V3(0, 0.3 * s, 0.25 * s), blend: 0.015)
            }
        }
    }

    // MARK: Double sunrise

    private func sunrise(_ report: RulesEngine.HarvestReport) -> Float {
        let disc = ball(0xFFB31A, 1.2), glow = halo(0xFF9A2E, size: 34)
        let sun = SCNNode(); sun.addChildNode(disc); sun.addChildNode(glow); disc.simdScale = V3(repeating: 5.2)
        world.glide = 1.5
        world.target = V3(0, 7.5, -16); world.eye = V3(0, 7, 25)
        move(sun, after: 0.5, for: 5.5) { n, t in n.simdPosition = V3(9, -7 + 25 * smooth(min(1, t * 2.6)), -58) }
        for i in 0..<20 { cue(0.8 + Float(i) * 0.09) { [weak self] in self?.light(1 + 0.75 * CGFloat(i) / 19, sky: 1 + 0.2 * CGFloat(i) / 19, color: 0xFFDF9A) } }
        cue(0.6) { [weak self] in self?.sound(.good) }
        world.settlers.forEach { $0.mood = .cheer }
        cue(2.8) { [weak self] in self?.world.overview() }
        for (i, (plot, by)) in changed(report).enumerated() {
            let at = 3.4 + Float(i) * 0.09
            cue(at) { [weak self] in guard let self else { return }; self.world.plotViews[plot].hauler?.mood = .cheer; self.burst(at: self.top(plot) + V3(0, 0.8, 0), [0xFFF0A0, 0x7FFFF0, 0xFFC93A], count: 12, reach: 2, size: 0.15); if i < 8 { self.sound(.harvest(i)) } }
            say("+\(by)", at: top(plot) + V3(0, 2, 0), good: true, size: 1.5, after: at, life: 6 - at)
        }
        return 6.1
    }

    // MARK: Lemonade rain

    private func lemonade(_ report: RulesEngine.HarvestReport) -> Float {
        world.overview()
        for i in 0..<12 { cue(0.2 + Float(i) * 0.08) { [weak self] in self?.light(1 - 0.22 * CGFloat(i) / 11, sky: 1, color: 0xFFE97A) } }
        var drops = Mesh(); var rng = RNG(seed: 5)
        func random(_ a: Float, _ b: Float) -> Float { a + (b - a) * Float(rng.next(int: 10_000)) / 10_000 }
        for _ in 0..<1300 {
            let p = SIMD2(random(-25, 25), random(-18, 19)), base = random(0, 1), w: Float = 0.055, h = random(0.8, 1.5)
            for d in [V3(w, 0, 0), V3(0, 0, w)] {
                let k = UInt32(drops.positions.count)
                for (s, y) in [(Float(-1), Float(0)), (1, 0), (-1, h), (1, h)] { drops.positions.append(V3(p.x, y, p.y) + d * s); drops.normals.append(V3(0, 1, 0)); drops.colors.append(V3(1, 1, 1)); drops.sway.append(base) }
                drops.indices += [k, k + 1, k + 2, k + 1, k + 3, k + 2]
            }
        }
        let m = Materials.glow(Paint.ns(0xFFE23D), 1.05); m.isDoubleSided = true; m.transparency = 0.85
        m.shaderModifiers = [.geometry: "#pragma body\n_geometry.position.y += fmod(_geometry.texcoords[0].x * 24.0 + 24.0 - fmod(scn_frame.time * 17.0, 24.0), 24.0) - 2.5;"]
        let rain = SCNNode(geometry: drops.swayingGeometry(m)); rain.castsShadow = false
        move(rain, after: 0.3, for: 5.2) { n, t in n.opacity = CGFloat(min(1, t * 8) * min(1, (1 - t) * 6)) }
        // Fizzy splashes.
        for i in 0..<70 {
            let p = SIMD2(random(-19, 19), random(-14, 14)), g = V3(p.x, max(Terrain3D.height(p.x, p.y), Terrain3D.waterLevel + Terrain3D.planet(p)) + 0.1, p.y)
            let ring = SCNNode(geometry: { let t = SCNTorus(ringRadius: 0.5, pipeRadius: 0.05); t.materials = [Materials.glow(Paint.ns(0xFFF3A0), 1.1)]; return t }()); ring.castsShadow = false
            move(ring, after: 0.7 + Float(i) * 0.062, for: 0.6) { n, t in n.simdPosition = g; n.simdScale = V3(0.2 + t * 1.3, 1, 0.2 + t * 1.3); n.opacity = CGFloat(1 - t) }
        }
        sound(.rain); cue(2.4) { [weak self] in self?.sound(.rain) }
        for (i, (plot, by)) in changed(report).enumerated() {
            let at = 2.2 + Float(i % 12) * 0.08, p = top(plot)
            cue(at) { [weak self] in
                guard let self else { return }
                self.world.plotViews[plot].hauler?.mood = by > 0 ? .cheer : .sad
                self.burst(at: p + V3(0, 0.8, 0), by > 0 ? [0x9BE04A, 0xFFE23D] : [0xFFFFFF, 0x7FFFF0, 0x2B2140], count: 10, reach: 1.8, size: 0.14)
                if i < 6 { self.sound(by > 0 ? .harvest(i) : .stalled) }
            }
            say(by > 0 ? "+\(by)" : "Bzzt! \(by)".replacingOccurrences(of: "-", with: "−"), at: p + V3(0, 2, 0), good: by > 0, size: 1.4, after: at, life: 5.4 - at)
        }
        return 5.7
    }

    // MARK: Fire at the Depot

    private func fire() -> Float {
        world.glide = 2.2
        world.target = V3(0, 2.6, -2.4); world.eye = V3(0.6, 7.6, 12.2)
        sound(.alarm); cue(1.0) { [weak self] in self?.sound(.fire) }; cue(3.2) { [weak self] in self?.sound(.fire) }
        world.settlers.forEach { $0.mood = .sad }
        figures.isHidden = true
        cue(6.2) { [weak self] in self?.world.overview() }
        let shops = world.spots.compactMap { s -> SIMD2<Float>? in if case .outfitter = s.kind { return s.position }; return nil }
        let colors: [[UInt32]] = [[0xFF5A4F, 0xFFD23D], [0x4FC3FF, 0xFFFFFF], [0xFF7FC2, 0xFFE27A], [0x7BE07A, 0xC79BFF]]
        for (i, s) in shops.enumerated() {
            let roof = Terrain3D.ground(s) + V3(0, 1.75, 0)
            for (k, d) in [V3(0, 0.45, 0), V3(-0.55, 0.15, 0.3), V3(0.55, 0.12, 0.35), V3(-0.2, 0.1, 0.65), V3(0.25, 0.2, 0.6)].enumerated() { flame(at: roof + d, size: [1.15, 0.75, 0.8, 0.6, 0.7][k], from: 0.5 + Float(i) * 0.3 + Float(k) * 0.15, until: 5.6 + Float(i) * 0.25, phase: Float(i * 3 + k)) }
            for k in 0..<13 { smoke(at: roof + V3(0, 1.8, -0.3), color: k % 2 == 0 ? 0x6E6480 : 0x8E839F, size: 0.62, after: 0.8 + Float(i) * 0.3 + Float(k) * 0.38) }
            // Somebody stacked the fireworks next to the toaster.
            for k in 0..<2 {
                let at = 1.5 + Float(i) * 0.34 + Float(k) * 1.5, peak = roof + V3(sin(Float(i * 2 + k) * 2.1) * 1.8, 2.6 + Float((i + k) % 3) * 0.8, 0)
                move(ball(0xFFF0A0, 1.2), after: at - 0.35, for: 0.35) { n, t in n.simdPosition = mix(roof, peak, t); n.simdScale = V3(0.09, 0.28, 0.09) }
                burst(at: peak, colors[(i + k) % 4], count: 26, reach: 2.0, size: 0.13, after: at, life: 1.0, up: 0.1, fall: 0.5)
                cue(at) { [weak self] in self?.sound(.firework) }
            }
            say("Sold out", at: Terrain3D.ground(s) + V3(0, 1.1, 1.3), good: false, size: 0.62, after: 2.7 + Float(i) * 0.12, life: 4.0)
        }
        // PIP to the rescue, with a very small bucket.
        let pip = world.pip.root
        world.pip.mood = .talk
        move(pip, after: 0.6, for: 6, keep: true, waits: true) { n, t in
            let x = sin(t * 15) * 4.4
            n.simdPosition = Terrain3D.ground(SIMD2(x, -0.9)) + V3(0, 2.6 + sin(t * 40) * 0.2, 0)
            n.simdEulerAngles = V3(0, cos(t * 15) * 0.9, 0)
        }
        for k in 0..<26 {
            let at = 1.2 + Float(k) * 0.18
            cue(at) { [weak self] in guard let self else { return }; self.burst(at: pip.simdPosition + V3(0, 0.2, -0.4), [0x7FD8FF, 0xFFFFFF], count: 5, reach: 1.1, size: 0.10, life: 0.5, up: 0.2, fall: 1.6) }
        }
        for (i, s) in shops.enumerated() { for k in 0..<4 { smoke(at: Terrain3D.ground(s) + V3(0, 2.6, 0.2), color: 0xFFFFFF, size: 0.8, after: 5.5 + Float(i) * 0.25 + Float(k) * 0.08, rise: 2, life: 0.9) } }
        return 7.2
    }

    // MARK: Incoming!

    private func meteor(_ report: RulesEngine.HarvestReport, _ state: GameState, _ settle: (Float) -> Void, _ reveal: (Float) -> Void) -> Float {
        let hit: Float = 2.3
        let plot = report.struckPlot
        let p = plot.map(top) ?? Terrain3D.ground(SIMD2(7.5, -22))
        world.glide = 2.6
        if plot == nil { world.target = p + V3(-3, 2, 6); world.eye = p + V3(-8, 13, 32) }
        else { world.target = p + V3(0, 1.4, 0); world.eye = p + V3(0, 13.5, 11) }
        sound(.alarm); cue(0.9) { [weak self] in self?.sound(.whoosh) }
        // A circle closes in on the unlucky spot.
        for k in 0..<4 {
            let ring = SCNNode(geometry: { let t = SCNTorus(ringRadius: 1, pipeRadius: 0.07); t.ringSegmentCount = 60; t.materials = [Materials.glow(Paint.ns(0xFF3B30), 1.2)]; return t }()); ring.castsShadow = false
            move(ring, after: 0.3 + Float(k) * 0.45, for: 0.6) { n, t in n.simdPosition = p + V3(0, 0.45, 0); n.simdScale = V3(2.6 - 2.0 * t, 1, 2.6 - 2.0 * t); n.opacity = CGFloat(min(1, t * 4)) }
        }
        if let plot { world.plotViews[plot].hauler?.mood = .sad; say("Hm?", at: p + V3(0, 1.9, 0), size: 0.7, after: 1.0, life: 1.1) }
        let rock = SCNNode(); rock.add(Props.tuft(2).scaled(3.2)); let fireball = ball(0xFF8A2E, 1.2); fireball.simdScale = V3(repeating: 0.95); fireball.opacity = 0.7; rock.addChildNode(fireball); rock.addChildNode(halo(0xFF9A3D, size: 5))
        let from = p + V3(-13, 25, -17)
        move(rock, after: 1.1, for: hit - 1.1) { n, t in n.simdPosition = mix(from, p + V3(0, 0.4, 0), t * t * 0.4 + t * 0.6) }
        for k in 0..<30 {
            let t = Float(k) / 30, at = 1.1 + t * (hit - 1.1)
            smoke(at: mix(from, p + V3(0, 0.4, 0), t * t * 0.4 + t * 0.6), color: [0xFFC23D, 0xFF7A2E, 0xC9B9D6][k % 3], size: 0.55, after: at, rise: 0.6, life: 0.8)
        }
        cue(hit) { [weak self] in
            guard let self else { return }
            self.sound(.boom); self.world.rumble(2.6)
            self.burst(at: p + V3(0, 0.6, 0), [0xFFF0A0, 0xFFB23D, 0xFF6A2E], count: 40, reach: 5, size: 0.42, life: 1.0)
            self.burst(at: p + V3(0, 0.3, 0), [0x8A5A3C, 0x6B4A54, 0xC98850], count: 26, reach: 3.6, size: 0.24, life: 1.3, fall: 2.2)
            let flash = self.ball(0xFFF6D0, 1.3)
            self.move(flash, for: 0.4) { n, t in n.simdPosition = p + V3(0, 0.6, 0); n.simdScale = V3(repeating: 0.5 + 3.6 * smooth(t)); n.opacity = CGFloat(1 - t) }
            // The hole it leaves.
            for (i, (r, color)) in [(Float(1.95), UInt32(0xC98850)), (1.5, 0x6B4436), (1.0, 0x3A2440)].enumerated() { self.heaps.addChildNode(self.patch(SIMD2(p.x, p.z), r, color, lift: 0.12 + Float(i) * 0.04, order: 4 + i)) }
            for k in 0..<10 { self.smoke(at: p + V3(0, 0.4, 0), color: 0x8E839F, size: 0.7, after: 0.3 + Float(k) * 0.25, rise: 4) }
            // Cartoon physics: the hauler is fine, just somewhere else now.
            if let plot, let h = self.world.plotViews[plot].release() {
                self.runaway = h; h.mood = .cheer
                self.move(h.root, for: 1.9) { n, t in
                    n.simdPosition = p + V3(10 * t, 0.5 + 24 * t - 8 * t * t, -16 * t)
                    n.simdEulerAngles = V3(t * 17, t * 9, 0); n.simdScale = V3(repeating: 0.85)
                }
                self.say("Wheeee!", at: p + V3(1.6, 3.4, -1), size: 0.8, after: 0.35, life: 1.3)
            }
        }
        settle(hit + 0.02); reveal(hit + 0.9)
        if let plot, state.mode.hasLumite, state.plots[plot].terrain != .river {
            cue(hit + 1.4) { [weak self] in
                guard let self else { return }
                self.sound(.good)
                for k in 0..<5 { let a = Float(k) * 1.26, gem = Critters.crystals(scale: 0.8 + Float(k % 2) * 0.35); let q = p + V3(sin(a) * 0.75, 0.1, cos(a) * 0.75)
                    self.move(gem, after: Float(k) * 0.1, for: 0.35, keep: true, in: self.heaps) { n, t in n.simdPosition = q; n.simdScale = V3(repeating: max(0.01, t + sin(t * .pi) * 0.4)) } }
                self.say("Lumite!", at: p + V3(0, 2.3, 0), good: true, after: 0.3, life: 1.9)
            }
        }
        cue(5.3) { [weak self] in self?.world.overview() }
        return 6.1
    }

    // MARK: Hauler on the loose

    private func escape(_ report: RulesEngine.HarvestReport, _ state: GameState, _ settle: @escaping (Float) -> Void, _ reveal: (Float) -> Void) -> Float {
        guard let plot = report.struckPlot, let h = world.plotViews[plot].release() else { settle(0.1); reveal(0.8); world.overview(); return 2.5 }
        let p = top(plot), out: Float = p.x < 0 ? -1 : 1
        runaway = h
        props.addChildNode(h.root)
        h.root.simdPosition = p; h.mood = .talk
        world.glide = 2.4
        world.target = p + V3(0, 1, 0); world.eye = p + V3(-out * 1.5, 6.2, 9.5)
        sound(.grummle)
        say("Freedom?", at: p + V3(0, 2.2, 0), size: 0.8, after: 0.7, life: 1.2)
        say("FREEDOM!", at: p + V3(0, 2.2, 0), size: 0.95, after: 1.9, life: 1.4)
        cue(1.9) { [weak self] in h.mood = .cheer; self?.sound(.caught) }
        // Straight over the fields and off the edge of the map.
        let goal = SIMD2(p.x + out * 24, p.z - 5), start = SIMD2(p.x, p.z)
        cue(2.9) { [weak self] in
            h.mood = .idle; h.speed = 1.6
            self?.world.glide = 1.4; self?.world.target = p + V3(out * 7, 1, -1.5); self?.world.eye = p + V3(out * 0.5, 7.2, 12.5)
        }
        move(h.root, after: 2.9, for: 3.6, waits: true) { n, t in
            let q = start + (goal - start) * t, on = abs(q.x) < 34 ? Terrain3D.ground(q) : Terrain3D.ground(SIMD2(q.x < 0 ? -34 : 34, q.y))
            n.simdPosition = V3(q.x, on.y, q.y); n.simdEulerAngles = V3(0, atan2(goal.x - start.x, goal.y - start.y), 0)
        }
        for k in 0..<14 { let t = Float(k) / 14, q = start + (goal - start) * t; smoke(at: Terrain3D.ground(SIMD2(simd_clamp(q.x, -34, 34), q.y)) + V3(0, 0.1, 0), color: 0xF3E3C3, size: 0.32, after: 2.95 + t * 3.6, rise: 0.8, life: 0.7) }
        say("Bye!", at: p + V3(out * 5, 2.4, -1), size: 0.9, after: 3.7, life: 1.3)
        cue(3.6) { [weak self] in self?.sound(.lost) }
        settle(2.95); reveal(3.6)
        return 6.3
    }

    // MARK: The Magpie Fleet

    private func raiders(_ report: RulesEngine.HarvestReport, _ state: GameState, _ reveal: (Float) -> Void) -> Float {
        let loot: Resource = state.mode.pirateTargetsLumite ? .lumite : .ferrite
        world.overview()
        world.target += V3(0, 1.6, 0)
        let ship = Self.magpie(); raider = ship
        props.addChildNode(ship.root)
        ship.root.simdScale = V3(repeating: 1.75)
        let hover = V3(0, 9, 5.2)
        // Everything that will be taken: piles on the land, then pockets.
        var takes: [(V3, SCNNode)] = []
        for (plot, pile) in piles { for (i, unit) in pile.enumerated() where unit.type == loot { takes.append((slot(plot, i), unit.node)) } }
        takes.sort { $0.0.x < $1.0.x }
        for (pid, h) in report.perPlayer.enumerated() where pid < world.settlers.count {
            let out = report.yields.filter { state.plots[$0.plotID].owner == pid && $0.resource == loot }.reduce(0) { $0 + $1.amount }
            for k in 0..<min(6, max(0, (h.stolen?[loot] ?? 0) - out)) { takes.append((world.settlers[pid].root.simdPosition + V3(Float(k % 3) * 0.3 - 0.3, 1, 0.2), Props.goods(loot))) }
        }
        if let shop = world.spots.first(where: { $0.kind == .outfitter(loot) }) { for k in 0..<3 { takes.append((Terrain3D.ground(shop.door) + V3(Float(k) * 0.4 - 0.4, 0.8, 0), Props.goods(loot))) } }
        let suck: Float = 2.7, spread = min(3.4, 1.2 + Float(takes.count) * 0.13), done = suck + spread + 0.7, total = done + 2.6

        sound(.alarm); cue(0.5) { [weak self] in self?.sound(.whoosh) }
        world.settlers.forEach { $0.mood = .talk }
        move(ship.root, for: total) { n, t in
            let s = t * total
            let enter = smooth(min(1, s / 1.9)), leave = max(0, (s - done - 1.0) / 1.6)
            var p = mix(V3(-44, 22, -20), hover, enter)
            p += V3(sin(s * 1.6) * 0.5, sin(s * 2.3) * 0.35, 0) * enter
            p += V3(48, 13, -22) * leave * leave
            n.simdPosition = p
            n.simdEulerAngles = V3(-0.5 * enter * (1 - min(1, leave)), mix(0.9, 0, enter) + leave * 1.2, (1 - enter) * -0.35 - leave * 0.4 + sin(s * 1.6) * 0.04)
        }
        say("Good evening!", at: hover + V3(0, 1.2, 4.6), size: 1.5, after: 1.7, life: 1.5)
        // The vacuum cleaner.
        let floor = Terrain3D.ground(SIMD2(0, 5.2)).y, height = hover.y - floor - 1
        let beam = SCNNode(geometry: { let c = SCNCone(topRadius: 0.7, bottomRadius: 4.6, height: CGFloat(height)); c.radialSegmentCount = 48; let m = Materials.glow(Paint.ns(0xFFF3B0)); m.isDoubleSided = true; m.writesToDepthBuffer = false; m.transparency = 0.4; c.materials = [m]; return c }())
        beam.castsShadow = false
        move(beam, after: suck - 0.3, for: spread + 1.2) { n, t in
            n.simdPosition = V3(hover.x, floor + height / 2, hover.z)
            let k = min(1, t * 7) * min(1, (1 - t) * 7); n.simdScale = V3(k, 1, k) * (1 + 0.04 * sin(t * 60)); n.opacity = CGFloat(k)
        }
        cue(suck - 0.3) { [weak self] in self?.sound(.vacuum); self?.world.settlers.forEach { $0.mood = .sad }; self?.world.rumble(0.5) }
        if spread > 2 { cue(suck + 1.7) { [weak self] in self?.sound(.vacuum) } }
        for (i, (from, goods)) in takes.enumerated() {
            let at = suck + spread * Float(i) / Float(max(1, takes.count))
            let mine = goods.parent != nil
            let fly: (SCNNode, Float) -> Void = { n, t in
                let k = t * t, swirl = (1 - k) * sin(t * .pi) * 2.2
                n.simdPosition = mix(from, hover + V3(0, -1, 0), k) + V3(sin(t * 11 + Float(i)) * swirl * 0.4, 0, cos(t * 11 + Float(i)) * swirl * 0.4)
                n.simdEulerAngles = V3(t * 7, t * 9, 0); n.simdScale = V3(repeating: 1.75 * max(0.01, 1 - k * 0.6))
            }
            if mine { cue(at) { [weak self] in self?.move(goods, for: 0.8, fly) } } else { move(goods, after: at, for: 0.8, fly) }
            if i % max(1, takes.count / 12) == 0 { cue(at + 0.75) { [weak self] in self?.sound(.pop) } }
        }
        for (plot, pile) in piles where pile.contains(where: { $0.type == loot }) {
            cue(suck + spread * 0.8, must: true) { [weak self] in
                guard let self else { return }
                self.piles[plot]?.forEach { $0.node.removeFromParentNode() }; self.piles[plot] = []
                self.tally(plot, "stolen", ink: 0xFFFFFF, plate: 0xD6455D, size: 1.3)
                self.world.plotViews[plot].hauler?.mood = .sad
            }
        }
        reveal(suck + spread * 0.8)
        let empty = report.perPlayer.allSatisfy { ($0.stolen?[loot] ?? 0) == 0 }
        say(empty ? "Oh. Is that all?" : "Thank you! Bye!", at: hover + V3(0, 1.2, 4.6), size: 1.5, after: done - 0.2, life: 1.5)
        cue(done + 1.0) { [weak self] in self?.sound(.whoosh); self?.sound(.sadTrombone) }
        return total
    }

    /// A spaceship with a beak and an eye for shiny things.
    static func magpie() -> Creature {
        let c = Creature(seed: 2)
        let night = Paint.hex(0x2A2F5E), snow = Paint.hex(0xFDFBFF), teal = Paint.hex(0x1FB5C9), gold = Paint.hex(0xFFB92E), steel = Paint.hex(0x8C93B5)
        c.body.addChildNode(Workshop.node("magpie", cell: 0.034, finish: "metal", material: { Materials.clay(.white, rough: 0.32, metal: 0.15) }) { k in
            k.blend = 0.12
            k.egg(V3(0, 0, 0), V3(1.5, 0.62, 1.7), night)
            k.egg(V3(0, -0.22, 0.1), V3(1.35, 0.5, 1.5), snow, blend: 0.05)
            k.ball(V3(0, 0.35, 1.25), 0.80, night, blend: 0.2)
            k.tube([V3(0, 0.28, 1.85), V3(0, 0.22, 2.35), V3(0, 0.06, 2.72)], 0.30, 0.06, gold, blend: 0.03)
            // Tail, long and proud.
            for s in [Float(-1), 0, 1] { k.egg(V3(s * 0.38, 0.14, -2.35 - (1 - abs(s)) * 0.35), V3(0.30, 0.10, 1.15), s == 0 ? teal : night, turn: V3(0.1, -s * 0.22, 0), blend: 0.05) }
            k.ring(V3(0, -0.02, 0), 1.62, 0.12, steel, blend: 0.03)
            k.drum(V3(0, -0.78, 0), radius: 0.42, top: 0.66, height: 0.5, round: 0.05, steel, blend: 0.05)
            k.limb(V3(0, 0.5, -0.5), V3(0, 1.85, -0.6), 0.05, 0.04, steel, blend: 0.02)
        })
        for s in [Float(-1), 1] {
            let wing = Workshop.node("magpie-wing\(s)", cell: 0.034, finish: "metal", material: { Materials.clay(.white, rough: 0.32, metal: 0.15) }) { k in
                k.blend = 0.08
                k.egg(V3(s * 0.95, 0, -0.1), V3(1.15, 0.12, 0.72), snow)
                for i in 0..<3 { k.egg(V3(s * (1.45 + Float(i) * 0.24), 0.02, -0.35 - Float(i) * 0.02 + Float(2 - i) * 0.3), V3(0.72, 0.10, 0.22), i == 1 ? teal : night, turn: V3(0, s * (0.15 + Float(i) * 0.12), 0)) }
            }
            c.body.add(wing, at: V3(s * 1.1, 0.12, -0.15))
            c.sway(wing, axis: V3(0, 0, s), reach: 0.28, pace: 5)
            c.eye(in: c.body, at: V3(s * 0.40, 0.85, 1.62), radius: 0.34, iris: 0xFFB800, skin: night, open: -0.45, look: V3(-0.35, s * 0.3, 0), tilt: s * 0.3)
        }
        for i in 0..<10 {
            let a = Float(i) / 10 * 2 * .pi, lamp = SCNNode(geometry: SCNSphere(radius: 0.12)); lamp.geometry!.materials = [Materials.glow(Paint.ns(i % 2 == 0 ? 0xFF5A8A : 0xFFE24A), 1.2)]; lamp.castsShadow = false
            c.body.add(lamp, at: V3(sin(a) * 1.68, 0.06, cos(a) * 1.68))
        }
        // The flag: a skull with a monocle would be rude, so it is a teaspoon.
        let flag = SCNNode(geometry: SCNPlane(width: 1.05, height: 0.68))
        let cloth = Materials.glow(.white); cloth.isDoubleSided = true
        cloth.diffuse.contents = Canvas.image(256, 168) { g, size in
            g.setFillColor(Paint.ns(0x2B2140).cgColor); g.fill(CGRect(origin: .zero, size: size))
            g.setFillColor(Paint.ns(0xFFF8E6).cgColor)
            for s in [CGFloat(1), -1] { g.saveGState(); g.translateBy(x: 128, y: 84); g.rotate(by: s * 0.8); g.fill(CGRect(x: -6, y: -20, width: 12, height: 78)); g.fillEllipse(in: CGRect(x: -19, y: -66, width: 38, height: 54)); g.restoreGState() }
        }
        flag.geometry!.materials = [cloth]
        c.body.add(flag, at: V3(0.56, 1.52, -0.6))
        c.height = 2.2
        return c
    }
}
