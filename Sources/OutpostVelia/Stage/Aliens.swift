import SceneKit
import simd
import Forge
import GameCore

/// The eight settlers. Every species has its own silhouette, hide, way of
/// moving and working clothes in the player's colour.
enum Aliens {

    static func make(_ race: Race, playerID: Int) -> Creature {
        let c = Creature(seed: playerID * 3 + (Race.allCases.firstIndex(of: race) ?? 0))
        switch race {
        case .hummock: hummock(c, playerID)
        case .lumoth: lumoth(c, playerID)
        case .crustok: crustok(c, playerID)
        case .octari: octari(c, playerID)
        case .tincan: tincan(c, playerID)
        case .petalin: petalin(c, playerID)
        case .axolu: axolu(c, playerID)
        case .stiltling: stiltling(c, playerID)
        }
        // Grown-up proportions: taller and leaner than they were sculpted.
        if race != .stiltling && race != .crustok { c.figure.simdScale = V3(0.93, 1.07, 0.93) }
        return c
    }

    // MARK: - Shared tailoring

    /// Sculpted clothing tinted in the player's colour; grey vertices are folds.
    private static func cloth(_ key: String, _ playerID: Int, cell: Float = 0.016, rough: CGFloat = 0.78, metal: CGFloat = 0, _ build: (inout Clay) -> Void) -> SCNNode {
        Workshop.node("cloth-" + key, cell: cell, finish: "player\(playerID)",
                      material: { Materials.clay(Paint.player(playerID).blended(withFraction: 0.24, of: Paint.ns(0x2B2A2C))!, rough: rough, metal: metal, grain: metal > 0 ? .paint : .cloth) }, build)
    }
    private static let plain = V3(1, 1, 1), fold = V3(0.62, 0.62, 0.62), seam = V3(0.38, 0.38, 0.38)

    private static func hex(_ v: UInt32) -> V3 { Paint.hex(v) }
    private static let metal = { Materials.clay(.white, rough: 0.34, metal: 0.55, grain: .metal) }
    private static let hide = { Materials.clay(.white, rough: 0.52, grain: .hide) }

    private static func around(_ i: Int, _ n: Int, _ r: Float, _ y: Float = 0, turn: Float = 0, squash: Float = 1) -> V3 {
        let a = Float(i) / Float(n) * 2 * .pi + turn
        return V3(sin(a) * r, y, cos(a) * r * squash)
    }

    /// A belt or hem: an oval band round the body.
    private static func band(_ c: inout Clay, _ centre: V3, _ rx: Float, _ rz: Float, _ thick: Float, _ color: V3, tilt: Float = 0) {
        for i in 0..<32 {
            func p(_ k: Int) -> V3 { let a = Float(k) / 32 * 2 * .pi; return centre + V3(sin(a) * rx, sin(a) * tilt, cos(a) * rz) }
            c.limb(p(i), p(i + 1), thick, thick, color, blend: 0.001)
        }
    }

    /// A sleeved arm with a hand of the wearer's own kind.
    private static func arm(_ k: Creature, _ key: String, _ pid: Int, _ s: Float, at p: V3, length: Float, width: Float, hand: UInt32, fingers: Int, rest: V3) {
        let a = SCNNode()
        a.addChildNode(cloth("\(key)-sleeve", pid) { c in
            c.blend = 0.03
            c.limb(V3(0, 0, 0), V3(0, -length * 0.5, 0), width * 1.15, width * 0.95, plain)
            c.limb(V3(0, -length * 0.5, 0), V3(0, -length * 0.92, length * 0.16), width * 0.95, width * 0.85, plain)
            c.ring(V3(0, -length * 0.94, length * 0.165), width * 0.75, width * 0.32, fold, turn: V3(-0.35, 0, 0), blend: 0.01)
            c.ring(V3(0, -length * 0.5, 0), width * 0.78, width * 0.24, fold, blend: 0.02)
        })
        a.addChildNode(Workshop.node("\(key)-hand", cell: 0.012, finish: "hide", material: hide) { c in
            c.blend = 0.018
            let wrist = V3(0, -length, length * 0.19)
            c.egg(wrist - V3(0, width * 0.5, -width * 0.12), V3(width * 0.72, width * 0.95, width * 0.50), hex(hand))
            for i in 0..<fingers {
                let x = (Float(i) - Float(fingers - 1) / 2) * width * 0.52
                c.tube([wrist - V3(-x, width * 1.0, 0), wrist - V3(-x * 1.35, width * 1.75, -width * 0.2), wrist - V3(-x * 1.4, width * 2.3, -width * 0.65)], width * 0.25, width * 0.15, hex(hand))
            }
        })
        k.arm(a, at: p, phase: s > 0 ? .pi : 0, rest: rest, elbow: V3(0, -length * 0.5, 0))
    }

    /// Trousers and boots. With `pid` the trousers are in the player's colour.
    private static func legs(_ k: Creature, _ key: String, hip: Float, spread: Float, width: Float, trouser: UInt32, boot: UInt32, pid: Int? = nil) {
        for s in [Float(1), -1] {
            let leg = SCNNode()
            let build: (inout Clay) -> Void = { c in
                let tone = pid == nil ? hex(trouser) : plain
                c.blend = 0.03
                c.limb(V3(0, 0.02, 0), V3(0, -hip * 0.48, 0.02), width * 1.2, width, tone)
                c.limb(V3(0, -hip * 0.48, 0.02), V3(0, -hip * 0.74, 0), width, width * 0.9, tone)
            }
            leg.addChildNode(pid.map { cloth("\(key)-leg", $0, build) } ?? Workshop.node("\(key)-leg", cell: 0.016, finish: "hide", material: hide, build))
            leg.addChildNode(Workshop.node("\(key)-boot", cell: 0.014, finish: "enamel", material: Materials.enamel) { c in
                c.blend = 0.03
                c.drum(V3(0, -hip * 0.80, 0), radius: width * 1.02, height: hip * 0.22, round: width * 0.25, hex(boot))
                c.box(V3(0, -hip + width * 0.62, width * 0.55), V3(width * 0.62, width * 0.22, width * 1.15), round: width * 0.40, hex(boot))
                c.paintBox(V3(0, -hip + width * 0.12, width * 0.5), V3(width * 2, width * 0.16, width * 3), Paint.ink, soft: 0.004)
                c.ring(V3(0, -hip * 0.70, 0), width * 1.05, width * 0.22, Paint.ink)
            })
            k.leg(leg, at: V3(spread * s, hip, 0), phase: s > 0 ? 0 : .pi, swing: 0.6, knee: V3(0, -hip * 0.46, 0.02))
        }
    }

    // MARK: - Hummock: old as the hills, and shaped like one

