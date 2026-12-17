import SceneKit
import simd
import Forge
import GameCore

/// Everyone on Velia who is not a settler.
enum Critters {
    private static func hex(_ v: UInt32) -> V3 { Paint.hex(v) }
    private static let metal = { Materials.clay(.white, rough: 0.42, metal: 0.12) }

    // MARK: Hauler

    /// A stubborn little robot donkey. The gear on its back shows its trade.
    static func hauler(_ type: Resource?, playerID: Int? = nil, seed: Int = 0) -> Creature {
        let k = Creature(seed: seed)
        k.height = 1.5
        let shell = hex(0xFFF1D6), trim = hex(0x5B5470), steel = hex(0xB8BECC)
        k.body.add(Workshop.node("hauler-body", cell: 0.018, finish: "metal", material: metal) { c in
            c.blend = 0.05
            c.box(V3(0, 0.62, -0.05), V3(0.19, 0.13, 0.30), round: 0.11, shell)
            c.paintRing(V3(0, 0.62, 0.10), 0.33, 0.02, trim, turn: V3(.pi / 2, 0, 0), soft: 0.006)
            c.paintRing(V3(0, 0.62, -0.24), 0.33, 0.02, trim, turn: V3(.pi / 2, 0, 0), soft: 0.006)
            c.egg(V3(0, 0.50, -0.05), V3(0.22, 0.12, 0.30), hex(0xE8D3AE))
            c.limb(V3(0, 0.70, 0.22), V3(0, 0.93, 0.40), 0.12, 0.10, trim)
            for i in 0..<3 { c.ring(mix(V3(0, 0.74, 0.25), V3(0, 0.90, 0.38), Float(i) / 2), 0.11, 0.022, steel, turn: V3(0.75, 0, 0), blend: 0.015) }
            for i in 0..<8 { let a = Float(i) / 8 * 2 * .pi; c.ball(V3(cos(a) * 0.20, 0.63 + sin(a) * 0.14, 0.355), 0.014, steel, blend: 0.005) }
            // Tail: a curly cable with a plug.
            c.tube([V3(0, 0.66, -0.44), V3(0, 0.72, -0.56), V3(0.05, 0.62, -0.62), V3(0, 0.52, -0.60)], 0.022, 0.018, trim)
            c.box(V3(0, 0.49, -0.60), V3(0.026, 0.026, 0.026), round: 0.012, hex(0xFF8A3D))
        })
        let head = SCNNode()
        k.body.add(head, at: V3(0, 0.98, 0.44))
        head.addChildNode(Workshop.node("hauler-head", cell: 0.015, finish: "metal", material: metal) { c in
            c.blend = 0.05
            c.box(V3(0, 0.03, 0.02), V3(0.11, 0.075, 0.09), round: 0.09, shell)
            c.egg(V3(0, -0.05, 0.22), V3(0.155, 0.115, 0.14), hex(0xFFC9A6))
            c.carve(V3(0.055, -0.02, 0.35), V3(0.022, 0.028, 0.03), hex(0x9A5A45))
            c.carve(V3(-0.055, -0.02, 0.35), V3(0.022, 0.028, 0.03), hex(0x9A5A45))
            for i in 0..<16 {
                let t = Float(i) / 15 * 2 - 1
                c.carve(V3(t * 0.075, -0.10 + t * t * 0.028, 0.345 - t * t * 0.02), V3(0.010, 0.008, 0.025), hex(0x9A5A45), blend: 0.004)
            }
            // Wild mane of copper wire.
            for i in 0..<5 {
                let t = Float(i) / 4
                c.limb(V3(0, 0.17, 0.08 - t * 0.14), V3((t - 0.5) * 0.16, 0.27, 0.06 - t * 0.20), 0.030, 0.012, hex(0xE8703A), blend: 0.02)
            }
        })
        for s in [Float(1), -1] {
            k.eye(in: head, at: V3(0.112 * s, 0.105, 0.185), radius: 0.082, iris: 0x6B4BD8, skin: hex(0xE0A878), open: -0.50, look: V3(0, 0.22 * s, 0))
            let ear = Workshop.node("hauler-ear", cell: 0.013, finish: "metal", material: metal) { c in
                c.limb(V3(0, 0, 0), V3(0, 0.07, 0), 0.035, 0.03, trim)
                c.egg(V3(0, 0.23, 0), V3(0.062, 0.19, 0.038), shell)
                c.paint(V3(0, 0.23, 0.04), V3(0.034, 0.14, 0.034), hex(0xFF9FB0), soft: 0.01)
            }
            head.add(ear, at: V3(0.10 * s, 0.14, -0.03))
            ear.simdEulerAngles = V3(0.10, 0, -0.52 * s)
            k.sway(ear, axis: V3(0.3, 0, s), reach: 0.16, pace: 2.7, phase: s * 0.8)
            for (i, z) in [Float(0.19), -0.27].enumerated() {
                k.leg(Workshop.node("hauler-leg", cell: 0.015, finish: "metal", material: metal) { c in
                    c.limb(V3(0, 0.02, 0), V3(0, -0.28, 0), 0.062, 0.050, trim)
                    c.ball(V3(0, -0.14, 0), 0.064, steel, blend: 0.01)
                    c.drum(V3(0, -0.37, 0.01), radius: 0.095, top: 0.072, height: 0.10, round: 0.02, shell)
                    c.drum(V3(0, -0.425, 0.01), radius: 0.098, height: 0.02, round: 0.012, hex(0xE8703A))
                }, at: V3(0.16 * s, 0.46, z), phase: (s > 0 ? 0 : .pi) + Float(i) * .pi, swing: 0.6)
            }
        }
        k.sway(head, axis: V3(1, 0.5, 0.3), reach: 0.07, pace: 1.6)
        if let playerID {
            k.body.add(Workshop.node("hauler-blanket", cell: 0.015, finish: "player\(playerID)", material: { Materials.clay(Paint.player(playerID), rough: 0.8) }) { c in
                c.box(V3(0, 0.64, -0.07), V3(0.215, 0.145, 0.115), round: 0.105)
            })
        }
        if let type { k.body.add(gear(type), at: V3(0, 0.86, -0.08)) }
        return k
    }

