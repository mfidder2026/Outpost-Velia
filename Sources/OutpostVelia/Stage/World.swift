import SceneKit
import AppKit
import simd
import Forge
import GameCore

/// Velia herself: the map, Haven, everybody's land and the settlers on it.
final class World {
    static let settlerScale: Float = 0.66

    struct Spot {
        enum Kind: Equatable { case outfitter(Resource), saloon, corral }
        var kind: Kind
        var position: SIMD2<Float>
        /// Where to stand to be served.
        var door: SIMD2<Float>
    }

    let scene = SCNScene()
    let camera = Light.camera(fov: 36)
    private(set) var settlers: [Creature] = []
    private(set) var spots: [Spot] = []
    /// What nobody walks through, and how wide it is. The town's own change as it grows.
    private var obstacles: [(SIMD2<Float>, Float)] = [], townObstacles: [(SIMD2<Float>, Float)] = []
    private(set) var plotViews: [PlotView] = []
    private(set) lazy var harvest = HarvestShow(self)
    private(set) lazy var theatre = Theatre(self)
    /// How hard the houses are wobbling, 0...1.
    var quake: Float = 0
    private let frame = SCNNode()
    private let grummle = Critters.grummle()
    private var grummleUp: Float = 0
    private var led: Creature?
    private var ledType: Resource?
    private let town = SCNNode()
    /// Shops and the square; hidden in the story of the old days.
    private let haven = SCNNode()
    private var townLevel = -1
    private var tags: [Resource: SCNNode] = [:]
    private var effects: [(node: SCNNode, age: Float, life: Float, step: (SCNNode, Float) -> Void)] = []
    private var mood: Story.Mood?
    private var clock: Float = 0
    let ship = Props.ship()
    let pip = Critters.pip()

    // Camera: eased toward `eye` looking at `target`.
    var eye = V3(0, 33, 26), target = V3(0, -1, 1)
    private var crane = Crane(eye: V3(0, 33, 26), target: V3(0, -1, 1))
    var glide: Float = 2.4
    private var shake: Float = 0

    // MARK: Building the world

    init(state: GameState?) {
        scene.rootNode.addChildNode(camera)
        let ground = SCNNode(geometry: Terrain3D.mesh.swayingGeometry(Terrain3D.groundMaterial(layered: true)))
        scene.rootNode.addChildNode(ground)
        scene.rootNode.addChildNode(Terrain3D.water())
        scene.rootNode.addChildNode(town)
        scene.rootNode.addChildNode(haven)
        haven.addChildNode(Terrain3D.plaza())
        haven.addChildNode(Terrain3D.gridLines())
        plantEverything()
        buildHaven()
        ship.simdPosition = Terrain3D.ground(SIMD2(-4, -19)) + V3(0, -0.05, 0)
        ship.simdScale = V3(repeating: 1.15)
        scene.rootNode.addChildNode(ship)
        grummle.root.simdScale = V3(repeating: 0.8)
        grummle.root.isHidden = true
        scene.rootNode.addChildNode(grummle.root)
        pip.root.simdScale = V3(repeating: 0.8)
        pip.root.simdPosition = Terrain3D.ground(Self.pipSpot) + V3(0, 0.3, 0)
        scene.rootNode.addChildNode(pip.root)
        buildFrame()
        for id in 0..<44 { plotViews.append(PlotView(id: id, in: scene.rootNode)) }
        set(mood: .day)
        if let state { populate(state); sync(state) }
    }

    func set(mood new: Story.Mood) {
        guard new != mood else { return }
        mood = new
        let look = switch new { case .dawn: Light.dawn; case .day: Light.day; case .golden: Light.golden; case .dusk: Light.dusk; case .aurora: Light.aurora }
        Light.install(look, in: scene, reach: 30, fog: 66...150, seenBy: camera)
    }

    private func plantEverything() {
        var meadow = Mesh(), woods = Mesh()
        var rng = RNG(seed: 11)
        func random(_ a: Float, _ b: Float) -> Float { a + (b - a) * Float(rng.next(int: 10_000)) / 10_000 }
        func mesh(_ node: SCNNode) -> String { node.name ?? "" }
        _ = mesh
        let tufts = (0..<4).map { Props.tuftMesh($0) }, trees = (0..<5).map { Props.treeMesh($0) }

        for _ in 0..<1500 {
            let p = SIMD2(random(-34, 34), random(-30, 27))
            if max(abs(p.x), abs(p.y)) < 5.6 || Terrain3D.shore(p) < 0.25 || Terrain3D.rockiness(p) > 0.5 { continue }
            let inside = abs(p.x) < 20 && abs(p.y) < 15
            let kind = rng.next(int: 10) < 6 ? 0 : 1 + rng.next(int: 3)
            if inside {
                // Keep the middle of a plot free for its hauler.
                let q = SIMD2(abs((p.x + 20).truncatingRemainder(dividingBy: 5) - 2.5), abs((p.y + 15).truncatingRemainder(dividingBy: 5) - 2.5))
                if max(q.x, q.y) < 1.75 || max(q.x, q.y) > 2.3 && kind == 2 { continue }
            }
            meadow.add(tufts[kind], at: Terrain3D.ground(p), heading: random(0, 6.28), scale: random(0.7, 1.25) * (kind == 2 ? 0.8 : 1), stiff: kind == 2 ? 0 : 1)
        }
        for _ in 0..<420 {
            let p = SIMD2(random(-42, 42), random(-38, 30))
            if abs(p.x) < 20.8 && abs(p.y) < 15.8 { continue }
            if Terrain3D.shore(p) < 0.6 || Terrain3D.rockiness(p) > 0.4 || simd_distance(p, SIMD2(-4, -19)) < 4.5 { continue }
            let near = simd_length(p) < 33
            if !near && rng.next(int: 3) != 0 { continue }
            let kind = Int((Noise.value(V3(p.x * 0.12, 5, p.y * 0.12)) + 1) * 2.4 + random(0, 1.2)) % 5
            woods.add(trees[kind], at: Terrain3D.ground(p), heading: random(0, 6.28), scale: random(0.75, 1.35), stiff: 0.28)
        }
        // A few lone trees on the map, always in the corner of a plot.
        for (i, p) in [SIMD2<Float>(-12.1, -5.6), SIMD2(-7.7, 12.2), SIMD2(2.8, -12.2), SIMD2(7.3, 2.6), SIMD2(17.3, -12.6), SIMD2(-17.4, 2.3), SIMD2(2.4, 12.7), SIMD2(-2.7, -7.8), SIMD2(17.6, -2.6), SIMD2(-12.6, 7.4), SIMD2(7.6, -7.9)].enumerated() {
            let centre = SIMD2((p.x / 5).rounded(.down) * 5 + 2.5, (p.y / 5).rounded(.down) * 5 + 2.5)
            woods.add(trees[i % 5], at: Terrain3D.ground(centre + SIMD2(1.9, p.y > 10 ? 1.9 : -1.9)), heading: Float(i), scale: 0.55, stiff: 0.28)
        }
        let wind = """
        #pragma body
        float w = _geometry.texcoords[0].x;
        float2 at = _geometry.position.xz;
        float gust = sin(scn_frame.time * 1.5 + at.x * 0.35 + at.y * 0.25) + 0.5 * sin(scn_frame.time * 3.3 + at.x * 1.3);
        _geometry.position.x += gust * 0.045 * w;
        _geometry.position.z += gust * 0.025 * w;
        """
        for plants in [meadow, woods] {
            let m = Materials.clay(.white, rough: 0.85, grain: .stone)
            m.shaderModifiers?[.geometry] = wind
            scene.rootNode.addChildNode(SCNNode(geometry: plants.swayingGeometry(m)))
        }
    }

