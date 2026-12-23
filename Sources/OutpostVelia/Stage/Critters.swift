import SceneKit
import simd
import Forge
import GameCore

/// Everyone on Velia who is not a settler.
enum Critters {
    private static func hex(_ v: UInt32) -> V3 { Paint.hex(v) }
    private static let metal = { Materials.clay(.white, rough: 0.36, metal: 0.45, grain: .metal) }
    private static let hide = { Materials.clay(.white, rough: 0.50, grain: .hide) }

    private static func hoop(_ radius: CGFloat, _ pipe: CGFloat, _ color: UInt32) -> SCNNode {
        let t = SCNTorus(ringRadius: radius, pipeRadius: pipe)
        t.ringSegmentCount = 64
        t.materials = [Materials.clay(Paint.ns(color), rough: 0.3, metal: 0.45)]
        return SCNNode(geometry: t)
    }

    private static func glass(_ radius: CGFloat, _ color: UInt32, depth: Float = 0.5) -> SCNNode {
        let ball = SCNSphere(radius: radius); ball.materials = [Materials.lamp(color, 1.1)]
        let n = SCNNode(geometry: ball); n.simdScale = V3(1, 1, depth); n.castsShadow = false
        return n
    }

    // MARK: Hauler

    /// A four-legged pack walker with a will of its own. The rig on its back
    /// shows its trade, the side plates show its owner.
    static func hauler(_ type: Resource?, playerID: Int? = nil, seed: Int = 0) -> Creature {
        let k = Creature(seed: seed)
        k.height = 1.45
        let shell = Paint.shell, dark = Paint.dark, steel = Paint.steel
        k.body.add(Workshop.node("hauler-body", cell: 0.016, finish: "metal", material: metal) { c in
            c.blend = 0.015
            // Keel, deck and engine.
            c.box(V3(0, 0.62, -0.05), V3(0.135, 0.085, 0.36), round: 0.05, dark)
            c.box(V3(0, 0.735, -0.06), V3(0.175, 0.030, 0.37), round: 0.025, shell)
            c.box(V3(0, 0.66, -0.43), V3(0.115, 0.085, 0.055), round: 0.035, steel)
            for i in 0..<5 { c.carveBox(V3(0, 0.715 - Float(i) * 0.030, -0.50), V3(0.085, 0.007, 0.03), round: 0.004, Paint.ink, blend: 0.003) }
            for s in [Float(1), -1] {
                c.limb(V3(0.085 * s, 0.70, -0.46), V3(0.085 * s, 0.90, -0.50), 0.026, 0.022, dark); c.ring(V3(0.085 * s, 0.90, -0.50), 0.024, 0.009, Paint.bronze, turn: V3(-0.2, 0, 0))
                c.limb(V3(0.170 * s, 0.79, -0.36), V3(0.170 * s, 0.79, 0.24), 0.014, 0.014, steel)
                for z in [Float(-0.36), -0.06, 0.24] { c.limb(V3(0.170 * s, 0.75, z), V3(0.170 * s, 0.79, z), 0.013, 0.013, steel) }
                for z in [Float(0.20), -0.30] { c.drum(V3(0.175 * s, 0.60, z), radius: 0.080, height: 0.07, round: 0.018, steel, turn: V3(0, 0, .pi / 2)) }
            }
            // Neck of cable and pistons.
            for i in 0..<6 { c.ring(mix(V3(0, 0.71, 0.30), V3(0, 0.93, 0.43), Float(i) / 5), 0.052, 0.026, i % 2 == 0 ? dark : steel, turn: V3(0.55, 0, 0), blend: 0.008) }
            c.speckle(0.14, scale: 12)
        })
        // A sensor head: wide visor, two lenses of different size.
        let head = SCNNode()
        k.body.add(head, at: V3(0, 0.98, 0.46))
        head.addChildNode(Workshop.node("hauler-head", cell: 0.013, finish: "metal", material: metal) { c in
            c.blend = 0.012
            c.box(V3(0, 0.035, 0.05), V3(0.130, 0.068, 0.145), round: 0.045, shell)
            c.box(V3(0, 0.115, -0.01), V3(0.100, 0.018, 0.10), round: 0.016, dark)
            c.carveBox(V3(0, 0.045, 0.245), V3(0.125, 0.048, 0.055), round: 0.02, Paint.ink, blend: 0.006)
            c.box(V3(0, -0.055, 0.135), V3(0.075, 0.026, 0.085), round: 0.020, dark)
            c.paintBox(V3(0, 0.035, -0.06), V3(0.3, 0.2, 0.018), Paint.signal, soft: 0.004)
            for s in [Float(1), -1] { c.drum(V3(0.150 * s, 0.055, -0.02), radius: 0.040, height: 0.035, round: 0.010, steel, turn: V3(0, 0, .pi / 2)) }
            c.speckle(0.12, scale: 14)
        })
        head.add(glass(0.042, 0xFFC25A), at: V3(0.052, 0.045, 0.192))
        head.add(glass(0.028, 0xFFC25A), at: V3(-0.062, 0.045, 0.192))
        for s in [Float(1), -1] {
            // Antenna vanes that swivel towards anything interesting.
            let ear = Workshop.node("hauler-ear", cell: 0.011, finish: "metal", material: metal) { c in
                c.blend = 0.01
                c.limb(V3(0, 0, 0), V3(0, 0.10, 0), 0.016, 0.014, dark)
                c.box(V3(0, 0.185, 0), V3(0.020, 0.090, 0.006), round: 0.012, shell); c.paintBox(V3(0, 0.275, 0), V3(0.1, 0.022, 0.1), Paint.signal, soft: 0.003)
            }
            head.add(ear, at: V3(0.152 * s, 0.085, -0.02))
            ear.simdEulerAngles = V3(-0.25, 0, -0.28 * s)
            k.sway(ear, axis: V3(0.8, 0.5 * s, 0.3 * s), reach: 0.16, pace: 2.1, phase: s * 0.8)
            for (i, z) in [Float(0.20), -0.30].enumerated() {
                k.leg(Workshop.node("hauler-leg\(i)", cell: 0.013, finish: "metal", material: metal) { c in
                    c.blend = 0.012
                    let bend: Float = i == 0 ? -0.07 : 0.07
                    c.limb(V3(0, 0, 0), V3(0, -0.21, bend), 0.044, 0.034, shell); c.drum(V3(0, -0.215, bend), radius: 0.046, height: 0.07, round: 0.012, steel, turn: V3(0, 0, .pi / 2))
                    c.limb(V3(0, -0.215, bend), V3(0, -0.46, 0), 0.032, 0.022, dark); c.limb(V3(0.0, -0.05, bend * 1.1), V3(0.0, -0.33, bend * 1.35), 0.012, 0.012, steel)
                    c.drum(V3(0, -0.525, 0.005), radius: 0.078, top: 0.045, height: 0.055, round: 0.014, dark); c.ring(V3(0, -0.545, 0.005), 0.080, 0.011, Paint.signal)
                }, at: V3(0.215 * s, 0.565, z), phase: (s > 0 ? 0 : .pi) + Float(i) * .pi, swing: 0.5, knee: V3(0, -0.215, i == 0 ? -0.07 : 0.07), fold: i == 0 ? -1 : 1)
            }
        }
        k.sway(head, axis: V3(0.6, 1, 0.2), reach: 0.09, pace: 1.1)
        if let playerID {
            k.body.add(Workshop.node("hauler-plates", cell: 0.013, finish: "player-enamel\(playerID)", material: { Materials.clay(Paint.player(playerID), rough: 0.42, metal: 0.1, grain: .paint) }) { c in
                for s in [Float(1), -1] {
                    c.box(V3(0.200 * s, 0.685, -0.05), V3(0.012, 0.085, 0.175), round: 0.022, turn: V3(0, 0, 0.10 * s), blend: 0.005)
                    c.paintBox(V3(0.215 * s, 0.685, -0.05), V3(0.05, 0.010, 0.17), V3(0.5, 0.5, 0.5), turn: V3(0, 0, 0.10 * s), soft: 0.003)
                }
                c.box(V3(0, 0.762, -0.06), V3(0.120, 0.014, 0.16), round: 0.012, blend: 0.005)
            })
        }
        if let type { k.body.add(gear(type), at: V3(0, 0.78, -0.08)) }
        return k
    }

