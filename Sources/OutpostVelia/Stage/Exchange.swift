import SceneKit
import simd
import Forge
import GameCore

/// The trading floor. Left is cheap, right is dear: where a settler stands is
/// what they bid or ask. Buyers walk in from the left, sellers from the right,
/// and goods change hands where they meet. The Depot has a window at each end.
final class Exchange {
    let scene = SCNScene()
    let camera = Light.camera(fov: 33)
    private(set) var settlers: [Creature] = []
    var folk: [Creature] { settlers + [sheldon, pip] }
    private let sheldon = Critters.sheldon()
    private let pip = Critters.pip()
    private let lines: [SCNNode]
    private var lineLabels: [SCNNode] = []
    private let bid = SCNNode(), ask = SCNNode()
    private let bidTag = SCNNode(), askTag = SCNNode()
    private let buySign = SCNNode(), sellSign = SCNNode()
    private let sellHouse = SCNNode(), buyHouse = SCNNode()
    private let prize = SCNNode()
    /// What the Depot has left to sell, piece by piece on its counter.
    private let shelf = SCNNode(), stockSign = SCNNode()
    private var shown: (Resource, Int)?
    /// Over every settler: how many they still want to sell or buy.
    private var wares: [SCNNode] = []
    private var podiums: [SCNNode] = []
    private var lastSerial = 0
    private var flying: [(node: SCNNode, from: V3, to: V3, age: Float, life: Float, height: Float, pop: Bool)] = []
    private var notes: [(node: SCNNode, p: V3, age: Float, life: Float)] = []
    private var confetti: [(node: SCNNode, v: V3, spin: V3)] = []
    private var mood: Story.Mood?
    private var clock: Float = 0
    private var eye = V3(0, 9.2, 17.2), target = V3(0, 0.75, 0)
    private var crane = Crane(eye: V3(0, 9.2, 17.2), target: V3(0, 0.75, 0))
    private(set) var isPodium = false
    /// Called when a unit lands, with the length of the streak.
    var onTrade: ((TradingFloor.Trade) -> Void)?

    static let half: Float = 6.4
    static func lane(_ id: Int) -> Float { Float(id) * 1.75 - 2.75 }

    init() {
        lines = (0..<12).map { _ in
            let b = SCNBox(width: 0.035, height: 0.02, length: 7.6, chamferRadius: 0.01)
            b.materials = [Materials.glow(Paint.ns(0xFFFFFF))]
            b.materials[0].transparency = 0.6
            let n = SCNNode(geometry: b); n.castsShadow = false
            return n
        }
        scene.rootNode.addChildNode(camera)
        build()
        set(mood: .day)
        cut()
    }

    func set(mood new: Story.Mood) {
        guard new != mood else { return }
        mood = new
        let look = switch new { case .dawn: Light.dawn; case .day: Light.day; case .golden: Light.golden; case .dusk: Light.dusk; case .aurora: Light.aurora }
        Light.install(look, in: scene, reach: 13, fog: 40...95, seenBy: camera)
    }