    private func place(_ node: SCNNode, _ p: SIMD2<Float>, facing: Float = 0, scale: Float = 1, block: Float = 0, in parent: SCNNode? = nil) {
        node.simdPosition = Terrain3D.ground(p)
        node.simdEulerAngles = V3(0, facing, 0)
        node.simdScale = V3(repeating: scale)
        (parent ?? scene.rootNode).addChildNode(node)
        guard block > 0 else { return }
        if parent === town { townObstacles.append((p, block)) } else { obstacles.append((p, block)) }
    }

    private func buildHaven() {
        for (i, r) in Resource.allCases.enumerated() {
            let p = SIMD2(Float(i) * 2.55 - 3.825, -3.15 + abs(Float(i) - 1.5) * 0.45)
            let turn = -(Float(i) - 1.5) * 0.20
            place(Props.house(Props.House(rawValue: r.rawValue)!), p, facing: turn, scale: 0.92, block: 0.86, in: haven)
            spots.append(.init(kind: .outfitter(r), position: p, door: p + SIMD2(sin(turn), cos(turn)) * 1.45))
            let tag = SCNNode()
            tag.simdPosition = Terrain3D.ground(p) + V3(sin(turn) * 1.0, 1.85, cos(turn) * 1.0)
            haven.addChildNode(tag)
            tags[r] = tag
        }
        let saloon = SIMD2<Float>(-3.9, 1.35)
        place(Props.house(.saloon), saloon, facing: 0.75, scale: 1.02, block: 1.1, in: haven)
        spots.append(.init(kind: .saloon, position: saloon, door: saloon + SIMD2(sin(0.75), cos(0.75)) * 1.6))
        obstacles.append((Self.pipSpot, 0.26))
        // Haulers are handed over at the gate; nobody walks through the fence.
        let corral = SIMD2<Float>(3.95, 1.6)
        place(Props.corral(), corral, scale: 1, block: Props.fence + 0.08, in: haven)
        spots.append(.init(kind: .corral, position: corral, door: corral - SIMD2(Props.fence + 0.5, 0)))
        for (i, p) in [SIMD2<Float>(3.5, 1.1), SIMD2(4.5, 1.9)].enumerated() {
            let spare = Workshop.coarse(1.6) { Critters.hauler(nil, seed: i + 3) }
            place(spare.root, p, facing: Float(i) * 2 - 0.6, scale: 0.55, in: haven)
            idlers.append(spare)
        }
    }
    private static let pipSpot = SIMD2<Float>(-2.55, 3.75)
    private var idlers: [Creature] = []
    /// Everything alive in this scene.
    var folk: [Creature] { settlers + [pip, grummle] + idlers + (led.map { [$0] } ?? []) + plotViews.compactMap(\.hauler) + bolters.map(\.who) + theatre.actors }
    /// Where each settler last staked a claim.
    var lastClaim: [Int: Int] = [:]
    private var hintNodes: [Int: (String, SCNNode)] = [:]
    private var rocks: SCNNode?

    /// Before the settlers came there was nothing but PIP and the rocks it had catalogued.
    func town(hidden: Bool) {
        town.isHidden = hidden; haven.isHidden = hidden
        for v in plotViews { v.hide(hidden) }
    }

    func signs(hidden: Bool) { plotViews.forEach { $0.sign(hidden: hidden) } }

    func lonelyPip(_ alone: Bool) {
        rocks?.removeFromParentNode(); rocks = nil
        pip.mood = alone ? .sad : .idle
        pip.root.simdPosition = Terrain3D.ground(alone ? SIMD2(0.4, 2.9) : Self.pipSpot) + V3(0, 0.3, 0)
        guard alone else { return }
        let n = SCNNode()
        for (i, (name, x, z)) in [("No. 1", Float(-1.5), Float(2.1)), ("No. 2", 2.1, 2.2), ("No. 14", -2.9, 0.2), ("No. 207", 3.9, 0.5), ("Margaret", 0.7, -0.6)].enumerated() {
            let rock = Props.tuft(2)
            rock.simdScale = V3(repeating: 1.6 + Float(i % 3) * 0.4); rock.simdEulerAngles = V3(0, Float(i) * 1.3, 0)
            n.add(rock, at: Terrain3D.ground(SIMD2(x, z)))
            n.add(Props.label(name, size: 0.30, ink: 0x1E2A33, plate: 0xF6EEDC), at: Terrain3D.ground(SIMD2(x, z)) + V3(0, 0.85, 0))
        }
        scene.rootNode.addChildNode(n)
        rocks = n
    }

    // MARK: Going home

    private static let pad = SIMD2<Float>(-4, -19)
    private var engines: SCNNode?