    private static func hummock(_ k: Creature, _ pid: Int) {
        k.height = 1.95; k.face = (1.22, 0.66)
        let skin = hex(0x8B8A72), dark = hex(0x5F5E4E), moss = hex(0x687F47), lichen = hex(0xA3A95F), bone = hex(0xE9DDBF)
        k.body.addChildNode(Workshop.node("hummock-body", cell: 0.018) { c in
            c.blend = 0.12
            c.egg(V3(0, 0.82, -0.04), V3(0.56, 0.50, 0.44), skin)
            c.egg(V3(0, 1.24, -0.20), V3(0.53, 0.47, 0.44), skin)
            c.egg(V3(0, 0.50, 0.00), V3(0.44, 0.26, 0.38), skin)
            for i in 0..<4 { c.egg(V3(0, 0.96 - Float(i) * 0.145, 0.355 - Float(i * i) * 0.004), V3(0.29 - Float(i) * 0.025, 0.085, 0.085), hex(0xB9B08C), blend: 0.025) }
            // A heavy head, carried low.
            c.limb(V3(0, 1.16, 0.10), V3(0, 1.20, 0.38), 0.25, 0.19, skin)
            c.egg(V3(0, 1.23, 0.46), V3(0.215, 0.19, 0.22), skin)
            c.box(V3(0, 1.085, 0.52), V3(0.13, 0.04, 0.12), round: 0.065, skin, blend: 0.05)
            c.limb(V3(-0.17, 1.315, 0.585), V3(0, 1.295, 0.645), 0.055, 0.045, dark, blend: 0.05); c.limb(V3(0.17, 1.315, 0.585), V3(0, 1.295, 0.645), 0.055, 0.045, dark, blend: 0.05)
            c.egg(V3(0, 1.205, 0.665), V3(0.085, 0.062, 0.06), skin, blend: 0.05)
            for s in [Float(1), -1] { c.carve(V3(0.035 * s, 1.205, 0.725), V3(0.016, 0.020, 0.02), hex(0x34332A)) }
            for i in -6...6 { let t = Float(i) / 6; c.carve(V3(t * 0.165, 1.128 - t * t * 0.018, 0.705 - t * t * 0.07), V3(0.020, 0.009, 0.03), hex(0x34332A), blend: 0.006) }
            for s in [Float(1), -1] {
                c.tube([V3(0.135 * s, 1.08, 0.635), V3(0.175 * s, 1.13, 0.700), V3(0.185 * s, 1.205, 0.705)], 0.030, 0.009, bone, blend: 0.01)
                c.carve(V3(0.100 * s, 1.243, 0.685), V3(0.056, 0.036, 0.040), hex(0x45443A), blend: 0.02)
            }
            // The meadow on its back.
            for i in 0..<70 {
                let a = Float(i) * 2.399, y = 1 - (Float(i) + 0.5) / 70 * 1.15, r = sqrt(max(0, 1 - y * y)), d = V3(cos(a) * r, y, sin(a) * r)
                if d.z > 0.42 { continue }
                let p = V3(0, 1.24, -0.20) + d * V3(0.53, 0.47, 0.44)
                c.limb(p, p + d * 0.06 + V3(0, -0.07, 0), 0.075, 0.026, i % 4 == 0 ? lichen : moss, blend: 0.05)
            }
            c.roughen(0.018, scale: 8); c.speckle(0.20, scale: 8)
        })
        k.body.add(Workshop.node("hummock-garden", cell: 0.013) { c in
            c.blend = 0.015
            for (p, h) in [(V3(-0.20, 1.66, -0.20), Float(0.26)), (V3(-0.06, 1.68, -0.34), 0.19)] {
                c.tube([p, p + V3(0.03, h * 0.6, 0), p + V3(0, h, 0)], 0.022, 0.014, hex(0x6E4F3C))
                for d in [V3(0.06, 0, 0), V3(-0.06, 0.02, 0.03), V3(0, 0.03, -0.05)] { c.egg(p + V3(0, h, 0) + d, V3(0.095, 0.030, 0.085), hex(0x4F7A6F), blend: 0.02) }
            }
            for i in 0..<7 { let a = Float(i) * 2.399, q = V3(0.18 + sin(a) * 0.08, 1.62, -0.16 + cos(a) * 0.08); c.limb(q, q + V3(sin(a) * 0.04, 0.17 + Float(i % 3) * 0.03, cos(a) * 0.04), 0.011, 0.007, hex(0xB59C55)); if i % 2 == 0 { c.ball(q + V3(sin(a) * 0.04, 0.19 + Float(i % 3) * 0.03, cos(a) * 0.04), 0.018, hex(0xE2D3A8)) } }
            c.egg(V3(0.30, 1.56, -0.34), V3(0.09, 0.06, 0.07), hex(0xA8A294)); c.egg(V3(0.20, 1.63, -0.40), V3(0.06, 0.05, 0.05), hex(0x8F897C))
        })
        for s in [Float(1), -1] { k.eye(in: k.body, at: V3(0.100 * s, 1.240, 0.640), radius: 0.044, iris: 0xE8A93A, skin: dark, open: -0.50, look: V3(0, 0.20 * s, 0)) }
        // Shoulder plates and a load-bearing harness.
        k.body.add(cloth("hummock-harness", pid, rough: 0.6, metal: 0.08) { c in
            c.blend = 0.015
            for s in [Float(1), -1] {
                c.egg(V3(0.50 * s, 1.07, 0.02), V3(0.235, 0.20, 0.265), plain)
                c.carveBox(V3(0.52 * s, 0.84, 0.02), V3(0.4, 0.17, 0.4), round: 0, fold)
                band(&c, V3(0.50 * s, 1.02, 0.02), 0.232, 0.262, 0.020, fold)
                c.limb(V3(0.40 * s, 1.08, 0.27), V3(0.29 * s, 0.90, 0.415), 0.045, 0.045, plain, blend: 0.001); c.limb(V3(0.29 * s, 0.90, 0.415), V3(0.17 * s, 0.68, 0.435), 0.045, 0.045, plain, blend: 0.001)
            }
            band(&c, V3(0, 0.64, -0.03), 0.565, 0.455, 0.055, plain)
        })
        k.body.add(Workshop.node("hummock-buckle", cell: 0.013, finish: "metal", material: metal) { c in
            c.box(V3(0, 0.64, 0.455), V3(0.085, 0.055, 0.02), round: 0.02, Paint.bronze)
            c.box(V3(0.36, 0.60, 0.40), V3(0.07, 0.08, 0.035), round: 0.03, hex(0x6E4F3C), turn: V3(0, 0.65, 0))
            for s in [Float(1), -1] { c.ball(V3(0.50 * s, 1.26, 0.06), 0.030, Paint.bronze) }
        })
        for s in [Float(1), -1] {
            k.arm(Workshop.node("hummock-arm", cell: 0.018) { c in
                c.blend = 0.06
                c.limb(V3(0, 0, 0), V3(0, -0.34, 0.03), 0.165, 0.125, skin)
                c.limb(V3(0, -0.34, 0.03), V3(0, -0.66, 0.10), 0.125, 0.155, skin)
                c.egg(V3(0, -0.79, 0.12), V3(0.145, 0.12, 0.15), dark)
                for x in [Float(-0.085), 0, 0.085] { c.ball(V3(x, -0.84, 0.24), 0.055, dark, blend: 0.02) }
                for i in 0..<5 { c.ball(V3(0.10 * cos(Float(i) * 2), -0.2 - Float(i) * 0.09, -0.06 + 0.05 * sin(Float(i) * 3)), 0.06, moss, blend: 0.05) }
                c.roughen(0.016, scale: 8); c.speckle(0.20, scale: 8)
            }, at: V3(0.56 * s, 0.98, 0.04), phase: s > 0 ? .pi : 0, swing: 0.35, rest: V3(-0.05, 0, 0.16 * s), elbow: V3(0, -0.34, 0.03))
            k.leg(Workshop.node("hummock-leg", cell: 0.018) { c in
                c.blend = 0.05
                c.limb(V3(0, 0.02, 0), V3(0, -0.28, 0.02), 0.20, 0.175, dark)
                c.egg(V3(0, -0.34, 0.05), V3(0.20, 0.085, 0.23), dark)
                for x in [Float(-0.11), 0, 0.11] { c.egg(V3(x, -0.375, 0.25), V3(0.045, 0.035, 0.05), bone, blend: 0.015) }
                c.roughen(0.014, scale: 8)
            }, at: V3(0.27 * s, 0.42, 0.02), phase: s > 0 ? 0 : .pi, swing: 0.45, knee: V3(0, -0.17, 0.02))
        }
    }

    // MARK: - Lumoth: a night pilot, wings folded like a cloak