    private func build() {
        // Steppe all round, table mountains behind, curving away like the planet.
        func rise(_ x: Float, _ z: Float) -> Float {
            let d = simd_length(SIMD2(x, z))
            let hill = Noise.fbm(V3(x * 0.09, 3, z * 0.09), 3) * smooth((d - 11) / 12) * 2.2
            return max(hill, Self.mesa(x, z)) - d * d / 260 - 0.12
        }
        var land = Mesh()
        let n = 241
        for j in 0..<n { for i in 0..<n {
            let x = (Float(i) / Float(n - 1) * 2 - 1) * 46, z = (Float(j) / Float(n - 1) * 2 - 1) * 46 - 12
            let h = rise(x, z), dx = (rise(x + 0.2, z) - h) / 0.2, dz = (rise(x, z + 0.2) - h) / 0.2
            land.positions.append(V3(x, h, z))
            land.normals.append(simd_normalize(V3(-dx, 1, -dz)))
            land.colors.append(Terrain3D.steppe(x + 40, z + 25, Noise.fbm(V3(x * 0.3, 1, z * 0.3), 3)))
            land.sway.append(simd_clamp(Self.mesa(x, z) * 2.2 - 0.5, 0, 1))
        } }
        for j in 0..<(n - 1) { for i in 0..<(n - 1) { let a = UInt32(j * n + i), m = UInt32(n); land.indices += [a, a + m, a + 1, a + 1, a + m, a + m + 1] } }
        scene.rootNode.addChildNode(SCNNode(geometry: land.swayingGeometry(Terrain3D.groundMaterial(layered: true))))

        // The trading deck: cast plates in a steel frame, a runner per settler.
        scene.rootNode.addChildNode(Workshop.node("exchange-stage", cell: 0.075, finish: "enamel", material: Materials.enamel) { c in
            c.blend = 0.03
            c.box(V3(0, -0.22, 0), V3(9.6, 0.10, 4.15), round: 0.12, Paint.dark)
            for s in [Float(1), -1] { c.limb(V3(-9.6, -0.06, 4.2 * s), V3(9.6, -0.06, 4.2 * s), 0.13, 0.13, Paint.shell) }
            for s in [Float(1), -1] { c.limb(V3(9.7 * s, -0.06, -4.2), V3(9.7 * s, -0.06, 4.2), 0.13, 0.13, Paint.shell) }
            for s in [Float(1), -1] { for t in [Float(1), -1] { c.ball(V3(9.68 * s, -0.04, 4.2 * t), 0.21, Paint.signal, blend: 0.01) } }
        })
        let deck = SCNPlane(width: 19, height: 8.2)
        let plates = Materials.clay(.white, rough: 0.8, grain: .stone)
        plates.diffuse.contents = Self.plates
        plates.diffuse.maxAnisotropy = 8
        deck.materials = [plates]
        let deckNode = SCNNode(geometry: deck)
        deckNode.simdEulerAngles = V3(-.pi / 2, 0, 0)
        deckNode.castsShadow = false
        scene.rootNode.add(deckNode, at: V3(0, 0.006, 0))
        // Every settler has a lane between two strips of light.
        for i in 0..<4 {
            let runner = SCNPlane(width: 16.9, height: 1.40)
            let tint = Materials.glow(Paint.player(i)); tint.transparency = 0.10; tint.writesToDepthBuffer = false
            runner.materials = [tint]
            let carpet = SCNNode(geometry: runner); carpet.simdEulerAngles = V3(-.pi / 2, 0, 0); carpet.castsShadow = false
            scene.rootNode.add(carpet, at: V3(0, 0.014, Self.lane(i)))
            for s in [Float(1), -1] {
                let strip = SCNBox(width: 16.9, height: 0.02, length: 0.025, chamferRadius: 0.008)
                let light = Materials.clay(Paint.player(i), rough: 0.4, glow: Paint.player(i)); light.emission.intensity = 0.6
                strip.materials = [light]
                let n = SCNNode(geometry: strip); n.castsShadow = false
                scene.rootNode.add(n, at: V3(0, 0.020, Self.lane(i) + 0.72 * s))
            }
        }
        for l in lines { scene.rootNode.addChildNode(l) }
        for _ in lines { let holder = SCNNode(); scene.rootNode.addChildNode(holder); lineLabels.append(holder) }

        func beam(_ node: SCNNode, _ color: UInt32) {
            let b = SCNBox(width: 0.07, height: 0.07, length: 7.7, chamferRadius: 0.035)
            b.materials = [Materials.glow(Paint.ns(color), 1.5)]
            let bar = SCNNode(geometry: b); bar.castsShadow = false
            node.add(bar, at: V3(0, 0.07, 0))
            // Light that spills over the deck on both sides.
            let spill = SCNPlane(width: 1.5, height: 7.7), m = Materials.glow(.white); m.writesToDepthBuffer = false
            m.diffuse.contents = Canvas.image(128, 4) { c, size in Canvas.gradient(c, [(0, Paint.ns(color, 0)), (0.3, Paint.ns(color, 0.14)), (0.5, Paint.ns(color, 0.62)), (0.7, Paint.ns(color, 0.14)), (1, Paint.ns(color, 0))], from: .zero, to: CGPoint(x: size.width, y: 0)) }
            m.blendMode = .alpha
            spill.materials = [m]
            let pool = SCNNode(geometry: spill); pool.simdEulerAngles = V3(-.pi / 2, 0, 0); pool.castsShadow = false
            node.add(pool, at: V3(0, 0.03, 0))
            scene.rootNode.addChildNode(node)
        }
        beam(bid, 0x1FA396); beam(ask, 0xE8702E)
        scene.rootNode.addChildNode(bidTag); scene.rootNode.addChildNode(askTag)

        // The Depot: PIP weighs what you bring, Sheldon sells what is left.
        func booth(_ key: String, _ roof: UInt32) -> SCNNode {
            Workshop.node("booth-\(key)", cell: 0.036, finish: "enamel", material: Materials.enamel) { c in
                c.blend = 0.03
                // Counter with a bright belt.
                c.box(V3(0, 0.44, 0.35), V3(1.18, 0.42, 0.20), round: 0.14, Paint.shell); c.paintBox(V3(0, 0.56, 0.35), V3(3, 0.085, 3), Paint.hex(roof), soft: 0.008)
                c.box(V3(0, 0.08, 0.35), V3(1.12, 0.07, 0.18), round: 0.05, Paint.dark); c.box(V3(0, 0.96, 0.42), V3(1.38, 0.028, 0.34), round: 0.05, Paint.steel)
                for s in [Float(1), -1] {
                    // Raked pylons under a butterfly roof.
                    c.limb(V3(1.12 * s, 0, -0.75), V3(1.42 * s, 2.80, -0.95), 0.075, 0.055, Paint.dark); c.limb(V3(1.24 * s, 0.9, 0.42), V3(1.46 * s, 2.80, 0.35), 0.050, 0.045, Paint.dark)
                    c.box(V3(0.80 * s, 2.80, -0.15), V3(0.86, 0.030, 1.02), round: 0.055, Paint.hex(roof), turn: V3(0.07, 0, 0.17 * s), blend: 0.02); c.box(V3(0.80 * s, 2.715, -0.15), V3(0.80, 0.015, 0.96), round: 0.03, Paint.shell, turn: V3(0.07, 0, 0.17 * s), blend: 0.005)
                    c.ball(V3(1.66 * s, 2.885, 0.84), 0.085, Paint.hex(0xFFE3A0), blend: 0.01)
                }
            }
        }
        buyHouse.addChildNode(booth("buys", 0x2A8C96))
        sellHouse.addChildNode(booth("sells", 0xC4512E))
        sellHouse.addChildNode(shelf)
        sellHouse.add(stockSign, at: V3(0, 0.36, 1.0))
        for _ in 0..<4 { let t = SCNNode(); scene.rootNode.addChildNode(t); wares.append(t) }
        scene.rootNode.add(buyHouse, at: V3(-Self.half - 0.1, 0, -5.4))
        scene.rootNode.add(sellHouse, at: V3(Self.half + 0.1, 0, -5.4))
        sheldon.root.simdScale = V3(repeating: 0.98)
        sellHouse.add(sheldon.root, at: V3(0, 0.15, -0.95))
        pip.root.simdScale = V3(repeating: 1.15)
        buyHouse.add(pip.root, at: V3(0, 0.85, -0.45))
        buyHouse.add(buySign, at: V3(0, 3.35, 0.7))
        sellHouse.add(sellSign, at: V3(0, 3.35, 0.7))

        // Haven in the background.
        for (i, h) in [Props.House.grain, .saloon, .voltite, .survey, .ferrite, .deed].enumerated() {
            let x = Float(i) * 4.6 - 11.5, z = -13.5 - abs(Float(i) - 2.5) * 0.4 - Float(i % 2) * 1.5
            let house = Props.house(h); house.simdScale = V3(repeating: 1.2)
            house.simdEulerAngles = V3(0, -x * 0.03, 0)
            scene.rootNode.add(house, at: V3(x, rise(x, z) - 0.05, z))
        }
        var woods = Mesh()
        for i in 0..<60 {
            let a = Float(i) * 2.399, r = 15 + Float(i % 13) * 1.7
            let p = SIMD2(sin(a) * r, cos(a) * r - 6)
            if p.y > 5 || (abs(p.x) < 13 && p.y > -17) { continue }
            woods.add(Props.treeMesh(i), at: V3(p.x, rise(p.x, p.y) - 0.05, p.y), heading: a, scale: 0.9 + Float(i % 5) * 0.12)
        }
        for i in 0..<90 {
            let a = Float(i) * 2.399, r = 10.5 + Float(i % 17) * 0.6
            let p = SIMD2(sin(a) * r, cos(a) * r * 0.75)
            if abs(p.x) < 10 && abs(p.y) < 4.9 { continue }
            woods.add(Props.tuftMesh(i % 4), at: V3(p.x, rise(p.x, p.y), p.y), heading: a, scale: 1)
        }
        scene.rootNode.addChildNode(SCNNode(geometry: woods.geometry(Materials.clay(.white, rough: 0.85, grain: .stone))))
        for s in [Float(1), -1] {
            scene.rootNode.add(Workshop.node("mast", cell: 0.04, finish: "enamel", material: Materials.enamel) { c in
                c.limb(V3(0, -0.3, 0), V3(0, 4.8, 0), 0.13, 0.06, Paint.shell); c.drum(V3(0, 0.15, 0), radius: 0.24, top: 0.16, height: 0.4, round: 0.04, Paint.dark)
                c.paintBox(V3(0, 1.3, 0), V3(0.3, 0.06, 0.3), Paint.signal, soft: 0.006)
                c.drum(V3(0, 4.82, 0), radius: 0.20, height: 0.05, round: 0.02, Paint.dark); c.ball(V3(0, 5.0, 0), 0.14, Paint.hex(0xFFE3A0), blend: 0.005)
            }, at: V3(9.9 * s, 0, -4.5))
        }
        scene.rootNode.addChildNode(Props.bunting(from: V3(-9.9, 4.85, -4.5), to: V3(0, 4.5, -4.8)))
        scene.rootNode.addChildNode(Props.bunting(from: V3(0, 4.5, -4.8), to: V3(9.9, 4.85, -4.5)))

        scene.rootNode.add(prize, at: V3(Self.half + 1.4, 0, 0))
        for i in 0..<4 {
            // A plinth of cut stone with a steel cap and one line of light.
            let p = Workshop.node("plinth", cell: 0.045, finish: "stone", material: { Materials.clay(.white, rough: 0.85, grain: .stone) }) { c in
                c.blend = 0.01
                c.box(V3(0, -1.80, 0), V3(0.84, 1.58, 0.78), round: 0.05, Paint.hex(0xABA59A)); c.box(V3(0, -0.135, 0), V3(0.78, 0.04, 0.72), round: 0.01, Paint.dark, blend: 0.004)
                for s in [Float(1), -1] { c.carveBox(V3(0.60 * s, -1.9, 0.80), V3(0.010, 1.45, 0.03), round: 0.005, Paint.hex(0x6E695F), blend: 0.004) }
            }
            p.addChildNode(Workshop.node("plinth-cap", cell: 0.035, finish: "metal", material: { Materials.clay(.white, rough: 0.35, metal: 0.6, grain: .metal) }) { c in
                c.box(V3(0, -0.05, 0), V3(0.88, 0.050, 0.82), round: 0.035, Paint.hex(0xB9BCBB))
            })
            let band = SCNBox(width: 1.80, height: 0.055, length: 1.68, chamferRadius: 0.01)
            let light = Materials.clay(Paint.player(i), rough: 0.4, glow: Paint.player(i)); light.emission.intensity = 1.6
            band.materials = [light]
            let line = SCNNode(geometry: band); line.castsShadow = false
            p.add(line, at: V3(0, -0.36, 0))
            p.isHidden = true
            scene.rootNode.addChildNode(p)
            podiums.append(p)
        }
    }