    /// The equipment a hauler carries for each trade.
    static func gear(_ type: Resource) -> SCNNode {
        let root = SCNNode()
        switch type {
        case .grain:
            root.addChildNode(Workshop.node("gear-grain", cell: 0.013) { c in
                c.blend = 0.015
                c.drum(V3(0, 0.07, 0), radius: 0.17, top: 0.20, height: 0.13, round: 0.02, hex(0xB97A45))
                for y in [Float(0.04), 0.11] { c.ring(V3(0, y, 0), 0.20, 0.012, hex(0x8A552B)) }
                for i in 0..<11 {
                    let a = Float(i) * 2.399, r = 0.15 * sqrt(Float(i) / 11)
                    let b = V3(sin(a) * r, 0.13, cos(a) * r), t = b + V3(sin(a) * r * 0.7, 0.20, cos(a) * r * 0.7)
                    c.limb(b, t, 0.010, 0.008, hex(0x8BBF3F))
                    for j in 0..<4 { c.egg(t + V3(0, Float(j) * 0.035, 0), V3(0.030, 0.026, 0.030), hex(0xFFC93D), blend: 0.008) }
                }
            })
        case .voltite:
            root.addChildNode(Workshop.node("gear-voltite", cell: 0.012, finish: "metal", material: metal) { c in
                c.blend = 0.01
                c.drum(V3(0, 0.06, 0), radius: 0.10, height: 0.12, round: 0.02, hex(0x4A5070))
                c.limb(V3(0, 0.10, 0), V3(0, 0.30, 0), 0.026, 0.022, hex(0xB8BECC))
                for i in 0..<6 {
                    let a = Float(i) / 6 * 2 * .pi
                    c.egg(V3(sin(a) * 0.17, 0.36, cos(a) * 0.17), V3(0.075, 0.014, 0.12), hex(0x2B6FD6), turn: V3(-0.35, a, 0))
                    c.paint(V3(sin(a) * 0.18, 0.39, cos(a) * 0.18), V3(0.045, 0.05, 0.085), hex(0x58B8FF), turn: V3(-0.35, a, 0), soft: 0.006)
                }
            })
            let bulb = SCNSphere(radius: 0.075)
            bulb.materials = [Materials.lamp(0x3BEBD6)]
            root.add(SCNNode(geometry: bulb), at: V3(0, 0.37, 0))
        case .ferrite:
            root.addChildNode(Workshop.node("gear-ferrite", cell: 0.013, finish: "metal", material: metal) { c in
                c.blend = 0.012
                c.box(V3(0, 0.05, 0), V3(0.13, 0.04, 0.13), round: 0.025, hex(0xF2B134))
                c.limb(V3(0, 0.08, -0.04), V3(0, 0.30, 0.06), 0.055, 0.050, hex(0x5B5470))
                c.drum(V3(0, 0.34, 0.10), radius: 0.085, height: 0.12, round: 0.02, hex(0xF2B134), turn: V3(1.15, 0, 0))
                // Spiral drill.
                for i in 0..<26 {
                    let t = Float(i) / 25, a = t * 20
                    let centre = V3(0, 0.37 + t * 0.10, 0.17 + t * 0.26)
                    let r = 0.075 * (1 - t) + 0.008
                    c.ball(centre, r, hex(0xAAB2C4), blend: 0.01)
                    c.ball(centre + V3(cos(a) * r, sin(a) * r * 0.9, -sin(a) * r * 0.3), 0.016, hex(0xE7ECF5), blend: 0.01)
                }
            })
        case .lumite:
            root.addChildNode(Workshop.node("gear-lumite", cell: 0.013, finish: "metal", material: metal) { c in
                c.blend = 0.012
                c.drum(V3(0, 0.05, 0), radius: 0.15, top: 0.19, height: 0.09, round: 0.02, hex(0x5B5470))
                c.ring(V3(0, 0.10, 0), 0.20, 0.018, hex(0xF2B134))
            })
            root.add(crystals(scale: 0.55), at: V3(0, 0.08, 0))
        }
        return root
    }

