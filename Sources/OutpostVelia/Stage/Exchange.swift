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
    private let sheldon = Critters.sheldon()
    private let pip = Critters.pip()
    private let lines: [SCNNode]
    private var lineLabels: [SCNNode] = []
    private let bid = SCNNode(), ask = SCNNode()
    private let bidTag = SCNNode(), askTag = SCNNode()
    private let buySign = SCNNode(), sellSign = SCNNode()
    private let sellHouse = SCNNode(), buyHouse = SCNNode()
    private let prize = SCNNode()
    private var podiums: [SCNNode] = []
    private var lastSerial = 0
    private var flying: [(node: SCNNode, from: V3, to: V3, age: Float, life: Float, height: Float, pop: Bool)] = []
    private var notes: [(node: SCNNode, p: V3, age: Float, life: Float)] = []
    private var confetti: [(node: SCNNode, v: V3, spin: V3)] = []
    private var mood: Story.Mood?
    private var clock: Float = 0
    private var eye = V3(0, 9.2, 17.2), target = V3(0, 0.75, 0)
    private var eyeNow = V3(0, 11, 22), targetNow = V3(0, 0.75, 0)
    private(set) var isPodium = false
    /// Called when a unit lands, with the length of the streak.
    var onTrade: ((TradingFloor.Trade) -> Void)?

    static let half: Float = 6.4
    static func lane(_ id: Int) -> Float { Float(id) * 1.75 - 2.75 }

    init() {
        lines = (0..<12).map { _ in
            let b = SCNBox(width: 0.07, height: 0.02, length: 7.6, chamferRadius: 0.01)
            b.materials = [Materials.glow(Paint.ns(0xFFFFFF))]
            b.materials[0].transparency = 0.75
            let n = SCNNode(geometry: b); n.castsShadow = false
            return n
        }
        scene.rootNode.addChildNode(camera)
        build()
        set(mood: .day)
        eyeNow = eye; targetNow = target; aim()
    }

    func set(mood new: Story.Mood) {
        guard new != mood else { return }
        mood = new
        let look = switch new { case .dawn: Light.dawn; case .day: Light.day; case .golden: Light.golden; case .dusk: Light.dusk; case .aurora: Light.aurora }
        Light.install(look, in: scene, reach: 13, fog: 40...95)
    }

    private func build() {
        // Grass all round, curving away like the rest of the planet.
        var lawn = Mesh()
        let n = 121
        for j in 0..<n { for i in 0..<n {
            let x = (Float(i) / Float(n - 1) * 2 - 1) * 46, z = (Float(j) / Float(n - 1) * 2 - 1) * 46 - 12
            let d = simd_length(SIMD2(x, z))
            let hill = Noise.fbm(V3(x * 0.09, 3, z * 0.09), 3) * smooth((d - 11) / 12) * 4
            lawn.positions.append(V3(x, hill - d * d / 260 - 0.12, z))
            lawn.normals.append(simd_normalize(V3(x / 130, 1, z / 130)))
            let patch = Noise.fbm(V3(x * 0.3, 1, z * 0.3), 3)
            lawn.colors.append(mix(Paint.hex(0x74C94F), Paint.hex(0xA9E05E), smooth(patch * 1.3 + 0.5)))
        } }
        for j in 0..<(n - 1) { for i in 0..<(n - 1) { let a = UInt32(j * n + i), m = UInt32(n); lawn.indices += [a, a + m, a + 1, a + 1, a + m, a + m + 1] } }
        scene.rootNode.addChildNode(SCNNode(geometry: lawn.geometry(Terrain3D.groundMaterial())))
        func rise(_ x: Float, _ z: Float) -> Float { let d = simd_length(SIMD2(x, z)); return Noise.fbm(V3(x * 0.09, 3, z * 0.09), 3) * smooth((d - 11) / 12) * 4 - d * d / 260 - 0.12 }

        // The stage itself: planks with a runner per settler.
        scene.rootNode.addChildNode(Workshop.node("exchange-stage", cell: 0.075) { c in
            c.blend = 0.03
            c.box(V3(0, -0.22, 0), V3(9.6, 0.10, 4.15), round: 0.12, Paint.hex(0xE7B37E))
            for s in [Float(1), -1] { c.limb(V3(-9.6, -0.06, 4.2 * s), V3(9.6, -0.06, 4.2 * s), 0.13, 0.13, Paint.hex(0xFFE2B0)) }
            for s in [Float(1), -1] { c.limb(V3(9.7 * s, -0.06, -4.2), V3(9.7 * s, -0.06, 4.2), 0.13, 0.13, Paint.hex(0xFFE2B0)) }
        })
        let deck = SCNPlane(width: 19, height: 8.2)
        let wood = Materials.clay(.white, rough: 0.8)
        wood.diffuse.contents = Self.planks
        wood.diffuse.maxAnisotropy = 8
        deck.materials = [wood]
        let deckNode = SCNNode(geometry: deck)
        deckNode.simdEulerAngles = V3(-.pi / 2, 0, 0)
        deckNode.castsShadow = false
        scene.rootNode.add(deckNode, at: V3(0, 0.006, 0))
        for i in 0..<4 {
            let r = SCNBox(width: 16.9, height: 0.03, length: 1.45, chamferRadius: 0.015)
            r.materials = [Materials.clay(Paint.player(i).blended(withFraction: 0.45, of: Paint.ns(0xFFF3DC))!, rough: 0.95)]
            scene.rootNode.add(SCNNode(geometry: r), at: V3(0, 0.012, Self.lane(i)))
        }
        for l in lines { scene.rootNode.addChildNode(l) }
        for _ in lines { let holder = SCNNode(); scene.rootNode.addChildNode(holder); lineLabels.append(holder) }

        func beam(_ node: SCNNode, _ color: UInt32) {
            let b = SCNBox(width: 0.16, height: 0.10, length: 7.7, chamferRadius: 0.05)
            b.materials = [Materials.glow(Paint.ns(color), 1.15)]
            let bar = SCNNode(geometry: b); bar.castsShadow = false
            node.add(bar, at: V3(0, 0.07, 0))
            scene.rootNode.addChildNode(node)
        }
        beam(bid, 0x16B89A); beam(ask, 0xFF7A2E)
        scene.rootNode.addChildNode(bidTag); scene.rootNode.addChildNode(askTag)

        // The Depot: PIP weighs what you bring, Sheldon sells what is left.
        func booth(_ key: String, _ roof: UInt32, _ trim: UInt32) -> SCNNode {
            Workshop.node("booth-\(key)", cell: 0.04) { c in
                c.blend = 0.03
                c.box(V3(0, 0.45, 0.35), V3(1.25, 0.45, 0.22), round: 0.08, Paint.hex(0xFFE9C4))
                c.box(V3(0, 0.97, 0.45), V3(1.38, 0.03, 0.34), round: 0.05, Paint.hex(0xC98A56))
                for s in [Float(1), -1] { c.limb(V3(1.28 * s, 0, 0.35), V3(1.28 * s, 2.7, 0.35), 0.07, 0.07, Paint.hex(0xA8704A)); c.limb(V3(1.28 * s, 0, -1.0), V3(1.28 * s, 3.0, -1.0), 0.07, 0.07, Paint.hex(0xA8704A)) }
                for i in 0..<11 {
                    let x = Float(i) / 10 * 2.9 - 1.45, color = i % 2 == 0 ? Paint.hex(roof) : Paint.hex(trim)
                    c.limb(V3(x, 3.02, -1.1), V3(x, 2.68, 0.72), 0.155, 0.155, color, blend: 0.01)
                    c.ball(V3(x, 2.56, 0.78), 0.155, color, blend: 0.02)
                }
            }
        }
        let shelf = { (parent: SCNNode) in
            for (i, r) in Resource.allCases.enumerated() { let g = Props.goods(r); g.simdScale = V3(repeating: 0.8); parent.add(g, at: V3(Float(i) * 0.62 - 0.95, 1.22, 0.52)) }
        }
        buyHouse.addChildNode(booth("buys", 0x2BB7C4, 0xFFFFFF))
        sellHouse.addChildNode(booth("sells", 0xF0503C, 0xFFF3DC))
        shelf(sellHouse)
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
        scene.rootNode.addChildNode(SCNNode(geometry: woods.geometry(Materials.clay(.white, rough: 0.85))))
        for i in 0..<5 {
            let c = Props.cloud(i); c.castsShadow = false; c.simdScale = V3(repeating: 1.3)
            scene.rootNode.add(c, at: V3(Float(i) * 11 - 22, 8 + Float(i % 2) * 2.4, -32 - Float(i % 3) * 5))
        }
        for s in [Float(1), -1] {
            scene.rootNode.add(Workshop.node("mast", cell: 0.05) { c in c.limb(V3(0, -0.3, 0), V3(0, 4.9, 0), 0.10, 0.07, Paint.hex(0xFFF3DC)); c.ball(V3(0, 5.0, 0), 0.17, Paint.hex(0xFFCB45)) }, at: V3(9.9 * s, 0, -4.5))
        }
        scene.rootNode.addChildNode(Props.bunting(from: V3(-9.9, 4.85, -4.5), to: V3(0, 4.5, -4.8)))
        scene.rootNode.addChildNode(Props.bunting(from: V3(0, 4.5, -4.8), to: V3(9.9, 4.85, -4.5)))

        scene.rootNode.add(prize, at: V3(Self.half + 1.4, 0, 0))
        for i in 0..<4 {
            let p = Workshop.node("podium", cell: 0.05, finish: "player\(i)", material: { Materials.clay(Paint.player(i), rough: 0.6) }) { c in
                c.drum(V3(0, -1.6, 0), radius: 1.0, height: 3.2, round: 0.08)
                c.ring(V3(0, -0.12, 0), 1.06, 0.07, V3(1, 1, 1)); c.paintBox(V3(0, -0.02, 0), V3(1.2, 0.08, 1.2), Paint.hex(0xFFF3DC), soft: 0.01)
            }
            p.isHidden = true
            scene.rootNode.addChildNode(p)
            podiums.append(p)
        }
    }

    private static let planks = Canvas.image(1900, 820) { c, size in
        var rng = RNG(seed: 8)
        let h: CGFloat = 820 / 9
        for row in 0..<9 {
            var x: CGFloat = -CGFloat(rng.next(int: 300))
            while x < size.width {
                let w = CGFloat(340 + rng.next(int: 260))
                let tone = Paint.ns([0xF0C48E, 0xE9BA83, 0xF5CE9C, 0xE4B07A][rng.next(int: 4)])
                let r = CGRect(x: x, y: CGFloat(row) * h, width: w, height: h)
                c.setFillColor(Paint.ns(0xA36F45).cgColor); c.fill(r)
                c.setFillColor(tone.cgColor); c.addPath(CGPath(roundedRect: r.insetBy(dx: 2, dy: 2), cornerWidth: 9, cornerHeight: 9, transform: nil)); c.fillPath()
                c.setStrokeColor(Paint.ns(0xB98355, 0.35).cgColor); c.setLineWidth(2)
                for k in 1..<5 { let y = r.minY + h * CGFloat(k) / 5; c.move(to: CGPoint(x: r.minX + 18, y: y)); c.addQuadCurve(to: CGPoint(x: r.maxX - 18, y: y), control: CGPoint(x: r.midX, y: y + CGFloat(rng.next(int: 18)) - 9)); c.strokePath() }
                x += w
            }
        }
    }

    // MARK: Cast

    func populate(_ state: GameState) {
        settlers.forEach { $0.root.removeFromParentNode() }
        settlers = state.players.map { p in
            let c = Aliens.make(p.race, playerID: p.id)
            c.root.simdScale = V3(repeating: p.race == .stiltling ? 0.72 : 0.86)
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
                set(lineLabels[i], "$\(Int(price))", size: 0.60, ink: 0x2B2140, plate: 0xFFF8E6)
            }
            price += step
        }
        // The two fronts.
        let buyer = trading ? f.bestBuyer() : nil, seller = trading ? f.bestSeller() : nil
        bid.isHidden = buyer == nil; ask.isHidden = seller == nil; bidTag.isHidden = buyer == nil; askTag.isHidden = seller == nil
        if let buyer {
            bid.simdPosition = V3(x(f.price[buyer], f) - 0.09, 0, 0)
            bidTag.simdPosition = bid.simdPosition + V3(-0.55, 0.42, -4.15)
            set(bidTag, "BID $\(Int(f.price[buyer]))", size: 0.62, ink: 0xFFFFFF, plate: 0x0E9C82)
        }
        if let seller {
            ask.simdPosition = V3(x(f.price[seller], f) + 0.09, 0, 0)
            askTag.simdPosition = ask.simdPosition + V3(0.55, 1.22, -4.15)
            set(askTag, "ASK $\(Int(f.price[seller]))", size: 0.62, ink: 0xFFFFFF, plate: 0xE85D12)
        }
        buyHouse.isHidden = f.resource == nil
        sellHouse.isHidden = false
        sellHouse.childNodes.forEach { $0.isHidden = f.resource == nil && $0 !== sheldon.root }
        set(buySign, f.depotBuys.map { "DEPOT PAYS $\($0)" } ?? "", size: 0.66, ink: 0xFFFFFF, plate: 0x128C9A)
        set(sellSign, f.resource == nil ? "" : (f.depotSells.map { "DEPOT SELLS $\($0)" } ?? "SOLD OUT"), size: 0.66, ink: 0xFFFFFF, plate: f.depotSells == nil ? 0x8A7F9C : 0xD93B2B)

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
        eye = V3(0, 10.2, 19.2); target = V3(0, 1.0, 0.1)
        if f.stage == .declare { eye = V3(0, 7.2, 16.4); target = V3(0, 1.1, -0.3) }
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
        let tag = Props.label(text, size: 0.75 + min(0.5, Float(t.streak) * 0.05), ink: 0x2B2140, plate: t.streak >= 3 ? 0xFFD23F : 0xFFFFFF)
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
        n.addChildNode(Workshop.node("pedestal", cell: 0.04) { c in
            c.drum(V3(0, 0.45, 0), radius: 0.75, top: 0.55, height: 0.9, round: 0.06, Paint.hex(0xFFF3DC)); c.ring(V3(0, 0.92, 0), 0.62, 0.07, Paint.hex(0xFFC145))
        })
        let model = SCNNode()
        model.addChildNode(Workshop.node("sample-\(t.rawValue)", cell: 0.03) { c in
            c.blend = 0.05
            c.box(V3(0, -0.14, 0), V3(0.88, 0.08, 0.88), round: 0.08, Paint.hex(0x9A5F3C))
            c.box(V3(0, 0, 0), V3(0.88, 0.05, 0.88), round: 0.08, Paint.hex(0x86D255))
            switch t {
            case .plains: for i in 0..<5 { let a = Float(i) * 1.26; c.egg(V3(sin(a) * 0.5, 0.06, cos(a) * 0.5), V3(0.3, 0.09, 0.25), Paint.hex(i % 2 == 0 ? 0x9BE063 : 0x74C94F)) }
            case .river:
                c.tube([V3(-1.0, 0.11, -0.5), V3(-0.3, 0.11, 0.1), V3(0.3, 0.11, -0.15), V3(1.0, 0.11, 0.5)], 0.22, 0.26, Paint.hex(0x35BDEB), blend: 0.01)
            case .mountain:
                for (p, r, h) in [(V3(-0.3, 0, -0.2), Float(0.5), Float(0.85)), (V3(0.35, 0, 0.1), 0.42, 0.62), (V3(-0.05, 0, 0.45), 0.3, 0.35)] { c.limb(p, p + V3(0, h, 0), r, 0.08, Paint.hex(0xC59ACF)); c.paint(p + V3(0, h + 0.05, 0), V3(repeating: 0.24), Paint.hex(0xFFF6F6), soft: 0.03) }
            }
        })
        if t != .mountain { let tree = Props.tree(t == .river ? 1 : 0); tree.simdScale = V3(repeating: 0.34); model.add(tree, at: V3(0.45, 0.1, -0.45)) }
        model.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 9)))
        n.add(model, at: V3(0, 1.45, 0))
        return n
    }

    // MARK: Podium

    /// Everybody on a pedestal as high as their score, winner in the middle.
    func showPodium(_ entries: [ScoreEntry], finale: Bool = false) {
        isPodium = true
        prize.isHidden = true; prizeID = nil
        for n in [bid, ask, bidTag, askTag] { n.isHidden = true }
        for (l, t) in zip(lines, lineLabels) { l.isHidden = true; t.isHidden = true }
        buyHouse.isHidden = true; sellHouse.isHidden = true
        let order: [Float] = [-1.25, 1.25, -3.75, 3.75]
        let best = Float(max(1, entries.first?.score ?? 1))
        for (rank, e) in entries.enumerated() {
            let h = 0.45 + 2.0 * pow(Float(max(0, e.score)) / best, 2.2)
            let p = podiums[e.playerID]
            p.isHidden = false
            goals[e.playerID] = V3(order[rank], h, -0.6 + Float(rank) * 0.15)
            p.simdPosition = V3(order[rank], 0, -0.6 + Float(rank) * 0.15)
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

    func party(_ count: Int = 140) {
        let colors: [UInt32] = [0xFF5A4F, 0xFFB800, 0x2F8FFF, 0x55D06A, 0x9B5CFF, 0xFF8FC0, 0xFFFFFF]
        for i in 0..<count {
            let g = SCNPlane(width: 0.16, height: 0.22); g.materials = [Materials.glow(Paint.ns(colors[i % colors.count]))]; g.materials[0].isDoubleSided = true
            let n = SCNNode(geometry: g); n.castsShadow = false
            scene.rootNode.add(n, at: V3(Float.random(in: -7...7), Float.random(in: 5...12), Float.random(in: -3...3)))
            confetti.append((n, V3(Float.random(in: -0.5...0.5), Float.random(in: -2.0 ... -1.1), 0), V3(Float.random(in: -5...5), Float.random(in: -5...5), Float.random(in: -5...5))))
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
            node.simdEulerAngles = V3(t * 5, t * 7, 0)
            if t >= 1 { node.removeFromParentNode(); flying.remove(at: i) }
        }
        for i in notes.indices.reversed() {
            notes[i].age += dt
            let t = notes[i].age / notes[i].life
            notes[i].node.simdPosition = notes[i].p + V3(0, t * 0.8, 0)
            notes[i].node.simdScale = V3(repeating: max(0.01, t < 0.15 ? 0.6 + t * 3.4 : (t > 0.8 ? (1 - t) * 5 : 1)))
            if t >= 1 { notes[i].node.removeFromParentNode(); notes.remove(at: i) }
        }
        for i in confetti.indices {
            let c = confetti[i]
            c.node.simdPosition += (c.v + V3(sin(clock * 2 + Float(i)) * 0.5, 0, 0)) * dt
            c.node.simdEulerAngles += c.spin * dt
            if c.node.simdPosition.y < 0.05 { c.node.simdPosition.y = 10 }
        }
        eyeNow = follow(eyeNow, eye, 3, dt); targetNow = follow(targetNow, target, 3, dt)
        aim()
    }
    private func aim() { camera.simdPosition = eyeNow; camera.gaze(targetNow) }
    func cut() { eyeNow = eye; targetNow = target; aim() }
}