    private static func lumoth(_ k: Creature, _ pid: Int) {
        k.height = 2.1; k.face = (1.66, 0.50)
        let fur = hex(0xE9DCC2), velvet = hex(0x54464A), tan = hex(0xB88F62), dusk = hex(0x5F4334), cream = hex(0xE6CFA4)
        k.body.addChildNode(Workshop.node("lumoth-head", cell: 0.014) { c in
            c.blend = 0.05
            c.limb(V3(0, 1.28, 0), V3(0, 1.48, 0.02), 0.09, 0.085, velvet)
            c.egg(V3(0, 1.645, 0.02), V3(0.160, 0.185, 0.165), velvet)
            c.egg(V3(0, 1.555, 0.115), V3(0.085, 0.10, 0.085), hex(0x7B686A))
            c.ring(V3(0, 1.485, 0.205), 0.034, 0.011, tan, turn: V3(0, 0, .pi / 2), blend: 0.01)
            for ring in 0..<3 {
                let count = 17
                for i in 0..<count {
                    let d = around(i, count, 1, turn: Float(ring) * 0.18), r = d.z < -0.45 ? Float(0.17) : 0.20 + Float(ring) * 0.05, y = 1.385 - Float(ring) * 0.055
                    c.limb(V3(d.x * 0.10, y, d.z * 0.10), V3(d.x * r, y - 0.06 - Float(ring) * 0.03, d.z * r), 0.062, 0.016, ring == 1 ? hex(0xCDB893) : fur, blend: 0.025)
                }
            }
            for i in 0..<9 { let a = Float(i) * 2.399, r = 0.09 * sqrt(Float(i) / 9); c.limb(V3(sin(a) * r, 1.78, cos(a) * r), V3(sin(a) * r * 2, 1.87, cos(a) * r * 2 - 0.05), 0.035, 0.012, fur, blend: 0.02) }
        })
        for s in [Float(1), -1] {
            // Compound eyes, black with a petrol sheen.
            let ball = SCNSphere(radius: 0.098); ball.segmentCount = 44
            let m = Materials.clay(Paint.ns(0x14242C), rough: 0.06, metal: 0.35, glow: Paint.ns(0x1E6470)); m.emission.intensity = 0.35
            ball.materials = [m]
            let eye = SCNNode(geometry: ball); eye.simdScale = V3(0.82, 1.22, 0.95); eye.simdEulerAngles = V3(0, 0.45 * s, -0.22 * s)
            k.body.add(eye, at: V3(0.118 * s, 1.685, 0.092))
            let antenna = Workshop.node("lumoth-antenna", cell: 0.011) { c in
                let spine = [V3(0, 0, 0), V3(0.04, 0.18, 0.05), V3(0.13, 0.34, 0.02), V3(0.26, 0.43, -0.10)]
                c.tube(spine, 0.016, 0.007, dusk, blend: 0.015)
                let path = Clay.spline(spine, steps: 6)
                for (i, p) in path.enumerated() where i > 2 {
                    let len = 0.095 * (1 - abs(Float(i) / Float(path.count - 1) - 0.5) * 1.1)
                    for z in [Float(1), -1] { c.limb(p, p + V3(0.02, len * 0.45, len * z), 0.009, 0.005, cream, blend: 0.008) }
                }
            }
            antenna.simdScale = V3(s, 1, 1)
            k.body.add(antenna, at: V3(0.065 * s, 1.80, 0.05))
            k.sway(antenna, axis: V3(0.8, 0, 0.5 * s), reach: 0.08, pace: 1.7, phase: s)
            // Folded wings with eye spots, brown as bark.
            let wing = Workshop.node("lumoth-wing", cell: 0.014) { c in
                c.blend = 0.03
                c.egg(V3(0.20, -0.36, 0), V3(0.27, 0.60, 0.020), tan, turn: V3(0, 0, 0.26))
                c.egg(V3(0.10, -0.62, 0.02), V3(0.20, 0.42, 0.018), hex(0x9A7450), turn: V3(0, 0, 0.08))
                c.paint(V3(0.17, -0.30, 0), V3(0.17, 0.46, 0.1), cream, turn: V3(0, 0, 0.26), soft: 0.05)
                for i in 0..<7 { let t = Float(i) / 6; c.limb(V3(0.02, -0.02, 0), V3(0.02 + t * 0.44, -0.92 + t * 0.30, 0), 0.010, 0.006, dusk, blend: 0.008) }
                for (p, r) in [(V3(0.27, -0.48, 0), Float(0.105)), (V3(0.12, -0.80, 0), 0.070)] { c.paint(p, V3(r, r, 0.1), dusk, soft: 0.008); c.paint(p, V3(r * 0.72, r * 0.72, 0.1), hex(0xD98A3C), soft: 0.008); c.paint(p, V3(r * 0.42, r * 0.42, 0.1), hex(0x1E2A33), soft: 0.006) }
            }
            wing.geometry?.firstMaterial?.isDoubleSided = true
            wing.simdScale = V3(s, 1, 1)
            k.body.add(wing, at: V3(0.06 * s, 1.26, -0.20))
            wing.simdEulerAngles = V3(0.14, -0.35 * s, 0.10 * s)
            k.sway(wing, axis: V3(0.3, -1 * s, 0.35 * s), reach: 0.09, pace: 1.6)
            arm(k, "lumoth", pid, s, at: V3(0.215 * s, 1.17, 0), length: 0.52, width: 0.066, hand: 0x54464A, fingers: 3, rest: V3(-0.08, 0, 0.20 * s))
        }
        // A long flight coat.
        k.body.add(cloth("lumoth-coat", pid) { c in
            c.blend = 0.04
            c.limb(V3(0, 1.17, 0), V3(0, 0.90, 0), 0.195, 0.160, plain)
            for s in [Float(1), -1] { c.ball(V3(0.185 * s, 1.17, 0), 0.095, plain) }
            c.drum(V3(0, 0.62, -0.01), radius: 0.275, top: 0.150, height: 0.50, round: 0.025, plain)
            for i in 0..<10 { c.limb(around(i, 10, 0.16, 0.84), around(i, 10, 0.295, 0.38), 0.016, 0.030, i % 2 == 0 ? fold : plain, blend: 0.03) }
            c.carveBox(V3(0, 0.52, 0.30), V3(0.028, 0.34, 0.2), round: 0.01, seam, turn: V3(-0.2, 0, 0))
            for s in [Float(1), -1] { c.limb(V3(0.12 * s, 1.24, 0.11), V3(0.03 * s, 0.96, 0.195), 0.030, 0.026, fold, blend: 0.015) }
        })
        k.body.add(Workshop.node("lumoth-belt", cell: 0.012, finish: "metal", material: metal) { c in
            band(&c, V3(0, 0.885, 0), 0.172, 0.172, 0.026, hex(0x4A3328))
            c.box(V3(0, 0.885, 0.185), V3(0.035, 0.028, 0.012), round: 0.01, Paint.bronze)
            for i in 0..<3 { c.ball(V3(0.055, 1.14 - Float(i) * 0.075, 0.175 - Float(i) * 0.002), 0.014, Paint.bronze) }
            c.box(V3(-0.175, 0.80, 0.04), V3(0.030, 0.065, 0.055), round: 0.02, hex(0x6A4B35))
        })
        legs(k, "lumoth", hip: 0.46, spread: 0.095, width: 0.062, trouser: 0x4A4148, boot: 0x5A4032)
    }

    // MARK: - Crustok: thirty years underground