    static func crystals(scale: Float = 1) -> SCNNode {
        let node = SCNNode()
        let m = { () -> SCNMaterial in
            let m = Materials.clay(Paint.ns(0xD58BFF), rough: 0.12, glow: Paint.ns(0x7A2FD0))
            m.emission.intensity = 0.55
            return m
        }
        for (i, spec) in [(V3(0, 0, 0), Float(0.62), V3(0, 0, 0)), (V3(0.15, 0, 0.05), 0.40, V3(0.1, 0.3, -0.45)), (V3(-0.15, 0, 0.04), 0.46, V3(0.1, 0.8, 0.40)), (V3(0.03, 0, 0.16), 0.32, V3(0.55, 0, 0)), (V3(-0.04, 0, -0.15), 0.38, V3(-0.5, 0.5, 0.1))].enumerated() {
            let g = SCNCylinder(radius: 0.09, height: CGFloat(spec.1)); g.radialSegmentCount = 6
            let tip = SCNCone(topRadius: 0.0, bottomRadius: 0.09, height: 0.14); tip.radialSegmentCount = 6
            let shared = m()
            g.materials = [shared]; tip.materials = [shared]
            let shard = SCNNode()
            shard.add(SCNNode(geometry: g), at: V3(0, spec.1 / 2, 0))
            shard.add(SCNNode(geometry: tip), at: V3(0, spec.1 + 0.07, 0))
            node.add(shard, at: spec.0)
            shard.simdEulerAngles = spec.2
            _ = i
        }
        node.simdScale = V3(repeating: scale)
        return node
    }

