import SceneKit
import simd
import Forge
import GameCore

/// The eight settlers. Every species has its own silhouette, skin, way of
/// moving and a piece of clothing in the player's colour.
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
        return c
    }

    /// Sculpted clothing tinted in the player's colour.
    private static func cloth(_ key: String, _ playerID: Int, cell: Float = 0.016, _ build: (inout Clay) -> Void) -> SCNNode {
        Workshop.node("cloth-" + key, cell: cell, finish: "player\(playerID)",
                      material: { Materials.clay(Paint.player(playerID), rough: 0.75) }, build)
    }

    private static func hex(_ v: UInt32) -> V3 { Paint.hex(v) }
    private static let mouthDark = Paint.hex(0x5A1830)
    private static let tongue = Paint.hex(0xFF7F8E)

    // MARK: - Hummock: a walking hill with a garden on its back

    private static func hummock(_ k: Creature, _ pid: Int) {
        k.height = 1.95
        let moss = hex(0x6FB83F), deep = hex(0x3F8A35), belly = hex(0xE9E3A6), nail = hex(0xFFF1CF)
        k.body.addChildNode(Workshop.node("hummock-body", cell: 0.018) { c in
            c.blend = 0.16
            c.egg(V3(0, 0.78, 0), V3(0.66, 0.60, 0.56), moss)
            c.egg(V3(0, 0.48, 0.05), V3(0.60, 0.36, 0.52), moss)
            c.egg(V3(0, 1.12, -0.02), V3(0.46, 0.34, 0.40), moss)
            // Shaggy tufts over the crown and shoulders.
            for i in 0..<30 {
                let a = Float(i) * 2.399, t = Float(i) / 30
                let r = 0.62 * sqrt(t) + 0.04
                let x = cos(a) * r, z = sin(a) * r * 0.82 - 0.05
                if z > 0.20 && abs(x) < 0.46 { continue }
                let y = 1.42 - r * r * 1.15
                c.limb(V3(x * 0.9, y - 0.06, z * 0.9), V3(x * 1.16, y + 0.05, z * 1.16), 0.10, 0.035,
                       i % 3 == 0 ? hex(0x94D04B) : deep, blend: 0.07)
            }
            c.paint(V3(0, 0.52, 0.52), V3(0.42, 0.36, 0.34), belly, soft: 0.07)
            // Snout, cheeks and a very wide smile.
            c.egg(V3(0, 0.98, 0.43), V3(0.17, 0.12, 0.13), hex(0x86C84C), blend: 0.08)
            c.ball(V3(0.30, 0.86, 0.40), 0.10, hex(0x86C84C), blend: 0.1)
            c.ball(V3(-0.30, 0.86, 0.40), 0.10, hex(0x86C84C), blend: 0.1)
            c.paint(V3(0.33, 0.87, 0.50), V3(0.09, 0.07, 0.09), hex(0xFF9C7A), soft: 0.05)
            c.paint(V3(-0.33, 0.87, 0.50), V3(0.09, 0.07, 0.09), hex(0xFF9C7A), soft: 0.05)
            c.carve(V3(0, 0.77, 0.58), V3(0.23, 0.075, 0.16), mouthDark)
            c.egg(V3(0, 0.735, 0.50), V3(0.12, 0.035, 0.09), tongue, blend: 0.01)
            c.limb(V3(0.17, 0.75, 0.54), V3(0.185, 0.87, 0.60), 0.034, 0.014, nail, blend: 0.01)
            c.limb(V3(-0.17, 0.75, 0.54), V3(-0.185, 0.87, 0.60), 0.034, 0.014, nail, blend: 0.01)
            c.carve(V3(0.055, 1.00, 0.56), V3(0.026, 0.02, 0.03), deep)
            c.carve(V3(-0.055, 1.00, 0.56), V3(0.026, 0.02, 0.03), deep)
            c.speckle(0.16, scale: 9)
        })
        // Leafy ears.
        for s in [Float(1), -1] {
            let ear = Workshop.node("hummock-ear", cell: 0.016) { c in
                c.egg(V3(0, 0.17, 0), V3(0.10, 0.20, 0.035), hex(0x8BCB47))
                c.paint(V3(0, 0.17, 0.05), V3(0.055, 0.14, 0.05), hex(0xC5E86C), soft: 0.02)
                c.limb(V3(0, 0, 0), V3(0, 0.30, 0.02), 0.016, 0.008, deep, blend: 0.02)
            }
            k.body.add(ear, at: V3(0.44 * s, 1.16, 0.08))
            ear.simdEulerAngles = V3(0.1, 0, -0.95 * s)
            k.sway(ear, axis: V3(0.1, 0, 0.12 * s), reach: 1, pace: 1.9, phase: s)
        }
        // The garden.
        k.body.add(Workshop.node("hummock-garden", cell: 0.014) { c in
            c.blend = 0.02
            func mushroom(_ p: V3, _ s: Float, _ cap: UInt32) {
                let top = p + V3(0, 0.17 * s, 0)
                c.egg(top, V3(0.13, 0.09, 0.13) * s, hex(cap), blend: 0.01)
                c.carve(top - V3(0, 0.07 * s, 0), V3(0.12, 0.05, 0.12) * s, hex(0xFFE3C4))
                c.limb(p - V3(0, 0.12 * s, 0), p + V3(0, 0.14 * s, 0), 0.052 * s, 0.038 * s, hex(0xFFF0D8), blend: 0.005)
                for i in 0..<5 {
                    let a = Float(i) * 1.3
                    c.paint(top + V3(cos(a) * 0.075, 0.06, sin(a) * 0.075) * s, V3(repeating: 0.026 * s), Paint.white, soft: 0.006)
                }
            }
            mushroom(V3(-0.20, 1.42, -0.06), 1.15, 0xFF4D4D)
            mushroom(V3(-0.36, 1.28, -0.18), 0.75, 0xFF7A3D)
            // A carrot that is almost ready.
            c.limb(V3(0.06, 1.42, -0.14), V3(0.06, 1.52, -0.14), 0.03, 0.055, hex(0xFF8A2B))
            for i in 0..<5 {
                let a = Float(i) * 1.256
                c.limb(V3(0.06, 1.55, -0.14), V3(0.06 + cos(a) * 0.08, 1.72, -0.14 + sin(a) * 0.08), 0.014, 0.022, hex(0x4FB548))
            }
            // A sunflower.
            c.tube([V3(0.26, 1.34, -0.10), V3(0.29, 1.52, -0.10), V3(0.27, 1.68, -0.04)], 0.018, 0.015, hex(0x4C9A3B))
            for i in 0..<10 {
                let a = Float(i) / 10 * 2 * .pi
                c.egg(V3(0.27 + cos(a) * 0.085, 1.71 + sin(a) * 0.085, 0), V3(0.048, 0.026, 0.014), hex(0xFFC628), turn: V3(0, 0, a))
            }
            c.ball(V3(0.27, 1.71, 0.005), 0.05, hex(0x7A4420))
        })
        k.eye(in: k.body, at: V3(0.175, 1.19, 0.395), radius: 0.125, iris: 0xB8702A, skin: deep, open: -0.62, look: V3(0, 0.16, 0))
        k.eye(in: k.body, at: V3(-0.175, 1.19, 0.395), radius: 0.125, iris: 0xB8702A, skin: deep, open: -0.62, look: V3(0, -0.16, 0))
        // Knitted scarf with a fringe, tied at the side.
        k.body.add(cloth("hummock-scarf", pid) { c in
            let light = V3(1, 1, 1), shade = V3(0.62, 0.62, 0.62)
            for i in 0..<36 {
                let a = Float(i) / 36 * 2 * .pi, b = Float(i + 1) / 36 * 2 * .pi
                func p(_ t: Float) -> V3 { V3(sin(t) * 0.635, 0.615 - cos(t) * 0.035, cos(t) * 0.565) }
                c.limb(p(a), p(b), 0.062, 0.062, i % 4 < 2 ? light : shade, blend: 0.02)
            }
            c.ball(V3(0.47, 0.60, 0.42), 0.095, light, blend: 0.03)
            c.tube([V3(0.48, 0.57, 0.45), V3(0.55, 0.45, 0.50), V3(0.55, 0.33, 0.50)], 0.062, 0.070, light)
            c.tube([V3(0.44, 0.57, 0.46), V3(0.42, 0.46, 0.55), V3(0.41, 0.37, 0.56)], 0.055, 0.062, shade)
            for i in 0..<4 {
                c.limb(V3(0.51 + Float(i) * 0.028, 0.31, 0.50), V3(0.50 + Float(i) * 0.035, 0.24, 0.50), 0.018, 0.012, shade, blend: 0.01)
                c.limb(V3(0.37 + Float(i) * 0.028, 0.35, 0.56), V3(0.36 + Float(i) * 0.035, 0.28, 0.56), 0.016, 0.011, light, blend: 0.01)
            }
        })
        for s in [Float(1), -1] {
            k.arm(Workshop.node("hummock-arm", cell: 0.018) { c in
                c.limb(V3(0, 0, 0), V3(0, -0.34, 0.06), 0.13, 0.11, moss)
                c.ball(V3(0, -0.40, 0.08), 0.135, moss)
                for x in [Float(-0.08), 0, 0.08] {
                    c.limb(V3(x, -0.45, 0.12), V3(x * 1.2, -0.52, 0.15), 0.05, 0.04, moss, blend: 0.03)
                    c.paint(V3(x * 1.2, -0.555, 0.17), V3(0.035, 0.035, 0.04), nail, soft: 0.01)
                }
                c.speckle(0.16, scale: 9)
            }, at: V3(0.60 * s, 0.86, 0.06), phase: s > 0 ? .pi : 0, rest: V3(-0.1, 0, 0.42 * s))
            k.leg(Workshop.node("hummock-leg", cell: 0.018) { c in
                c.limb(V3(0, 0.02, 0), V3(0, -0.20, 0.02), 0.17, 0.16, deep)
                c.egg(V3(0, -0.21, 0.06), V3(0.18, 0.10, 0.23), moss)
                for x in [Float(-0.10), 0, 0.10] { c.ball(V3(x, -0.24, 0.25), 0.052, nail, blend: 0.02) }
            }, at: V3(0.27 * s, 0.31, 0.02), phase: s > 0 ? 0 : .pi, swing: 0.5)
        }
    }

    // MARK: - Lumoth: a fluffy moth in love with light

    private static func lumoth(_ k: Creature, _ pid: Int) {
        k.height = 1.95
        let fur = hex(0xFFF4E2), skin = hex(0xB79CF2), dusk = hex(0x6A4BC4), rose = hex(0xFF9EC4)
        k.body.addChildNode(Workshop.node("lumoth-body", cell: 0.016) { c in
            c.blend = 0.08
            // Striped, tapering abdomen.
            c.limb(V3(0, 0.90, 0), V3(0, 0.46, -0.04), 0.22, 0.17, skin)
            for (i, y) in [Float(0.78), 0.64, 0.50].enumerated() {
                c.paintRing(V3(0, y, -0.02), 0.215 - Float(i) * 0.015, 0.032, dusk, soft: 0.012)
            }
            c.ball(V3(0, 1.36, 0.02), 0.31, skin)
            c.egg(V3(0, 1.27, 0.10), V3(0.27, 0.20, 0.24), skin)
            // Big fur collar.
            for ring in 0..<3 {
                let count = 15 - ring * 2
                for i in 0..<count {
                    let a = (Float(i) + Float(ring) * 0.5) / Float(count) * 2 * .pi
                    let r = 0.20 + Float(ring) * 0.035
                    let y = 1.08 - Float(ring) * 0.075
                    c.limb(V3(sin(a) * r * 0.6, y, cos(a) * r * 0.6),
                           V3(sin(a) * (r + 0.15), y - 0.10, cos(a) * (r + 0.13)), 0.085, 0.022, fur, blend: 0.035)
                }
            }
            // Fluffy forelock.
            for i in 0..<7 {
                let x = Float(i - 3) * 0.05
                c.limb(V3(x * 0.7, 1.62, 0.02), V3(x * 1.7, 1.73 - abs(x) * 0.5, 0.12), 0.055, 0.018, fur, blend: 0.03)
            }
            c.paint(V3(0, 1.20, 0.34), V3(0.18, 0.11, 0.14), hex(0xD9C7FF), soft: 0.05)
            c.paint(V3(0.20, 1.21, 0.26), V3(0.07, 0.05, 0.10), rose, soft: 0.04)
            c.paint(V3(-0.20, 1.21, 0.26), V3(0.07, 0.05, 0.10), rose, soft: 0.04)
            c.ball(V3(0, 1.255, 0.335), 0.032, rose, blend: 0.02)
            c.carve(V3(0, 1.175, 0.335), V3(0.06, 0.022, 0.06), mouthDark)
            c.speckle(0.06, scale: 14)
        })
        // Huge, shiny night eyes.
        for s in [Float(1), -1] {
            k.eye(in: k.body, at: V3(0.145, 1.40, 0.205) * V3(s, 1, 1), radius: 0.138, iris: 0x31D8F2, skin: skin,
                  open: -0.70, look: V3(0, 0.30 * s, 0), tilt: -0.08 * s, white: 0x2A1B57)
            // Feathery antennae.
            let antenna = Workshop.node("lumoth-antenna", cell: 0.013) { c in
                let spine = [V3(0, 0, 0), V3(0.05, 0.20, 0.06), V3(0.17, 0.36, 0.14), V3(0.31, 0.42, 0.20)]
                c.tube(spine, 0.022, 0.010, dusk, blend: 0.02)
                let path = Clay.spline(spine, steps: 4)
                for (i, p) in path.enumerated() where i > 2 {
                    let len = 0.105 * (1 - abs(Float(i) / Float(path.count - 1) - 0.55))
                    c.limb(p, p + V3(0.03, len * 0.4, len), 0.012, 0.007, rose, blend: 0.012)
                    c.limb(p, p + V3(0.03, len * 0.4, -len), 0.012, 0.007, rose, blend: 0.012)
                }
                c.ball(spine[3], 0.032, hex(0xFFE066))
            }
            antenna.simdScale = V3(s, 1, 1)
            k.body.add(antenna, at: V3(0.10 * s, 1.60, 0.10))
            k.sway(antenna, axis: V3(0.8, 0, 0.5 * s), reach: 0.13, pace: 2.3, phase: s)

            // Two pairs of wings with eye spots.
            let upper = Workshop.node("lumoth-wing", cell: 0.014) { c in
                c.blend = 0.05
                c.egg(V3(0.42, 0.22, 0), V3(0.46, 0.33, 0.022), hex(0xFFB86B), turn: V3(0, 0, 0.45))
                c.egg(V3(0.22, 0.06, 0), V3(0.26, 0.16, 0.024), hex(0xFFB86B), turn: V3(0, 0, 0.3))
                c.paint(V3(0.42, 0.22, 0), V3(0.36, 0.24, 0.1), hex(0xFFD98F), turn: V3(0, 0, 0.45), soft: 0.04)
                c.paint(V3(0.50, 0.27, 0), V3(0.15, 0.15, 0.1), dusk, soft: 0.012)
                c.paint(V3(0.50, 0.27, 0), V3(0.10, 0.10, 0.1), hex(0x39D7E8), soft: 0.012)
                c.paint(V3(0.50, 0.27, 0), V3(0.05, 0.05, 0.1), hex(0x1C1240), soft: 0.01)
                c.paint(V3(0.47, 0.31, 0), V3(0.02, 0.02, 0.1), Paint.white, soft: 0.008)
                for i in 0..<4 {
                    let a = 0.02 + Float(i) * 0.24
                    c.limb(V3(0.02, 0, 0), V3(cos(a) * 0.80, sin(a) * 0.62, 0), 0.020, 0.006, hex(0xE8854A), blend: 0.02)
                }
            }
            let lower = Workshop.node("lumoth-wing2", cell: 0.014) { c in
                c.egg(V3(0.26, -0.16, 0), V3(0.29, 0.21, 0.02), hex(0xFF8FB5), turn: V3(0, 0, -0.5))
                c.paint(V3(0.28, -0.18, 0), V3(0.20, 0.13, 0.1), hex(0xFFC9DC), turn: V3(0, 0, -0.5), soft: 0.03)
                c.paint(V3(0.31, -0.20, 0), V3(0.065, 0.065, 0.1), dusk, soft: 0.01)
                c.paint(V3(0.31, -0.20, 0), V3(0.034, 0.034, 0.1), hex(0xFFE066), soft: 0.01)
            }
            let hinge = SCNNode()
            hinge.addChildNode(upper)
            hinge.add(lower, at: V3(0, -0.02, 0.02))
            hinge.simdScale = V3(s, 1, 1)
            k.body.add(hinge, at: V3(0.10 * s, 0.98, -0.17))
            hinge.simdEulerAngles = V3(0, 0.50 * s, 0)
            k.sway(hinge, axis: V3(0, s, 0), reach: 0.30, pace: 3.1)

            k.arm(Workshop.node("lumoth-arm", cell: 0.014) { c in
                c.limb(V3(0, 0, 0), V3(0, -0.19, 0.03), 0.05, 0.04, skin)
                c.limb(V3(0, -0.19, 0.03), V3(0, -0.34, 0.11), 0.045, 0.038, skin)
                c.ball(V3(0, -0.28, 0.08), 0.065, fur)
                for x in [Float(-0.035), 0, 0.035] { c.limb(V3(x * 0.5, -0.35, 0.12), V3(x, -0.43, 0.14), 0.024, 0.018, dusk, blend: 0.015) }
            }, at: V3(0.20 * s, 0.94, 0.06), phase: s > 0 ? .pi : 0, rest: V3(-0.25, 0, 0.42 * s))
            k.leg(Workshop.node("lumoth-leg", cell: 0.014) { c in
                c.limb(V3(0, 0, 0), V3(0, -0.36, 0), 0.055, 0.042, skin)
                for i in 0..<9 {
                    let a = Float(i) / 9 * 2 * .pi
                    c.limb(V3(sin(a) * 0.03, -0.30, cos(a) * 0.03), V3(sin(a) * 0.10, -0.40, cos(a) * 0.10), 0.05, 0.02, fur, blend: 0.03)
                }
                c.egg(V3(0, -0.43, 0.05), V3(0.085, 0.05, 0.13), dusk)
            }, at: V3(0.10 * s, 0.48, 0), phase: s > 0 ? 0 : .pi, swing: 0.75)
        }
        // Flying goggles, pushed up, and a belt bag.
        k.body.add(cloth("lumoth-kit", pid, cell: 0.013) { c in
            c.ring(V3(0, 1.545, 0.015), 0.262, 0.038, turn: V3(-0.22, 0, 0), blend: 0.02)
            c.ring(V3(0, 0.60, -0.03), 0.205, 0.048, blend: 0.02)
            c.box(V3(0.21, 0.54, 0.09), V3(0.07, 0.07, 0.045), round: 0.028, turn: V3(0, 0.9, 0))
        })
        k.body.add(Workshop.node("lumoth-goggles", cell: 0.011, finish: "metal", material: { Materials.clay(.white, rough: 0.25, metal: 0.3) }) { c in
            for s in [Float(1), -1] {
                c.drum(V3(0.085 * s, 1.60, 0.235), radius: 0.078, height: 0.05, round: 0.014, hex(0xE3A93C), turn: V3(1.15, 0, 0), blend: 0.01)
                c.paint(V3(0.085 * s, 1.625, 0.27), V3(0.058, 0.058, 0.058), hex(0x54E3F2), soft: 0.008)
                c.paint(V3(0.065 * s, 1.645, 0.285), V3(0.016, 0.016, 0.03), Paint.white, soft: 0.006)
            }
        })
    }

    // MARK: - Crustok: grumpy pit boss with one enormous claw

    private static func crustok(_ k: Creature, _ pid: Int) {
        k.height = 1.85
        let shell = hex(0xF0532D), dark = hex(0xB02C1F), soft = hex(0xFFD3A1), cream = hex(0xFFF0D0)
        k.body.addChildNode(Workshop.node("crustok-body", cell: 0.018) { c in
            c.blend = 0.10
            c.egg(V3(0, 0.74, 0), V3(0.68, 0.40, 0.46), shell)
            c.egg(V3(0, 0.60, 0.08), V3(0.54, 0.30, 0.42), soft)
            // Ridge of horns along the shell.
            for i in 0..<9 {
                let t = Float(i) / 8 * 2 - 1
                let x = t * 0.62, y = 0.80 + 0.30 * (1 - t * t)
                c.limb(V3(x, y, -0.10), V3(x * 1.17, y + 0.13, -0.17), 0.075, 0.018, dark, blend: 0.05)
            }
            for p in [V3(0.30, 1.04, 0.12), V3(-0.22, 1.08, 0.10), V3(0.46, 0.94, -0.02), V3(-0.44, 0.96, 0.04), V3(0.02, 1.12, -0.02)] {
                c.ball(p, 0.055, dark, blend: 0.04)
            }
            // Barnacles.
            for p in [V3(-0.50, 0.92, 0.20), V3(-0.56, 0.84, 0.12), V3(-0.43, 0.86, 0.27)] {
                c.ball(p, 0.052, cream, blend: 0.02)
                c.carve(p + simd_normalize(p - V3(0, 0.7, 0)) * 0.05, V3(repeating: 0.028), hex(0x9C7B66))
            }
            // Segmented belly and a grumpy mouth with whiskers.
            for y in [Float(0.40), 0.49] { c.paintRing(V3(0, y, 0.08), 0.40, 0.010, hex(0xE79B6A), soft: 0.01) }
            c.carve(V3(0, 0.665, 0.52), V3(0.19, 0.045, 0.12), mouthDark)
            c.egg(V3(0, 0.725, 0.47), V3(0.24, 0.045, 0.07), shell, blend: 0.03)
            for s in [Float(1), -1] {
                c.limb(V3(0.10 * s, 0.70, 0.50), V3(0.13 * s, 0.56, 0.56), 0.042, 0.02, soft, blend: 0.02)
                c.limb(V3(0.20 * s, 0.70, 0.47), V3(0.25 * s, 0.55, 0.52), 0.038, 0.018, soft, blend: 0.02)
                c.limb(V3(0.05 * s, 0.645, 0.50), V3(0.05 * s, 0.685, 0.52), 0.02, 0.01, cream, blend: 0.005)
            }
            c.speckle(0.13, scale: 11)
        })
        // Eyes on stalks, heavy brows.
        for s in [Float(1), -1] {
            let stalk = SCNNode()
            stalk.addChildNode(Workshop.node("crustok-stalk", cell: 0.015) { c in
                c.tube([V3(0, -0.06, 0), V3(0.01, 0.14, 0.02), V3(0, 0.30, 0.05)], 0.065, 0.05, shell)
                c.ball(V3(0, 0.36, 0.04), 0.115, shell, blend: 0.05)
            })
            k.body.add(stalk, at: V3(0.20 * s, 1.06, 0.22))
            stalk.simdEulerAngles = V3(0.05, 0, -0.16 * s)
            k.eye(in: stalk, at: V3(0, 0.37, 0.075), radius: 0.118, iris: 0x3BA55A, skin: dark, open: -0.12, look: V3(0, 0.10 * s, 0), slit: true, tilt: -0.32 * s)
            k.sway(stalk, axis: V3(0.5, 0, s), reach: 0.07, pace: 1.6, phase: s * 1.4)
        }
        // Hard hat with a lamp.
        k.body.add(cloth("crustok-hat", pid) { c in
            c.egg(V3(0, 1.17, 0.02), V3(0.25, 0.22, 0.27))
            c.carveBox(V3(0, 0.95, 0.02), V3(0.5, 0.18, 0.5), round: 0)
            c.drum(V3(0, 1.145, 0.06), radius: 0.28, height: 0.012, round: 0.018)
            c.limb(V3(0, 1.37, -0.18), V3(0, 1.38, 0.20), 0.035, 0.035, blend: 0.03)
        })
        k.body.add(Workshop.node("crustok-lamp", cell: 0.013) { c in
            c.drum(V3(0, 1.27, 0.27), radius: 0.07, height: 0.05, hex(0x5C5470), turn: V3(.pi / 2, 0, 0))
        })
        k.body.add(SCNNode(geometry: { let g = SCNSphere(radius: 0.06); g.materials = [Materials.glow(Paint.ns(0xFFF6B8), 1.2)]; return g }()), at: V3(0, 1.27, 0.285))

        // One enormous claw, one small one.
        func claw(_ c: inout Clay, _ s: Float) {
            c.blend = 0.05
            c.limb(V3(0, 0, 0), V3(0.10, -0.12, 0.10) , 0.085, 0.08, dark)
            c.limb(V3(0.10, -0.12, 0.10), V3(0.10, -0.05, 0.26), 0.09, 0.11, shell)
            let p = V3(0.10, 0.04, 0.30)
            c.egg(p + V3(0, 0.12, 0.06) * s, V3(0.21, 0.25, 0.15) * s, shell, turn: V3(0.2, 0, 0))
            c.tube([p + V3(0.10, 0.26, 0.06) * s, p + V3(0.20, 0.46, 0.08) * s, p + V3(0.07, 0.62, 0.09) * s], 0.125 * s, 0.025 * s, shell)
            c.tube([p + V3(-0.10, 0.27, 0.06) * s, p + V3(-0.17, 0.42, 0.08) * s, p + V3(-0.06, 0.55, 0.09) * s], 0.095 * s, 0.02 * s, hex(0xFF7A45))
            for i in 0..<3 {
                let y = 0.36 + Float(i) * 0.08
                c.ball(p + V3(0.085, y, 0.08) * s, 0.032 * s, cream, blend: 0.02)
                c.ball(p + V3(-0.075, y - 0.01, 0.08) * s, 0.026 * s, cream, blend: 0.02)
            }
            c.paint(p + V3(0, 0.05, 0.22) * s, V3(0.13, 0.17, 0.08) * s, hex(0xFF9C63), soft: 0.05)
            for q in [V3(0.14, 0.15, 0.16), V3(-0.08, 0.20, 0.17), V3(0.04, 0.02, 0.19)] { c.ball(p + q * s, 0.026 * s, dark, blend: 0.02) }
        }
        let big = Workshop.node("crustok-claw-big", cell: 0.018) { claw(&$0, 1.18) }
        k.arm(big, at: V3(0.56, 0.80, 0.12), phase: .pi, swing: 0.25, rest: V3(0.12, 0.1, -0.22))
        let small = SCNNode()
        let smallClaw = Workshop.node("crustok-claw-small", cell: 0.015) { claw(&$0, 0.62) }
        smallClaw.simdScale = V3(-1, 1, 1)
        smallClaw.geometry?.firstMaterial?.isDoubleSided = true
        small.addChildNode(smallClaw)
        k.arm(small, at: V3(-0.58, 0.74, 0.12), phase: 0, swing: 0.3, rest: V3(0.15, -0.1, 0.1))
        // Three pairs of pointed legs.
        for s in [Float(1), -1] {
            for i in 0..<3 {
                let z = 0.20 - Float(i) * 0.20
                let leg = Workshop.node("crustok-leg-\(s > 0)", cell: 0.015) { c in
                    c.blend = 0.04
                    c.limb(V3(0, 0, 0), V3(0.24 * s, 0.09, 0), 0.072, 0.062, dark)
                    c.limb(V3(0.24 * s, 0.09, 0), V3(0.36 * s, -0.24, 0.02), 0.066, 0.048, shell)
                    c.limb(V3(0.36 * s, -0.24, 0.02), V3(0.33 * s, -0.46, 0.04), 0.05, 0.016, cream)
                }
                k.leg(leg, at: V3(0.34 * s, 0.47, z), phase: Float(i) * 2.1 + (s > 0 ? 0 : .pi), swing: 0.3,
                      rest: V3(0, (Float(i) - 1) * 0.35 * s, 0))
            }
        }
    }

    // MARK: - Octari: eight hands and a chef's hat

    private static func octari(_ k: Creature, _ pid: Int) {
        k.height = 2.15
        let skin = hex(0x8A4FE0), pale = hex(0xE5B8FF), pink = hex(0xFF7FC2), teal = hex(0x3CE0D2)
        k.body.addChildNode(Workshop.node("octari-body", cell: 0.018) { c in
            c.blend = 0.14
            c.egg(V3(0, 1.22, -0.06), V3(0.46, 0.47, 0.46), skin)
            c.egg(V3(0, 0.90, 0.06), V3(0.36, 0.30, 0.34), skin)
            c.egg(V3(0, 0.66, 0.02), V3(0.26, 0.20, 0.25), skin)
            // Puffy cheeks, freckles and a pouting mouth.
            c.ball(V3(0.23, 0.88, 0.28), 0.10, skin, blend: 0.10)
            c.ball(V3(-0.23, 0.88, 0.28), 0.10, skin, blend: 0.10)
            c.paint(V3(0.26, 0.87, 0.37), V3(0.08, 0.06, 0.08), pink, soft: 0.04)
            c.paint(V3(-0.26, 0.87, 0.37), V3(0.08, 0.06, 0.08), pink, soft: 0.04)
            c.ring(V3(0, 0.83, 0.395), 0.058, 0.032, hex(0xB57BFF), turn: V3(.pi / 2 - 0.15, 0, 0), blend: 0.03)
            c.carve(V3(0, 0.83, 0.43), V3(0.042, 0.042, 0.06), mouthDark)
            // Glowing dapples over the mantle.
            for i in 0..<22 {
                let a = Float(i) * 2.399, h = Float(i) / 22
                let y = 1.62 - h * 0.62
                let r = sqrt(max(0, 1 - pow((y - 1.22) / 0.47, 2))) * 0.46
                let p = V3(sin(a) * r, y, cos(a) * r - 0.06)
                if p.z > 0.22 && p.y < 1.38 { continue }
                let size = 0.030 + 0.030 * Float((i * 7) % 5) / 5
                c.paint(p, V3(repeating: size * 1.6), hex(0xB78BFF), soft: 0.02)
                c.paint(p, V3(repeating: size), i % 2 == 0 ? teal : pink, soft: 0.012)
            }
            c.speckle(0.05, scale: 8)
        })
        for s in [Float(1), -1] {
            k.eye(in: k.body, at: V3(0.155 * s, 1.08, 0.315), radius: 0.125, iris: 0xFFB020, skin: hex(0x6B35C4), open: -0.62,
                  look: V3(0, 0.18 * s, 0), slit: true, tilt: -0.10 * s)
            // Lashes.
            let lash = Workshop.node("octari-lash", cell: 0.010) { c in
                for i in 0..<3 {
                    let a = 0.55 + Float(i) * 0.33
                    c.limb(V3(cos(a) * 0.11, sin(a) * 0.11, 0.04), V3(cos(a) * 0.185, sin(a) * 0.19, 0.06), 0.013, 0.006, hex(0x2B1450))
                }
            }
            lash.simdScale = V3(s, 1, 1)
            k.body.add(lash, at: V3(0.155 * s, 1.08, 0.315))
        }
        // Tentacles: six to walk on, two to wave with.
        for i in 0..<6 {
            let a = (Float(i) + 0.5) / 6 * 2 * .pi
            let t = Workshop.node("octari-leg", cell: 0.017) { c in
                c.blend = 0.05
                c.tube([V3(0, 0, 0), V3(0, -0.22, 0.12), V3(0, -0.46, 0.26), V3(0, -0.53, 0.46), V3(0, -0.40, 0.58), V3(0, -0.33, 0.50)],
                       0.115, 0.030, skin)
                for j in 0..<5 {
                    let f = Float(j) / 4
                    c.ball(V3(0, -0.58 + f * f * 0.06, 0.28 + f * 0.26), 0.036 - f * 0.012, pale, blend: 0.015)
                }
                c.paint(V3(0, -0.28, 0.23), V3(0.05, 0.05, 0.06), teal, soft: 0.015)
                c.paint(V3(0, -0.12, 0.15), V3(0.04, 0.04, 0.05), pink, soft: 0.015)
            }
            let hip = SCNNode()
            hip.addChildNode(t)
            k.leg(hip, at: V3(sin(a) * 0.13, 0.60, cos(a) * 0.12), phase: Float(i) * 1.9, swing: 0.20, rest: V3(0, a, 0))
            t.simdEulerAngles = .zero
            k.sway(t, axis: V3(1, 0.5, 0), reach: 0.06, pace: 2.0, phase: Float(i) * 1.1)
        }
        for s in [Float(1), -1] {
            let arm = Workshop.node("octari-arm", cell: 0.015) { c in
                c.blend = 0.04
                c.tube([V3(0, 0, 0), V3(0.16, -0.10, 0.06), V3(0.28, 0.02, 0.14), V3(0.31, 0.20, 0.16), V3(0.22, 0.28, 0.16), V3(0.18, 0.21, 0.16)],
                       0.078, 0.024, skin)
                for q in [V3(0.21, -0.045, 0.15), V3(0.25, 0.04, 0.19), V3(0.265, 0.13, 0.20), V3(0.25, 0.21, 0.20)] { c.ball(q, 0.026, pale, blend: 0.012) }
            }
            arm.simdScale = V3(s, 1, 1)
            arm.geometry?.firstMaterial?.isDoubleSided = true
            let shoulder = SCNNode()
            shoulder.addChildNode(arm)
            k.arm(shoulder, at: V3(0.24 * s, 0.76, 0.14), phase: s > 0 ? 0 : .pi, swing: 0.35)
            k.sway(arm, axis: V3(0.4, 0, s), reach: 0.16, pace: 2.6, phase: s)
        }
        // Chef's hat and neckerchief.
        let hat = SCNNode()
        hat.addChildNode(Workshop.node("octari-hat", cell: 0.015) { c in
            c.blend = 0.06
            c.drum(V3(0, 0.05, 0), radius: 0.20, height: 0.16, round: 0.02, Paint.white)
            for i in 0..<7 {
                let a = Float(i) / 7 * 2 * .pi
                c.ball(V3(sin(a) * 0.16, 0.25, cos(a) * 0.16), 0.125, Paint.white)
            }
            c.ball(V3(0, 0.31, 0), 0.16, Paint.white)
        })
        hat.addChildNode(cloth("octari-hatband", pid) { c in c.drum(V3(0, 0.0, 0), radius: 0.222, height: 0.085, round: 0.014) })
        k.body.add(hat, at: V3(0.08, 1.665, -0.06))
        hat.simdEulerAngles = V3(-0.06, 0, -0.16)
        k.body.add(cloth("octari-kerchief", pid) { c in
            c.ring(V3(0, 0.665, 0.04), 0.275, 0.058, blend: 0.03)
            c.egg(V3(0, 0.58, 0.32), V3(0.12, 0.11, 0.035), turn: V3(-0.25, 0, 0), blend: 0.05)
            c.limb(V3(0.02, 0.655, 0.335), V3(-0.02, 0.655, 0.335), 0.055, 0.055)
        })
    }

    // MARK: - Tincan: wins at cards, loses bolts

    private static func tincan(_ k: Creature, _ pid: Int) {
        k.height = 1.95
        let shellTeal = hex(0x37A6A0), rust = hex(0xC9733A), steel = hex(0xC9CFD8), darkSteel = hex(0x4A4F63), brass = hex(0xF0B84A)
        let metal = { Materials.clay(.white, rough: 0.36, metal: 0.25) }
        k.body.addChildNode(Workshop.node("tincan-body", cell: 0.015, finish: "metal", material: metal) { c in
            c.blend = 0.015
            c.drum(V3(0, 0.70, 0), radius: 0.31, top: 0.35, height: 0.46, round: 0.045, shellTeal)
            for y in [Float(0.50), 0.90] { c.ring(V3(0, y, 0), y < 0.6 ? 0.355 : 0.385, 0.026, brass) }
            for i in 0..<14 {
                let a = Float(i) / 14 * 2 * .pi
                c.ball(V3(sin(a) * 0.375, 0.56, cos(a) * 0.375), 0.018, steel)
                c.ball(V3(sin(a) * 0.395, 0.845, cos(a) * 0.395), 0.018, steel)
            }
            // Patches of rust and a welded repair.
            for (p, r) in [(V3(-0.33, 0.62, 0.15), Float(0.09)), (V3(0.30, 0.82, -0.2), 0.11), (V3(0.12, 0.49, 0.34), 0.06)] {
                c.paint(p, V3(repeating: r), rust, soft: 0.03)
            }
            c.drum(V3(0, 0.97, 0), radius: 0.13, height: 0.10, round: 0.01, darkSteel)
            c.ring(V3(0, 0.99, 0), 0.135, 0.022, steel)
            // Television head.
            c.box(V3(0, 1.32, 0), V3(0.36, 0.245, 0.23), round: 0.075, shellTeal)
            c.box(V3(0, 1.32, 0.215), V3(0.315, 0.20, 0.06), round: 0.05, brass)
            c.carveBox(V3(0, 1.32, 0.33), V3(0.255, 0.15, 0.07), round: 0.045, hex(0x15202E))
            c.paint(V3(0.34, 1.52, 0.1), V3(repeating: 0.11), rust, soft: 0.04)
            for s in [Float(1), -1] {
                c.drum(V3(0.46 * s, 1.32, 0), radius: 0.095, height: 0.06, round: 0.015, brass, turn: V3(0, 0, .pi / 2))
                c.drum(V3(0.50 * s, 1.32, 0), radius: 0.05, height: 0.05, round: 0.01, darkSteel, turn: V3(0, 0, .pi / 2))
            }
            c.speckle(0.10, scale: 16)
        })
        // The face is a live picture tube.
        let glass = SCNPlane(width: 0.56, height: 0.35)
        glass.cornerRadius = 0.07
        let tube = SCNMaterial()
        tube.lightingModel = .constant
        tube.diffuse.contents = tincanFace
        glass.materials = [tube]
        k.body.add(SCNNode(geometry: glass), at: V3(0, 1.32, 0.287))
        // Antenna with a bulb.
        let antenna = SCNNode()
        antenna.addChildNode(Workshop.node("tincan-antenna", cell: 0.012, finish: "metal", material: metal) { c in
            c.drum(V3(0, 0.02, 0), radius: 0.06, height: 0.03, round: 0.01, darkSteel)
            c.tube([V3(0, 0, 0), V3(0.02, 0.12, 0), V3(-0.02, 0.20, 0), V3(0.02, 0.28, 0)], 0.014, 0.012, steel)
        })
        antenna.add(SCNNode(geometry: { let g = SCNSphere(radius: 0.052); g.materials = [Materials.glow(Paint.ns(0xFF5E4D), 1.2)]; return g }()), at: V3(0.02, 0.31, 0))
        k.body.add(antenna, at: V3(0.12, 1.64, 0))
        k.sway(antenna, axis: V3(0.4, 0, 1), reach: 0.16, pace: 5.1)
        // Chest plate.
        k.body.add(cloth("tincan-plate", pid, cell: 0.013) { c in
            c.egg(V3(0, 0.72, 0.16), V3(0.24, 0.17, 0.26), blend: 0.01)
        })
        k.body.add(Workshop.node("tincan-dials", cell: 0.010, finish: "metal", material: metal) { c in
            c.drum(V3(-0.09, 0.75, 0.395), radius: 0.045, height: 0.03, round: 0.008, Paint.cream, turn: V3(.pi / 2, 0, 0))
            c.limb(V3(-0.09, 0.75, 0.42), V3(-0.065, 0.775, 0.42), 0.006, 0.006, hex(0xE23B3B), blend: 0.002)
            for (i, col) in [UInt32(0xFF5E4D), 0xFFD23F, 0x56E08A].enumerated() { c.ball(V3(0.03 + Float(i) * 0.055, 0.765, 0.405), 0.022, hex(col), blend: 0.002) }
        })
        for s in [Float(1), -1] {
            k.arm(Workshop.node("tincan-arm-\(s > 0)", cell: 0.014, finish: "metal", material: metal) { c in
                c.blend = 0.008
                c.ball(V3(0, 0, 0), 0.085, brass)
                let hose = Clay.spline([V3(0.02 * s, 0, 0), V3(0.10 * s, -0.18, 0.02), V3(0.04 * s, -0.36, 0.10)], steps: 5)
                for (i, p) in hose.enumerated() { c.ball(p, i % 2 == 0 ? 0.056 : 0.043, i % 2 == 0 ? darkSteel : steel, blend: 0.02) }
                let h = V3(0.04 * s, -0.42, 0.13)
                c.drum(h + V3(0, 0.03, -0.01), radius: 0.07, height: 0.05, round: 0.01, brass)
                c.tube([h + V3(0.04, 0, 0), h + V3(0.085, -0.07, 0.02), h + V3(0.03, -0.14, 0.03)], 0.03, 0.020, steel)
                c.tube([h + V3(-0.04, 0, 0), h + V3(-0.085, -0.07, 0.02), h + V3(-0.03, -0.14, 0.03)], 0.03, 0.020, steel)
            }, at: V3(0.43 * s, 0.83, 0), phase: s > 0 ? .pi : 0, rest: V3(-0.1, 0, 0.14 * s))
            k.leg(Workshop.node("tincan-leg", cell: 0.014, finish: "metal", material: metal) { c in
                c.blend = 0.008
                for i in 0..<5 { c.ball(V3(0, -Float(i) * 0.055, 0), i % 2 == 0 ? 0.07 : 0.055, i % 2 == 0 ? darkSteel : steel, blend: 0.02) }
                c.egg(V3(0, -0.33, 0.06), V3(0.135, 0.12, 0.20), rust, blend: 0.01)
                c.carveBox(V3(0, -0.47, 0.06), V3(0.3, 0.07, 0.4), round: 0, darkSteel)
                c.box(V3(0, -0.395, 0.06), V3(0.125, 0.012, 0.18), round: 0.012, darkSteel)
                c.ball(V3(0.07, -0.26, 0.17), 0.02, steel); c.ball(V3(-0.07, -0.26, 0.17), 0.02, steel)
            }, at: V3(0.17 * s, 0.42, 0), phase: s > 0 ? 0 : .pi, swing: 0.6)
        }
    }

    private static let tincanFace = Canvas.image(560, 350) { c, size in
        c.setFillColor(Paint.ns(0x123043).cgColor)
        c.fill(CGRect(origin: .zero, size: size))
        Canvas.gradient(c, [(0, Paint.ns(0x2A7F8E)), (1, Paint.ns(0x0E2436))], radial: CGPoint(x: 280, y: 160), 330)
        let glow = Paint.ns(0x8CFFE1)
        c.setShadow(offset: .zero, blur: 26, color: glow.cgColor)
        c.setFillColor(glow.cgColor)
        for x in [165.0, 395.0] { c.addPath(CGPath(roundedRect: CGRect(x: x - 37, y: 82, width: 74, height: 104), cornerWidth: 34, cornerHeight: 34, transform: nil)) }
        c.fillPath()
        c.setStrokeColor(glow.cgColor)
        c.setLineWidth(20)
        c.setLineCap(.round)
        c.move(to: CGPoint(x: 205, y: 235))
        c.addQuadCurve(to: CGPoint(x: 355, y: 235), control: CGPoint(x: 280, y: 312))
        c.strokePath()
        c.setShadow(offset: .zero, blur: 0, color: nil)
        c.setFillColor(Paint.ns(0x0E2436).cgColor)
        for x in [178.0, 408.0] { c.fillEllipse(in: CGRect(x: x - 15, y: 98, width: 28, height: 34)) }
        c.setFillColor(NSColor.black.withAlphaComponent(0.16).cgColor)
        for y in stride(from: 0, to: 350, by: 8) { c.fill(CGRect(x: 0, y: y, width: 560, height: 3)) }
    }

    // MARK: - Petalin: a flower that walked off with its pot

    private static func petalin(_ k: Creature, _ pid: Int) {
        k.height = 2.0
        let stem = hex(0x58B356), leaf = hex(0x3E9A4B), face = hex(0xFFE08A), pink = hex(0xFF5C9E), blush = hex(0xFFB3D1)
        k.body.addChildNode(Workshop.node("petalin-stem", cell: 0.015) { c in
            c.blend = 0.05
            c.tube([V3(0, 0.62, 0), V3(0.03, 0.84, 0.02), V3(0, 1.10, 0.02)], 0.10, 0.065, stem)
            for (y, a) in [(Float(0.74), Float(0.6)), (0.86, 3.6), (0.95, 1.9)] {
                c.limb(V3(sin(a) * 0.07, y, cos(a) * 0.07), V3(sin(a) * 0.12, y + 0.04, cos(a) * 0.12), 0.022, 0.006, leaf)
            }
            // Soil and sprouts in the pot.
            c.egg(V3(0, 0.63, 0), V3(0.29, 0.07, 0.29), hex(0x6B4128), blend: 0.02)
            for i in 0..<6 {
                let a = Float(i) * 1.05 + 0.4
                c.limb(V3(sin(a) * 0.2, 0.66, cos(a) * 0.2), V3(sin(a) * 0.26, 0.80, cos(a) * 0.26), 0.022, 0.008, hex(0x8AD651))
            }
        })
        let head = SCNNode()
        k.body.add(head, at: V3(0, 1.30, 0.04))
        head.addChildNode(Workshop.node("petalin-head", cell: 0.015) { c in
            c.blend = 0.03
            // Two rows of petals, like a sunrise.
            for i in 0..<11 {
                let a = Float(i) / 11 * 2 * .pi
                c.egg(V3(cos(a) * 0.43, sin(a) * 0.43, -0.075), V3(0.215, 0.125, 0.036), pink, turn: V3(0, 0, a))
            }
            for i in 0..<11 {
                let a = (Float(i) + 0.5) / 11 * 2 * .pi
                c.egg(V3(cos(a) * 0.36, sin(a) * 0.36, -0.02), V3(0.18, 0.10, 0.036), hex(0xFF8DBB), turn: V3(0, 0, a))
                c.paint(V3(cos(a) * 0.30, sin(a) * 0.30, 0.02), V3(0.15, 0.035, 0.08), hex(0xFFD24D), turn: V3(0, 0, a), soft: 0.04)
            }
            c.egg(V3(0, 0, 0.04), V3(0.29, 0.28, 0.20), face, blend: 0.02)
            // Seeds around the edge of the face.
            for i in 0..<26 {
                let a = Float(i) / 26 * 2 * .pi
                c.ball(V3(cos(a) * 0.262, sin(a) * 0.252, 0.115), 0.024, hex(0xE79A2E), blend: 0.012)
            }
            c.paint(V3(0.165, -0.065, 0.2), V3(0.055, 0.04, 0.1), hex(0xFF9A8A), soft: 0.03)
            c.paint(V3(-0.165, -0.065, 0.2), V3(0.055, 0.04, 0.1), hex(0xFF9A8A), soft: 0.03)
            c.carve(V3(0, -0.095, 0.245), V3(0.085, 0.05, 0.07), mouthDark)
            c.carveBox(V3(0, -0.035, 0.28), V3(0.12, 0.028, 0.06), face)
            c.egg(V3(0, -0.125, 0.215), V3(0.05, 0.022, 0.03), tongue, blend: 0.005)
            c.ball(V3(0, -0.005, 0.245), 0.024, hex(0xF2B23C), blend: 0.015)
            for p in [V3(0.10, 0.01, 0.23), V3(0.13, -0.015, 0.22), V3(-0.10, 0.01, 0.23), V3(-0.13, -0.015, 0.22)] { c.paint(p, V3(repeating: 0.010), hex(0xC97B23), soft: 0.004) }
            // Calyx.
            for i in 0..<6 {
                let a = Float(i) / 6 * 2 * .pi
                c.limb(V3(cos(a) * 0.08, sin(a) * 0.08, -0.12), V3(cos(a) * 0.28, sin(a) * 0.28, -0.12), 0.06, 0.015, leaf)
            }
        })
        k.sway(head, axis: V3(0.3, 0.2, 1), reach: 0.07, pace: 1.9)
        for s in [Float(1), -1] {
            k.eye(in: head, at: V3(0.098 * s, 0.065, 0.185), radius: 0.078, iris: 0x2C9E57, skin: hex(0xF2C25A), open: -1.0, look: V3(-0.05, 0.12 * s, 0))
            k.arm(Workshop.node("petalin-arm-\(s > 0)", cell: 0.014) { c in
                c.blend = 0.03
                c.tube([V3(0, 0, 0), V3(0.12 * s, -0.07, 0.04), V3(0.22 * s, -0.05, 0.10)], 0.036, 0.028, stem)
                c.egg(V3(0.36 * s, 0.00, 0.15), V3(0.19, 0.085, 0.026), leaf, turn: V3(0, -0.35 * s, 0.35 * s))
                c.limb(V3(0.20 * s, -0.05, 0.10), V3(0.50 * s, 0.05, 0.205), 0.016, 0.006, hex(0xA7E27A), blend: 0.015)
                c.egg(V3(0.26 * s, -0.09, 0.15), V3(0.075, 0.035, 0.02), leaf, turn: V3(0, -0.3 * s, -0.6 * s))
            }, at: V3(0.07 * s, 0.92, 0.03), phase: s > 0 ? .pi : 0, rest: V3(-0.1, 0, -0.12 * s))
            // Root feet sticking out of the pot.
            k.leg(Workshop.node("petalin-foot", cell: 0.015) { c in
                c.blend = 0.04
                c.limb(V3(0, 0.02, 0), V3(0, -0.14, 0.02), 0.075, 0.065, hex(0xD9A05F))
                for x in [Float(-0.07), 0.0, 0.075] { c.tube([V3(x * 0.4, -0.13, 0.02), V3(x, -0.175, 0.12), V3(x * 1.7, -0.165, 0.22)], 0.048, 0.018, hex(0xD9A05F)) }
                c.limb(V3(0, -0.14, 0), V3(0, -0.175, -0.11), 0.045, 0.02, hex(0xD9A05F))
            }, at: V3(0.14 * s, 0.20, 0), phase: s > 0 ? 0 : .pi, swing: 0.8)
        }
        // The pot, in the player's colour, with a glazed zigzag.
        k.body.add(cloth("petalin-pot", pid) { c in
            c.drum(V3(0, 0.38, 0), radius: 0.235, top: 0.325, height: 0.38, round: 0.03)
            c.drum(V3(0, 0.585, 0), radius: 0.36, height: 0.07, round: 0.03)
            c.carve(V3(0, 0.66, 0), V3(0.31, 0.09, 0.31))
            for i in 0..<12 {
                let a = Float(i) / 12 * 2 * .pi, b = (Float(i) + 0.5) / 12 * 2 * .pi, e = (Float(i) + 1) / 12 * 2 * .pi
                for (f, t) in [((a, Float(0.36)), (b, Float(0.43))), ((b, 0.43), (e, 0.36))] {
                    for q in 0...5 {
                        let u = Float(q) / 5, g = f.0 + (t.0 - f.0) * u, y = f.1 + (t.1 - f.1) * u
                        let r = 0.265 + (y - 0.19) / 0.38 * 0.09
                        c.paint(V3(sin(g) * r, y, cos(g) * r), V3(repeating: 0.030), V3(1, 0.97, 0.9), soft: 0.008)
                    }
                }
            }
        })
        // A ladybird on a permanent holiday.
        let bug = Workshop.node("petalin-bug", cell: 0.008) { c in
            c.egg(.zero, V3(0.045, 0.032, 0.055), hex(0xE5262B), blend: 0.01)
            c.ball(V3(0, 0, 0.05), 0.024, hex(0x241a2e), blend: 0.01)
            for p in [V3(0.022, 0.022, 0.015), V3(-0.022, 0.022, 0.015), V3(0.022, 0.02, -0.025), V3(-0.022, 0.02, -0.025)] { c.paint(p, V3(repeating: 0.012), hex(0x241a2e), soft: 0.003) }
        }
        head.add(bug, at: V3(0.20, 0.29, 0.03))
        bug.simdEulerAngles = V3(1.2, 0.3, -0.6)
        _ = blush
    }

    // MARK: - Axolu: a smiling battery in rain boots

    private static func axolu(_ k: Creature, _ pid: Int) {
        k.height = 1.75
        let skin = hex(0xFFA9BE), light = hex(0xFFE3E6), hot = hex(0xFF4F86), spark = hex(0x2BD9F5)
        k.body.addChildNode(Workshop.node("axolu-body", cell: 0.016) { c in
            c.blend = 0.10
            c.egg(V3(0, 1.17, 0.04), V3(0.48, 0.31, 0.34), skin)
            c.egg(V3(0, 1.06, 0.16), V3(0.42, 0.20, 0.27), skin)
            c.limb(V3(0, 0.82, 0), V3(0, 0.50, 0.02), 0.22, 0.27, skin)
            // Tail with a glowing fin.
            c.tube([V3(0, 0.44, -0.16), V3(0, 0.36, -0.42), V3(0, 0.46, -0.66), V3(0, 0.66, -0.80)], 0.15, 0.03, skin)
            let spine = Clay.spline([V3(0, 0.50, -0.20), V3(0, 0.46, -0.42), V3(0, 0.56, -0.64), V3(0, 0.74, -0.78)], steps: 4)
            for (i, p) in spine.enumerated() {
                let t = Float(i) / Float(spine.count - 1)
                c.egg(p + V3(0, 0.05, 0), V3(0.018, 0.10 - t * 0.02, 0.07), hot, blend: 0.05)
            }
            c.paint(V3(0, 0.60, 0.26), V3(0.20, 0.26, 0.16), light, soft: 0.05)
            c.paint(V3(0, 1.00, 0.36), V3(0.34, 0.13, 0.20), light, soft: 0.06)
            // The widest smile in the fleet.
            for i in 0..<56 {
                let t = Float(i) / 55 * 2 - 1
                let x = t * 0.27, y = 1.055 + t * t * 0.085
                let z = 0.05 + sqrt(max(0, 1 - pow(x / 0.47, 2))) * 0.372
                c.carve(V3(x, y, z), V3(0.017, 0.013, 0.045), hex(0xA62A55), blend: 0.006)
            }
            c.paint(V3(0, 1.035, 0.43), V3(0.05, 0.016, 0.05), tongue, soft: 0.01)
            c.paint(V3(0.31, 1.10, 0.30), V3(0.075, 0.05, 0.09), hot, soft: 0.04)
            c.paint(V3(-0.31, 1.10, 0.30), V3(0.075, 0.05, 0.09), hot, soft: 0.04)
            c.carve(V3(0.04, 1.155, 0.395), V3(0.013, 0.010, 0.03), hot)
            c.carve(V3(-0.04, 1.155, 0.395), V3(0.013, 0.010, 0.03), hot)
            // Freckles.
            for p in [V3(0.10, 1.45, 0.14), V3(-0.05, 1.47, 0.10), V3(0.02, 1.43, 0.22), V3(-0.16, 1.42, 0.14), V3(0.22, 1.41, 0.06), V3(0.16, 1.36, 0.27)] {
                c.paint(p, V3(repeating: 0.026), hot, soft: 0.008)
            }
            c.speckle(0.05, scale: 8)
        })
        for s in [Float(1), -1] {
            k.eye(in: k.body, at: V3(0.265 * s, 1.235, 0.265), radius: 0.092, iris: 0x1FA7D8, skin: hex(0xFF8BA8), open: -0.95, look: V3(0, 0.36 * s, 0))
            // Three feathery gills on each side, with live wires at the tips.
            for i in 0..<3 {
                let gill = Workshop.node("axolu-gill", cell: 0.013) { c in
                    c.blend = 0.02
                    let spine = [V3(0, 0, 0), V3(0.15, 0.06, -0.02), V3(0.29, 0.16, -0.05), V3(0.36, 0.29, -0.08)]
                    c.tube(spine, 0.046, 0.016, hot)
                    let path = Clay.spline(spine, steps: 4)
                    for (j, p) in path.enumerated() where j > 1 {
                        let len = 0.095 * (1.15 - Float(j) / Float(path.count))
                        c.limb(p, p + V3(0.05, len, 0.02), 0.020, 0.010, hex(0xFF7FA8))
                        c.limb(p, p + V3(0.06, -len, 0.02), 0.020, 0.010, hex(0xFF7FA8))
                    }
                    c.ball(spine[3], 0.040, spark)
                }
                let root = SCNNode()
                gill.simdScale = V3(repeating: 1 - Float(i) * 0.10) * V3(s, 1, 1)
                gill.geometry?.firstMaterial?.isDoubleSided = true
                root.addChildNode(gill)
                root.simdEulerAngles = V3(0, 0.25 * s, (0.55 - Float(i) * 0.62) * s)
                k.body.add(root, at: V3(0.40 * s, 1.28 - Float(i) * 0.11, -0.06 - Float(i) * 0.02))
                k.sway(root, axis: V3(0.2, 0.4, s), reach: 0.10, pace: 2.2, phase: Float(i) * 0.9)
            }
            k.arm(Workshop.node("axolu-arm", cell: 0.015) { c in
                c.blend = 0.04
                c.limb(V3(0, 0, 0), V3(0, -0.24, 0.07), 0.075, 0.062, skin)
                c.ball(V3(0, -0.27, 0.09), 0.076, skin)
                for x in [Float(-0.055), 0, 0.055] { c.limb(V3(x * 0.6, -0.30, 0.11), V3(x * 1.4, -0.37, 0.14), 0.030, 0.026, skin, blend: 0.02) }
                c.paint(V3(0, -0.12, 0.10), V3(0.03, 0.03, 0.04), hot, soft: 0.01)
            }, at: V3(0.23 * s, 0.78, 0.06), phase: s > 0 ? .pi : 0, rest: V3(-0.3, 0, 0.55 * s))
            // Yellow rain boots.
            k.leg(Workshop.node("axolu-boot", cell: 0.015) { c in
                c.blend = 0.03
                c.limb(V3(0, 0.04, 0), V3(0, -0.12, 0), 0.10, 0.09, skin)
                c.drum(V3(0, -0.15, 0), radius: 0.115, height: 0.15, round: 0.02, hex(0xFFD028))
                c.ring(V3(0, -0.075, 0), 0.125, 0.026, hex(0xFFE889))
                c.egg(V3(0, -0.23, 0.08), V3(0.13, 0.09, 0.19), hex(0xFFD028))
                c.box(V3(0, -0.292, 0.06), V3(0.105, 0.008, 0.16), round: 0.018, hex(0x6B4F2A), blend: 0.01)
            }, at: V3(0.145 * s, 0.32, 0.02), phase: s > 0 ? 0 : .pi, swing: 0.7)
        }
        // Overalls.
        k.body.add(cloth("axolu-overall", pid) { c in
            c.blend = 0.05
            c.egg(V3(0, 0.46, 0.015), V3(0.315, 0.20, 0.315))
            c.limb(V3(0, 0.52, 0.01), V3(0, 0.46, 0.01), 0.285, 0.30)
            c.carveBox(V3(0, 0.90, 0), V3(0.6, 0.28, 0.6), round: 0)
            c.box(V3(0, 0.66, 0.245), V3(0.125, 0.10, 0.018), round: 0.022, turn: V3(-0.12, 0, 0), blend: 0.03)
            for s in [Float(1), -1] { c.tube([V3(0.11 * s, 0.75, 0.25), V3(0.17 * s, 0.90, 0.13), V3(0.15 * s, 0.86, -0.10), V3(0.10 * s, 0.60, -0.26)], 0.030, 0.030) }
        })
        k.body.add(Workshop.node("axolu-bolt", cell: 0.009) { c in
            c.blend = 0.003
            let z: Float = 0.295
            c.limb(V3(0.035, 0.735, z - 0.008), V3(-0.030, 0.665, z), 0.018, 0.016, hex(0xFFE14A))
            c.limb(V3(-0.030, 0.665, z), V3(0.032, 0.660, z), 0.016, 0.016, hex(0xFFE14A))
            c.limb(V3(0.032, 0.660, z), V3(-0.030, 0.585, z + 0.010), 0.016, 0.008, hex(0xFFE14A))
        })
    }

    // MARK: - Stiltling: three eyes, two doctorates

    private static func stiltling(_ k: Creature, _ pid: Int) {
        k.height = 2.55
        let plume = hex(0x2F4FD0), deep = hex(0x1F2F8F), sky = hex(0x63B7FF), beak = hex(0xFF9A2E), legs = hex(0xFFB347), chest = hex(0xFFF2DA)
        k.body.addChildNode(Workshop.node("stiltling-body", cell: 0.017) { c in
            c.blend = 0.07
            c.egg(V3(0, 1.12, -0.04), V3(0.33, 0.29, 0.40), plume)
            c.paint(V3(0, 1.10, 0.30), V3(0.22, 0.24, 0.20), chest, soft: 0.04)
            // Tail feathers.
            for i in 0..<7 {
                let a = (Float(i) - 3) * 0.26
                c.egg(V3(sin(a) * 0.42, 1.28 + cos(a) * 0.16, -0.50), V3(0.065, 0.26, 0.03), i % 2 == 0 ? sky : plume, turn: V3(-0.6, 0, -a), blend: 0.03)
                c.paint(V3(sin(a) * 0.56, 1.44 + cos(a) * 0.20, -0.62), V3(0.045, 0.05, 0.09), hex(0xFFD23F), soft: 0.01)
            }
            // Ruffled skirt.
            for i in 0..<16 {
                let a = Float(i) / 16 * 2 * .pi
                c.limb(V3(sin(a) * 0.20, 1.00, cos(a) * 0.24 - 0.04), V3(sin(a) * 0.33, 0.83, cos(a) * 0.37 - 0.04), 0.085, 0.03, i % 2 == 0 ? deep : plume, blend: 0.03)
            }
            // Long, curious neck.
            c.tube([V3(0, 1.26, 0.18), V3(0, 1.50, 0.34), V3(0, 1.76, 0.26), V3(0, 1.98, 0.24)], 0.135, 0.085, plume)
            for (i, y) in [Float(1.56), 1.68, 1.80].enumerated() { c.paintRing(V3(0, y, 0.31 - Float(i) * 0.025), 0.095, 0.024, sky, soft: 0.01) }
            c.speckle(0.07, scale: 12)
        })
        let head = SCNNode()
        k.body.add(head, at: V3(0, 2.08, 0.26))
        head.addChildNode(Workshop.node("stiltling-head", cell: 0.013) { c in
            c.blend = 0.05
            c.egg(V3(0, 0.02, 0), V3(0.20, 0.205, 0.20), plume)
            c.paint(V3(0, -0.07, 0.16), V3(0.15, 0.09, 0.14), chest, soft: 0.03)
            // A beak made for lecturing.
            c.tube([V3(0, -0.045, 0.13), V3(0, -0.055, 0.30), V3(0, -0.115, 0.46)], 0.088, 0.022, beak, blend: 0.02)
            c.tube([V3(0, -0.095, 0.13), V3(0, -0.125, 0.26), V3(0, -0.150, 0.36)], 0.055, 0.016, hex(0xE5741C), blend: 0.008)
            c.carve(V3(0.03, -0.015, 0.24), V3(0.010, 0.010, 0.022), hex(0x8F420F))
            c.carve(V3(-0.03, -0.015, 0.24), V3(0.010, 0.010, 0.022), hex(0x8F420F))
            // Unruly crest.
            for i in 0..<6 {
                let t = Float(i) / 5
                c.tube([V3(0, 0.18, -0.02 - t * 0.10), V3((t - 0.5) * 0.14, 0.30, -0.08 - t * 0.12), V3((t - 0.5) * 0.36, 0.38 - t * 0.04, -0.10 - t * 0.16)], 0.026, 0.012, i % 2 == 0 ? sky : hex(0xFFD23F), blend: 0.02)
            }
        })
        k.sway(head, axis: V3(0.4, 1, 0.5), reach: 0.10, pace: 1.1)
        // Three eyes, and a monocle for the important one.
        k.eye(in: head, at: V3(0.105, 0.045, 0.135), radius: 0.078, iris: 0xE8452C, skin: deep, open: -0.6, look: V3(0, 0.32, 0))
        k.eye(in: head, at: V3(-0.105, 0.045, 0.135), radius: 0.078, iris: 0xE8452C, skin: deep, open: -0.6, look: V3(0, -0.32, 0))
        k.eye(in: head, at: V3(0, 0.155, 0.135), radius: 0.066, iris: 0x2FBF7A, skin: deep, open: -0.75, look: V3(-0.22, 0, 0))
        head.add(Workshop.node("stiltling-monocle", cell: 0.008, finish: "metal", material: { Materials.clay(.white, rough: 0.25, metal: 0.7) }) { c in
            c.ring(V3(0.125, 0.045, 0.195), 0.088, 0.010, hex(0xFFCB45), turn: V3(.pi / 2, 0.32, 0))
            c.tube([V3(0.205, 0.00, 0.16), V3(0.24, -0.14, 0.10), V3(0.16, -0.26, 0.06)], 0.006, 0.006, hex(0xFFCB45))
        })
        k.body.add(cloth("stiltling-bow", pid, cell: 0.013) { c in
            c.ball(V3(0, 1.43, 0.42), 0.048)
            c.egg(V3(0.11, 1.44, 0.40), V3(0.105, 0.075, 0.04), turn: V3(0, 0.2, 0.28), blend: 0.02)
            c.egg(V3(-0.11, 1.44, 0.40), V3(0.105, 0.075, 0.04), turn: V3(0, -0.2, -0.28), blend: 0.02)
            c.ring(V3(0, 1.42, 0.295), 0.115, 0.032, turn: V3(0.35, 0, 0))
        })
        for s in [Float(1), -1] {
            k.arm(Workshop.node("stiltling-wing-\(s > 0)", cell: 0.015) { c in
                c.blend = 0.03
                c.egg(V3(0.02 * s, -0.14, -0.04), V3(0.055, 0.21, 0.17), plume)
                for i in 0..<4 { c.egg(V3(0.035 * s, -0.27 - Float(i % 2) * 0.03, 0.06 - Float(i) * 0.075), V3(0.032, 0.14, 0.045), i % 2 == 0 ? sky : deep, turn: V3(0.25, 0, 0)) }
            }, at: V3(0.31 * s, 1.24, -0.02), phase: s > 0 ? .pi : 0, swing: 0.3, rest: V3(0.1, 0, 0.16 * s))
            // Legs that go on and on, in stripy socks.
            k.leg(Workshop.node("stiltling-leg", cell: 0.014) { c in
                c.blend = 0.025
                c.limb(V3(0, 0, 0), V3(0, -0.44, -0.05), 0.052, 0.040, legs)
                c.ball(V3(0, -0.45, -0.05), 0.062, hex(0xE88A2A))
                c.limb(V3(0, -0.45, -0.05), V3(0, -0.86, 0.01), 0.038, 0.036, legs)
                for i in 0..<4 { c.paint(V3(0, -0.57 - Float(i) * 0.075, -0.03), V3(0.08, 0.019, 0.08), hex(0xE23B5A), soft: 0.005) }
                for a in [Float(-0.55), 0, 0.55] { c.tube([V3(0, -0.87, 0.01), V3(sin(a) * 0.10, -0.895, 0.02 + cos(a) * 0.12), V3(sin(a) * 0.19, -0.905, 0.02 + cos(a) * 0.22)], 0.040, 0.022, hex(0xE88A2A)) }
                c.limb(V3(0, -0.87, 0), V3(0, -0.905, -0.12), 0.035, 0.018, hex(0xE88A2A))
            }, at: V3(0.13 * s, 0.93, -0.03), phase: s > 0 ? 0 : .pi, swing: 0.55)
        }
    }
}