    /// The ship on its pad and PIP at its post, as on any other day.
    func land() {
        engines?.removeFromParentNode(); engines = nil
        camera.camera?.screenSpaceAmbientOcclusionIntensity = 1.1
        ship.isHidden = false
        ship.simdPosition = Terrain3D.ground(Self.pad)
        ship.simdEulerAngles = .zero
        pip.root.isHidden = false; pip.root.opacity = 1; pip.root.simdScale = V3(repeating: 0.8)
        lonelyPip(false)
    }

    /// Everybody lines up behind the shops, highest score in front.
    func lineUp(_ order: [Int]) {
        land(); hints([:]); hidePrices(); lead(nil, by: 0); signs(hidden: true)
        boarding = order
        for (i, id) in order.enumerated() {
            stand(id, at: Self.queue(i), heading: .pi)
            settlers[id].root.isHidden = false; settlers[id].root.opacity = 1; settlers[id].mood = .idle
        }
    }
    private var boarding: [Int] = []
    private static func queue(_ i: Int) -> SIMD2<Float> { SIMD2(-3.1 + Float(i) * 0.95, -10.6 + Float(i) * 0.55) }
    private static let firstStep: Float = 1.6, between: Float = 1.5, walk: Float = 3.4, climb: Float = 1.5
    /// Seconds until the hatch closes behind the last of them.
    func boardingTime(withPip: Bool) -> Float { Self.firstStep + Float(boarding.count - 1 + (withPip ? 1 : 0)) * Self.between + Self.walk + Self.climb + 0.6 }

    /// Where everybody is, `t` seconds into the boarding.
    func board(_ t: Float, withPip: Bool) {
        let foot = Self.pad + SIMD2(0, 1.95), hatch = Terrain3D.ground(Self.pad) + V3(0, 1.80, 1.10)
        func go(_ root: SCNNode, from a: SIMD2<Float>, start: Float, lift: Float) -> Float {
            let k = (t - start) / Self.walk, up = (t - start - Self.walk) / Self.climb
            if k <= 0 { return 0 }
            if up <= 0 {
                let q = a + (foot - a) * k
                root.simdPosition = Terrain3D.ground(q) + V3(0, lift, 0)
                turn(root, toward: atan2(foot.x - a.x, foot.y - a.y), 1 / 60)
                return simd_distance(a, foot) / Self.walk / 4.4
            }
            let u = min(1, up), base = Terrain3D.ground(foot) + V3(0, lift, 0)
            // Up the ladder first, then in through the hatch.
            let high = smooth(min(1, u / 0.72)), deep = smooth(max(0, (u - 0.62) / 0.38))
            root.simdPosition = V3(base.x, mix(base.y, hatch.y, high), mix(mix(base.z, hatch.z + 0.42, high), hatch.z - 0.5, deep))
            root.simdEulerAngles = V3(0, .pi, 0)
            root.opacity = CGFloat(1 - smooth((u - 0.78) / 0.2))
            root.isHidden = u >= 1
            return u < 1 ? 0.45 : 0
        }
        for (i, id) in boarding.enumerated() { settlers[id].speed = go(settlers[id].root, from: Self.queue(i), start: Self.firstStep + Float(i) * Self.between, lift: 0) }
        if withPip { _ = go(pip.root, from: Self.pipSpot * SIMD2(0.6, -2.6), start: Self.firstStep + Float(boarding.count) * Self.between, lift: 0.3) }
    }

    /// Engines lit, then up: slowly at first.
    func liftOff(_ t: Float) {
        let ground = Terrain3D.ground(Self.pad), power = smooth(t / 1.4)
        if engines == nil {
            let n = SCNNode()
            for i in 0..<3 {
                let a = Float(i) / 3 * 2 * .pi + .pi / 3, p = V3(sin(a) * 0.42, 0.62, cos(a) * 0.42)
                let flame = Vapour.jet(); flame.name = "flame"
                n.add(flame, at: p)
                n.add(Vapour.glow(0xFFC27A, core: true).scaled(0.9), at: p - V3(0, 0.15, 0))
            }
            let light = SCNLight(); light.type = .omni; light.color = Paint.ns(0xFFB066); light.attenuationEndDistance = 16; light.attenuationFalloffExponent = 2; light.name = "engine"
            let lit = SCNNode(); lit.light = light; n.add(lit, at: V3(0, -0.6, 0))
            ship.addChildNode(n); engines = n
        }
        engines?.childNodes.forEach { c in
            if c.name == "flame" { c.simdScale = V3(0.75, (0.5 + 0.9 * power) * (1 + 0.08 * sin(clock * 37)), 0.75) }
            c.opacity = CGFloat(power); c.light?.intensity = CGFloat(60 * power)
        }
        // Smoke sheets would throw hard corner shadows on the hull.
        camera.camera?.screenSpaceAmbientOcclusionIntensity = 1.1 * CGFloat(1 - smooth(t / 0.5))
        let climb = max(0, t - 1.6)
        ship.simdPosition = ground + V3(sin(clock * 41) * 0.012 * power * (climb < 1 ? 1 : 0.3), 0.55 * climb * climb + 0.05 * climb * climb * climb, 0)
        ship.simdEulerAngles = V3(0, climb * 0.05, sin(climb * 0.5) * 0.012)
        if climb < 3.2, power > 0.2 {
            rumble(0.35)
            smoking += 1
            if smoking % 5 == 0 {
                let a = Float(smoking) * 2.399, out = V3(sin(a), 0, cos(a)), big = 0.9 + 0.5 * power
                effect(Vapour.smoke(0xD9CDBB, smoking), at: ground, life: 3.0) { node, k in
                    let e = 1 - (1 - k) * (1 - k)
                    node.simdPosition = ground + V3(0, 0.35 + 0.9 * e, 0) + out * (0.8 + 4.6 * e)
                    node.simdScale = V3(repeating: big * (0.5 + 1.9 * e))
                    node.opacity = CGFloat(min(1, k * 8) * (1 - k) * 0.62)
                }
            }
        }
    }
    private var smoking = 0

    /// Advice floating over plots: what would this hauler do here?
    func hints(_ wanted: [Int: (String, UInt32)]) {
        for (id, old) in hintNodes where wanted[id]?.0 != old.0 { old.1.removeFromParentNode(); hintNodes[id] = nil }
        for (id, hint) in wanted where hintNodes[id] == nil {
            let n = Props.label(hint.0, size: 0.62, ink: 0xFFFFFF, plate: hint.1)
            scene.rootNode.add(n, at: Terrain3D.ground(plotViews[id].centre) + V3(0, 1.5, 0))
            hintNodes[id] = (hint.0, n)
        }
    }