    // MARK: The Grummle

    static func grummle() -> Creature {
        let k = Creature(seed: 4)
        k.height = 1.5
        let fur = hex(0x7A3FC8), dark = hex(0x4B2391), horn = hex(0xFFE7B8)
        k.body.add(Workshop.node("grummle-body", cell: 0.018) { c in
            c.blend = 0.06
            c.egg(V3(0, 0.66, 0), V3(0.50, 0.50, 0.46), fur)
            // Shaggy all over.
            for i in 0..<90 {
                let t = (Float(i) + 0.5) / 90, a = Float(i) * 2.399963
                let y = 1 - 2 * t, r = sqrt(1 - y * y)
                let d = V3(cos(a) * r, y, sin(a) * r)
                if d.z > 0.62 && d.y > -0.35 && d.y < 0.55 { continue }
                let p = V3(0, 0.66, 0) + d * V3(0.46, 0.46, 0.42)
                c.limb(p, p + d * 0.12 + V3(0, -0.09, 0), 0.085, 0.018, i % 3 == 0 ? dark : fur, blend: 0.045)
            }
            c.paint(V3(0, 0.70, 0.42), V3(0.32, 0.26, 0.2), hex(0xA877F0), soft: 0.06)
            for s in [Float(1), -1] { c.tube([V3(0.24 * s, 1.06, 0.06), V3(0.40 * s, 1.24, 0.06), V3(0.36 * s, 1.42, 0.10)], 0.085, 0.018, horn, blend: 0.03) }
            c.carve(V3(0, 0.515, 0.47), V3(0.15, 0.045, 0.12), hex(0x2A0E3F))
            for x in [Float(-0.08), 0.0, 0.08] { c.limb(V3(x, 0.555, 0.44), V3(x, 0.505, 0.455), 0.022, 0.010, Paint.white, blend: 0.004) }
            c.ball(V3(0, 0.665, 0.455), 0.045, hex(0xFF6FA8), blend: 0.015)
        })
        for s in [Float(1), -1] {
            k.eye(in: k.body, at: V3(0.16 * s, 0.82, 0.335), radius: 0.145, iris: 0xFFC21F, skin: dark, open: -0.70, look: V3(0, 0.15 * s, 0), slit: false, tilt: 0.18 * s)
            k.arm(Workshop.node("grummle-arm", cell: 0.018) { c in
                c.limb(V3(0, 0, 0), V3(0, -0.28, 0.08), 0.10, 0.085, dark)
                for x in [Float(-0.06), 0, 0.06] { c.limb(V3(x, -0.32, 0.10), V3(x * 1.2, -0.40, 0.14), 0.032, 0.012, horn, blend: 0.01) }
            }, at: V3(0.44 * s, 0.68, 0.10), phase: s, rest: V3(0, 0, 0.5 * s))
            k.leg(Workshop.node("grummle-foot", cell: 0.018) { c in
                c.egg(V3(0, -0.12, 0.08), V3(0.17, 0.10, 0.24), dark)
                for x in [Float(-0.08), 0, 0.08] { c.ball(V3(x, -0.15, 0.29), 0.040, horn, blend: 0.01) }
            }, at: V3(0.20 * s, 0.22, 0.02), phase: s > 0 ? 0 : .pi, swing: 0.8)
        }
        return k
    }

    // MARK: PIP

