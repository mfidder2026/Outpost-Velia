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
    private var obstacles: [(SIMD2<Float>, Float)] = []
    private var plotViews: [PlotView] = []
    private let frame = SCNNode()
    private let grummle = Critters.grummle()
    private var grummleUp: Float = 0
    private var led: Creature?
    private var ledType: Resource?
    private let town = SCNNode()
    /// Shops and the square; hidden in the story of the old days.
    private let haven = SCNNode()
    private var townLevel = -1
    private var clouds: [SCNNode] = []
    private var tags: [Resource: SCNNode] = [:]
    private var effects: [(node: SCNNode, age: Float, life: Float, step: (SCNNode, Float) -> Void)] = []
    private var mood: Story.Mood?
    private var clock: Float = 0
    let ship = Props.ship()
    let pip = Critters.pip()

    // Camera: eased toward `eye` looking at `target`.
    var eye = V3(0, 33, 26), target = V3(0, -1, 1)
    private var eyeNow = V3(0, 33, 26), targetNow = V3(0, -1, 1)
    var glide: Float = 2.4
    private var shake: Float = 0

    // MARK: Building the world

    init(state: GameState?) {
        scene.rootNode.addChildNode(camera)
        let ground = SCNNode(geometry: Terrain3D.mesh.geometry(Terrain3D.groundMaterial()))
        scene.rootNode.addChildNode(ground)
        scene.rootNode.addChildNode(Terrain3D.water())
        scene.rootNode.addChildNode(town)
        scene.rootNode.addChildNode(haven)
        haven.addChildNode(Terrain3D.plaza())
        haven.addChildNode(Terrain3D.gridLines())
        plantEverything()
        buildHaven()
        for i in 0..<9 {
            let cloud = Props.cloud(i)
            cloud.simdPosition = V3(Float(i) * 14 - 58, 4.5 + Float(i % 4) * 1.8, -30 - Float(i % 3) * 9)
            cloud.simdScale = V3(repeating: 1.4 + Float(i % 3) * 0.5)
            cloud.castsShadow = false
            scene.rootNode.addChildNode(cloud)
            clouds.append(cloud)
        }
        ship.simdPosition = Terrain3D.ground(SIMD2(-4, -19)) + V3(0, -0.05, 0)
        ship.simdScale = V3(repeating: 1.15)
        scene.rootNode.addChildNode(ship)
        grummle.root.simdScale = V3(repeating: 0.8)
        grummle.root.isHidden = true
        scene.rootNode.addChildNode(grummle.root)
        pip.root.simdScale = V3(repeating: 0.8)
        pip.root.simdPosition = Terrain3D.ground(SIMD2(-3.1, 4.0)) + V3(0, 0.3, 0)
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
        Light.install(look, in: scene, reach: 30, fog: 48...125)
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
            woods.add(trees[i % 5], at: Terrain3D.ground(p), heading: Float(i), scale: 0.62, stiff: 0.28)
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
            let m = Materials.clay(.white, rough: 0.85)
            m.shaderModifiers?[.geometry] = wind
            scene.rootNode.addChildNode(SCNNode(geometry: plants.swayingGeometry(m)))
        }
    }

    private func place(_ node: SCNNode, _ p: SIMD2<Float>, facing: Float = 0, scale: Float = 1, block: Float = 0, in parent: SCNNode? = nil) {
        node.simdPosition = Terrain3D.ground(p)
        node.simdEulerAngles = V3(0, facing, 0)
        node.simdScale = V3(repeating: scale)
        (parent ?? scene.rootNode).addChildNode(node)
        if block > 0 { obstacles.append((p, block)) }
    }

    private func buildHaven() {
        for (i, r) in Resource.allCases.enumerated() {
            let p = SIMD2(Float(i) * 2.55 - 3.825, -3.15 + abs(Float(i) - 1.5) * 0.45)
            let turn = -(Float(i) - 1.5) * 0.20
            place(Props.house(Props.House(rawValue: r.rawValue)!), p, facing: turn, scale: 0.92, block: 0.86, in: haven)
            spots.append(.init(kind: .outfitter(r), position: p, door: p + SIMD2(sin(turn), cos(turn)) * 1.45))
            let tag = SCNNode()
            tag.simdPosition = Terrain3D.ground(p) + V3(0, 3.35, 0)
            haven.addChildNode(tag)
            tags[r] = tag
        }
        let saloon = SIMD2<Float>(-3.9, 1.35)
        place(Props.house(.saloon), saloon, facing: 0.75, scale: 1.02, block: 1.1, in: haven)
        spots.append(.init(kind: .saloon, position: saloon, door: saloon + SIMD2(sin(0.75), cos(0.75)) * 1.6))
        let corral = SIMD2<Float>(3.95, 1.6)
        place(Props.corral(), corral, scale: 1, in: haven)
        spots.append(.init(kind: .corral, position: corral, door: corral))
        for (i, p) in [SIMD2<Float>(3.5, 1.1), SIMD2(4.5, 1.9)].enumerated() {
            let spare = Workshop.coarse(1.6) { Critters.hauler(nil, seed: i + 3) }
            place(spare.root, p, facing: Float(i) * 2 - 0.6, scale: 0.55, in: haven)
            idlers.append(spare)
        }
    }
    private var idlers: [Creature] = []
    /// Where each settler last staked a claim.
    var lastClaim: [Int: Int] = [:]
    private var hintNodes: [Int: (String, SCNNode)] = [:]
    private var rocks: SCNNode?

    /// Before the settlers came there was nothing but PIP and his rocks.
    func town(hidden: Bool) {
        town.isHidden = hidden; haven.isHidden = hidden
        for v in plotViews { v.hide(hidden) }
    }

    func lonelyPip(_ alone: Bool) {
        rocks?.removeFromParentNode(); rocks = nil
        pip.mood = alone ? .sad : .idle
        pip.root.simdPosition = Terrain3D.ground(alone ? SIMD2(0.4, 2.9) : SIMD2(-3.1, 4.0)) + V3(0, 0.3, 0)
        guard alone else { return }
        let n = SCNNode()
        for (i, (name, x, z)) in [("Steve", Float(-1.5), Float(2.1)), ("Barbara", 2.1, 2.2), ("Rocky IV", -2.9, 0.2), ("Doug", 3.9, 0.5), ("Aunt Pebble", 0.7, -0.6)].enumerated() {
            let rock = Props.tuft(2)
            rock.simdScale = V3(repeating: 1.6 + Float(i % 3) * 0.4); rock.simdEulerAngles = V3(0, Float(i) * 1.3, 0)
            n.add(rock, at: Terrain3D.ground(SIMD2(x, z)))
            n.add(Props.label(name, size: 0.30, ink: 0x2B2140, plate: 0xFFF8E6), at: Terrain3D.ground(SIMD2(x, z)) + V3(0, 0.85, 0))
        }
        scene.rootNode.addChildNode(n)
        rocks = n
    }

    /// Advice floating over plots: what would this hauler do here?
    func hints(_ wanted: [Int: (String, UInt32)]) {
        for (id, old) in hintNodes where wanted[id]?.0 != old.0 { old.1.removeFromParentNode(); hintNodes[id] = nil }
        for (id, hint) in wanted where hintNodes[id] == nil {
            let n = Props.label(hint.0, size: 0.62, ink: 0xFFFFFF, plate: hint.1)
            scene.rootNode.add(n, at: Terrain3D.ground(plotViews[id].centre) + V3(0, 1.5, 0))
            hintNodes[id] = (hint.0, n)
        }
    }

    /// Haven grows with the colony.
    func grow(to level: Int) {
        guard level != townLevel else { return }
        let first = townLevel < 0
        townLevel = level
        town.childNodes.forEach { $0.removeFromParentNode() }
        obstacles.removeAll { $0.1 == 0.95 || $0.1 == 0.72 }
        func pop(_ node: SCNNode) { if !first { let s = node.simdScale; node.simdScale = s * 0.01; node.runAction(.scale(to: CGFloat(s.x), duration: 0.6)) } }
        if level >= 1 { let f = Props.fountain(); place(f, SIMD2(0, 1.15), scale: 0.78, block: 0.72, in: town); pop(f) }
        else { let t = Props.campfire(); place(t, SIMD2(0, 1.15), in: town) }
        if level >= 2 { for (i, p) in [SIMD2<Float>(-1.9, 3.5), SIMD2(1.9, -1.0), SIMD2(-1.9, -1.0), SIMD2(3.0, 3.7)].enumerated() { let l = Props.lamp(); place(l, p, facing: Float(i), in: town); pop(l) } }
        if level >= 3 { let h = Props.house(.survey); place(h, SIMD2(-1.6, 4.9), facing: .pi, scale: 0.8, block: 0.95, in: town); pop(h) }
        if level >= 4 { let h = Props.house(.deed); place(h, SIMD2(1.6, 4.9), facing: .pi, scale: 0.8, block: 0.95, in: town); pop(h) }
        if level >= 1 {
            for i in 0..<(level * 2 + 2) {
                let a = Float(i) / Float(level * 2 + 2) * 2 * .pi
                place(Props.planter(i), SIMD2(sin(a) * 2.0, 1.15 + cos(a) * 1.9), facing: a, in: town)
            }
        }
        if level >= 2 { town.addChildNode(Props.bunting(from: Terrain3D.ground(SIMD2(-4.9, -1.6)) + V3(0, 2.5, 0), to: Terrain3D.ground(SIMD2(4.9, -1.6)) + V3(0, 2.5, 0))) }
    }

    private func buildFrame() {
        let m = Materials.glow(Paint.ns(0xFFD21F), 1.1)
        let arrow = SCNNode(geometry: { let c = SCNCone(topRadius: 0.75, bottomRadius: 0, height: 1.4); c.materials = [m]; return c }())
        arrow.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.5, z: 0, duration: 0.25), .moveBy(x: 0, y: -0.5, z: 0, duration: 0.25)])))
        frame.add(arrow, at: V3(0, 2.6, 0))
        frame.castsShadow = false
        frame.isHidden = true
        scene.rootNode.addChildNode(frame)
    }

    // MARK: Following the game

    func populate(_ state: GameState) {
        settlers.forEach { $0.root.removeFromParentNode() }
        settlers = state.players.map { p in
            let c = Aliens.make(p.race, playerID: p.id)
            c.root.simdScale = V3(repeating: Self.settlerScale)
            scene.rootNode.addChildNode(c.root)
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
        for (o, r) in obstacles {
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
        led = h
        puff(at: h.root.simdPosition)
    }

    func sync(_ state: GameState) {
        for plot in state.plots { plotViews[plot.id].show(plot, state: state) }
        grow(to: state.townLevel)
        frame.isHidden = state.landClaim == nil || state.landClaim!.claimed.count == state.players.count
        for v in plotViews { v.light(!frame.isHidden && v.id == state.landClaim!.currentPlotID) }
        tags[.lumite]?.isHidden = !state.mode.hasLumite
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
        tag.addChildNode(Props.label(text, size: 0.47, ink: affordable ? 0x2B2140 : 0xB9324A, plate: 0xFFF8E6))
    }
    func hidePrices() { tags.values.forEach { $0.childNodes.forEach { $0.removeFromParentNode() }; $0.name = nil } }

    // MARK: Frame by frame

    func update(_ dt: Float) {
        clock += dt
        for c in settlers where !c.root.isHidden { c.update(dt) }
        for c in idlers { c.update(dt) }
        pip.update(dt)
        for v in plotViews { v.update(dt) }
        if let led, let leader = settlers.first(where: { $0.speed > 0 }) ?? settlers.min(by: { simd_distance($0.root.simdPosition, led.root.simdPosition) < simd_distance($1.root.simdPosition, led.root.simdPosition) }) {
            let a = led.root.simdPosition, b = leader.root.simdPosition
            let gap = SIMD2(b.x - a.x, b.z - a.z), far = simd_length(gap)
            if far > 1.05 {
                let p = SIMD2(a.x, a.z) + gap / far * min(far - 1.05, 11 * dt)
                led.root.simdPosition = Terrain3D.ground(p)
                turn(led.root, toward: atan2(gap.x, gap.y), dt)
                led.speed = 1
            } else { led.speed = 0 }
            led.update(dt)
        }
        if !grummle.root.isHidden {
            grummleUp = min(1, grummleUp + dt * 3)
            grummle.mood = .cheer
            grummle.root.simdScale = V3(repeating: 0.8 * smooth(grummleUp))
            turn(grummle.root, toward: sin(clock * 1.3) * 1.2, dt)
            grummle.update(dt)
        }
        for (i, cloud) in clouds.enumerated() {
            cloud.simdPosition.x += dt * (0.35 + Float(i % 3) * 0.12)
            if cloud.simdPosition.x > 60 { cloud.simdPosition.x = -60 }
        }
        for i in effects.indices.reversed() {
            effects[i].age += dt
            effects[i].step(effects[i].node, effects[i].age / effects[i].life)
            if effects[i].age >= effects[i].life { effects[i].node.removeFromParentNode(); effects.remove(at: i) }
        }
        eyeNow = follow(eyeNow, eye, glide, dt)
        targetNow = follow(targetNow, target, glide, dt)
        shake = follow(shake, 0, 3, dt)
        aim()
    }

    private func aim() {
        let jitter = V3(sin(clock * 47), cos(clock * 53), 0) * shake * 0.25
        camera.simdPosition = eyeNow + jitter
        camera.gaze(targetNow + jitter * 0.5)
    }

    /// Jump straight to the wanted view.
    func cut() { eyeNow = eye; targetNow = target; aim() }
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

    func puff(at p: V3, color: UInt32 = 0xFFF6E6, count: Int = 9, size: Float = 0.3) {
        for i in 0..<count {
            let g = SCNSphere(radius: CGFloat(size)); g.segmentCount = 14
            g.materials = [Materials.glow(Paint.ns(color))]
            let n = SCNNode(geometry: g); n.castsShadow = false
            let a = Float(i) / Float(count) * 2 * .pi, d = V3(sin(a), 0.5 + 0.5 * cos(a * 3), cos(a))
            effect(n, at: p + V3(0, 0.3, 0), life: 0.6) { node, t in
                node.simdPosition = p + V3(0, 0.3, 0) + d * smooth(t) * size * 3.6
                node.simdScale = V3(repeating: max(0.01, 1 - t))
            }
        }
    }

    func float(_ text: String, at p: V3, ink: UInt32 = 0x2B2140, plate: UInt32 = 0xFFF8E6, size: Float = 0.9, life: Float = 1.8) {
        effect(Props.label(text, size: size, ink: ink, plate: plate), at: p, life: life) { node, t in
            node.simdPosition = p + V3(0, smooth(min(1, t * 2)) * 1.1, 0)
            let s = t < 0.12 ? t / 0.12 : (t > 0.85 ? (1 - t) / 0.15 : 1)
            node.simdScale = V3(repeating: max(0.01, s))
        }
    }

    /// One plot brings in its crop: goods hop out, with the count above.
    func celebrate(_ yield: RulesEngine.PlotYield) {
        let view = plotViews[yield.plotID]
        let p = V3(view.centre.x, view.top, view.centre.y)
        if yield.stalled { view.hauler?.mood = .sad; float("No power", at: p + V3(0, 1.6, 0), ink: 0xFFFFFF, plate: 0xD6455D, size: 0.85, life: 2.4); return }
        view.hauler?.mood = .cheer
        for i in 0..<yield.amount {
            let a = Float(i) / Float(max(1, yield.amount)) * 2 * .pi
            let goods = Props.goods(yield.resource)
            let delay = Float(i) * 0.06
            effect(goods, at: p, life: 1.7) { node, t in
                let k = max(0, min(1, (t * 1.7 - delay) / 1.2))
                node.simdPosition = p + V3(sin(a) * 1.2 * k, 0.5 + sin(k * .pi) * 2.6, cos(a) * 1.2 * k)
                node.simdEulerAngles = V3(0, k * 6, 0)
                node.simdScale = V3(repeating: max(0.01, min(1, k * 5) * (k > 0.85 ? (1 - k) / 0.15 : 1)) * 1.25)
            }
        }
        float("+\(yield.amount)", at: p + V3(0, 2.0, 0), ink: 0x2B2140, plate: Paint.resource(yield.resource), size: 1.15, life: 2.2)
    }
    func settleHaulers() { plotViews.forEach { $0.hauler?.mood = .idle } }

    /// A falling star for an unlucky hauler.
    func meteor(on plot: Int) {
        let view = plotViews[plot]
        let p = V3(view.centre.x, view.top, view.centre.y)
        let rock = SCNNode(geometry: SCNSphere(radius: 0.5))
        rock.geometry!.materials = [Materials.glow(Paint.ns(0xFFB23D), 1.4)]
        effect(rock, at: p, life: 0.9) { [weak self] node, t in
            node.simdPosition = p + V3(-9, 22, -6) * (1 - t)
            if t >= 1 { self?.puff(at: p, color: 0xFFB23D, count: 18, size: 0.55); self?.rumble(1.5) }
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

    init(id: Int, in parent: SCNNode) {
        self.id = id
        let at = MapGen.plotPositions()[id]
        centre = Terrain3D.centre(row: at.row, col: at.col)
        top = Terrain3D.height(centre.x, centre.y)
        parent.addChildNode(root)
        root.addChildNode(outline)
    }

    func hide(_ on: Bool) { root.isHidden = on }

    func show(_ plot: Plot, state: GameState) {
        if owner != .some(plot.owner) { owner = .some(plot.owner); drawOutline(plot.owner) }
        if crop != plot.hauler?.type || (hauler == nil) != (plot.hauler == nil) { settle(plot) }
        if plot.forSale != (sign != nil) {
            sign?.removeFromParentNode(); sign = nil
            if plot.forSale { let s = Props.saleSign(); s.simdPosition = Terrain3D.ground(centre + SIMD2(1.6, 1.8)); root.addChildNode(s); sign = s }
        }
        if plot.surveyed && survey == nil && state.mode.hasLumite {
            let stars = plot.lumiteQuality
            let n = Props.label(stars == 0 ? "no Lumite" : String(repeating: "◆", count: stars), size: 0.55, ink: stars == 0 ? 0x6B5F86 : 0xFFFFFF, plate: stars == 0 ? 0xE7DFF5 : 0x9B3FE0)
            n.simdPosition = Terrain3D.ground(centre + SIMD2(-1.4, 1.9)) + V3(0, 0.75, 0)
            root.addChildNode(n); survey = n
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
        let material = Materials.clay(Paint.player(owner), rough: 0.5, glow: Paint.player(owner))
        material.emission.intensity = 0.25
        material.isDoubleSided = true
        outline.addChildNode(SCNNode(geometry: ribbon(width: 0.14, rise: 0.16).geometry(material)))
        let corner = centre + SIMD2(-1.95, -1.95)
        let flag = Props.flag(owner)
        flag.simdPosition = V3(corner.x, lift(corner), corner.y)
        flag.simdScale = V3(repeating: 0.01)
        outline.addChildNode(flag)
        flag.runAction(.scale(to: 1, duration: 0.35))
    }

    /// The bright square that hops over the map during the land grant.
    private var spotlight: SCNNode?
    func light(_ on: Bool) {
        if on && spotlight == nil {
            let n = SCNNode()
            n.addChildNode(SCNNode(geometry: ribbon(width: 0.30, rise: 0.34).geometry(Materials.glow(Paint.ns(0xFFD21F), 1.1))))
            var sheet = Mesh()
            let cells = 14, half = Terrain3D.tile / 2 - 0.2
            for j in 0...cells { for i in 0...cells {
                let p = centre + SIMD2(Float(i) / Float(cells) * 2 - 1, Float(j) / Float(cells) * 2 - 1) * half
                sheet.positions.append(V3(p.x, lift(p) + 0.14, p.y)); sheet.normals.append(V3(0, 1, 0)); sheet.colors.append(V3(1, 1, 1))
            } }
            for j in 0..<cells { for i in 0..<cells { let a = UInt32(j * (cells + 1) + i), m = UInt32(cells + 1); sheet.indices += [a, a + m, a + 1, a + 1, a + m, a + m + 1] } }
            let m = Materials.glow(Paint.ns(0xFFF3A0), 1); m.transparency = 0.42; m.writesToDepthBuffer = false
            n.addChildNode(SCNNode(geometry: sheet.geometry(m)))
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

    /// Worked earth, in the colour of the trade.
    private func soil(_ type: Resource, _ owner: SCNNode) -> SCNNode {
        let (a, b): (UInt32, UInt32) = switch type { case .grain: (0xA9683C, 0xC98850); case .voltite: (0x8ED9D0, 0xC4F2E8); case .ferrite: (0xA3674F, 0xD08B62); case .lumite: (0xB08ADB, 0xD9BFF5) }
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
        let node = SCNNode(geometry: mesh.geometry(Materials.clay(.white, rough: 0.95)))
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