    private static func crustok(_ k: Creature, _ pid: Int) {
        k.height = 1.6; k.face = (0.92, 0.62); k.figure.simdScale = V3(repeating: 0.88)
        let shell = hex(0xA04D32), dark = hex(0x64301F), pale = hex(0xE3CDA6)
        k.body.addChildNode(Workshop.node("crustok-body", cell: 0.018, finish: "hide", material: { Materials.clay(.white, rough: 0.40, grain: .hide) }) { c in
            c.blend = 0.05
            c.egg(V3(0, 0.96, -0.04), V3(0.66, 0.36, 0.50), shell)
            c.carve(V3(0, 0.66, 0.60), V3(0.46, 0.26, 0.26), dark, blend: 0.04)
            c.egg(V3(0, 0.74, 0.00), V3(0.48, 0.25, 0.38), pale)
            for i in 0..<4 { c.ring(V3(0, 0.70 - Float(i) * 0.055, 0.02), 0.40 - Float(i) * 0.06, 0.018, hex(0xC9A67C), blend: 0.02) }
            c.egg(V3(0, 0.87, 0.33), V3(0.25, 0.16, 0.16), dark, blend: 0.03)
            for i in 0..<15 {
                let a = (Float(i) / 14 - 0.5) * 4.9 + .pi, d = V3(sin(a), 0, cos(a)), p = V3(0, 0.93, -0.04) + d * V3(0.64, 0, 0.48)
                c.limb(p, p + d * 0.11 + V3(0, 0.03, 0), 0.052, 0.010, i % 2 == 0 ? pale : shell, blend: 0.02)
            }
            // Mouthparts, feelers and old scars.
            for s in [Float(1), -1] {
                c.tube([V3(0.14 * s, 0.85, 0.44), V3(0.13 * s, 0.74, 0.52), V3(0.035 * s, 0.66, 0.53)], 0.042, 0.014, pale, blend: 0.01)
                c.tube([V3(0.07 * s, 0.84, 0.47), V3(0.06 * s, 0.76, 0.53), V3(0.015 * s, 0.71, 0.54)], 0.028, 0.012, hex(0xC9A67C), blend: 0.01)
                c.tube([V3(0.20 * s, 0.94, 0.42), V3(0.34 * s, 1.08, 0.62), V3(0.52 * s, 1.02, 0.80), V3(0.62 * s, 0.90, 0.86)], 0.018, 0.005, shell, blend: 0.01)
                c.limb(V3(0.145 * s, 0.98, 0.38), V3(0.165 * s, 1.165, 0.49), 0.052, 0.040, shell, blend: 0.03)
            }
            for (p, r) in [(V3(-0.47, 1.10, 0.18), Float(0.045)), (V3(-0.54, 1.05, 0.06), 0.035), (V3(-0.40, 1.12, 0.27), 0.030)] { c.ring(p, r, r * 0.42, pale, turn: V3(0.4, 0, 0.6), blend: 0.01); c.carve(p + V3(-0.01, 0.02, 0), V3(repeating: r * 0.6), dark) }
            c.roughen(0.010, scale: 11); c.speckle(0.22, scale: 10)
        })
        for s in [Float(1), -1] { k.eye(in: k.body, at: V3(0.170 * s, 1.205, 0.505), radius: 0.062, iris: 0xE09A34, skin: shell, open: -0.50, look: V3(0, 0.18 * s, 0), white: 0x241C1A) }
        // Company plate bolted over the carapace.
        k.body.add(cloth("crustok-plate", pid, rough: 0.45, metal: 0.1) { c in
            c.blend = 0.01
            c.egg(V3(0, 1.000, -0.05), V3(0.665, 0.365, 0.505), plain)
            c.carveBox(V3(0, 0.80, 0), V3(1, 0.33, 1), round: 0, fold)
            c.paintBox(V3(0, 1.3, -0.06), V3(0.075, 0.3, 0.6), fold, soft: 0.004)
            for s in [Float(1), -1] { c.paintBox(V3(0.32 * s, 1.3, -0.06), V3(0.012, 0.3, 0.6), seam, soft: 0.004) }
        })
        k.body.add(Workshop.node("crustok-gear", cell: 0.013, finish: "metal", material: metal) { c in
            for i in 0..<10 { let d = around(i, 10, 1, turn: 0.3); c.ball(V3(0, 1.175, -0.05) + d * V3(0.585, 0, 0.445), 0.022, Paint.steel) }
            c.drum(V3(0, 1.365, 0.12), radius: 0.075, height: 0.12, round: 0.02, Paint.dark, turn: V3(.pi / 2 - 0.1, 0, 0)); c.ring(V3(0, 1.36, 0.19), 0.078, 0.018, Paint.bronze, turn: V3(.pi / 2 - 0.1, 0, 0))
            c.tube([V3(0, 1.36, 0.05), V3(0.10, 1.37, -0.15), V3(0.24, 1.28, -0.28)], 0.018, 0.018, Paint.ink); c.box(V3(0.26, 1.26, -0.28), V3(0.09, 0.05, 0.07), round: 0.02, Paint.dark, turn: V3(0.3, 0.3, -0.4))
        })
        let lamp = SCNSphere(radius: 0.066); lamp.materials = [Materials.glow(Paint.ns(0xFFEBB8), 1.2)]
        let bulb = SCNNode(geometry: lamp); bulb.simdScale = V3(1, 1, 0.45); bulb.castsShadow = false
        k.body.add(bulb, at: V3(0, 1.36, 0.195))
        // One claw for digging, one for detail work.
        for (s, size) in [(Float(1), Float(1)), (-1, 0.66)] {
            let claw = Workshop.node("crustok-claw\(s)", cell: 0.016, finish: "hide", material: { Materials.clay(.white, rough: 0.40, grain: .hide) }) { c in
                c.blend = 0.035
                func p(_ x: Float, _ y: Float, _ z: Float) -> V3 { V3(x * s, y, z) * size }
                c.limb(p(0, 0, 0), p(0.18, -0.14, 0.14), 0.085 * size, 0.075 * size, shell); c.ball(p(0.18, -0.14, 0.14), 0.095 * size, dark)
                c.egg(p(0.20, -0.06, 0.40), V3(0.175, 0.20, 0.27) * size, shell)
                c.tube([p(0.14, 0.06, 0.58), p(0.10, 0.11, 0.80), p(0.16, 0.00, 0.98)], 0.115 * size, 0.030 * size, shell)
                c.tube([p(0.26, -0.16, 0.56), p(0.30, -0.17, 0.74), p(0.22, -0.08, 0.92)], 0.080 * size, 0.022 * size, dark)
                c.ball(p(0.165, -0.01, 0.985), 0.036 * size, pale, blend: 0.015); c.ball(p(0.215, -0.075, 0.925), 0.028 * size, pale, blend: 0.015)
                for i in 0..<4 { c.ball(p(0.135, 0.015, 0.66 + Float(i) * 0.075), 0.024 * size, pale, blend: 0.008) }
                for i in 0..<5 { c.ball(p(0.30 - Float(i) * 0.05, 0.10 + 0.03 * sin(Float(i)), 0.32 + Float(i % 3) * 0.07), 0.022 * size, dark, blend: 0.02) }
                c.roughen(0.008, scale: 11); c.speckle(0.2, scale: 10)
            }
            k.arm(claw, at: V3(0.56 * s, 0.90, 0.20), phase: s > 0 ? .pi : 0, swing: 0.22, rest: V3(0, 0.12 * s, 0))
            for (i, z) in [Float(0.14), -0.08, -0.30].enumerated() {
                k.leg(Workshop.node("crustok-leg\(s)\(i)", cell: 0.015, finish: "hide", material: { Materials.clay(.white, rough: 0.40, grain: .hide) }) { c in
                    c.blend = 0.02
                    let out = Float(i - 1) * -0.14
                    c.limb(V3(0, 0, 0), V3(0.25 * s, 0.10, out * 0.6), 0.070, 0.056, shell); c.ball(V3(0.25 * s, 0.10, out * 0.6), 0.062, dark)
                    c.limb(V3(0.25 * s, 0.10, out * 0.6), V3(0.40 * s, -0.36, out), 0.056, 0.036, shell)
                    c.limb(V3(0.40 * s, -0.36, out), V3(0.36 * s, -0.755, out * 1.1), 0.034, 0.010, pale)
                    c.speckle(0.2, scale: 10)
                }, at: V3(0.40 * s, 0.76, z), phase: Float(i) * 2.1 + (s > 0 ? 0 : .pi), swing: 0.35)
            }
        }
    }

    // MARK: - Octari: kitchens, kingdoms, all the same