    /// The survey drone who has been alone for forty years.
    static func pip() -> Creature {
        let k = Creature(seed: 2)
        k.height = 1.1
        k.body.add(Workshop.node("pip-body", cell: 0.013, finish: "metal", material: metal) { c in
            c.blend = 0.03
            c.egg(V3(0, 0.55, 0), V3(0.36, 0.33, 0.33), hex(0xFFFAF0))
            c.paintBox(V3(0, 0.40, 0), V3(0.5, 0.035, 0.5), hex(0xFF8A3D), soft: 0.005)
            c.ring(V3(0, 0.575, 0.262), 0.215, 0.045, hex(0x47506B), turn: V3(.pi / 2, 0, 0), blend: 0.015)
            c.carve(V3(0, 0.575, 0.40), V3(0.225, 0.225, 0.135), hex(0x122033))
            // Forty years of plasters and dents.
            c.paint(V3(0.20, 0.80, 0.13), V3(0.085, 0.08, 0.026), hex(0xFF9B85), turn: V3(0.5, 0.5, -0.6), soft: 0.004)
            c.paint(V3(0.20, 0.80, 0.13), V3(0.026, 0.08, 0.085), hex(0xFF9B85), turn: V3(0.5, 0.5, -0.6), soft: 0.004)
            c.carve(V3(-0.30, 0.68, 0.14), V3(0.05, 0.05, 0.05), hex(0xD8CDBB), blend: 0.03)
            for s in [Float(1), -1] {
                c.drum(V3(0.37 * s, 0.55, 0), radius: 0.085, height: 0.06, round: 0.015, hex(0xFF8A3D), turn: V3(0, 0, .pi / 2))
            }
            c.limb(V3(0, 0.86, 0), V3(0, 0.98, 0), 0.026, 0.022, hex(0x47506B))
            c.drum(V3(0, 0.25, 0), radius: 0.10, top: 0.14, height: 0.05, round: 0.01, hex(0x47506B))
        })
        let face = SCNPlane(width: 0.37, height: 0.37)
        face.cornerRadius = 0.185
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = pipFace
        face.materials = [m]
        k.body.add(SCNNode(geometry: face), at: V3(0, 0.575, 0.312))
        let rotor = SCNNode()
        for i in 0..<3 {
            let blade = Workshop.node("pip-blade", cell: 0.012) { c in c.egg(V3(0, 0, 0.17), V3(0.045, 0.010, 0.17), hex(0x5DE0D0)) }
            blade.simdEulerAngles = V3(0, Float(i) * 2.094, 0)
            rotor.addChildNode(blade)
        }
        rotor.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 0.35)))
        k.body.add(rotor, at: V3(0, 1.0, 0))
        for s in [Float(1), -1] {
            k.arm(Workshop.node("pip-arm", cell: 0.012, finish: "metal", material: metal) { c in
                c.limb(V3(0, 0, 0), V3(0, -0.16, 0.05), 0.026, 0.024, hex(0x47506B))
                c.ball(V3(0, -0.20, 0.07), 0.058, hex(0xFFFAF0))
            }, at: V3(0.39 * s, 0.50, 0.02), phase: s, rest: V3(0, 0, 0.35 * s))
        }
        return k
    }

    private static let pipFace = Canvas.image(360, 360) { c, size in
        Canvas.gradient(c, [(0, Paint.ns(0x1F4D66)), (1, Paint.ns(0x0D1B2C))], radial: CGPoint(x: 180, y: 150), 200)
        let glow = Paint.ns(0x7DFBE8)
        c.setShadow(offset: .zero, blur: 18, color: glow.cgColor)
        c.setFillColor(glow.cgColor)
        for x in [115.0, 245.0] { c.fillEllipse(in: CGRect(x: x - 34, y: 96, width: 68, height: 88)) }
        c.setStrokeColor(glow.cgColor); c.setLineWidth(15); c.setLineCap(.round)
        c.move(to: CGPoint(x: 130, y: 232)); c.addQuadCurve(to: CGPoint(x: 230, y: 232), control: CGPoint(x: 180, y: 288)); c.strokePath()
        c.setShadow(offset: .zero, blur: 0, color: nil)
        c.setFillColor(NSColor.white.cgColor)
        for x in [128.0, 258.0] { c.fillEllipse(in: CGRect(x: x - 11, y: 110, width: 22, height: 26)) }
    }

    // MARK: The Depot keeper

    /// Sheldon, a snail of few words, with the Depot on his back.
    static func sheldon() -> Creature {
        let k = Creature(seed: 6)
        k.height = 2.4
        let skin = hex(0x7FC8A9), pale = hex(0xC6EBD2), shell = hex(0xE2735B), swirl = hex(0xFFC46B)
        k.body.add(Workshop.node("sheldon", cell: 0.024) { c in
            c.blend = 0.14
            c.limb(V3(0, 0.22, -0.95), V3(0, 0.26, 0.35), 0.10, 0.32, skin)
            c.limb(V3(0, 0.30, 0.35), V3(0, 1.05, 0.72), 0.34, 0.25, skin)
            c.ball(V3(0, 1.22, 0.78), 0.33, skin)
            c.paint(V3(0, 0.75, 0.98), V3(0.26, 0.55, 0.30), pale, soft: 0.06)
            for i in 0..<9 { c.paintRing(V3(0, 0.30 + Float(i) * 0.09, 0.62), 0.36, 0.009, hex(0x9ED9BC), turn: V3(0.5, 0, 0), soft: 0.01) }
            // The spiral shell.
            c.egg(V3(0, 0.98, -0.38), V3(0.50, 0.78, 0.78), shell, blend: 0.05)
            for i in 0..<120 {
                let t = Float(i) / 119, a = t * 15.5 + 0.6, r = 0.72 * (1 - t)
                let y = 0.98 + sin(a) * r, z = -0.38 + cos(a) * r
                let bulge = 0.50 * sqrt(max(0, 1 - r * r / 0.61))
                for s in [Float(1), -1] { c.paint(V3(bulge * s, y, z), V3(0.12, 0.045, 0.045), swirl, soft: 0.02) }
            }
            for i in 0..<22 {
                let t = Float(i) / 21 * 2 - 1
                c.carve(V3(t * 0.12, 1.075 + t * t * 0.04, 1.085 - t * t * 0.035), V3(0.014, 0.011, 0.04), hex(0x2F6B55), blend: 0.005)
            }
            // A dignified moustache.
            for s in [Float(1), -1] { c.tube([V3(0.03 * s, 1.215, 1.105), V3(0.16 * s, 1.175, 1.09), V3(0.29 * s, 1.20, 1.02), V3(0.35 * s, 1.32, 0.97)], 0.058, 0.012, hex(0xFFF7E6), blend: 0.015) }
        })
        for s in [Float(1), -1] {
            let stalk = SCNNode()
            stalk.addChildNode(Workshop.node("sheldon-stalk", cell: 0.018) { c in c.tube([V3(0, 0, 0), V3(0, 0.24, 0.03), V3(0, 0.44, 0.02)], 0.065, 0.055, skin) })
            k.body.add(stalk, at: V3(0.15 * s, 1.46, 0.80))
            stalk.simdEulerAngles = V3(0.12, 0, -0.22 * s)
            k.eye(in: stalk, at: V3(0, 0.50, 0.03), radius: 0.135, iris: 0x8A5A2B, skin: hex(0x5FAE8D), open: -0.18, look: V3(0, 0.08 * s, 0))
            k.sway(stalk, axis: V3(0.4, 0, s), reach: 0.08, pace: 1.2, phase: s)
        }
        // A shopkeeper's visor.
        k.body.add(Workshop.node("sheldon-visor", cell: 0.018) { c in
            c.ring(V3(0, 1.43, 0.77), 0.275, 0.030, hex(0x2E9E6B), turn: V3(0.25, 0, 0))
            c.egg(V3(0, 1.43, 1.07), V3(0.26, 0.022, 0.18), hex(0x3CCB88), turn: V3(0.25, 0, 0))
        })
        return k
    }
}