    /// Haven grows with the colony. The square itself stays clear: that is where
    /// the settlers gather, and where every turn begins.
    func grow(to level: Int) {
        guard level != townLevel else { return }
        townLevel = level
        town.childNodes.forEach { $0.removeFromParentNode() }
        townObstacles = []
        let middle = SIMD2<Float>(0, 1.15)
        if level >= 1 {
            // Every step up adds plants to the ring round the fountain. One round shape: nothing to get caught behind.
            place(Props.fountain(), middle, scale: 0.78, block: 1.24, in: town)
            let n = level * 2 + 2
            for i in 0..<n {
                let a = (Float(i) + 0.5) / Float(n) * 2 * .pi
                place(Props.planter(i), middle + SIMD2(sin(a), cos(a)) * 1.03, facing: a, scale: 0.86, in: town)
            }
        } else {
            place(Props.campfire(), middle, block: 0.5, in: town)
            townObstacles += Props.benches.map { (middle + $0, 0.3) }
        }
        if level >= 2 {
            // Lamps at the edge of the square, and a string of lights between two masts.
            for p in [SIMD2<Float>(-4.8, 2.95), SIMD2(2.75, 3.9)] { place(Props.lamp(), p, block: 0.12, in: town) }
            let masts = [SIMD2<Float>(-5.0, -1.5), SIMD2(5.0, -1.5)]
            for p in masts { place(Props.mast(), p, block: 0.12, in: town) }
            town.addChildNode(Props.bunting(from: Terrain3D.ground(masts[0]) + V3(0, Props.mastHeight, 0), to: Terrain3D.ground(masts[1]) + V3(0, Props.mastHeight, 0)))
        }
        // The offices take the front corners, out of the way of whoever looks at the square.
        if level >= 3 { place(Props.house(.survey), SIMD2(-4.25, 4.35), facing: 1.9, scale: 0.78, block: 0.80, in: town) }
        if level >= 4 { place(Props.house(.deed), SIMD2(4.15, 4.35), facing: -1.9, scale: 0.78, block: 0.80, in: town) }
    }

    private func buildFrame() {
        frame.add(Vapour.shaft(0xFFC868, top: 2.3, bottom: 2.0, height: 9, strength: 0.55), at: V3(0, 4.3, 0))
        frame.castsShadow = false
        frame.isHidden = true
        scene.rootNode.addChildNode(frame)
    }

    // MARK: Following the game

    /// Back to bare land and four shops: nothing of the last game stays behind.
    func vacate() {
        settlers.forEach { $0.root.removeFromParentNode() }; settlers = []
        lead(nil, by: 0); hints([:]); hidePrices()
        bolters.forEach { $0.who.root.removeFromParentNode() }; bolters = []
        frame.isHidden = true; grummle.root.isHidden = true
        plotViews.forEach { $0.clear() }
        town.childNodes.forEach { $0.removeFromParentNode() }
        townObstacles = []; townLevel = -1
    }

    func populate(_ state: GameState) {
        vacate()
        settlers = state.players.map { p in
            let c = Aliens.make(p.race, playerID: p.id)
            c.root.simdScale = V3(repeating: Self.settlerScale)
            scene.rootNode.addChildNode(c.root)
            c.onStep = { [weak self] p, force in self?.footfall(p, force) }
            return c
        }
        gather()
    }

    /// Everyone waits around the square.
    func gather() {
        lastClaim = [:]
        for (i, c) in settlers.enumerated() {
            c.speed = 0; c.mood = .idle
            stand(i, at: SIMD2(Float(i) * 1.15 - 1.75, 3.0 + (i % 2 == 0 ? 0.35 : 0)), heading: 0)
        }
    }

    func stand(_ id: Int, at p: SIMD2<Float>, heading: Float? = nil) {
        guard settlers.indices.contains(id) else { return }
        settlers[id].root.simdPosition = Terrain3D.ground(p)
        if let heading { settlers[id].root.simdEulerAngles = V3(0, heading, 0) }
    }

    func place(of id: Int) -> SIMD2<Float> {
        let p = settlers[id].root.simdPosition
        return SIMD2(p.x, p.z)
    }

    func plotCentre(_ id: Int) -> SIMD2<Float> { plotViews[id].centre }

    /// Moves a settler over the map, around houses and slower through rough land.
    func walk(_ id: Int, _ direction: SIMD2<Float>, _ dt: Float, pace: Float, sure: Bool) -> Bool {
        let c = settlers[id]
        let length = simd_length(direction)
        c.speed = length > 0.05 ? pace : 0
        guard length > 0.05 else { return false }
        let d = direction / max(1, length)
        var p = place(of: id)
        let slow: Float = !sure && Terrain3D.isRough(p) ? 0.5 : 1
        p += d * 6.6 * pace * slow * dt
        for (o, r) in obstacles + townObstacles {
            let away = p - o, near = simd_length(away), keep = r + 0.18
            guard near < keep, near > 0.001 else { continue }
            // Push back out, and slide along the wall instead of stopping dead.
            let wall = SIMD2(-away.y, away.x) / near, along = simd_dot(d, wall)
            p = o + away / near * keep + wall * (along < 0 ? -1 : 1) * (1 - abs(along)) * 4.2 * pace * dt
        }
        p.x = simd_clamp(p.x, -19.6, 19.6); p.y = simd_clamp(p.y, -14.6, 14.6)
        c.root.simdPosition = Terrain3D.ground(p)
        turn(c.root, toward: atan2(d.x, d.y), dt)
        c.speed = pace * slow
        return true
    }

    func turn(_ node: SCNNode, toward heading: Float, _ dt: Float) {
        var delta = (heading - node.simdEulerAngles.y).truncatingRemainder(dividingBy: 2 * .pi)
        if delta > .pi { delta -= 2 * .pi }
        if delta < -.pi { delta += 2 * .pi }
        node.simdEulerAngles = V3(0, node.simdEulerAngles.y + delta * (1 - exp(-12 * dt)), 0)
    }