    private static func octari(_ k: Creature, _ pid: Int) {
        k.height = 2.3; k.face = (1.68, 0.60)
        let skin = hex(0x7A5F92), deep = hex(0x4B3A68), pale = hex(0xDCC9D6), glow = hex(0x6FB7B0)
        k.body.addChildNode(Workshop.node("octari-head", cell: 0.016, finish: "hide", material: { Materials.clay(.white, rough: 0.36, grain: .hide) }) { c in
            c.blend = 0.08
            c.limb(V3(0, 1.20, 0), V3(0, 1.50, 0.01), 0.12, 0.14, skin)
            c.egg(V3(0, 1.64, 0.02), V3(0.235, 0.215, 0.225), skin)
            c.tube([V3(0, 1.70, 0), V3(0, 1.98, -0.08), V3(0, 2.18, -0.30)], 0.235, 0.095, skin)
            for s in [Float(1), -1] { c.limb(V3(0.055 * s, 1.700, 0.232), V3(0.205 * s, 1.745, 0.135), 0.042, 0.032, deep, blend: 0.05) }
            for i in 0..<26 { let a = Float(i) * 2.399, t = Float(i) / 26, y = 1.76 + t * 0.42, r = 0.235 - t * 0.11; c.paint(V3(sin(a) * r, y, cos(a) * r - t * t * 0.28), V3(repeating: 0.032 + 0.02 * Float(i % 3)), i % 3 == 0 ? glow : deep, soft: 0.02) }
            c.paint(V3(0, 1.55, 0.22), V3(0.15, 0.08, 0.10), hex(0x9A7FAE), soft: 0.05)
            for i in 0..<5 {
                let x = (Float(i) - 2) * 0.062, long = 0.30 - abs(Float(i) - 2) * 0.045
                c.tube([V3(x, 1.535, 0.185), V3(x * 1.3, 1.535 - long * 0.45, 0.265), V3(x * 1.5, 1.535 - long, 0.235), V3(x * 1.9, 1.535 - long * 1.12, 0.275)], 0.046, 0.011, i % 2 == 0 ? skin : hex(0x8B70A2), blend: 0.03)
            }
            c.speckle(0.10, scale: 12)
        })
        for s in [Float(1), -1] { k.eye(in: k.body, at: V3(0.140 * s, 1.655, 0.172), radius: 0.062, iris: 0xE2B03A, skin: skin, open: -0.30, look: V3(0, 0.42 * s, 0), slit: true, tilt: -0.16 * s, white: 0x2A2136) }
        // A gown with a collar that enters the room first.
        k.body.add(cloth("octari-gown", pid, cell: 0.018) { c in
            c.blend = 0.04
            c.drum(V3(0, 0.62, 0), radius: 0.425, top: 0.165, height: 0.96, round: 0.035, plain)
            c.egg(V3(0, 1.11, 0), V3(0.285, 0.115, 0.19), plain)
            for i in 0..<14 { c.limb(around(i, 14, 0.175, 1.06), around(i, 14, 0.455, 0.14), 0.016, 0.042, i % 2 == 0 ? fold : plain, blend: 0.03) }
            // Ribbed and open at the throat.
            for i in 0...46 {
                let t = Float(i) / 23 - 1, a = .pi + t * 2.45, back = 1 - t * t
                c.limb(V3(sin(a) * 0.170, 1.16, cos(a) * 0.135 - 0.01), V3(sin(a) * 0.385, 1.46 + back * 0.16, cos(a) * 0.35 - 0.05), 0.022, 0.026, i % 4 < 2 ? plain : V3(0.8, 0.8, 0.8), blend: 0.012)
            }
        })
        k.body.add(Workshop.node("octari-gold", cell: 0.012, finish: "metal", material: metal) { c in
            c.blend = 0.008
            c.ring(V3(0, 1.905, -0.055), 0.222, 0.020, Paint.bronze, turn: V3(-0.40, 0, 0)); c.egg(V3(0, 1.815, 0.165), V3(0.030, 0.042, 0.020), hex(0x52B8A8))
            c.limb(V3(0, 1.10, 0.195), V3(0, 0.135, 0.470), 0.020, 0.026, Paint.bronze)
            c.drum(V3(0, 1.12, 0.195), radius: 0.055, height: 0.02, round: 0.01, Paint.bronze, turn: V3(.pi / 2, 0, 0)); c.ball(V3(0, 1.12, 0.212), 0.032, hex(0x52B8A8))
            band(&c, V3(0, 0.150, 0), 0.482, 0.482, 0.026, Paint.bronze)
        })
        for i in 0..<6 {
            let a = (Float(i) + 0.5) / 6 * 2 * .pi
            let t = Workshop.node("octari-foot", cell: 0.016, finish: "hide", material: { Materials.clay(.white, rough: 0.36, grain: .hide) }) { c in
                c.blend = 0.03
                c.tube([V3(0, 0.02, 0.20), V3(0, -0.10, 0.40), V3(0, -0.135, 0.58), V3(0, -0.07, 0.70), V3(0, -0.01, 0.66)], 0.085, 0.022, skin)
                for j in 0..<4 { c.ball(V3(0, -0.165 + Float(j) * 0.004, 0.40 + Float(j) * 0.075), 0.026 - Float(j) * 0.004, pale, blend: 0.012) }
            }
            let hip = SCNNode(); hip.addChildNode(t)
            k.leg(hip, at: V3(0, 0.19, 0), phase: Float(i) * 1.9, swing: 0.12, rest: V3(0, a, 0))
            k.sway(t, axis: V3(0.3, 1, 0), reach: 0.07, pace: 1.6, phase: Float(i) * 1.1)
        }
        for s in [Float(1), -1] {
            let shoulder = SCNNode()
            let arm = Workshop.node("octari-arm", cell: 0.014, finish: "hide", material: { Materials.clay(.white, rough: 0.36, grain: .hide) }) { c in
                c.blend = 0.03
                c.tube([V3(0, 0, 0), V3(0.13, -0.24, 0.06), V3(0.17, -0.46, 0.18), V3(0.09, -0.52, 0.32), V3(0.01, -0.43, 0.36), V3(0.04, -0.37, 0.31)], 0.070, 0.020, skin)
                for q in [V3(0.14, -0.42, 0.24), V3(0.10, -0.475, 0.33), V3(0.045, -0.455, 0.375)] { c.ball(q, 0.022, pale, blend: 0.01) }
            }
            let sleeve = cloth("octari-sleeve", pid) { c in c.blend = 0.02; c.limb(V3(0, 0, 0), V3(0.12, -0.24, 0.06), 0.085, 0.135, plain); c.carve(V3(0.155, -0.33, 0.085), V3(0.115, 0.12, 0.115), seam); for i in 0..<5 { let a = Float(i) * 1.256; c.limb(V3(sin(a) * 0.07, -0.04, cos(a) * 0.07), V3(0.12 + sin(a) * 0.135, -0.26, 0.06 + cos(a) * 0.135), 0.010, 0.018, fold, blend: 0.02) } }
            arm.simdScale = V3(s, 1, 1); sleeve.simdScale = V3(s, 1, 1)
            for n in [arm, sleeve] { n.geometry?.firstMaterial?.isDoubleSided = true; shoulder.addChildNode(n) }
            k.arm(shoulder, at: V3(0.245 * s, 1.11, 0.02), phase: s > 0 ? 0 : .pi, swing: 0.30)
        }
    }

    // MARK: - Tincan: freedom won at cards, warranty lost years ago

    private static func tincan(_ k: Creature, _ pid: Int) {
        k.height = 1.95; k.face = (1.50, 0.50)
        let gun = hex(0x97A2A6), dark = hex(0x3B464E), brass = Paint.bronze, rust = hex(0xA85C34)
        k.body.addChildNode(Workshop.node("tincan-body", cell: 0.014, finish: "metal", material: metal) { c in
            c.blend = 0.01
            c.drum(V3(0, 0.50, 0), radius: 0.19, top: 0.23, height: 0.12, round: 0.02, dark)
            for i in 0..<4 { c.ring(V3(0, 0.585 + Float(i) * 0.040, 0), 0.165, 0.026, i % 2 == 0 ? gun : dark) }
            c.drum(V3(0, 1.215, 0), radius: 0.345, top: 0.17, height: 0.09, round: 0.03, gun)
            c.drum(V3(0, 1.295, 0), radius: 0.11, height: 0.08, round: 0.01, dark); c.ring(V3(0, 1.30, 0), 0.115, 0.018, gun)
            // Helmet head with a visor slot and a speaker grille.
            c.drum(V3(0, 1.48, 0), radius: 0.205, top: 0.19, height: 0.26, round: 0.035, gun)
            c.egg(V3(0, 1.615, 0), V3(0.222, 0.155, 0.222), gun)
            c.ring(V3(0, 1.605, 0), 0.222, 0.016, dark)
            c.carveBox(V3(0, 1.535, 0.235), V3(0.145, 0.032, 0.07), round: 0.012, hex(0x141B20), blend: 0.005)
            c.box(V3(0, 1.590, 0.215), V3(0.160, 0.008, 0.030), round: 0.008, dark)
            for i in 0..<4 { c.carveBox(V3(0, 1.450 - Float(i) * 0.026, 0.245), V3(0.078 - Float(i) * 0.008, 0.0045, 0.03), round: 0.003, hex(0x141B20), blend: 0.002) }
            c.box(V3(0, 1.745, -0.03), V3(0.012, 0.045, 0.135), round: 0.010, brass)
            for s in [Float(1), -1] { c.drum(V3(0.245 * s, 1.52, 0), radius: 0.070, height: 0.045, round: 0.012, brass, turn: V3(0, 0, .pi / 2)); c.limb(V3(0.265 * s, 1.55, -0.01), V3(0.285 * s, 1.86, -0.04), 0.018, 0.013, dark) }
            for (p, r) in [(V3(-0.17, 1.66, 0.12), Float(0.055)), (V3(0.20, 1.40, 0.06), 0.05), (V3(0.26, 1.22, 0.16), 0.06)] { c.paint(p, V3(repeating: r), rust, soft: 0.03) }
            c.speckle(0.16, scale: 13)
        })
        for s in [Float(1), -1] {
            let g = SCNSphere(radius: 0.030); g.materials = [Materials.lamp(0xFFB347, 1.2)]
            let lamp = SCNNode(geometry: g); lamp.castsShadow = false; k.body.add(lamp, at: V3(0.068 * s, 1.535, 0.185))
        }
        // Boiler chest in fresh enamel.
        k.body.add(cloth("tincan-chest", pid, cell: 0.014, rough: 0.38, metal: 0.15) { c in
            c.blend = 0.01
            c.drum(V3(0, 0.95, 0), radius: 0.255, top: 0.345, height: 0.42, round: 0.045, plain)
            c.paintBox(V3(0, 0.745, 0), V3(0.6, 0.016, 0.6), seam, soft: 0.003); c.paintBox(V3(0, 1.135, 0), V3(0.6, 0.010, 0.6), seam, soft: 0.003)
        })
        k.body.add(Workshop.node("tincan-chestgear", cell: 0.011, finish: "metal", material: metal) { c in
            c.blend = 0.004
            for i in 0..<18 { let d = around(i, 18, 1); c.ball(d * 0.393 + V3(0, 1.155, 0), 0.013, gun); c.ball(d * 0.305 + V3(0, 0.742, 0), 0.013, gun) }
            c.box(V3(0, 0.965, 0.315), V3(0.145, 0.090, 0.030), round: 0.015, dark, turn: V3(0.21, 0, 0))
            c.drum(V3(-0.075, 0.975, 0.352), radius: 0.048, height: 0.02, round: 0.006, Paint.cream, turn: V3(.pi / 2 + 0.21, 0, 0)); c.ring(V3(-0.075, 0.975, 0.360), 0.050, 0.009, brass, turn: V3(.pi / 2 + 0.21, 0, 0)); c.limb(V3(-0.075, 0.975, 0.372), V3(-0.048, 1.000, 0.378), 0.005, 0.004, hex(0xB3341F))
            for i in 0..<4 { c.box(V3(0.070, 1.010 - Float(i) * 0.030, 0.362 - Float(i) * 0.006), V3(0.048, 0.005, 0.006), round: 0.004, gun) }
        })
        for s in [Float(1), -1] {
            k.arm(Workshop.node("tincan-arm", cell: 0.013, finish: "metal", material: metal) { c in
                c.blend = 0.008
                c.ball(V3(0, 0, 0), 0.105, gun); c.ring(V3(0, 0, 0), 0.105, 0.014, dark, turn: V3(0, 0, .pi / 2))
                for i in 0..<6 { c.ring(V3(0, -0.10 - Float(i) * 0.036, 0), i % 2 == 0 ? 0.050 : 0.040, 0.024, i % 2 == 0 ? dark : gun) }
                c.ball(V3(0, -0.325, 0.01), 0.068, brass)
                c.limb(V3(0, -0.34, 0.015), V3(0, -0.54, 0.075), 0.060, 0.088, gun); c.ring(V3(0, -0.545, 0.076), 0.076, 0.020, dark, turn: V3(-0.29, 0, 0))
                for a in [Float(0), 2.09, 4.19] { let d = V3(sin(a), 0, cos(a)); c.tube([V3(0, -0.565, 0.082) + d * 0.045, V3(0, -0.64, 0.10) + d * 0.090, V3(0, -0.73, 0.125) + d * 0.030], 0.022, 0.013, dark) }
            }, at: V3(0.385 * s, 1.12, 0), phase: s > 0 ? .pi : 0, swing: 0.45, rest: V3(-0.08, 0, 0.13 * s), elbow: V3(0, -0.325, 0.01))
            k.leg(Workshop.node("tincan-leg", cell: 0.013, finish: "metal", material: metal) { c in
                c.blend = 0.008
                for i in 0..<4 { c.ring(V3(0, -0.02 - Float(i) * 0.034, 0), 0.046, 0.026, i % 2 == 0 ? dark : gun) }
                c.drum(V3(0, -0.26, 0), radius: 0.125, top: 0.080, height: 0.22, round: 0.015, gun); c.ring(V3(0, -0.365, 0), 0.128, 0.014, brass)
                c.box(V3(0, -0.425, 0.045), V3(0.090, 0.028, 0.145), round: 0.030, dark)
                c.paint(V3(0.10, -0.30, 0.06), V3(repeating: 0.05), rust, soft: 0.03); c.speckle(0.16, scale: 13)
            }, at: V3(0.135 * s, 0.485, 0), phase: s > 0 ? 0 : .pi, swing: 0.55, knee: V3(0, -0.12, 0))
        }
    }