    /// The equipment a hauler carries for each trade.
    static func gear(_ type: Resource) -> SCNNode {
        let root = SCNNode()
        switch type {
        case .grain:
            // A seed hopper with a tray of sprouts.
            root.addChildNode(Workshop.node("gear-grain", cell: 0.012, finish: "metal", material: metal) { c in
                c.blend = 0.01
                c.drum(V3(0, 0.10, 0), radius: 0.12, top: 0.185, height: 0.18, round: 0.015, Paint.steel); c.drum(V3(0, 0.195, 0), radius: 0.190, height: 0.018, round: 0.008, hex(0xD9A036)); c.drum(V3(0, 0.205, 0), radius: 0.165, height: 0.02, round: 0.008, hex(0x5A4433))
                for i in 0..<13 {
                    let a = Float(i) * 2.399, r = 0.145 * sqrt(Float(i) / 13), b = V3(sin(a) * r, 0.20, cos(a) * r), t = b + V3(sin(a) * r * 0.35, 0.17, cos(a) * r * 0.35)
                    c.limb(b, t, 0.010, 0.008, hex(0x9C8B45)); c.egg(t + V3(0, 0.045, 0), V3(0.021, 0.060, 0.021), hex(Paint.resource(.grain)), blend: 0.008)
                }
            })
        case .voltite:
            // A mast of insulators with folding panels.
            root.addChildNode(Workshop.node("gear-voltite", cell: 0.011, finish: "metal", material: metal) { c in
                c.blend = 0.006
                c.box(V3(0, 0.045, 0), V3(0.105, 0.035, 0.12), round: 0.02, Paint.dark); c.limb(V3(0, 0.06, 0), V3(0, 0.42, 0), 0.022, 0.018, Paint.steel)
                for i in 0..<4 { c.drum(V3(0, 0.14 + Float(i) * 0.055, 0), radius: 0.062 - Float(i) * 0.007, height: 0.018, round: 0.010, Paint.shell) }
                for s in [Float(1), -1] {
                    c.box(V3(0.185 * s, 0.30, 0), V3(0.125, 0.009, 0.155), round: 0.006, Paint.steel, turn: V3(0, 0, 0.42 * s)); c.paintBox(V3(0.180 * s, 0.312, 0), V3(0.112, 0.012, 0.140), hex(0x23566E), turn: V3(0, 0, 0.42 * s), soft: 0.003)
                    for z in [Float(-0.07), 0, 0.07] { c.paintBox(V3(0.180 * s, 0.312, z), V3(0.12, 0.02, 0.004), hex(0x9FB9C0), turn: V3(0, 0, 0.42 * s), soft: 0.002) }
                }
            })
            root.add(glass(0.050, 0x55E0D2, depth: 1), at: V3(0, 0.46, 0))
        case .ferrite:
            // A swing-arm drill.
            root.addChildNode(Workshop.node("gear-ferrite", cell: 0.012, finish: "metal", material: metal) { c in
                c.blend = 0.008
                c.drum(V3(0, 0.04, 0), radius: 0.125, height: 0.07, round: 0.015, Paint.dark); c.box(V3(0, 0.12, -0.04), V3(0.065, 0.060, 0.085), round: 0.025, hex(Paint.resource(.ferrite)))
                c.limb(V3(0, 0.14, -0.04), V3(0, 0.34, 0.06), 0.036, 0.032, Paint.steel); c.drum(V3(0, 0.345, 0.07), radius: 0.050, height: 0.10, round: 0.012, Paint.dark, turn: V3(0, 0, .pi / 2))
                c.drum(V3(0, 0.365, 0.155), radius: 0.060, height: 0.13, round: 0.012, hex(Paint.resource(.ferrite)), turn: V3(1.35, 0, 0)); c.ring(V3(0, 0.378, 0.215), 0.060, 0.013, Paint.ink, turn: V3(1.35, 0, 0))
                for i in 0..<26 {
                    let t = Float(i) / 25, a = t * 22, centre = V3(0, 0.382 + t * 0.052, 0.23 + t * 0.24), r = 0.052 * (1 - t) + 0.007
                    c.ball(centre, r, Paint.steel, blend: 0.008); c.ball(centre + V3(cos(a) * r, sin(a) * r * 0.95, 0), 0.013, hex(0xD5DBDD), blend: 0.008)
                }
            })
        case .lumite:
            // A padded cradle for the crystals.
            root.addChildNode(Workshop.node("gear-lumite", cell: 0.012, finish: "metal", material: metal) { c in
                c.blend = 0.008
                c.drum(V3(0, 0.05, 0), radius: 0.13, top: 0.175, height: 0.08, round: 0.015, Paint.dark); c.ring(V3(0, 0.095, 0), 0.180, 0.014, Paint.bronze)
                for i in 0..<3 { let a = Float(i) * 2.094 + 0.5; c.tube([V3(sin(a) * 0.18, 0.09, cos(a) * 0.18), V3(sin(a) * 0.215, 0.24, cos(a) * 0.215), V3(sin(a) * 0.15, 0.36, cos(a) * 0.15)], 0.016, 0.012, Paint.steel) }
            })
            root.add(crystals(scale: 0.52), at: V3(0, 0.07, 0))
        }
        return root
    }