    /// The hauler that trots behind the settler whose turn it is.
    private var steps = 0
    func lead(_ type: Resource?, by id: Int) {
        guard type != ledType || (type != nil && led == nil) else { return }
        ledType = type
        let old = led?.root
        old?.removeFromParentNode()
        led = nil
        guard let type else { return }
        let h = Workshop.coarse(1.3) { Critters.hauler(type, playerID: id) }
        h.root.simdScale = V3(repeating: 0.62)
        let p = place(of: id)
        h.root.simdPosition = old?.simdPosition ?? Terrain3D.ground(p + SIMD2(0.2, -0.9))
        scene.rootNode.addChildNode(h.root)
        h.onStep = { [weak self] p, force in self?.footfall(p, force * 0.7) }
        led = h
        puff(at: h.root.simdPosition)
    }

    /// The hauler you were leading has had enough, and runs for the hills.
    func bolt() {
        guard let h = led else { return }
        led = nil; ledType = nil
        let p = SIMD2(h.root.simdPosition.x, h.root.simdPosition.z), out = simd_length(p) > 0.5 ? simd_normalize(p) : SIMD2(0, 1)
        h.mood = .cheer
        bolters.append((h, simd_normalize(out + SIMD2(-out.y, out.x) * 0.45), 0))
        puff(at: h.root.simdPosition, count: 12, size: 0.4)
        float("Free!", at: h.root.simdPosition + V3(0, 1.3, 0), size: 0.7)
    }
    private var bolters: [(who: Creature, way: SIMD2<Float>, age: Float)] = []

    func sync(_ state: GameState) {
        for plot in state.plots { plotViews[plot.id].show(plot, state: state) }
        grow(to: state.townLevel)
        frame.isHidden = state.landClaim == nil || state.landClaim!.claimed.count == state.players.count
        for v in plotViews { v.light(!frame.isHidden && v.id == state.landClaim!.currentPlotID) }
        if let lc = state.landClaim {
            let c = plotViews[lc.currentPlotID].centre
            frame.simdPosition = V3(c.x, plotViews[lc.currentPlotID].top + 0.35, c.y)
        }
        if let plot = state.build?.grummlePlot {
            if grummle.root.isHidden {
                let c = plotViews[plot].centre + SIMD2(-0.1, 0.5)
                grummle.root.simdPosition = Terrain3D.ground(c)
                grummle.root.isHidden = false
                grummleUp = 0
            }
        } else if !grummle.root.isHidden { puff(at: grummle.root.simdPosition); grummle.root.isHidden = true }
    }

    var grummlePosition: SIMD2<Float>? {
        grummle.root.isHidden ? nil : SIMD2(grummle.root.simdPosition.x, grummle.root.simdPosition.z)
    }

    /// Price boards over the shops.
    func price(_ r: Resource, _ text: String, affordable: Bool) {
        guard let tag = tags[r] else { return }
        let key = "\(text)-\(affordable)"
        guard tag.name != key else { return }
        tag.name = key
        tag.childNodes.forEach { $0.removeFromParentNode() }
        tag.addChildNode(Props.label(text, size: 0.47, ink: affordable ? 0x1E2A33 : 0xB3341F, plate: 0xF6EEDC))
    }
    func hidePrices() { tags.values.forEach { $0.childNodes.forEach { $0.removeFromParentNode() }; $0.name = nil } }

    // MARK: Frame by frame

    func update(_ dt: Float) {
        clock += dt
        // Whoever moves is worth looking at; so is a beast on the land.
        let mover = settlers.first { $0.speed > 0 }, beast = grummle.root.isHidden ? nil : grummle.root.simdPosition + V3(0, 0.8, 0)
        for c in settlers {
            let other = mover.flatMap { $0 === c ? nil : $0.root.simdPosition + V3(0, 0.9, 0) }
            let near = beast.flatMap { simd_distance($0, c.root.simdPosition) < 9 ? $0 : nil }
            c.watch = near ?? other
        }
        pip.watch = mover.map { $0.root.simdPosition + V3(0, 0.9, 0) }
        for c in settlers where !c.root.isHidden { c.update(dt) }
        for c in idlers { c.update(dt) }
        pip.update(dt)
        for v in plotViews { v.update(dt) }
        if let led, let leader = settlers.first(where: { $0.speed > 0 }) ?? settlers.min(by: { simd_distance($0.root.simdPosition, led.root.simdPosition) < simd_distance($1.root.simdPosition, led.root.simdPosition) }) {
            let a = led.root.simdPosition, b = leader.root.simdPosition
            let gap = SIMD2(b.x - a.x, b.z - a.z), far = simd_length(gap)
            if far > 1.05 {
                var p = SIMD2(a.x, a.z) + gap / far * min(far - 1.05, 11 * dt)
                // It goes round things as well, unless it has fallen far behind.
                if far < 3 { for (o, r) in obstacles + townObstacles {
                    let away = p - o, near = simd_length(away)
                    if near < r + 0.2, near > 0.001 { p = o + away / near * (r + 0.2) }
                } }
                led.root.simdPosition = Terrain3D.ground(p)
                turn(led.root, toward: atan2(gap.x, gap.y), dt)
                led.speed = 1
            } else { led.speed = 0 }
            led.update(dt)
        }
        for i in bolters.indices.reversed() {
            bolters[i].age += dt
            let (h, way, age) = bolters[i], a = h.root.simdPosition
            // A moment to look round, and then it is gone.
            if age > 0.35 {
                h.root.simdPosition = Terrain3D.ground(SIMD2(a.x, a.z) + way * 9.5 * smooth((age - 0.35) * 2) * dt); h.speed = 1.8
                if Int(age * 9) != Int((age - dt) * 9) { puff(at: h.root.simdPosition, count: 3, size: 0.25) }
            }
            turn(h.root, toward: atan2(way.x, way.y), dt)
            h.root.opacity = CGFloat(1 - smooth((age - 2.3) / 0.5))
            h.update(dt)
            if age > 2.8 { h.root.removeFromParentNode(); bolters.remove(at: i) }
        }
        if !grummle.root.isHidden {
            grummleUp = min(1, grummleUp + dt * 3)
            grummle.mood = .cheer
            grummle.root.simdScale = V3(repeating: 0.8 * smooth(grummleUp))
            turn(grummle.root, toward: sin(clock * 1.3) * 1.2, dt)
            grummle.update(dt)
        }
        for i in effects.indices.reversed() {
            effects[i].age += dt
            effects[i].step(effects[i].node, effects[i].age / effects[i].life)
            if effects[i].age >= effects[i].life { effects[i].node.removeFromParentNode(); effects.remove(at: i) }
        }
        haven.simdEulerAngles = V3(0, 0, sin(clock * 31) * 0.016 * quake); town.simdEulerAngles = haven.simdEulerAngles
        crane.move(eye: eye, target: target, glide: glide, dt)
        shake = follow(shake, 0, 3, dt)
        aim()
    }