    // MARK: - Petalin: a botanist who is also a botanical specimen

    private static func petalin(_ k: Creature, _ pid: Int) {
        k.height = 2.15; k.face = (1.68, 0.62)
        let stem = hex(0x66854E), leaf = hex(0x47684A), petal = hex(0xF1E3CF), vein = hex(0xB5496B), throat = hex(0x7E2F4A), root = hex(0x8B6C4C)
        k.body.addChildNode(Workshop.node("petalin-body", cell: 0.015) { c in
            c.blend = 0.05
            c.limb(V3(0, 0.56, 0), V3(0, 1.14, 0), 0.135, 0.105, stem); c.tube([V3(0, 1.14, 0), V3(0, 1.36, -0.03), V3(0, 1.58, 0.0)], 0.085, 0.062, stem)
            for i in 0..<7 { c.limb(around(i, 7, 0.125, 0.58), around(i, 7, 0.095, 1.14), 0.016, 0.012, hex(0x7F9E62), blend: 0.02) }
            for i in 0..<5 { let a = Float(i) / 5 * 2 * .pi + 0.3, d = V3(sin(a), 0, cos(a)); c.egg(d * 0.15 + V3(0, 1.33 - Float(i % 2) * 0.05, 0), V3(0.055, 0.15, 0.016), leaf, turn: V3(0.75, a, 0), blend: 0.02) }
            c.speckle(0.12, scale: 10)
        })
        let head = SCNNode()
        k.body.add(head, at: V3(0, 1.68, 0.02))
        head.addChildNode(Workshop.node("petalin-head", cell: 0.012) { c in
            c.blend = 0.015
            func blade(_ a: Float, _ long: Float, _ wide: Float, _ z: Float, _ back: Float) {
                let d = V3(sin(a), cos(a), 0)
                c.egg(d * long * 0.62 + V3(0, 0, z), V3(wide, long * 0.62, 0.016), petal, turn: V3(back, 0, -a), blend: 0.02)
                for j in -2...2 {
                    let side = V3(cos(a), -sin(a), 0) * Float(j) * wide, reach = 0.36 - abs(Float(j)) * 0.055
                    c.paint(d * long * (0.18 + reach) + side * 0.26 + V3(0, 0, z), V3(0.0075, long * reach, 0.07), vein, turn: V3(0, 0, -a - Float(j) * 0.17), soft: 0.010)
                }
                for j in 0..<6 { let t = Float(j) * 0.618; c.paint(d * long * (0.30 + 0.05 * Float(j)) + V3(cos(a), -sin(a), 0) * wide * ((t - floor(t)) * 1.1 - 0.55) + V3(0, 0, z), V3(0.012 + 0.004 * Float(j % 3), 0.014, 0.07), vein, soft: 0.008) }
                c.paint(d * long * 0.18 + V3(0, 0, z), V3(wide * 0.75, long * 0.22, 0.08), vein, turn: V3(0, 0, -a), soft: 0.04)
            }
            blade(0, 0.40, 0.125, -0.06, -0.12); blade(2.25, 0.36, 0.115, -0.06, 0); blade(-2.25, 0.36, 0.115, -0.06, 0)
            blade(1.18, 0.41, 0.185, -0.025, 0); blade(-1.18, 0.41, 0.185, -0.025, 0)
            // The face sits in the throat of the flower.
            c.egg(V3(0, 0.015, 0.03), V3(0.125, 0.150, 0.085), throat)
            c.egg(V3(0, 0.125, 0.085), V3(0.075, 0.050, 0.070), petal, blend: 0.02); c.paint(V3(0, 0.145, 0.13), V3(0.03, 0.03, 0.04), hex(0xE0A83C), soft: 0.01)
            c.egg(V3(0, -0.130, 0.115), V3(0.105, 0.050, 0.105), hex(0xCC5F80), blend: 0.02); c.egg(V3(0, -0.175, 0.190), V3(0.085, 0.040, 0.045), petal, blend: 0.03)
            for i in 0..<12 { let a = Float(i) * 2.399, r = 0.075 * sqrt(Float(i) / 12); c.paint(V3(sin(a) * r, -0.10, 0.14 + cos(a) * r), V3(0.010, 0.05, 0.010), throat, soft: 0.004) }
            c.carve(V3(0, -0.070, 0.135), V3(0.046, 0.010, 0.04), hex(0x3A1422), blend: 0.006)
        })
        for s in [Float(1), -1] { k.eye(in: head, at: V3(0.056 * s, 0.032, 0.102), radius: 0.033, iris: 0xE6C65A, skin: throat, open: -0.48, look: V3(0, 0.18 * s, 0), slit: true, tilt: 0.22 * s, white: 0x2C0F1C) }
        k.sway(head, axis: V3(0.5, 0, 1), reach: 0.035, pace: 1.3)
        // A wrapped field cloak.
        k.body.add(cloth("petalin-wrap", pid) { c in
            c.blend = 0.03
            c.drum(V3(0, 0.72, 0), radius: 0.275, top: 0.155, height: 0.42, round: 0.02, plain)
            c.limb(V3(0, 0.92, 0), V3(0, 1.10, 0), 0.155, 0.140, plain)
            c.egg(V3(0, 1.13, 0), V3(0.245, 0.095, 0.185), plain)
            for i in 0..<6 { let t = Float(i) / 5; c.limb(V3(0.17 - t * 0.05, 1.17 - t * 0.03, 0.10 + t * 0.05), V3(-0.20 - t * 0.02, 0.76 - t * 0.10, 0.12 + t * 0.06), 0.018, 0.024, i % 2 == 0 ? fold : plain, blend: 0.02) }
            for i in 0..<12 { c.limb(around(i, 12, 0.165, 0.88), around(i, 12, 0.290, 0.52), 0.014, 0.026, i % 2 == 0 ? fold : plain, blend: 0.025) }
            c.egg(V3(-0.20, 0.50, 0.20), V3(0.055, 0.16, 0.018), plain, turn: V3(-0.2, -0.7, 0.1))
        })
        k.body.add(Workshop.node("petalin-pin", cell: 0.010, finish: "metal", material: metal) { c in c.drum(V3(0.13, 1.145, 0.165), radius: 0.038, height: 0.02, round: 0.008, Paint.bronze, turn: V3(.pi / 2, 0.4, 0)); c.ball(V3(0.137, 1.145, 0.180), 0.018, hex(0x52B8A8)) })
        for s in [Float(1), -1] {
            k.arm(Workshop.node("petalin-arm\(s)", cell: 0.012) { c in
                c.blend = 0.02
                c.tube([V3(0, 0, 0), V3(0.02 * s, -0.22, 0.02), V3(0, -0.44, 0.10)], 0.046, 0.030, stem)
                c.egg(V3(0.02 * s, -0.30, 0.02), V3(0.030, 0.12, 0.075), leaf, turn: V3(0.35, 0, 0.25 * s))
                for i in 0..<4 { let x = (Float(i) - 1.5) * 0.026; c.tube([V3(x, -0.45, 0.10), V3(x * 2.0, -0.53, 0.13), V3(x * 2.3, -0.60, 0.185)], 0.013, 0.006, hex(0x7F9E62)) }
            }, at: V3(0.205 * s, 1.13, 0.02), phase: s > 0 ? .pi : 0, swing: 0.4, rest: V3(-0.18, 0, 0.20 * s), elbow: V3(0.02 * s, -0.22, 0.02))
        }
        for i in 0..<4 {
            let a = Float(i) / 4 * 2 * .pi + .pi / 4
            let r = Workshop.node("petalin-root", cell: 0.014) { c in
                c.blend = 0.025
                c.tube([V3(0, 0.04, 0.02), V3(0, -0.20, 0.10), V3(0, -0.42, 0.10), V3(0, -0.50, 0.20)], 0.062, 0.032, root)
                for x in [Float(-0.08), 0, 0.08] { c.tube([V3(0, -0.47, 0.14), V3(x * 0.8, -0.515, 0.23), V3(x * 1.4, -0.53, 0.32 - abs(x) * 0.5)], 0.028, 0.010, root) }
                c.roughen(0.008, scale: 14); c.speckle(0.16, scale: 12)
            }
            let hip = SCNNode(); hip.addChildNode(r)
            k.leg(hip, at: V3(sin(a) * 0.06, 0.545, cos(a) * 0.06), phase: Float(i) * .pi * 0.5, swing: 0.28, rest: V3(0, a, 0), knee: V3(0, -0.20, 0.10))
        }
    }