    static func crystals(scale: Float = 1) -> SCNNode {
        let node = SCNNode()
        let shared = Materials.clay(Paint.ns(0xB48ADB), rough: 0.10, metal: 0.1, glow: Paint.ns(0x5B2C9E))
        shared.emission.intensity = 0.55
        for spec in [(V3(0, 0, 0), Float(0.62), V3(0, 0, 0)), (V3(0.15, 0, 0.05), 0.40, V3(0.1, 0.3, -0.45)), (V3(-0.15, 0, 0.04), 0.46, V3(0.1, 0.8, 0.40)), (V3(0.03, 0, 0.16), 0.32, V3(0.55, 0, 0)), (V3(-0.04, 0, -0.15), 0.38, V3(-0.5, 0.5, 0.1))] {
            let g = SCNCylinder(radius: 0.085, height: CGFloat(spec.1)); g.radialSegmentCount = 6
            let tip = SCNCone(topRadius: 0.0, bottomRadius: 0.085, height: 0.17); tip.radialSegmentCount = 6
            g.materials = [shared]; tip.materials = [shared]
            let shard = SCNNode()
            shard.add(SCNNode(geometry: g), at: V3(0, spec.1 / 2, 0))
            shard.add(SCNNode(geometry: tip), at: V3(0, spec.1 + 0.085, 0))
            node.add(shard, at: spec.0)
            shard.simdEulerAngles = spec.2
        }
        node.simdScale = V3(repeating: scale)
        return node
    }