    private func aim() {
        crane.place(camera, clock: clock, shake: V3(sin(clock * 47), cos(clock * 53), 0) * shake * 0.25)
        // Close by, the lens holds on to the subject and lets the rest go soft.
        let far = simd_distance(crane.eye, crane.target)
        Light.lens(camera, focus: far < 13 ? far : nil, stop: 0.32)
    }

    /// Jump straight to the wanted view.
    func cut() { crane.cut(eye: eye, target: target); aim() }
    func rumble(_ amount: Float = 1) { shake = max(shake, amount) }

    func overview() { eye = V3(0, 40.2, 34.2); target = V3(0, -1.5, 4.0); glide = 2.4 }
    func focus(_ p: SIMD2<Float>, close: Float = 1) {
        let g = Terrain3D.ground(p)
        target = g + V3(0, 0.6, -0.4)
        // Look down more steeply behind the row of shops, so nobody gets lost there.
        let behind = smooth((-p.y - 2.5) / 2.5) * smooth((11 + p.y) / 2.5) * smooth((7.5 - abs(p.x)) / 2)
        eye = g + mix(V3(0, 10.5, 10.2), V3(0, 13.8, 5.4), behind) * close
    }

    // MARK: Little effects

    func effect(_ node: SCNNode, at p: V3, life: Float, _ step: @escaping (SCNNode, Float) -> Void) {
        scene.rootNode.add(node, at: p)
        step(node, 0)
        effects.append((node, 0, life, step))
    }

    /// A little dust where a foot comes down; none on the paved square.
    private func footfall(_ p: V3, _ force: Float) {
        let here = SIMD2(p.x, p.z)
        guard simd_length(here) > 4.6, effects.count < 90, Terrain3D.height(p.x, p.z) > Terrain3D.waterLevel + Terrain3D.planet(here) else { return }
        steps += 1
        let turn = Float(steps) * 2.399, drift = V3(sin(turn), 0, cos(turn)) * 0.10, g = Terrain3D.ground(here)
        effect(Vapour.smoke(0xD8BE94, steps), at: g, life: 0.75) { node, t in
            let out = 1 - (1 - t) * (1 - t)
            node.simdPosition = g + V3(0, 0.06 + 0.20 * out, 0) + drift * out
            node.simdEulerAngles = V3(0, 0, turn + out)
            node.simdScale = V3(repeating: (0.10 + 0.24 * out) * (0.6 + 0.6 * force))
            node.opacity = CGFloat(min(1, t * 8) * (1 - t) * (1 - t) * 0.42 * force)
        }
    }

    /// Dust kicked up from the ground.
    func puff(at p: V3, color: UInt32 = 0xD8BE94, count: Int = 9, size: Float = 0.3) {
        for i in 0..<count {
            let n = Vapour.smoke(color, i)
            let a = Float(i) * 2.399, d = V3(sin(a), 0.35 + 0.35 * Float(i % 3), cos(a)) * (0.6 + 0.4 * Float(i % 2)), spin = (Float(i % 2) - 0.5) * 1.6
            effect(n, at: p + V3(0, 0.2, 0), life: 1.1 + Float(i % 3) * 0.25) { node, t in
                let out = 1 - (1 - t) * (1 - t)
                node.simdPosition = p + V3(0, 0.15, 0) + d * out * size * 2.6
                node.simdEulerAngles = V3(0, 0, a + spin * out)
                node.simdScale = V3(repeating: size * (0.6 + 1.6 * out))
                node.opacity = CGFloat(min(1, t * 10) * (1 - t) * (1 - t) * 0.75)
            }
        }
    }

    func float(_ text: String, at p: V3, ink: UInt32 = 0x1E2A33, plate: UInt32 = 0xF6EEDC, size: Float = 0.58, life: Float = 1.8) {
        effect(Props.label(text, size: size, ink: ink, plate: plate), at: p, life: life) { node, t in
            node.simdPosition = p + V3(0, smooth(min(1, t * 2)) * 1.1, 0)
            node.simdScale = V3(repeating: 0.86 + 0.14 * smooth(t / 0.14))
            node.opacity = CGFloat(smooth(t / 0.10) * (1 - smooth((t - 0.78) / 0.22)))
        }
    }
}

// MARK: - One plot of land

final class PlotView {
    let id: Int
    let centre: SIMD2<Float>
    let top: Float
    private let root = SCNNode()
    private let outline = SCNNode()
    private var owner: Int?? = .none
    private(set) var hauler: Creature?
    private var crop: Resource?
    private var field: SCNNode?
    private var grown: Float = 1
    private var sign: SCNNode?
    private var survey: SCNNode?
    private var pit: SCNNode?

    init(id: Int, in parent: SCNNode) {
        self.id = id
        let at = MapGen.plotPositions()[id]
        centre = Terrain3D.centre(row: at.row, col: at.col)
        top = Terrain3D.height(centre.x, centre.y)
        parent.addChildNode(root)
        root.addChildNode(outline)
    }

    func hide(_ on: Bool) { root.isHidden = on }

    /// Nobody's land again, as on the first day.
    func clear() {
        root.childNodes.forEach { if $0 !== outline { $0.removeFromParentNode() } }
        outline.childNodes.forEach { $0.removeFromParentNode() }
        owner = .none; hauler = nil; crop = nil; field = nil; sign = nil; survey = nil; spotlight = nil; pit = nil
        grown = 1; grazed = false; found = 0
    }