    // MARK: - Axolu: deep-water engineer

    private static func axolu(_ k: Creature, _ pid: Int) {
        k.height = 1.85; k.face = (1.46, 0.58)
        let skin = hex(0x5E7C86), dark = hex(0x3C5560), belly = hex(0xD3CDAE), gill = hex(0xB9432F), spot = hex(0xDDA34E)
        k.body.addChildNode(Workshop.node("axolu-head", cell: 0.015, finish: "hide", material: { Materials.clay(.white, rough: 0.30, grain: .hide) }) { c in
            c.blend = 0.08
            c.limb(V3(0, 1.14, 0), V3(0, 1.36, 0.02), 0.145, 0.15, skin)
            c.egg(V3(0, 1.485, 0.04), V3(0.255, 0.165, 0.245), skin)
            c.egg(V3(0, 1.440, 0.20), V3(0.205, 0.105, 0.165), skin)
            c.paint(V3(0, 1.355, 0.20), V3(0.23, 0.075, 0.26), belly, soft: 0.03)
            for i in -9...9 { let t = Float(i) / 9; c.carve(V3(t * 0.195, 1.418 + t * t * 0.022, 0.362 - t * t * 0.145), V3(0.018, 0.007, 0.030), hex(0x1D2C33), blend: 0.005) }
            for s in [Float(1), -1] { c.carve(V3(0.045 * s, 1.475, 0.362), V3(0.011, 0.009, 0.02), hex(0x1D2C33)); c.ball(V3(0.180 * s, 1.560, 0.135), 0.070, skin, blend: 0.05) }
            c.tube([V3(0, 1.63, 0.10), V3(0, 1.665, -0.06), V3(0, 1.56, -0.24)], 0.030, 0.018, dark, blend: 0.03)
            for i in 0..<20 { let a = Float(i) * 2.399, r = 0.20 * sqrt(Float(i) / 20); c.paint(V3(sin(a) * r, 1.62, cos(a) * r + 0.02), V3(0.020 + 0.008 * Float(i % 3), 0.09, 0.020), i % 3 == 0 ? spot : dark, soft: 0.010) }
            c.speckle(0.10, scale: 14)
        })
        for s in [Float(1), -1] {
            k.eye(in: k.body, at: V3(0.195 * s, 1.575, 0.160), radius: 0.055, iris: 0xE3B23F, skin: skin, open: -0.45, look: V3(-0.06, 0.62 * s, 0), slit: true, white: 0x20302F)
            for i in 0..<3 {
                let g = Workshop.node("axolu-gill", cell: 0.011) { c in
                    let spine = [V3(0, 0, 0), V3(0.14, 0.04, -0.05), V3(0.27, 0.12, -0.15), V3(0.36, 0.23, -0.27)]
                    c.tube(spine, 0.030, 0.010, hex(0x8C3226), blend: 0.02)
                    let path = Clay.spline(spine, steps: 5)
                    for (j, p) in path.enumerated() where j > 2 { let len = 0.085 * (1 - Float(j) / Float(path.count) * 0.45); for (u, v) in [(Float(1), Float(0.3)), (-1, 0.1)] { c.limb(p, p + V3(0.02, len * u, len * v - 0.02), 0.013, 0.008, j % 2 == 0 ? gill : hex(0xD8684A), blend: 0.01) } }
                }
                let pivot = SCNNode(); pivot.addChildNode(g); g.simdScale = V3(s, 1, 1) * (1 - Float(i) * 0.10)
                k.body.add(pivot, at: V3(0.195 * s, 1.545 - Float(i) * 0.065, -0.07 - Float(i) * 0.015))
                pivot.simdEulerAngles = V3(0, 0, (0.45 - Float(i) * 0.50) * s)
                k.sway(pivot, axis: V3(0, 0.6, 0.8 * s), reach: 0.09, pace: 1.8, phase: Float(i) * 0.7)
            }
            arm(k, "axolu", pid, s, at: V3(0.265 * s, 1.06, 0), length: 0.46, width: 0.082, hand: 0x5E7C86, fingers: 4, rest: V3(-0.10, 0, 0.24 * s))
        }
        // Pressure suit, brass collar and tanks.
        k.body.add(cloth("axolu-suit", pid, rough: 0.62) { c in
            c.blend = 0.06
            c.limb(V3(0, 1.03, 0), V3(0, 0.70, 0), 0.225, 0.235, plain); c.egg(V3(0, 0.56, 0), V3(0.245, 0.155, 0.205), plain)
            for s in [Float(1), -1] { c.ball(V3(0.235 * s, 1.06, 0), 0.105, plain); c.paintBox(V3(0.155 * s, 0.85, 0.2), V3(0.010, 0.22, 0.2), seam, soft: 0.004) }
            band(&c, V3(0, 0.80, 0), 0.236, 0.236, 0.018, fold)
        })
        k.body.add(Workshop.node("axolu-gear", cell: 0.013, finish: "metal", material: metal) { c in
            c.blend = 0.01
            c.ring(V3(0, 1.205, 0.005), 0.185, 0.048, Paint.bronze); for i in 0..<10 { c.ball(around(i, 10, 0.228, 1.225), 0.018, hex(0xD9B870)) }
            c.box(V3(0, 0.955, 0.225), V3(0.090, 0.060, 0.030), round: 0.018, Paint.dark); c.drum(V3(-0.040, 0.960, 0.262), radius: 0.034, height: 0.015, round: 0.006, Paint.cream, turn: V3(.pi / 2, 0, 0)); c.drum(V3(0.048, 0.960, 0.268), radius: 0.026, height: 0.03, round: 0.008, Paint.signal, turn: V3(.pi / 2, 0, 0))
            c.tube([V3(0.10, 0.955, 0.225), V3(0.23, 1.00, 0.17), V3(0.20, 1.17, 0.06)], 0.022, 0.022, Paint.ink)
            band(&c, V3(0, 0.685, 0), 0.246, 0.238, 0.028, Paint.ink); c.box(V3(0, 0.685, 0.255), V3(0.040, 0.030, 0.014), round: 0.008, Paint.bronze)
            for s in [Float(1), -1] { c.limb(V3(0.100 * s, 0.78, -0.290), V3(0.100 * s, 1.10, -0.290), 0.085, 0.085, Paint.steel); c.ring(V3(0.100 * s, 0.98, -0.290), 0.086, 0.012, Paint.ink); c.ball(V3(0.100 * s, 1.205, -0.290), 0.030, Paint.bronze) }
        })
        let tail = Workshop.node("axolu-tail", cell: 0.016, finish: "hide", material: { Materials.clay(.white, rough: 0.30, grain: .hide) }) { c in
            c.blend = 0.05
            let spine = [V3(0, 0, 0.06), V3(0, -0.14, -0.22), V3(0, -0.20, -0.50), V3(0, -0.10, -0.78), V3(0, 0.06, -0.94)]
            c.tube(spine, 0.115, 0.020, skin)
            for (i, p) in Clay.spline(spine, steps: 4).enumerated() where i > 2 { c.egg(p + V3(0, 0.055, 0), V3(0.012, 0.085, 0.075), dark, blend: 0.02) }
        }
        k.body.add(tail, at: V3(0, 0.54, -0.16)); k.sway(tail, axis: V3(0, 1, 0), reach: 0.16, pace: 1.6)
        legs(k, "axolu", hip: 0.46, spread: 0.130, width: 0.090, trouser: 0, boot: 0x4A545B, pid: pid)
    }