    /// How high the table mountains behind the market rise.
    private static func mesa(_ x: Float, _ z: Float) -> Float {
        let away = max(-z - 19, abs(x) - 18)
        guard away > 0 else { return 0 }
        let lump = Noise.fbm(V3(x * 0.085 + 4, 7, z * 0.085), 3) + 0.10
        guard lump > 0 else { return 0 }
        let top = 2.6 + 2.2 * Noise.value(V3(x * 0.05, 2, z * 0.05)) + min(3, away * 0.16)
        let h = top * smooth(min(1, lump * 5.5)) * smooth(away / 5), step = top * 0.28, q = h / step, f = q.rounded(.down)
        return (f + mix(q - f, smooth((q - f - 0.2) / 0.6), 0.85)) * step
    }

    private static let plates = Canvas.image(1900, 820) { c, size in
        var rng = RNG(seed: 8)
        c.setFillColor(Paint.ns(0x5F5B54).cgColor); c.fill(CGRect(origin: .zero, size: size))
        let w: CGFloat = 1900 / 10, h: CGFloat = 820 / 5
        for j in 0..<5 { for i in 0..<10 {
            let r = CGRect(x: CGFloat(i) * w, y: CGFloat(j) * h, width: w, height: h).insetBy(dx: 2, dy: 2)
            c.setFillColor(Paint.ns([0xA9A399, 0xA29C92, 0xB0AAA0, 0x9C968C][rng.next(int: 4)]).cgColor); c.fill(r)
            c.setFillColor(Paint.ns(0x79746B).cgColor)
            for p in [CGPoint(x: r.minX + 12, y: r.minY + 12), CGPoint(x: r.maxX - 12, y: r.minY + 12), CGPoint(x: r.minX + 12, y: r.maxY - 12), CGPoint(x: r.maxX - 12, y: r.maxY - 12)] { c.fillEllipse(in: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)) }
        } }
        for _ in 0..<700 {
            let s = CGFloat(2 + rng.next(int: 9))
            c.setFillColor(Paint.ns(rng.next(int: 2) == 0 ? 0x5C574E : 0xCFC8BB, 0.16).cgColor)
            c.fillEllipse(in: CGRect(x: CGFloat(rng.next(int: 1900)), y: CGFloat(rng.next(int: 820)), width: s, height: s * 0.7))
        }
    }

    // MARK: Cast

    func populate(_ state: GameState) {
        settlers.forEach { $0.root.removeFromParentNode() }
        settlers = state.players.map { p in
            let c = Aliens.make(p.race, playerID: p.id)
            c.root.simdScale = V3(repeating: p.race == .stiltling ? 0.70 : 0.86)
            scene.rootNode.add(c.root, at: V3(0, 0.03, Self.lane(p.id)))
            return c
        }
    }

    private func set(_ holder: SCNNode, _ text: String, size: Float, ink: UInt32, plate: UInt32) {
        guard holder.name != text else { return }
        holder.name = text
        holder.childNodes.forEach { $0.removeFromParentNode() }
        if !text.isEmpty { holder.addChildNode(Props.label(text, size: size, ink: ink, plate: plate)) }
    }

    func x(_ price: Double, _ f: TradingFloor) -> Float {
        Float((price - f.low) / f.span) * Self.half * 2 - Self.half
    }

    // MARK: Market

    func sync(_ state: GameState, _ dt: Float) {
        guard let f = state.floor else { return }
        if isPodium { leavePodium() }
        let trading = f.stage != .declare
        let step: Double = f.resource == nil ? 20 : 5
        // Painted price lines slide along when the ladder moves.
        var price = (f.low / step).rounded(.up) * step
        for (i, l) in lines.enumerated() {
            let visible = trading && price <= f.high + 0.01
            l.isHidden = !visible; lineLabels[i].isHidden = !visible
            if visible {
                let at = x(price, f)
                l.simdPosition = V3(at, 0.035, 0)
                lineLabels[i].simdPosition = V3(at, 0.25, 4.45)
                set(lineLabels[i], "$\(Int(price))", size: 0.60, ink: 0x1E2A33, plate: 0xF6EEDC)
            }
            price += step
        }
        // The two fronts.
        let buyer = trading ? f.bestBuyer() : nil, seller = trading ? f.bestSeller() : nil
        bid.isHidden = buyer == nil; ask.isHidden = seller == nil; bidTag.isHidden = buyer == nil; askTag.isHidden = seller == nil
        if let buyer {
            bid.simdPosition = V3(x(f.price[buyer], f) - 0.09, 0, 0)
            bidTag.simdPosition = bid.simdPosition + V3(-0.2, 0.25, 5.35)
            set(bidTag, "BID $\(Int(f.price[buyer]))", size: 0.62, ink: 0xFFFFFF, plate: 0x1A6F69)
        }
        if let seller {
            ask.simdPosition = V3(x(f.price[seller], f) + 0.09, 0, 0)
            askTag.simdPosition = ask.simdPosition + V3(0.2, 0.25, 5.35)
            set(askTag, "ASK $\(Int(f.price[seller]))", size: 0.62, ink: 0xFFFFFF, plate: 0xB34A22)
        }
        buyHouse.isHidden = f.resource == nil
        sellHouse.isHidden = false
        sellHouse.childNodes.forEach { $0.isHidden = f.resource == nil && $0 !== sheldon.root }
        set(buySign, f.depotBuys.map { "DEPOT PAYS $\($0)" } ?? "", size: 0.66, ink: 0xFFFFFF, plate: 0x255E6E)
        set(sellSign, f.resource == nil ? "" : (f.depotSells.map { "DEPOT SELLS $\($0)" } ?? "SOLD OUT"), size: 0.66, ink: 0xFFFFFF, plate: f.depotSells == nil ? 0x66737B : 0x9E3D22)

        for pid in settlers.indices {
            let c = settlers[pid], role = f.roles[pid]
            var goal: Float, heading: Float
            switch (f.stage, role) {
            case (.declare, .buy): goal = -4.9 + 0.9 * Float(pid % 2); heading = .pi / 2 - 0.5
            case (.declare, .sell): goal = 4.9 - 0.9 * Float(pid % 2); heading = -.pi / 2 + 0.5
            case (_, .out): goal = 0; heading = 0
            case (_, .buy): goal = x(f.price[pid], f) - 0.62; heading = .pi / 2 - 0.7
            case (_, .sell): goal = x(f.price[pid], f) + 0.62; heading = -.pi / 2 + 0.7
            }
            // Spectators step back to the rear of the stage.
            let z = trading && role == .out ? -3.6 - 0.2 * Float(pid % 2) : Self.lane(pid)
            if trading && role == .out { goal = Float(pid) * 1.7 - 2.5 }
            var p = c.root.simdPosition
            let before = p
            let rate: Float = f.stage == .trading && role != .out ? 22 : 5
            p.x = follow(p.x, goal, rate, dt); p.z = follow(p.z, z, 6, dt); p.y = 0.03
            c.root.simdPosition = p
            let pace = simd_distance(p, before) / max(0.001, dt)
            c.speed = follow(c.speed, pace > 0.25 ? min(1.2, 0.5 + pace / 5) : 0, 12, dt)
            let facing = c.speed > 0.2 && !(f.stage == .trading && role != .out) ? atan2(p.x - before.x, p.z - before.z) : heading
            turn(c.root, toward: facing, dt)
            if f.stage == .closed, let w = f.winner { c.mood = w == pid ? .cheer : .idle }
            else if f.stage == .trading && f.streak[pid] > 0 && f.sinceTrade < 0.5 { c.mood = .cheer }
            else { c.mood = .idle }
        }
        if let trade = f.lastTrade, trade.serial != lastSerial {
            lastSerial = trade.serial
            if let r = f.resource { throwGoods(trade, r, f) }
            onTrade?(trade)
        }
        if f.tradeCount == 0 && f.lastTrade == nil { lastSerial = 0 }
        showPrize(f, state)
        label(state, f)
        if let r = f.resource { fillShelf(r, f.depotSells == nil ? 0 : state.depotStock[r] ?? 0) }
        eye = V3(0, 10.2, 19.2); target = V3(0, 1.0, 0.1)
        if f.stage == .declare { eye = V3(0, 7.2, 16.4); target = V3(0, 1.1, -0.3) }
    }

    private static let shelfRoom = 30
    private func fillShelf(_ r: Resource, _ count: Int) {
        guard shown?.0 != r || shown?.1 != count else { return }
        shown = (r, count)
        set(stockSign, count == 0 ? "SOLD OUT" : "\(count) IN STOCK", size: 0.50, ink: count == 0 ? 0xFFFFFF : 0x1E2A33, plate: count == 0 ? 0x66737B : 0xF6EEDC)
        let wanted = min(count, Self.shelfRoom)
        if shelf.name != r.rawValue { shelf.childNodes.forEach { $0.removeFromParentNode() }; shelf.name = r.rawValue }
        while shelf.childNodes.count > wanted { shelf.childNodes.last!.removeFromParentNode() }
        while shelf.childNodes.count < wanted {
            // Ten in a row, three rows deep, the back ones a step up.
            let i = shelf.childNodes.count, row = i / 10
            let g = Props.goods(r); g.simdScale = V3(repeating: 0.50); g.castsShadow = false
            shelf.add(g, at: V3(Float(i % 10) * 0.255 - 1.15, 1.10 + Float(row) * 0.16, 0.66 - Float(row) * 0.20))
        }
    }

    private func label(_ state: GameState, _ f: TradingFloor) {
        for (pid, holder) in wares.enumerated() where settlers.indices.contains(pid) {
            var text = ""
            if let r = f.resource, f.stage != .closed {
                let have = state.players[pid].amount(r), need = f.need[pid]
                switch f.roles[pid] {
                case .sell: text = have > need ? "sells \(have - need)" : have > 0 ? "keeps \(have)" : "all sold"
                case .buy: text = need > have ? "needs \(need - have)" : "has enough"
                case .out: text = ""
                }
            }
            set(holder, text, size: 0.42, ink: 0xFFFFFF, plate: Paint.players[pid % 4])
            holder.simdPosition = settlers[pid].root.simdPosition + V3(0, settlers[pid].height * settlers[pid].root.simdScale.y + 0.32, 0)
        }
    }

    private func throwGoods(_ t: TradingFloor.Trade, _ r: Resource, _ f: TradingFloor) {
        func spot(_ pid: Int?, buying: Bool) -> V3 {
            if let pid { return settlers[pid].root.simdPosition + V3(0, 1.1, 0.2) }
            return buying ? V3(-Self.half - 0.1, 1.4, -4.8) : V3(Self.half + 0.1, 1.4, -4.8)
        }
        let a = spot(t.seller, buying: false), b = spot(t.buyer, buying: true)
        let goods = Props.goods(r); goods.simdScale = V3(repeating: 1.15)
        let money = Props.coin(); money.simdScale = V3(repeating: 1.6)
        scene.rootNode.add(goods, at: a); scene.rootNode.add(money, at: b)
        flying.append((goods, a, b, 0, 0.42, 1.5, true))
        flying.append((money, b, a, 0, 0.42, 2.1, false))
        // Beside the window when the Depot is trading, so its sign stays readable.
        let mid = t.seller == nil ? a + V3(-2.6, 0.4, 0.8) : t.buyer == nil ? b + V3(2.6, 0.4, 0.8) : (a + b) / 2 + V3(0, 2.1, 0)
        let text = t.streak >= 3 ? "$\(t.price)  x\(t.streak)" : "$\(t.price)"
        let tag = Props.label(text, size: 0.75 + min(0.5, Float(t.streak) * 0.05), ink: 0x1E2A33, plate: t.streak >= 3 ? 0xE9B44C : 0xF6EEDC)
        scene.rootNode.add(tag, at: mid)
        notes.append((tag, mid, 0, 0.9))
        if notes.count > 4 { notes.removeFirst().node.removeFromParentNode() }
    }

    private var prizeID: Int?
    private func showPrize(_ f: TradingFloor, _ state: GameState) {
        guard case .land(let id) = f.kind else { prize.isHidden = true; prizeID = nil; return }
        prize.isHidden = false
        guard prizeID != id else { return }
        prizeID = id
        prize.childNodes.forEach { $0.removeFromParentNode() }
        prize.addChildNode(Self.sample(state.plots[id].terrain))
    }

    /// The lot under the hammer, as a scale model on a pedestal.
    static func sample(_ t: Terrain) -> SCNNode {
        let n = SCNNode()
        n.addChildNode(Workshop.node("pedestal", cell: 0.04, finish: "enamel", material: Materials.enamel) { c in
            c.drum(V3(0, 0.45, 0), radius: 0.72, top: 0.48, height: 0.9, round: 0.05, Paint.dark); c.drum(V3(0, 0.90, 0), radius: 0.66, height: 0.08, round: 0.03, Paint.shell); c.ring(V3(0, 0.92, 0), 0.70, 0.035, Paint.signal)
        })
        let model = SCNNode()
        model.addChildNode(Workshop.node("sample-\(t.rawValue)", cell: 0.028) { c in
            c.blend = 0.05
            c.box(V3(0, -0.20, 0), V3(0.86, 0.14, 0.86), round: 0.05, Paint.hex(0xA65338)); c.paintBox(V3(0, -0.16, 0), V3(2, 0.045, 2), Paint.hex(0xDDA273), soft: 0.006); c.paintBox(V3(0, -0.28, 0), V3(2, 0.030, 2), Paint.hex(0xCB7F50), soft: 0.006)
            c.box(V3(0, 0, 0), V3(0.86, 0.05, 0.86), round: 0.05, Paint.hex(0xE2C383), blend: 0.005)
            switch t {
            case .plains: for i in 0..<5 { let a = Float(i) * 1.26; c.egg(V3(sin(a) * 0.5, 0.06, cos(a) * 0.5), V3(0.3, 0.08, 0.25), Paint.hex(i % 2 == 0 ? 0x9FB283 : 0xEBD196)) }
            case .river:
                for s in [Float(1), -1] { c.egg(V3(0.45 * s, 0.05, -0.45 * s), V3(0.4, 0.07, 0.4), Paint.hex(0x9FB283)) }
                c.tube([V3(-0.92, 0.075, -0.5), V3(-0.3, 0.075, 0.1), V3(0.3, 0.075, -0.15), V3(0.92, 0.075, 0.5)], 0.20, 0.23, Paint.hex(0x2F9AA3), blend: 0.01)
            case .mountain:
                for (p, r, steps) in [(V3(-0.28, 0, -0.22), Float(0.50), 4), (V3(0.42, 0, 0.12), 0.34, 3), (V3(-0.05, 0, 0.52), 0.26, 2)] {
                    for k in 0..<steps { c.drum(p + V3(0, 0.12 + Float(k) * 0.20, 0), radius: r * (1 - Float(k) * 0.16), top: r * (0.95 - Float(k) * 0.16), height: 0.19, round: 0.03, Paint.hex([0xB5613C, 0xDDA273, 0x9E4C33, 0xE3B983][k]), blend: 0.012) }
                }
            }
        })
        if t != .mountain { let tree = Props.tree(t == .river ? 1 : 0); tree.simdScale = V3(repeating: 0.34); model.add(tree, at: V3(0.45, 0.1, -0.45)) }
        model.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 9)))
        n.add(model, at: V3(0, 1.45, 0))
        return n
    }

    // MARK: Podium

    /// Everybody on a pedestal as high as their score, winner on the left.
    func showPodium(_ entries: [ScoreEntry], finale: Bool = false) {
        isPodium = true
        wares.forEach { set($0, "", size: 0.4, ink: 0, plate: 0) }
        prize.isHidden = true; prizeID = nil
        for n in [bid, ask, bidTag, askTag] { n.isHidden = true }
        for (l, t) in zip(lines, lineLabels) { l.isHidden = true; t.isHidden = true }
        buyHouse.isHidden = true; sellHouse.isHidden = true
        // First place on the left and highest, then down the stairs: everybody
        // stands above their own card.
        let step: Float = finale ? 3.95 : 3.32
        let best = Float(max(1, entries.first?.score ?? 1))
        for (rank, e) in entries.enumerated() {
            let h = 0.40 + 1.65 * pow(Float(max(0, e.score)) / best, 2.2) + 0.16 * Float(entries.count - 1 - rank)
            let x = (Float(rank) - Float(entries.count - 1) / 2) * step
            let p = podiums[e.playerID]
            p.isHidden = false
            goals[e.playerID] = V3(x, h, -0.5)
            p.simdPosition = V3(x, 0, -0.5)
        }
        podiumTime = 0
        winner = entries.first?.playerID
        last = entries.last?.playerID
        eye = finale ? V3(0, 4.9, 19.4) : V3(0, 4.6, 14.6); target = V3(0, finale ? 3.15 : 2.0, -0.5)
    }
    private var goals: [Int: V3] = [:]
    private var podiumTime: Float = 0
    private var winner: Int?
    private var last: Int?

    private func leavePodium() {
        isPodium = false
        podiums.forEach { $0.isHidden = true }
        confetti.forEach { $0.node.removeFromParentNode() }; confetti = []
    }

    /// Gold leaf on the wind, caught by the sun.
    func party(_ count: Int = 46) {
        for i in 0..<count {
            let g = SCNPlane(width: 0.05, height: 0.075)
            let m = Materials.clay(Paint.ns(i % 4 == 0 ? 0xF1E7D2 : 0xD9A441), rough: 0.25, metal: 0.8, glow: Paint.ns(0xD9A441)); m.emission.intensity = 0.25; m.isDoubleSided = true
            g.materials = [m]
            let n = SCNNode(geometry: g); n.castsShadow = false
            scene.rootNode.add(n, at: V3(Float.random(in: -8...8), Float.random(in: 3...11), Float.random(in: -3...3)))
            confetti.append((n, V3(Float.random(in: 0.2...0.7), Float.random(in: -0.75 ... -0.35), 0), V3(Float.random(in: -3...3), Float.random(in: -2...2), Float.random(in: -3...3))))
        }
    }

    // MARK: Frame by frame

    private func turn(_ node: SCNNode, toward heading: Float, _ dt: Float) {
        var delta = (heading - node.simdEulerAngles.y).truncatingRemainder(dividingBy: 2 * .pi)
        if delta > .pi { delta -= 2 * .pi }
        if delta < -.pi { delta += 2 * .pi }
        node.simdEulerAngles = V3(0, node.simdEulerAngles.y + delta * (1 - exp(-10 * dt)), 0)
    }

    func update(_ dt: Float) {
        clock += dt
        if isPodium {
            podiumTime += dt
            for (pid, g) in goals where settlers.indices.contains(pid) {
                let k = smooth((podiumTime - 0.3) / 1.5)
                podiums[pid].simdPosition.y = g.y * k
                let c = settlers[pid]
                c.root.simdPosition = follow(c.root.simdPosition, V3(g.x, g.y * k + 0.06, g.z), 8, dt)
                turn(c.root, toward: -g.x * 0.04, dt)
                c.speed = 0
                c.mood = podiumTime > 1.8 ? (pid == winner ? .cheer : (pid == last ? .sad : .idle)) : .idle
            }
        }
        settlers.forEach { $0.update(dt) }
        sheldon.update(dt); pip.update(dt)
        for i in flying.indices.reversed() {
            flying[i].age += dt
            let t = min(1, flying[i].age / flying[i].life)
            let node = flying[i].node
            node.simdPosition = mix(flying[i].from, flying[i].to, smooth(t)) + V3(0, sin(t * .pi) * flying[i].height, 0)
            node.simdEulerAngles = V3(0.25, smooth(t) * .pi, 0)
            node.opacity = CGFloat(smooth(t / 0.12) * (1 - smooth((t - 0.9) / 0.1)))
            if t >= 1 { node.removeFromParentNode(); flying.remove(at: i) }
        }
        for i in notes.indices.reversed() {
            notes[i].age += dt
            let t = notes[i].age / notes[i].life
            notes[i].node.simdPosition = notes[i].p + V3(0, (1 - (1 - t) * (1 - t)) * 0.7, 0)
            notes[i].node.simdScale = V3(repeating: 0.88 + 0.12 * smooth(t / 0.15))
            notes[i].node.opacity = CGFloat(smooth(t / 0.10) * (1 - smooth((t - 0.72) / 0.28)))
            if t >= 1 { notes[i].node.removeFromParentNode(); notes.remove(at: i) }
        }
        for i in confetti.indices {
            let c = confetti[i]
            c.node.simdPosition += (c.v + V3(sin(clock * 2 + Float(i)) * 0.5, 0, 0)) * dt
            c.node.simdEulerAngles += c.spin * dt
            if c.node.simdPosition.y < 0.05 { c.node.simdPosition.y = 10 }
            if c.node.simdPosition.x > 9 { c.node.simdPosition.x -= 18 }
        }
        crane.move(eye: eye, target: target, glide: 2.6, dt)
        aim()
    }
    private func aim() {
        crane.place(camera, clock: clock)
        Light.lens(camera, focus: isPodium ? simd_distance(crane.eye, crane.target) : nil, stop: 0.22)
    }
    func cut() { crane.cut(eye: eye, target: target); aim() }
}