    /// Lets go of the hauler, for a dramatic exit. Its field goes with the next `show`.
    func release() -> Creature? {
        let h = hauler
        h?.root.removeFromParentNode(); hauler = nil
        return h
    }
    /// Crops nibbled down to the stalks; they grow back.
    func graze() { grazed = true; grown = 1; field?.childNodes.first?.simdScale = V3(1, 0.12, 1) }
    func regrow() { if grazed { grazed = false; grown = 0 } }
    private var grazed = false
    private var found = 0
    /// The survey sign, out of the way while somebody tells a story.
    func sign(hidden: Bool) { survey?.isHidden = hidden }

    func show(_ plot: Plot, state: GameState) {
        if owner != .some(plot.owner) { owner = .some(plot.owner); drawOutline(plot.owner) }
        if crop != plot.hauler?.type || (hauler == nil) != (plot.hauler == nil) { settle(plot) }
        if plot.crater == true, pit == nil {
            // The hole stays for the rest of the game, with ore along its rim.
            let n = HarvestShow.crater(centre, 2.0)
            for k in 0..<6 {
                let a = Float(k) * 1.05 + 0.4, gem = Critters.crystals(scale: 0.55 + Float(k % 3) * 0.22), q = centre + SIMD2(sin(a), cos(a)) * 1.55
                gem.simdPosition = Terrain3D.ground(q) + V3(0, 0.25, 0); gem.simdEulerAngles = V3(0, a * 2, 0); n.addChildNode(gem)
            }
            root.addChildNode(n); pit = n
        }
        if plot.forSale != (sign != nil) {
            sign?.removeFromParentNode(); sign = nil
            if plot.forSale { let s = Props.saleSign(); s.simdPosition = Terrain3D.ground(centre + SIMD2(1.6, 1.8)); root.addChildNode(s); sign = s }
        }
        // A meteor can change what is in the ground, also after a survey.
        if plot.surveyed && (survey == nil || found != plot.lumiteQuality) {
            let stars = plot.lumiteQuality, away = survey?.isHidden ?? false
            survey?.removeFromParentNode(); found = stars
            let n = Props.label(stars == 0 ? "no Lumite" : String(repeating: "◆", count: stars), size: 0.46, ink: stars == 0 ? 0x5A6670 : 0xFFFFFF, plate: stars == 0 ? 0xE4DCCB : 0x7B3FA8)
            n.simdPosition = Terrain3D.ground(centre + SIMD2(-1.4, 1.9)) + V3(0, 0.75, 0)
            n.isHidden = away; root.addChildNode(n); survey = n
        }
    }

    private func path(_ inset: Float) -> [SIMD2<Float>] {
        let h = Terrain3D.tile / 2 - inset, r: Float = 0.55
        var out: [SIMD2<Float>] = []
        for (corner, start) in [(SIMD2(h - r, h - r), Float(0)), (SIMD2(-(h - r), h - r), Float.pi / 2), (SIMD2(-(h - r), -(h - r)), Float.pi), (SIMD2(h - r, -(h - r)), Float.pi * 1.5)] {
            for i in 0...5 { let a = start + Float(i) / 5 * .pi / 2; out.append(centre + corner + SIMD2(cos(a), sin(a)) * r) }
        }
        var dense: [SIMD2<Float>] = []
        for i in out.indices {
            let a = out[i], b = out[(i + 1) % out.count], n = max(1, Int(simd_distance(a, b) / 0.22))
            for k in 0..<n { dense.append(a + (b - a) * Float(k) / Float(n)) }
        }
        return dense
    }

    private func lift(_ p: SIMD2<Float>) -> Float {
        max(Terrain3D.height(p.x, p.y), Terrain3D.waterLevel + Terrain3D.planet(p) + 0.03)
    }

    private func drawOutline(_ owner: Int?) {
        outline.childNodes.forEach { $0.removeFromParentNode() }
        guard let owner else { return }
        // A slim rail of light, its glow on the land, and a post at each corner.
        let material = Materials.clay(Paint.player(owner), rough: 0.4, glow: Paint.player(owner))
        material.emission.intensity = 1.0
        material.isDoubleSided = true
        let rail = SCNNode(geometry: ribbon(width: 0.030, rise: 0.07).geometry(material)); rail.castsShadow = false
        outline.addChildNode(rail)
        outline.addChildNode(aura(Paint.players[owner % 4], strength: 0.50, reach: 0.30))
        for (i, d) in [SIMD2<Float>(2.14, -2.14), SIMD2(-2.14, 2.14), SIMD2(2.14, 2.14)].enumerated() {
            let post = Props.marker(owner), p = centre + d
            post.simdPosition = V3(p.x, lift(p), p.y); post.simdEulerAngles = V3(0, Float(i), 0)
            outline.addChildNode(post)
        }
        let corner = centre + SIMD2(-2.08, -2.08)
        let flag = Props.flag(owner)
        flag.simdPosition = V3(corner.x, lift(corner), corner.y)
        flag.simdScale = V3(1, 0.01, 1)
        outline.addChildNode(flag)
        let up = SCNAction.customAction(duration: 0.7) { n, t in let k = Float(t) / 0.7; n.simdScale = V3(1, max(0.01, 1 - powf(1 - k, 3)), 1) }
        flag.runAction(up)
    }

    /// Colour that bleeds from the edge of the plot inwards.
    private func aura(_ color: UInt32, strength: CGFloat, reach: Float) -> SCNNode {
        let edge = path(0.20), rings = 5
        var mesh = Mesh()
        for k in 0...rings { for p in edge {
            let q = centre + (p - centre) * (1 - reach * Float(k) / Float(rings))
            mesh.positions.append(V3(q.x, lift(q) + 0.07, q.y)); mesh.normals.append(V3(0, 1, 0)); mesh.colors.append(V3(1, 1, 1)); mesh.sway.append(Float(k) / Float(rings))
        } }
        let n = UInt32(edge.count)
        for k in 0..<UInt32(rings) { for i in 0..<n { let j = (i + 1) % n, a = k * n; mesh.indices += [a + i, a + j, a + n + i, a + j, a + n + j, a + n + i] } }
        let m = Materials.glow(Paint.ns(color)); m.isDoubleSided = true; m.writesToDepthBuffer = false
        m.blendMode = .alpha
        m.shaderModifiers = [.fragment: "#pragma body\nfloat fade = 1.0 - _surface.diffuseTexcoord.x; _output.color *= fade * fade * \(strength);"]
        let node = SCNNode(geometry: mesh.swayingGeometry(m)); node.castsShadow = false; node.renderingOrder = 2
        return node
    }