    // MARK: The Umber

    /// The shy beast of the hills: half ox, half avalanche.
    static func grummle() -> Creature {
        let k = Creature(seed: 4)
        k.height = 1.7
        let fur = hex(0x7A5138), dark = hex(0x503526), horn = hex(0xD9C39A), hoof = hex(0x2E2622)
        k.body.add(Workshop.node("umber-body", cell: 0.020) { c in
            c.blend = 0.07
            c.egg(V3(0, 0.80, -0.22), V3(0.42, 0.40, 0.58), fur); c.egg(V3(0, 1.00, 0.06), V3(0.43, 0.43, 0.40), fur)
            for i in 0..<120 {
                let t = (Float(i) + 0.5) / 120, a = Float(i) * 2.399963, y = 1 - 1.75 * t, r = sqrt(max(0, 1 - y * y)), d = V3(cos(a) * r, y, sin(a) * r)
                let front = i % 2 == 0, p = front ? V3(0, 1.00, 0.06) + d * V3(0.41, 0.41, 0.38) : V3(0, 0.80, -0.22) + d * V3(0.40, 0.38, 0.56)
                if d.z > 0.75 { continue }
                c.limb(p, p + d * 0.06 + V3(0, -0.17, -0.03), 0.080, 0.018, i % 3 == 0 ? dark : (i % 7 == 0 ? hex(0x9A6C4A) : fur), blend: 0.04)
            }
            // A row of lights down each flank, for company in the dark.
            for s in [Float(1), -1] { for i in 0..<4 { let z = 0.10 - Float(i) * 0.19; c.ball(V3((0.445 - Float(i) * 0.012) * s, 1.03 - Float(i) * 0.055, z), 0.046, hex(0x9FE0C8), blend: 0.015) } }
        })
        let head = SCNNode()
        k.body.add(head, at: V3(0, 0.96, 0.44))
        head.addChildNode(Workshop.node("umber-head", cell: 0.015, finish: "hide", material: hide) { c in
            c.blend = 0.05
            c.egg(V3(0, 0, 0.02), V3(0.20, 0.20, 0.22), dark); c.egg(V3(0, -0.10, 0.19), V3(0.135, 0.115, 0.15), hex(0x8E6A50))
            c.egg(V3(0, -0.075, 0.325), V3(0.080, 0.050, 0.035), hoof, blend: 0.02)
            for s in [Float(1), -1] {
                c.carve(V3(0.034 * s, -0.080, 0.362), V3(0.014, 0.017, 0.02), hex(0x120E0C)); c.limb(V3(0.15 * s, 0.085, 0.145), V3(0.03 * s, 0.075, 0.215), 0.034, 0.030, dark)
                // Ram's horns.
                for i in 0..<18 { func p(_ j: Int) -> V3 { let t = Float(j) / 18, a = 1.1 - t * 5.0, r = 0.205 - t * 0.085; return V3((0.15 + t * 0.20) * s, 0.10 + sin(a) * r, -0.06 + cos(a) * r * 0.95) }; let w = 0.072 * (1 - Float(i) / 22); c.limb(p(i), p(i + 1), w, w * 0.96, i % 3 == 2 ? hex(0xA98F66) : horn, blend: 0.004) }
                c.egg(V3(0.23 * s, -0.04, -0.02), V3(0.10, 0.035, 0.05), fur, turn: V3(0, 0, -0.5 * s))
            }
            for i in -5...5 { let t = Float(i) / 5; c.carve(V3(t * 0.085, -0.155 + t * t * 0.012, 0.325 - t * t * 0.045), V3(0.014, 0.006, 0.02), hex(0x120E0C), blend: 0.004) }
            for i in 0..<9 { let x = (Float(i) - 4) * 0.032; c.limb(V3(x, -0.17, 0.20), V3(x * 1.1, -0.34 + abs(x) * 0.6, 0.18), 0.030, 0.010, i % 2 == 0 ? fur : dark, blend: 0.02) }
            for i in 0..<7 { let x = (Float(i) - 3) * 0.040; c.limb(V3(x, 0.17, 0.02), V3(x * 1.2, 0.10, 0.185), 0.040, 0.014, i % 2 == 0 ? fur : hex(0x9A6C4A), blend: 0.025) }
        })
        for s in [Float(1), -1] { k.eye(in: head, at: V3(0.108 * s, 0.018, 0.165), radius: 0.040, iris: 0xE8B040, skin: dark, open: -0.50, look: V3(0, 0.42 * s, 0), white: 0x2A1E18) }
        k.sway(head, axis: V3(0.6, 1, 0), reach: 0.10, pace: 0.9)
        for s in [Float(1), -1] {
            for (i, z) in [Float(0.18), -0.52].enumerated() {
                k.leg(Workshop.node("umber-leg", cell: 0.017) { c in
                    c.blend = 0.04
                    c.limb(V3(0, 0.04, 0), V3(0, -0.36, 0), 0.135, 0.095, dark); c.drum(V3(0, -0.485, 0.01), radius: 0.110, top: 0.090, height: 0.09, round: 0.02, hoof, blend: 0.01)
                    for j in 0..<7 { let a = Float(j) / 7 * 2 * .pi; c.limb(V3(sin(a) * 0.09, -0.26, cos(a) * 0.09), V3(sin(a) * 0.125, -0.43, cos(a) * 0.125), 0.045, 0.014, j % 2 == 0 ? fur : dark, blend: 0.03) }
                }, at: V3(0.235 * s, 0.54, z), phase: (s > 0 ? 0 : .pi) + Float(i) * .pi, swing: 0.6, knee: V3(0, -0.22, 0), fold: 1)
            }
        }
        return k
    }