    // MARK: - Stiltling: three eyes, two doctorates

    private static func stiltling(_ k: Creature, _ pid: Int) {
        k.height = 2.78; k.face = (2.46, 0.50)
        let slate = hex(0x566B80), deep = hex(0x33424F), pale = hex(0xE9E3D4), bill = hex(0xC58D3F), shin = hex(0x9A8763)
        let head = SCNNode(); head.simdScale = V3(1.22, 1.17, 1.22)
        k.body.add(head, at: V3(0, -0.255, 0))
        head.addChildNode(Workshop.node("stiltling-head", cell: 0.013) { c in
            c.blend = 0.05
            c.tube([V3(0, 1.48, -0.02), V3(0, 1.72, 0.09), V3(0, 1.94, 0.00), V3(0, 2.26, 0.04)], 0.120, 0.066, pale)
            c.paint(V3(0, 2.20, -0.06), V3(0.10, 0.30, 0.09), slate, soft: 0.04)
            c.egg(V3(0, 2.335, 0.075), V3(0.105, 0.100, 0.140), slate); c.paint(V3(0, 2.285, 0.130), V3(0.12, 0.050, 0.13), pale, soft: 0.02)
            c.limb(V3(0, 2.325, 0.185), V3(0, 2.245, 0.640), 0.046, 0.008, bill, blend: 0.025); c.limb(V3(0, 2.290, 0.185), V3(0, 2.235, 0.560), 0.032, 0.007, hex(0x9C6C2E), blend: 0.015)
            for s in [Float(1), -1] { c.carve(V3(0.030 * s, 2.330, 0.280), V3(0.008, 0.007, 0.022), deep) }
            for (x, up, back) in [(Float(0), Float(0.10), Float(0.50)), (0.04, 0.04, 0.44), (-0.04, 0.05, 0.40), (0.015, 0.16, 0.36)] { c.tube([V3(x * 0.5, 2.405, 0.02), V3(x, 2.43 + up * 0.8, -0.16), V3(x * 1.6, 2.39 + up, -back)], 0.026, 0.006, deep, blend: 0.02) }
        })
        for s in [Float(1), -1] { k.eye(in: head, at: V3(0.082 * s, 2.355, 0.142), radius: 0.036, iris: 0xE0922E, skin: slate, open: -0.55, look: V3(0, 0.80 * s, 0), white: 0xF0E7CF) }
        k.eye(in: head, at: V3(0, 2.420, 0.145), radius: 0.032, iris: 0x52A89B, skin: slate, open: -0.55, look: V3(-0.45, 0, 0), white: 0xF0E7CF)
        let rim = SCNTorus(ringRadius: 0.052, pipeRadius: 0.007); rim.materials = [Materials.clay(Paint.ns(0xB0803F), rough: 0.25, metal: 0.6)]
        let monocle = SCNNode(geometry: rim); monocle.simdEulerAngles = V3(.pi / 2, 0.80, 0)
        head.add(monocle, at: V3(0.104, 2.357, 0.164))
        // A field coat with tails; the waistcoat is his own plumage.
        k.body.add(cloth("stiltling-coat", pid) { c in
            c.blend = 0.04
            c.egg(V3(0, 1.26, -0.05), V3(0.250, 0.330, 0.245), plain)
            c.carve(V3(0, 1.30, 0.20), V3(0.115, 0.34, 0.12), fold, blend: 0.015)
            for s in [Float(1), -1] {
                c.limb(V3(0.115 * s, 1.545, 0.070), V3(0.105 * s, 1.06, 0.170), 0.032, 0.026, fold, blend: 0.015)
                c.egg(V3(0.105 * s, 0.86, -0.215), V3(0.095, 0.300, 0.026), plain, turn: V3(0.30, 0.25 * s, 0), blend: 0.05)
                c.ball(V3(0.190 * s, 1.43, -0.02), 0.085, plain)
            }
            for i in 0..<7 { func p(_ j: Int) -> V3 { let a = (Float(j) / 7 - 0.5) * 4.0 + .pi; return V3(sin(a) * 0.135, 1.60, cos(a) * 0.135) }; c.limb(p(i), p(i + 1), 0.036, 0.036, plain, blend: 0.02) }
        })
        k.body.add(Workshop.node("stiltling-front", cell: 0.013) { c in
            c.blend = 0.03
            c.egg(V3(0, 1.27, 0.035), V3(0.155, 0.300, 0.175), pale)
            for i in 0..<14 { let y = 1.46 - Float(i / 3) * 0.085, x = (Float(i % 3) - 1) * 0.060 + (i / 3 % 2 == 0 ? 0 : 0.022); c.limb(V3(x, y, 0.155 - abs(x) * 0.3), V3(x * 1.05, y - 0.065, 0.195 - abs(x) * 0.3), 0.034, 0.012, i % 2 == 0 ? hex(0xD5CDBA) : pale, blend: 0.02) }
        })
        k.body.add(Workshop.node("stiltling-kit", cell: 0.010, finish: "metal", material: metal) { c in
            c.blend = 0.006
            // Specimen satchel on a strap.
            c.box(V3(-0.265, 1.00, 0.05), V3(0.030, 0.085, 0.105), round: 0.025, hex(0x6E4A33)); c.box(V3(-0.298, 1.03, 0.05), V3(0.008, 0.050, 0.100), round: 0.010, hex(0x8A6044)); c.box(V3(-0.312, 0.985, 0.05), V3(0.006, 0.016, 0.016), round: 0.006, Paint.bronze)
            c.tube([V3(-0.262, 1.10, 0.06), V3(-0.150, 1.28, 0.205), V3(0.095, 1.52, 0.130), V3(0.16, 1.54, -0.04)], 0.014, 0.014, hex(0x6E4A33))
        })
        for s in [Float(1), -1] {
            let wing = SCNNode()
            wing.addChildNode(cloth("stiltling-sleeve", pid) { c in c.blend = 0.03; c.limb(V3(0, 0, 0), V3(0, -0.34, -0.03), 0.080, 0.066, plain); c.ring(V3(0, -0.36, -0.03), 0.056, 0.022, fold) })
            wing.addChildNode(Workshop.node("stiltling-feathers", cell: 0.012) { c in
                c.blend = 0.015
                for i in 0..<5 { let z = (Float(i) - 2) * 0.034; c.limb(V3(0, -0.36, z * 0.6 - 0.03), V3(0, -0.62 + abs(Float(i) - 1.5) * 0.035, z * 1.8 - 0.03), 0.026, 0.012, i % 2 == 0 ? slate : deep) }
            })
            k.arm(wing, at: V3(0.225 * s, 1.43, -0.02), phase: s > 0 ? .pi : 0, swing: 0.35, rest: V3(0.05, 0, 0.13 * s), elbow: V3(0, -0.34, -0.03))
            k.leg(Workshop.node("stiltling-leg", cell: 0.012) { c in
                c.blend = 0.015
                c.limb(V3(0, 0.04, 0), V3(0, -0.22, 0.01), 0.070, 0.036, deep)
                c.limb(V3(0, -0.20, 0.01), V3(0, -0.46, 0.04), 0.026, 0.022, shin); c.ball(V3(0, -0.47, 0.04), 0.036, shin); c.limb(V3(0, -0.47, 0.04), V3(0, -0.93, -0.02), 0.022, 0.020, shin)
                for a in [Float(-0.45), 0, 0.45] { c.tube([V3(0, -0.93, -0.02), V3(sin(a) * 0.10, -0.955, cos(a) * 0.10 - 0.02), V3(sin(a) * 0.22, -0.965, cos(a) * 0.22 - 0.02)], 0.018, 0.009, shin) }
                c.limb(V3(0, -0.94, -0.02), V3(0, -0.965, -0.12), 0.016, 0.008, shin)
                for i in 0..<5 { c.ring(V3(0, -0.56 - Float(i) * 0.075, 0.028 - Float(i) * 0.010), 0.021, 0.006, hex(0x7C6B4C), blend: 0.004) }
            }, at: V3(0.095 * s, 0.985, 0), phase: s > 0 ? 0 : .pi, swing: 0.5, knee: V3(0, -0.47, 0.04), fold: -1)
        }
    }
}