    /// The square of light that moves over the map during the land grant.
    private var spotlight: SCNNode?
    func light(_ on: Bool) {
        if on && spotlight == nil {
            let n = SCNNode()
            n.addChildNode(SCNNode(geometry: ribbon(width: 0.12, rise: 0.22).geometry(Materials.glow(Paint.ns(0xFFD27A), 1.5))))
            n.addChildNode(aura(0xFFD27A, strength: 0.85, reach: 0.85))
            n.childNodes.forEach { $0.castsShadow = false }
            root.addChildNode(n); spotlight = n
        }
        spotlight?.isHidden = !on
    }

    private func ribbon(width: Float, rise: Float) -> Mesh {
        let points = path(0.20)
        var mesh = Mesh()
        let n = points.count
        for i in 0..<n {
            let a = points[i], b = points[(i + 1) % n], z = points[(i + n - 1) % n], y = points[(i + 2) % n]
            func side(_ p: SIMD2<Float>, _ q: SIMD2<Float>) -> SIMD2<Float> { let d = simd_normalize(q - p); return SIMD2(-d.y, d.x) * width }
            let sa = side(z, b), sb = side(a, y)
            let base = UInt32(mesh.positions.count)
            for (p, s) in [(a, sa), (b, sb)] {
                let h = lift(p)
                for (o, up, normal) in [(p - s * 1.25, Float(-0.12), V3(-s.x, 0.05, -s.y)), (p - s, rise, V3(-s.x * 4, 1, -s.y * 4)), (p + s, rise, V3(s.x * 4, 1, s.y * 4)), (p + s * 1.25, Float(-0.12), V3(s.x, 0.05, s.y))] {
                    mesh.positions.append(V3(o.x, h + up, o.y)); mesh.normals.append(simd_normalize(normal)); mesh.colors.append(V3(1, 1, 1))
                }
            }
            for k in 0..<3 { let q = base + UInt32(k); mesh.indices += [q, q + 1, q + 4, q + 1, q + 5, q + 4] }
        }
        return mesh
    }

    private func settle(_ plot: Plot) {
        hauler?.root.removeFromParentNode(); hauler = nil
        field?.removeFromParentNode(); field = nil
        crop = plot.hauler?.type
        guard let type = crop, let owner = plot.owner else { return }
        let h = Workshop.coarse(1.7) { Critters.hauler(type, playerID: owner, seed: id) }
        h.root.simdScale = V3(repeating: 0.72)
        h.root.simdPosition = V3(centre.x, lift(centre), centre.y)
        h.root.simdEulerAngles = V3(0, 0.6 + Float(id % 5) * 0.25 - 0.5, 0)
        root.addChildNode(h.root)
        hauler = h
        let rows = SCNNode()
        var plants = Mesh()
        let model = Workshop.coarse(1.5) { Props.cropMesh(type) }
        for i in 0..<12 {
            let a = Float(i) / 12 * 2 * .pi + 0.26
            let r: Float = i % 2 == 0 ? 1.45 : 1.75
            let p = SIMD2(cos(a) * r, sin(a) * r)
            let q = simd_clamp(p, SIMD2(-1.75, -1.75), SIMD2(1.75, 1.75))
            if q.x < -1.3 && q.y < -1.3 { continue }
            plants.add(model, at: V3(q.x, lift(centre + q) - top, q.y), heading: a * 3, scale: 0.95 + 0.2 * sin(a * 5))
        }
        rows.addChildNode(SCNNode(geometry: plants.geometry(Props.cropMaterial(type))))
        rows.simdPosition = V3(centre.x, top, centre.y)
        root.addChildNode(rows)
        root.addChildNode(soil(type, rows))
        field = rows
        grown = 0
    }

    private static let earth = Terrain3D.groundMaterial()
    /// Worked earth, in the colour of the trade.
    private func soil(_ type: Resource, _ owner: SCNNode) -> SCNNode {
        let (a, b): (UInt32, UInt32) = switch type { case .grain: (0x5C4030, 0x8A6444); case .voltite: (0x55666C, 0x78898C); case .ferrite: (0x6E3D2E, 0x99593F); case .lumite: (0x544764, 0x7B6C8C) }
        var mesh = Mesh()
        let n = 26, half: Float = 2.12
        for j in 0..<n { for i in 0..<n {
            var q = SIMD2(Float(i) / Float(n - 1) * 2 - 1, Float(j) / Float(n - 1) * 2 - 1)
            // Pull the corners in, so the field has a smooth round edge.
            let rim = pow(pow(abs(q.x), 5) + pow(abs(q.y), 5), 0.2)
            if rim > 0.97 { q *= 0.97 / rim }
            let p = centre + q * half
            mesh.positions.append(V3(p.x - centre.x, Terrain3D.height(p.x, p.y) - top + (i == 0 || j == 0 || i == n - 1 || j == n - 1 ? -0.02 : 0.035), p.y - centre.y))
            let e: Float = 0.1
            mesh.normals.append(simd_normalize(V3(Terrain3D.height(p.x - e, p.y) - Terrain3D.height(p.x + e, p.y), 2 * e, Terrain3D.height(p.x, p.y - e) - Terrain3D.height(p.x, p.y + e))))
            mesh.colors.append(mix(Paint.hex(a), Paint.hex(b), 0.5 + 0.5 * sin(Float(j) * 1.55)))
        } }
        for j in 0..<(n - 1) { for i in 0..<(n - 1) { let q = UInt32(j * n + i), m = UInt32(n); mesh.indices += [q, q + m, q + 1, q + 1, q + m, q + m + 1] } }
        let node = SCNNode(geometry: mesh.geometry(Self.earth))
        node.castsShadow = false
        owner.addChildNode(node)
        node.name = "soil"
        return SCNNode()
    }

    func update(_ dt: Float) {
        hauler?.update(dt)
        if grown < 1, let field {
            grown = min(1, grown + dt * 1.3)
            let k = smooth(grown)
            field.childNodes.first?.simdScale = V3(1, max(0.02, k + sin(k * .pi) * 0.25), 1)
        }
    }
}