    // MARK: PIP

    /// The survey drone who has been alone for forty years.
    static func pip() -> Creature {
        let k = Creature(seed: 2)
        k.height = 1.15; k.floats = true
        k.body.add(Workshop.node("pip-body", cell: 0.012, finish: "metal", material: metal) { c in
            c.blend = 0.012
            c.egg(V3(0, 0.60, 0), V3(0.295, 0.285, 0.295), Paint.shell)
            c.paintBox(V3(0, 0.405, 0), V3(0.5, 0.032, 0.5), Paint.signal, soft: 0.004); c.paintBox(V3(0, 0.60, -0.1), V3(0.5, 0.005, 0.34), hex(0xA79C86), soft: 0.003); c.paintBox(V3(0, 0.60, -0.16), V3(0.005, 0.5, 0.5), hex(0xA79C86), soft: 0.003)
            // The eye socket, with a brow to keep the dust out.
            c.drum(V3(0, 0.615, 0.235), radius: 0.185, height: 0.14, round: 0.02, Paint.dark, turn: V3(.pi / 2, 0, 0)); c.carve(V3(0, 0.615, 0.37), V3(0.160, 0.160, 0.15), hex(0x10181E))
            c.box(V3(0, 0.800, 0.270), V3(0.125, 0.010, 0.065), round: 0.010, Paint.signal, turn: V3(0.12, 0, 0))
            for i in 0..<8 { let a = Float(i) / 8 * 2 * .pi; c.ball(V3(sin(a) * 0.188, 0.615 + cos(a) * 0.188, 0.308), 0.013, Paint.steel, blend: 0.002) }
            // Forty years of repairs.
            c.box(V3(0.212, 0.745, 0.085), V3(0.052, 0.007, 0.045), round: 0.006, Paint.steel, turn: V3(0.35, 0, -0.85)); c.carve(V3(-0.235, 0.755, 0.085), V3(0.045, 0.045, 0.045), hex(0xC4B79E), blend: 0.025)
            for s in [Float(1), -1] { c.drum(V3(0.300 * s, 0.60, 0), radius: 0.070, height: 0.07, round: 0.012, Paint.dark, turn: V3(0, 0, .pi / 2)) }
            c.limb(V3(0, 0.87, 0), V3(0, 0.99, 0), 0.030, 0.022, Paint.dark); c.drum(V3(0, 0.305, 0), radius: 0.085, top: 0.140, height: 0.06, round: 0.010, Paint.dark)
            c.limb(V3(0.13, 0.82, -0.12), V3(0.16, 1.12, -0.15), 0.014, 0.011, Paint.steel)
            c.speckle(0.20, scale: 14)
        })
        // One good eye, with a working shutter.
        k.eye(in: k.body, at: V3(0, 0.615, 0.215), radius: 0.140, iris: 0x3FC4BA, skin: Paint.steel, open: -0.72, white: 0x16242C)
        k.body.add({ let h = hoop(0.158, 0.013, 0xB0803F); h.simdEulerAngles = V3(.pi / 2, 0, 0); return h }(), at: V3(0, 0.615, 0.315))
        // A shrouded rotor.
        let rotor = SCNNode()
        for i in 0..<3 {
            let blade = Workshop.node("pip-blade", cell: 0.011, finish: "metal", material: metal) { c in c.egg(V3(0, 0, 0.15), V3(0.036, 0.010, 0.145), Paint.dark, turn: V3(0, 0, 0.2)) }
            blade.simdEulerAngles = V3(0, Float(i) * 2.094, 0)
            rotor.addChildNode(blade)
        }
        rotor.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 0.35)))
        k.body.add(rotor, at: V3(0, 1.0, 0))
        k.body.add(hoop(0.315, 0.014, 0xE0692B), at: V3(0, 1.0, 0))
        for s in [Float(1), -1] {
            k.arm(Workshop.node("pip-arm", cell: 0.011, finish: "metal", material: metal) { c in
                c.blend = 0.006
                c.limb(V3(0, 0, 0), V3(0, -0.13, 0.02), 0.022, 0.018, Paint.steel); c.ball(V3(0, -0.135, 0.02), 0.030, Paint.dark); c.limb(V3(0, -0.135, 0.02), V3(0, -0.23, 0.10), 0.018, 0.016, Paint.steel)
                for x in [Float(-1), 1] { c.tube([V3(0, -0.23, 0.10), V3(0.040 * x, -0.265, 0.135), V3(0.012 * x, -0.300, 0.175)], 0.014, 0.009, Paint.dark) }
            }, at: V3(0.335 * s, 0.57, 0.02), phase: s, rest: V3(0, 0, 0.22 * s))
        }
        return k
    }

    // MARK: The Depot keeper

    /// Sheldon, who has been in trade longer than most species have been upright.
    static func sheldon() -> Creature {
        let k = Creature(seed: 6)
        k.height = 2.55
        let skin = hex(0xC58B5C), hood = hex(0x8E4A32), pale = hex(0xE8CFA6), shell = hex(0xE6D5B0), stripe = hex(0x9C4A2F)
        let centre = V3(0, 1.48, -0.42)
        k.body.add(Workshop.node("sheldon-shell", cell: 0.026, finish: "hide", material: hide) { c in
            // A coiled shell, one ring for every good year.
            let n = 76
            func p(_ j: Int) -> (V3, Float) {
                let t = Float(j) / Float(n), a = -0.42 + (1 - t) * 4.2 * .pi, r = 0.10 + 0.62 * pow(t, 1.5)
                return (centre + V3(0, sin(a) * r, cos(a) * r), 0.075 + 0.355 * pow(t, 1.5))
            }
            for j in 0..<n { let (a, ra) = p(j), (b, rb) = p(j + 1); c.limb(a, b, ra + (j % 2 == 0 ? 0.016 : 0), rb, j % 6 < 2 ? stripe : shell, blend: 0.02) }
        })
        let mouth = centre + V3(0, -0.28, 0.62)
        k.body.add(Workshop.node("sheldon", cell: 0.021, finish: "hide", material: hide) { c in
            c.blend = 0.07
            c.egg(mouth + V3(0, 0.02, 0.14), V3(0.365, 0.340, 0.34), skin); c.egg(mouth + V3(0, 0.215, 0.12), V3(0.385, 0.200, 0.385), hood, blend: 0.04)
            for i in 0..<14 { let a = Float(i) * 2.399, r = 0.28 * sqrt(Float(i) / 14); c.paint(mouth + V3(sin(a) * r, 0.40, 0.12 + cos(a) * r), V3(repeating: 0.040), hex(0xB86E48), soft: 0.02) }
            // Arms by the dozen: short ones to talk with, long ones to stand on.
            for row in 0..<2 { for i in 0..<7 {
                let x = (Float(i) - 3) * 0.085, drop = 0.36 + Float(row) * 0.16 - abs(Float(i) - 3) * 0.02, q = mouth + V3(x, -0.06 - Float(row) * 0.10, 0.40 - Float(row) * 0.05)
                c.tube([q, q + V3(x * 0.25, -drop * 0.35, 0.16), q + V3(x * 0.6, -drop * 0.85, 0.12), q + V3(x * 0.9, -drop, 0.22)], 0.055, 0.016, (i + row) % 2 == 0 ? skin : pale, blend: 0.03)
            } }
            for i in 0..<8 {
                let a = (Float(i) + 0.5) / 8 * 2 * .pi, d = V3(sin(a), 0, cos(a)), q = V3(0, mouth.y - 0.20, mouth.z + 0.02)
                c.tube([q + d * 0.14, V3(0, 0.62, mouth.z) + d * 0.30, V3(0, 0.18, mouth.z) + d * 0.40, V3(0, 0.06, mouth.z) + d * 0.66, V3(0, 0.12, mouth.z) + d * 0.78], 0.130, 0.034, i % 2 == 0 ? skin : hex(0xB57A4E), blend: 0.05)
            }
            c.speckle(0.10, scale: 9)
        })
        for s in [Float(1), -1] { k.eye(in: k.body, at: mouth + V3(0.275 * s, 0.075, 0.335), radius: 0.105, iris: 0xE3B74C, skin: hood, open: -0.28, look: V3(0, 0.50 * s, 0), slit: true, white: 0x3A2A20) }
        // A jeweller's loupe. He sees everything; this is for effect.
        let loupe = SCNNode(); loupe.simdEulerAngles = V3(0, 0.50, 0)
        loupe.add({ let h = hoop(0.118, 0.016, 0xB0803F); h.simdEulerAngles = V3(.pi / 2, 0, 0); return h }(), at: V3(0, 0, 0.085))
        k.body.add(loupe, at: mouth + V3(0.275, 0.075, 0.335))
        return k
    }
}
