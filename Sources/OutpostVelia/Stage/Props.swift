import SceneKit
import simd
import Forge
import GameCore

/// Plants, crops, goods, machines and the ship that brought them.
enum Props {
    private static func hex(_ v: UInt32) -> V3 { Paint.hex(v) }
    private static func around(_ i: Int, _ n: Int, _ r: Float, _ y: Float = 0, turn: Float = 0) -> V3 {
        let a = Float(i) / Float(n) * 2 * .pi + turn
        return V3(sin(a) * r, y, cos(a) * r)
    }

    // MARK: Goods

    /// One unit of a resource, as it flies across the trading floor.
    static func goods(_ r: Resource) -> SCNNode {
        switch r {
        case .grain:
            return Workshop.node("goods-grain", cell: 0.013) { c in
                c.blend = 0.012
                for i in 0..<15 {
                    let a = Float(i) * 2.399, q = sqrt(Float(i) / 15)
                    let top = V3(sin(a) * q * 0.17, 0.16, cos(a) * q * 0.17)
                    c.limb(V3(sin(a) * q * 0.10, -0.26, cos(a) * q * 0.10), V3(sin(a) * q * 0.05, -0.04, cos(a) * q * 0.05), 0.022, 0.018, hex(0xB98A34))
                    c.limb(V3(sin(a) * q * 0.05, -0.04, cos(a) * q * 0.05), top, 0.018, 0.018, hex(0xD3A23C))
                    for j in 0..<4 { c.egg(top + V3(sin(a) * q * 0.02 * Float(j), Float(j) * 0.042, cos(a) * q * 0.02 * Float(j)), V3(0.036, 0.032, 0.036), hex(0xECBE57), blend: 0.006) }
                }
                c.ring(V3(0, -0.05, 0), 0.085, 0.028, hex(0x7A4B2C))
            }
        case .voltite:
            let n = SCNNode()
            n.addChildNode(Workshop.node("goods-voltite", cell: 0.012, finish: "metal", material: { Materials.clay(.white, rough: 0.3, metal: 0.5, grain: .metal) }) { c in
                for y in [Float(-0.20), 0.20] { c.drum(V3(0, y, 0), radius: 0.15, height: 0.07, round: 0.02, Paint.dark) }
                c.drum(V3(0, 0.26, 0), radius: 0.06, height: 0.05, round: 0.012, Paint.bronze)
                for i in 0..<4 { let p = around(i, 4, 0.145); c.limb(p - V3(0, 0.2, 0), p + V3(0, 0.2, 0), 0.016, 0.016, hex(0xB9C1C6)) }
            })
            let core = SCNCylinder(radius: 0.112, height: 0.36)
            core.materials = [Materials.lamp(0x43CFC4)]
            n.addChildNode(SCNNode(geometry: core))
            return n
        case .ferrite:
            return Workshop.node("goods-ferrite", cell: 0.013, finish: "ore", material: { Materials.clay(.white, rough: 0.32, metal: 0.6, grain: .metal) }) { c in
                c.blend = 0.008
                func bar(_ p: V3, _ turn: Float, _ col: UInt32) {
                    c.box(p, V3(0.215, 0.050, 0.085), round: 0.012, hex(col), turn: V3(0, turn, 0))
                    c.carveBox(p + V3(0, 0.075, 0), V3(0.13, 0.02, 0.035), round: 0.006, hex(0x8C3F22), turn: V3(0, turn, 0), blend: 0.006)
                }
                bar(V3(0, -0.15, 0.11), 0, 0xC4623A); bar(V3(0, -0.15, -0.11), 0, 0xAF5230); bar(V3(0, -0.022, 0), 0.12, 0xD67A4E)
            }
        case .lumite:
            let n = SCNNode()
            n.add(Critters.crystals(scale: 0.75), at: V3(0, -0.28, 0))
            return n
        }
    }

    static func coin() -> SCNNode {
        Workshop.node("coin", cell: 0.010, finish: "gold", material: { Materials.clay(.white, rough: 0.25, metal: 0.75, grain: .metal) }) { c in
            c.drum(.zero, radius: 0.13, height: 0.03, round: 0.012, hex(0xD9A640), turn: V3(.pi / 2, 0, 0))
            c.ring(.zero, 0.115, 0.020, hex(0xECC56C), turn: V3(.pi / 2, 0, 0), blend: 0.005)
            for z in [Float(0.028), -0.028] { c.box(V3(0, 0, z), V3(0.014, 0.055, 0.004), round: 0.006, hex(0xF6DC97), blend: 0.004) }
        }
    }

    // MARK: Plants

    private struct Plant { var key: String; var cell: Float; var sculpt: (inout Clay) -> Void }

    /// What grows between the mesas: dry, tall and a little prehistoric.
    private static let trees: [Plant] = [
        Plant(key: "tree-parasol", cell: 0.05) { c in // flat-topped shade tree
            c.blend = 0.08
            let bark = hex(0x7B5A45)
            c.tube([V3(0, -0.2, 0), V3(0.16, 0.7, 0.04), V3(0.02, 1.55, 0)], 0.15, 0.09, bark)
            for (p, q) in [(V3(0.02, 1.5, 0), V3(0.75, 2.12, 0.1)), (V3(0.02, 1.5, 0), V3(-0.70, 2.2, 0.15)), (V3(0.02, 1.5, 0), V3(0.05, 2.25, -0.65)), (V3(0.1, 1.2, 0.02), V3(0.15, 1.75, 0.75))] { c.limb(p, q, 0.075, 0.035, bark) }
            for (p, r) in [(V3(0.62, 2.22, 0.10), Float(0.62)), (V3(-0.58, 2.32, 0.10), 0.66), (V3(0.05, 2.38, -0.55), 0.60), (V3(0.15, 1.86, 0.72), 0.42)] {
                c.egg(p, V3(r, 0.13, r), hex(0x55807A), blend: 0.06); c.paint(p + V3(0, 0.14, 0), V3(r * 0.95, 0.09, r * 0.95), hex(0x8FB09A), soft: 0.05)
            }
            c.roughen(0.030, scale: 5)
        },
        Plant(key: "tree-organ", cell: 0.045) { c in // clustered columns
            c.blend = 0.04
            for (i, (p, h)) in [(V3(0, 0, 0), Float(2.2)), (V3(0.34, 0, 0.10), 1.5), (V3(-0.30, 0, 0.18), 1.75), (V3(0.06, 0, -0.34), 1.25), (V3(0.14, 0, 0.40), 0.85)].enumerated() {
                c.limb(p - V3(0, 0.2, 0), p * 1.15 + V3(0, h, 0), 0.19, 0.15, hex(i % 2 == 0 ? 0x6F8F6E : 0x62826A))
                for k in 0..<8 { let d = around(k, 8, 0.175, turn: Float(i)); c.limb(p + d, p * 1.15 + d * 0.82 + V3(0, h, 0), 0.030, 0.026, hex(0x8FAA80), blend: 0.02) }
                c.ball(p * 1.15 + V3(0, h + 0.13, 0), 0.07, hex(0x8C6A4A), blend: 0.03)
            }
        },
        Plant(key: "tree-pods", cell: 0.045) { c in // seed pods on bent stalks
            c.blend = 0.05
            for (lean, h, r) in [(V3(0.35, 0, 0.10), Float(2.35), Float(0.125)), (V3(-0.45, 0, 0.15), 1.85, 0.115), (V3(0.05, 0, -0.45), 1.45, 0.10)] {
                let top = lean + V3(0, h, 0)
                c.tube([V3(0, -0.2, 0), lean * 0.25 + V3(0, h * 0.5, 0), top], 0.085, 0.038, hex(0x6E7F56))
                c.egg(top + V3(0, r * 1.05, 0), V3(r, r * 2.1, r), hex(0x7A5A3C), blend: 0.03)
                for k in 0..<6 { let d = around(k, 6, r * 0.88); c.paint(top + d + V3(0, r * 1.05, 0), V3(0.018, r * 1.8, 0.018), hex(0xA98A5E), soft: 0.015) }
                c.limb(top + V3(0, r * 2.9, 0), top + V3(0, r * 4.2, 0), 0.016, 0.008, hex(0x8C7A55), blend: 0.02)
            }
            for k in 0..<5 { let d = around(k, 5, 0.42); c.tube([V3(0, 0, 0), d * 0.6 + V3(0, 0.30, 0), d + V3(0, 0.22, 0)], 0.07, 0.015, hex(0x7F9468)) }
        },
        Plant(key: "tree-blades", cell: 0.045) { c in // giant agave with a dead flower spike
            c.blend = 0.04
            for i in 0..<15 {
                let a = Float(i) * 2.399, out = 0.35 + 0.62 * (1 - Float(i) / 15), up = 0.55 + 0.75 * Float(i) / 15
                let d = V3(sin(a), 0, cos(a))
                c.tube([d * 0.06, d * out * 0.62 + V3(0, up * 0.75, 0), d * out + V3(0, up, 0)], 0.125, 0.012, hex(i % 2 == 0 ? 0x5C8A86 : 0x6E9C92), blend: 0.03)
            }
            c.limb(V3(0, 0.3, 0), V3(0.06, 2.4, 0.03), 0.055, 0.03, hex(0xA98B58))
            for i in 0..<9 { let d = around(i, 9, 0.20 - Float(i) * 0.014, 1.5 + Float(i) * 0.11, turn: Float(i) * 1.7); c.limb(V3(0.05, d.y - 0.05, 0.02), d, 0.02, 0.03, hex(0xC98A4A)); c.ball(d, 0.05, hex(0xE0B468)) }
        },
        Plant(key: "tree-fan", cell: 0.04) { c in // leafless red fan
            c.blend = 0.04
            func grow(_ p: V3, _ a: Float, _ len: Float, _ r: Float, _ level: Int) {
                let q = p + V3(sin(a) * len, cos(a) * len, sin(a * 3) * 0.06)
                c.limb(p, q, r, r * 0.72, hex(level > 1 ? 0x94644C : 0x70483A))
                guard level < 4 else { c.ball(q, r * 1.5, hex(0xE6B98A), blend: 0.015); return }
                grow(q, a - 0.42 + Float(level) * 0.03, len * 0.76, r * 0.72, level + 1); grow(q, a + 0.38, len * 0.72, r * 0.72, level + 1)
            }
            grow(V3(0, -0.2, 0), 0.05, 0.85, 0.105, 0)
        },
    ]

    private static let tufts: [Plant] = [
        Plant(key: "tuft-grass", cell: 0.024) { c in
            c.blend = 0.03
            for i in 0..<9 { let a = Float(i) * 0.7, r = 0.18 + Float(i % 3) * 0.07; c.tube([V3(sin(a) * 0.05, -0.05, cos(a) * 0.05), V3(sin(a) * 0.10, 0.18, cos(a) * 0.10), V3(sin(a) * r, 0.30 + Float(i % 4) * 0.05, cos(a) * r)], 0.022, 0.014, hex([0xC2A054, 0xA99A58, 0xD8BC74][i % 3])) }
        },
        Plant(key: "tuft-rosette", cell: 0.025) { c in
            c.blend = 0.015
            for i in 0..<12 { let a = Float(i) * 2.399, out = 0.21 - Float(i) * 0.013, up = 0.07 + Float(i) * 0.013; c.limb(V3(sin(a) * 0.03, 0.02, cos(a) * 0.03), V3(sin(a) * out, up, cos(a) * out), 0.045, 0.016, hex(i % 3 == 0 ? 0x7FA596 : 0x6A9488)); c.ball(V3(sin(a) * out, up, cos(a) * out), 0.012, hex(0x8C5A44), blend: 0.01) }
        },
        Plant(key: "tuft-rock", cell: 0.04) { c in
            c.blend = 0.03
            c.box(V3(0, 0.07, 0), V3(0.17, 0.10, 0.13), round: 0.07, hex(0xB57A52), turn: V3(0.1, 0.4, 0.12)); c.box(V3(0.24, 0.03, 0.10), V3(0.09, 0.06, 0.08), round: 0.05, hex(0xA0623F), turn: V3(0, 0.9, 0.2)); c.box(V3(-0.13, 0.03, 0.19), V3(0.05, 0.04, 0.06), round: 0.04, hex(0xC98F62))
            c.paintBox(V3(0, 0.13, 0), V3(0.4, 0.022, 0.4), hex(0xDDAE7C), turn: V3(0.1, 0.4, 0.12), soft: 0.01)
            c.roughen(0.03, scale: 7)
        },
        Plant(key: "tuft-reeds", cell: 0.025) { c in
            c.blend = 0.012
            for i in 0..<6 {
                let a = Float(i) * 1.9, r = 0.05 + Float(i % 3) * 0.05
                let top = V3(sin(a) * r * 1.8, 0.36 + Float(i % 4) * 0.07, cos(a) * r * 1.8)
                c.limb(V3(sin(a) * r * 0.5, -0.05, cos(a) * r * 0.5), top, 0.014, 0.010, hex(0x8C8B57)); c.egg(top + V3(0, 0.04, 0), V3(0.026, 0.062, 0.026), hex(i % 2 == 0 ? 0xCFC3A4 : 0xA07A55))
            }
        },
    ]

    /// The sculpted mesh behind a prop, for planting whole forests at once.
    static func treeMesh(_ kind: Int) -> Mesh { let p = trees[kind % trees.count]; return Workshop.mesh(p.key, cell: p.cell, p.sculpt) }
    static func tuftMesh(_ kind: Int) -> Mesh { let p = tufts[kind % tufts.count]; return Workshop.mesh(p.key, cell: p.cell, p.sculpt) }
    /// A tall flower the Umber plant: a pale cup on a dark stem.
    static func bloom(_ kind: Int) -> SCNNode {
        let petal = [hex(0xF2E3C2), hex(0xE58A5E), hex(0xC7A2E0)][kind % 3]
        return Workshop.node("bloom\(kind % 3)", cell: 0.018) { c in
            c.blend = 0.012
            c.limb(V3(0, -0.05, 0), V3(0.02, 0.62, 0), 0.022, 0.016, hex(0x3F6B4E))
            for s in [Float(-1), 1] { c.egg(V3(s * 0.09, 0.20 + s * 0.05, 0), V3(0.10, 0.022, 0.045), hex(0x4F8060), turn: V3(0, 0, s * 0.5)) }
            for i in 0..<6 { let a = Float(i) * .pi / 3; c.egg(V3(0.02 + sin(a) * 0.105, 0.68, cos(a) * 0.105), V3(0.060, 0.034, 0.060), petal) }
            c.ball(V3(0.02, 0.70, 0), 0.055, hex(0xE9B23C))
        }
    }
    static func tree(_ kind: Int) -> SCNNode { let p = trees[kind % trees.count]; return Workshop.node(p.key, cell: p.cell, p.sculpt) }
    static func tuft(_ kind: Int) -> SCNNode { let p = tufts[kind % tufts.count]; return Workshop.node(p.key, cell: p.cell, p.sculpt) }

    // MARK: Crops, as they stand on a working plot

    private static func crop(_ r: Resource) -> Plant {
        switch r {
        case .grain:
            return Plant(key: "crop-grain", cell: 0.022) { c in
                c.blend = 0.012
                for i in 0..<6 {
                    let a = Float(i) * 1.3, q = V3(sin(a) * 0.11, -0.05, cos(a) * 0.11), top = q + V3(sin(a) * 0.07, 0.58 + Float(i % 2) * 0.06, cos(a) * 0.07)
                    c.limb(q, top, 0.018, 0.014, hex(0xA2A250))
                    for j in 0..<5 { c.egg(top + V3(0, Float(j) * 0.045, 0), V3(0.044, 0.036, 0.044), hex(j == 4 ? 0xF1D488 : 0xDDA93D), blend: 0.008) }
                }
            }
        case .voltite: // collector: a tilted panel on a mast
            return Plant(key: "crop-voltite", cell: 0.022) { c in
                c.blend = 0.008
                c.limb(V3(0, -0.05, 0), V3(0, 0.42, 0), 0.035, 0.030, hex(0xC9D0D4))
                let tilt = V3(0.62, 0, 0)
                c.box(V3(0, 0.50, 0), V3(0.235, 0.014, 0.165), round: 0.010, hex(0xD6DBDD), turn: tilt)
                c.paintBox(V3(0, 0.525, 0.018), V3(0.222, 0.018, 0.152), hex(0x1E4E78), turn: tilt, soft: 0.005)
                for x in [Float(-0.08), 0.08] { c.paintBox(V3(x, 0.50, 0), V3(0.008, 0.06, 0.18), hex(0x8FD0E0), turn: tilt, soft: 0.004) }
                c.ball(V3(0, 0.40, 0), 0.055, Paint.signal)
            }
        case .ferrite: // a drill over its own spoil
            return Plant(key: "crop-ferrite", cell: 0.028) { c in
                c.blend = 0.03
                c.egg(V3(0, 0.02, 0), V3(0.30, 0.14, 0.27), hex(0x8A4A35)); c.egg(V3(0.20, 0.02, 0.14), V3(0.16, 0.11, 0.14), hex(0x74402F))
                for i in 0..<3 { let d = around(i, 3, 0.22); c.limb(d, V3(0, 0.62, 0), 0.026, 0.022, Paint.steel, blend: 0.01) }
                c.limb(V3(0, 0.02, 0), V3(0, 0.56, 0), 0.040, 0.040, hex(0xB9C1C6), blend: 0.01)
                c.drum(V3(0, 0.60, 0), radius: 0.085, height: 0.13, round: 0.02, Paint.signal, blend: 0.01)
                for p in [V3(0.16, 0.14, 0.18), V3(-0.18, 0.12, 0.12)] { c.ball(p, 0.06, hex(0xD98053), blend: 0.015) }
            }
        case .lumite:
            return Plant(key: "crop-lumite", cell: 0.022) { c in
                c.blend = 0.01
                for (p, h, lean) in [(V3(0, 0, 0), Float(0.62), V3(0.03, 0, 0)), (V3(0.15, 0, 0.05), 0.40, V3(0.16, 0, 0.04)), (V3(-0.15, 0, 0.04), 0.46, V3(-0.17, 0, 0.05)), (V3(0.03, 0, 0.16), 0.30, V3(0.02, 0, 0.16))] {
                    c.limb(p - V3(0, 0.1, 0), p + lean + V3(0, h, 0), 0.085, 0.07, hex(0x9460C4)); c.limb(p + lean + V3(0, h, 0), p + lean * 1.25 + V3(0, h + 0.13, 0), 0.065, 0.008, hex(0xD9BCEB))
                }
            }
        }
    }
    static func cropMesh(_ r: Resource) -> Mesh { let p = crop(r); return Workshop.mesh(p.key, cell: p.cell, p.sculpt) }
    static func cropMaterial(_ r: Resource) -> SCNMaterial {
        switch r {
        case .grain: return Materials.clay(.white, rough: 0.8, grain: .stone)
        case .voltite: return Materials.clay(.white, rough: 0.30, metal: 0.4, grain: .metal)
        case .ferrite: return Materials.clay(.white, rough: 0.45, metal: 0.4, grain: .metal)
        case .lumite:
            let m = Materials.clay(.white, rough: 0.14, glow: Paint.ns(0x5E2FA0)); m.emission.intensity = 0.4; return m
        }
    }
    static func crop(_ r: Resource, _ index: Int) -> SCNNode {
        let p = crop(r)
        return Workshop.node(p.key, cell: p.cell, finish: "crop", material: { cropMaterial(r) }, p.sculpt)
    }

    // MARK: Haven

    enum House: String, CaseIterable { case grain, voltite, ferrite, lumite, saloon, survey, deed }

    /// A lit round window in a steel frame.
    private static func porthole(_ r: Float, _ light: UInt32 = 0xFFD58A) -> SCNNode {
        let n = SCNNode()
        n.addChildNode(Workshop.node("porthole\(r)", cell: 0.016, finish: "enamel", material: Materials.enamel) { c in c.ring(.zero, r, r * 0.22, Paint.dark, turn: V3(.pi / 2, 0, 0)) })
        let pane = SCNCylinder(radius: CGFloat(r), height: 0.02); pane.materials = [Materials.lamp(light, 0.40)]
        let p = SCNNode(geometry: pane); p.simdEulerAngles = V3(.pi / 2, 0, 0); p.castsShadow = false
        n.addChildNode(p)
        return n
    }

    private static func bulb(_ r: CGFloat, _ color: UInt32, _ strength: CGFloat = 0.9) -> SCNNode {
        let s = SCNSphere(radius: r); s.segmentCount = 32; s.materials = [Materials.lamp(color, strength)]
        return SCNNode(geometry: s)
    }

    /// Airlock with a ramp, the same on every building.
    private static func airlock(_ c: inout Clay, _ z: Float, _ trim: V3) {
        c.box(V3(0, 0.47, z), V3(0.27, 0.43, 0.10), round: 0.07, trim, blend: 0.02)
        c.carveBox(V3(0, 0.45, z + 0.17), V3(0.20, 0.38, 0.10), round: 0.05, hex(0x2B3740), blend: 0.008)
        c.box(V3(0, 0.45, z + 0.065), V3(0.21, 0.39, 0.012), round: 0.01, hex(0x55636C), blend: 0.005)
        c.box(V3(0, 0.45, z + 0.085), V3(0.012, 0.36, 0.01), round: 0.004, hex(0x2B3740), blend: 0.003)
        c.box(V3(0, 0.03, z + 0.30), V3(0.28, 0.025, 0.18), round: 0.02, Paint.steel, blend: 0.01)
        for i in 0..<4 { c.paintBox(V3(Float(i) * 0.16 - 0.24, 0.06, z + 0.43), V3(0.035, 0.05, 0.05), Paint.signal, turn: V3(0, 0.5, 0), soft: 0.004) }
    }

    /// Every trade has its own machine; the sample on the mast says which.
    static func house(_ h: House) -> SCNNode {
        let n = SCNNode()
        func body(_ sculpt: (inout Clay) -> Void) {
            n.addChildNode(Workshop.node("house-\(h.rawValue)", cell: 0.027, finish: "enamel", material: Materials.enamel) { c in
                c.blend = 0.015
                c.drum(V3(0, 0.03, 0), radius: 1.10, height: 0.06, round: 0.03, Paint.concrete)
                sculpt(&c)
                c.speckle(0.07, scale: 4)
            })
        }
        func window(_ a: Float, _ r: Float, _ y: Float, _ size: Float = 0.12, _ light: UInt32 = 0xFFD58A) {
            let w = porthole(size, light); w.simdEulerAngles = V3(0, a, 0); n.add(w, at: V3(sin(a), 0, cos(a)) * (r + 0.045) + V3(0, y, 0))
        }
        func sign(_ model: SCNNode, _ scale: Float, _ y: Float = 2.62) {
            // A trade sign, not a toy: small, and it stands still.
            model.simdScale = V3(repeating: scale * 0.72)
            n.add(model, at: V3(0, y - 0.14, 0))
        }
        switch h {
        case .grain: // greenhouse dome with a silo
            body { c in
                c.drum(V3(0, 0.46, 0), radius: 0.93, height: 0.80, round: 0.05, Paint.shell)
                c.paintBox(V3(0, 0.74, 0), V3(1.2, 0.055, 1.2), hex(0x6F8B4E)); c.paintBox(V3(0, 0.14, 0), V3(1.2, 0.05, 1.2), Paint.dark)
                for y in [(Float(0.90), Float(0.93)), (1.28, 0.83), (1.60, 0.57)] { c.ring(V3(0, y.0, 0), y.1, 0.030, Paint.shell, blend: 0.01) }
                for i in 0..<10 {
                    var last = around(i, 10, 0.93, 0.90)
                    for k in 1...5 { let a = Float(k) / 5 * 1.42, p = around(i, 10, 0.93 * cos(a), 0.90 + 0.93 * sin(a), turn: (k % 2 == 1 ? 0.31 : 0)); c.limb(last, p, 0.022, 0.022, Paint.shell, blend: 0.008); last = p }
                }
                c.drum(V3(0, 1.85, 0), radius: 0.20, height: 0.08, round: 0.02, Paint.dark); c.limb(V3(0, 1.85, 0), V3(0, 2.28, 0), 0.03, 0.02, Paint.steel)
                // Silo, with a spiral of steps.
                c.limb(V3(-0.86, 0.1, -0.62), V3(-0.86, 1.55, -0.62), 0.27, 0.27, hex(0xD9CDB4), blend: 0.01)
                for y in [Float(0.5), 0.95, 1.4] { c.ring(V3(-0.86, y, -0.62), 0.275, 0.018, Paint.steel) }
                c.paintBox(V3(-0.86, 1.70, -0.62), V3(0.4, 0.14, 0.4), hex(0x6F8B4E))
                airlock(&c, 0.88, hex(0x6F8B4E))
                // Seedlings under the glass.
                for i in 0..<13 { let a = Float(i) * 2.399, r = 0.66 * sqrt(Float(i) / 13), q = V3(sin(a) * r, 0.9, cos(a) * r); c.limb(q, q + V3(0, 0.28, 0), 0.03, 0.02, hex(0x5E7F42)); c.egg(q + V3(0, 0.34, 0), V3(0.11, 0.07, 0.11), hex(i % 3 == 0 ? 0xD9A843 : 0x7FA052), blend: 0.03) }
            }
            let glass = SCNSphere(radius: 0.91); glass.segmentCount = 60; glass.materials = [Materials.glass(Paint.ns(0xBFE6DC), 0.22)]
            let dome = SCNNode(geometry: glass); dome.castsShadow = false; dome.renderingOrder = 3
            n.add(dome, at: V3(0, 0.90, 0))
            sign(goods(.grain), 1.35)
        case .voltite: // power station: insulator stack between collector wings
            body { c in
                c.drum(V3(0, 0.44, 0), radius: 0.86, height: 0.76, round: 0.05, Paint.shell)
                c.paintBox(V3(0, 0.70, 0), V3(1.2, 0.05, 1.2), hex(0x2F8F92)); c.paintBox(V3(0, 0.14, 0), V3(1.2, 0.05, 1.2), Paint.dark)
                for i in 0..<5 { let r = 0.62 - Float(i) * 0.085, y = 0.94 + Float(i) * 0.17; c.drum(V3(0, y, 0), radius: r, top: r * 0.86, height: 0.075, round: 0.035, i % 2 == 0 ? hex(0x2F8F92) : Paint.shell); c.drum(V3(0, y + 0.08, 0), radius: r * 0.62, height: 0.08, round: 0.01, Paint.dark) }
                c.limb(V3(0, 1.6, 0), V3(0, 2.25, 0), 0.05, 0.03, Paint.steel)
                for s in [Float(1), -1] { for z in [Float(-0.36), 0.22] {
                    c.limb(V3(0.75 * s, 0.6, z), V3(1.02 * s, 1.02, z), 0.035, 0.035, Paint.steel)
                    c.box(V3(1.03 * s, 1.10, z), V3(0.30, 0.015, 0.24), round: 0.012, hex(0xD6DBDD), turn: V3(0.35, 0, -0.45 * s)); c.paintBox(V3(1.04 * s, 1.125, z + 0.008), V3(0.28, 0.02, 0.22), hex(0x1E4E78), turn: V3(0.35, 0, -0.45 * s), soft: 0.005)
                } }
                airlock(&c, 0.82, hex(0x2F8F92))
            }
            sign(goods(.voltite), 1.35)
        case .ferrite: // foundry: hopper, chimneys and a furnace mouth
            body { c in
                c.box(V3(0, 0.50, 0), V3(0.80, 0.42, 0.62), round: 0.06, Paint.rust)
                c.paintBox(V3(0, 0.14, 0), V3(1.2, 0.07, 1.2), Paint.dark)
                for x in [Float(-0.55), 0.55] { c.box(V3(x, 0.50, 0.66), V3(0.035, 0.42, 0.03), round: 0.01, hex(0x8E3E24)) }
                c.box(V3(0, 0.97, 0), V3(0.86, 0.03, 0.68), round: 0.02, Paint.shell)
                c.drum(V3(0, 1.34, 0.05), radius: 0.30, top: 0.56, height: 0.50, round: 0.03, Paint.steel); c.paintBox(V3(0, 1.50, 0.05), V3(0.8, 0.045, 0.8), hex(0xE0A23E)); c.carve(V3(0, 1.66, 0.05), V3(0.50, 0.12, 0.50), hex(0x6B3A28)); for i in 0..<7 { c.ball(around(i, 7, 0.28, 1.58) + V3(0, 0, 0.05), 0.12, hex(i % 2 == 0 ? 0xB4552F : 0x8A4A35), blend: 0.03) }
                for (x, top) in [(Float(-0.66), Float(2.15)), (0.70, 1.85)] { c.limb(V3(x, 0.9, -0.42), V3(x, top, -0.42), 0.15, 0.12, Paint.shell); for y in [top - 0.12, top - 0.42] { c.ring(V3(x, y, -0.42), 0.13, 0.035, Paint.rust) }; c.carve(V3(x, top + 0.12, -0.42), V3(0.09, 0.14, 0.09), hex(0x2B2B2B)) }
                c.tube([V3(0.80, 0.35, 0.30), V3(1.08, 0.45, 0.28), V3(1.06, 1.05, 0.1), V3(0.60, 1.20, 0.02)], 0.075, 0.075, Paint.steel, blend: 0.01)
                c.limb(V3(0, 1.6, 0.05), V3(0, 2.26, 0.05), 0.03, 0.02, Paint.steel)
                airlock(&c, 0.66, Paint.shell)
            }
            for s in [Float(1), -1] { let g = SCNBox(width: 0.24, height: 0.10, length: 0.03, chamferRadius: 0.01); g.materials = [Materials.lamp(0xFF9A45, 1)]; n.add(SCNNode(geometry: g), at: V3(0.55 * s + 0.12 * s, 0.70, 0.69)) }
            sign(goods(.ferrite), 1.45)
        case .lumite: // laboratory: a sphere inside its containment ring
            body { c in
                c.drum(V3(0, 0.20, 0), radius: 0.74, top: 0.60, height: 0.34, round: 0.04, Paint.dark)
                c.ball(V3(0, 1.02, 0), 0.82, Paint.shell); c.paintBox(V3(0, 1.02, 0), V3(1, 0.045, 1), hex(0x7B55A0)); c.paintBox(V3(0, 1.17, 0), V3(1, 0.018, 1), hex(0x7B55A0))
                c.ring(V3(0, 1.02, 0), 1.06, 0.070, Paint.steel, turn: V3(0.16, 0, -0.10))
                for i in 0..<6 { let p = around(i, 6, 1.06, 1.02, turn: 0.5) + V3(0, sin(0.5 + Float(i) / 6 * 2 * .pi) * 0.11 - cos(0.5 + Float(i) / 6 * 2 * .pi) * 0.17, 0); c.ball(p, 0.11, hex(0x7B55A0), blend: 0.02); c.limb(p, around(i, 6, 0.78, 1.02, turn: 0.5), 0.03, 0.03, Paint.dark, blend: 0.01) }
                c.drum(V3(0, 1.86, 0), radius: 0.24, height: 0.10, round: 0.02, Paint.dark); c.limb(V3(0, 1.85, 0), V3(0, 2.22, 0), 0.03, 0.02, Paint.steel)
                airlock(&c, 0.72, hex(0x7B55A0))
            }
            for i in 0..<9 { let a = Float(i - 4) * 0.30, w = porthole(0.062, 0xD9A8F5); w.simdEulerAngles = V3(-0.52, a, 0); n.add(w, at: V3(sin(a) * 0.728, 1.435, cos(a) * 0.728)) }
            sign(goods(.lumite), 1.25)
        case .saloon: // a bar built like a flying saucer
            body { c in
                c.drum(V3(0, 0.46, 0), radius: 0.80, height: 0.84, round: 0.04, Paint.shell); c.paintBox(V3(0, 0.14, 0), V3(1.2, 0.07, 1.2), Paint.dark)
                for i in 0..<12 { let p = around(i, 12, 0.82, turn: .pi / 12); c.limb(p + V3(0, 0.1, 0), p * 1.12 + V3(0, 1.1, 0), 0.030, 0.030, Paint.rust, blend: 0.01) }
                c.egg(V3(0, 1.22, 0), V3(1.34, 0.28, 1.34), hex(0x74382D)); c.paintBox(V3(0, 0.98, 0), V3(1.5, 0.20, 1.5), Paint.shell, soft: 0.01)
                c.ring(V3(0, 1.19, 0), 1.32, 0.045, hex(0xE3B15A))
                c.egg(V3(0, 1.42, 0), V3(0.62, 0.36, 0.62), hex(0x8A4A3B)); c.ring(V3(0, 1.50, 0), 0.60, 0.035, Paint.shell)
                c.limb(V3(0, 1.7, 0), V3(0, 2.08, 0), 0.035, 0.025, Paint.steel)
                airlock(&c, 0.78, hex(0xE3B15A))
            }
            for i in 0..<22 { let b = bulb(0.020, 0xFFD58A, 0.8); b.castsShadow = false; n.add(b, at: around(i, 22, 1.36, 1.19)) }
            for a in [Float(0.62), -0.62, 1.15, -1.15] { window(a, 0.81, 0.62, 0.14, 0xFFC062) }
            sign(neonGlass(), 1.0, 2.40)
        case .survey: // observatory
            body { c in
                c.drum(V3(0, 0.50, 0), radius: 0.88, top: 0.84, height: 0.88, round: 0.04, Paint.shell); c.paintBox(V3(0, 0.80, 0), V3(1.2, 0.05, 1.2), hex(0x31597F)); c.paintBox(V3(0, 0.14, 0), V3(1.2, 0.05, 1.2), Paint.dark)
                c.ball(V3(0, 1.02, 0), 0.86, hex(0xAFBDC4), blend: 0.01)
                for i in 0..<12 { var last = around(i, 12, 0.865, 1.02); for k in 1...4 { let a = Float(k) / 4 * 1.45, p = around(i, 12, 0.865 * cos(a), 1.02 + 0.865 * sin(a)); c.limb(last, p, 0.014, 0.014, hex(0x8A9AA3), blend: 0.01); last = p } }
                c.carveBox(V3(0, 1.78, 0.45), V3(0.17, 0.50, 0.55), round: 0.02, hex(0x24303A), blend: 0.01)
                c.limb(V3(0, 1.15, 0), V3(0, 2.15, 0.98), 0.12, 0.15, Paint.dark, blend: 0.005); c.ring(V3(0, 2.12, 0.95), 0.155, 0.030, hex(0xE3B15A), turn: V3(0.775, 0, 0)); c.ball(V3(0, 2.20, 1.02), 0.11, hex(0x7FC4D8), blend: 0.004)
                airlock(&c, 0.84, hex(0x31597F))
            }
            for a in [Float(0.75), -0.75] { window(a, 0.88, 0.48) }
        case .deed: // registry: control tower with a glass cab
            body { c in
                c.drum(V3(0, 0.40, 0), radius: 0.90, height: 0.66, round: 0.05, Paint.shell); c.paintBox(V3(0, 0.62, 0), V3(1.2, 0.05, 1.2), hex(0xC58B3A)); c.paintBox(V3(0, 0.14, 0), V3(1.2, 0.05, 1.2), Paint.dark)
                c.drum(V3(0, 1.30, 0), radius: 0.32, top: 0.24, height: 1.2, round: 0.02, Paint.shell); for y in [Float(1.0), 1.2, 1.4] { c.ring(V3(0, y, 0), 0.29, 0.022, Paint.rust) }
                c.drum(V3(0, 1.98, 0), radius: 0.38, top: 0.58, height: 0.10, round: 0.02, Paint.dark); c.drum(V3(0, 2.46, 0), radius: 0.60, top: 0.42, height: 0.12, round: 0.03, hex(0xC58B3A))
                for i in 0..<8 { let p = around(i, 8, 0.54, 2.02, turn: 0.39); c.limb(p, p * V3(1.02, 1, 1.02) + V3(0, 0.40, 0), 0.022, 0.022, Paint.shell, blend: 0.005) }
                c.limb(V3(0, 2.5, 0), V3(0, 3.05, 0), 0.03, 0.015, Paint.steel); c.limb(V3(-0.22, 2.82, 0), V3(0.22, 2.82, 0), 0.015, 0.015, Paint.steel)
                airlock(&c, 0.84, hex(0xC58B3A))
            }
            let cab = SCNCylinder(radius: 0.53, height: 0.36); cab.materials = [Materials.lamp(0x9FDCE0, 0.45)]; n.add(SCNNode(geometry: cab), at: V3(0, 2.21, 0))
            for a in [Float(0.75), -0.75] { window(a, 0.90, 0.40) }
        }
        return n
    }

    /// A cocktail glass in bent neon tube, turning over the bar.
    private static func neonGlass() -> SCNNode {
        let n = SCNNode()
        func tube(_ key: String, _ color: UInt32, _ build: @escaping (inout Clay) -> Void) {
            let t = Workshop.node(key, cell: 0.020, finish: "neon", material: { Materials.lamp(color, 1.1) }, build); t.castsShadow = false; n.addChildNode(t)
        }
        tube("neon-glass", 0xFF7E52) { c in
            c.blend = 0.01
            let r: Float = 0.034
            c.limb(V3(-0.40, 0.62, 0), V3(0, 0.16, 0), r, r, Paint.white); c.limb(V3(0.40, 0.62, 0), V3(0, 0.16, 0), r, r, Paint.white); c.limb(V3(-0.40, 0.62, 0), V3(0.40, 0.62, 0), r, r, Paint.white)
            c.limb(V3(0, 0.16, 0), V3(0, -0.26, 0), r, r, Paint.white); c.limb(V3(-0.20, -0.28, 0), V3(0.20, -0.28, 0), r, r, Paint.white)
        }
        tube("neon-olive", 0x52D3C4) { c in c.limb(V3(-0.06, 0.34, 0), V3(0.30, 0.82, 0), 0.026, 0.026, Paint.white); c.ring(V3(0.04, 0.46, 0), 0.085, 0.030, Paint.white, turn: V3(.pi / 2, 0, 0), blend: 0.005) }
        return n
    }

    /// A basin with a model of Velia and her sister in steel hoops.
    static func fountain() -> SCNNode {
        let n = SCNNode()
        n.addChildNode(Workshop.node("fountain", cell: 0.035, finish: "enamel", material: Materials.enamel) { c in
            c.blend = 0.02
            c.drum(V3(0, 0.15, 0), radius: 0.97, height: 0.28, round: 0.04, Paint.concrete)
            c.carve(V3(0, 0.42, 0), V3(0.84, 0.24, 0.84), hex(0x9C8F78))
            c.drum(V3(0, 0.42, 0), radius: 0.20, top: 0.10, height: 0.6, round: 0.03, Paint.dark)
            c.ball(V3(0, 1.16, 0), 0.20, hex(0xC97A4C)); c.paintBox(V3(0, 1.16, 0), V3(0.3, 0.03, 0.3), hex(0xEBCBA0)); c.paintBox(V3(0, 1.25, 0), V3(0.3, 0.015, 0.3), hex(0xEBCBA0))
        })
        let hoops = SCNNode()
        for (r, turn, color) in [(CGFloat(0.44), V3(.pi / 2, 0, 0), UInt32(0xA9B2B7)), (0.40, V3(0.35, 0, 0.5), 0xC08A45), (0.36, V3(.pi / 2, 0, 1.2), 0xA9B2B7)] {
            let t = SCNTorus(ringRadius: r, pipeRadius: 0.022); t.ringSegmentCount = 72; t.materials = [Materials.clay(Paint.ns(color), rough: 0.3, metal: 0.5)]
            let hoop = SCNNode(geometry: t); hoop.simdEulerAngles = turn; hoops.addChildNode(hoop)
        }
        hoops.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 24)))
        n.add(hoops, at: V3(0, 1.16, 0))
        let water = SCNCylinder(radius: 0.84, height: 0.02); water.materials = [Materials.clay(Paint.ns(0x3A9EA6), rough: 0.06)]
        n.add(SCNNode(geometry: water), at: V3(0, 0.26, 0))
        return n
    }

    /// The second-hand colony ship: a stout lander with tanks round its waist.
    static func ship() -> SCNNode {
        let n = SCNNode()
        n.addChildNode(Workshop.node("ship", cell: 0.036, finish: "hull", material: { Materials.clay(.white, rough: 0.40, metal: 0.25, grain: .paint) }) { c in
            c.blend = 0.05
            let hull = hex(0xB9B7AF), dark = Paint.dark, steel = Paint.steel, orange = hex(0x6B7278)
            c.egg(V3(0, 2.7, 0), V3(1.10, 2.75, 1.10), hull)
            c.carveBox(V3(0, 0.2, 0), V3(2, 0.95, 2), round: 0, dark, blend: 0.04)
            c.drum(V3(0, 1.22, 0), radius: 0.98, height: 0.16, round: 0.04, dark)
            c.paintBox(V3(0, 5.20, 0), V3(1, 0.52, 1), hex(0x4A3A34)); c.paintBox(V3(0, 4.02, 0), V3(1.2, 0.035, 1.2), hex(0x8F4A33))
            // Plating: seams all round, darker panels where it has been replaced.
            for i in 0..<12 { let a = Float(i) / 12 * 2 * .pi; c.paintBox(V3(sin(a) * 1.05, 2.8, cos(a) * 1.05), V3(0.008, 1.25, 0.16), hex(0x77787A), turn: V3(0, a, 0), soft: 0.004) }
            for y in [Float(2.35), 2.95] { c.paintBox(V3(0, y, 0), V3(1.2, 0.008, 1.2), hex(0x77787A), soft: 0.004) }
            for (i, y) in [(1, Float(2.65)), (4, 3.25), (6, 2.0), (9, 2.65), (10, 3.25)] { let a = (Float(i) + 0.5) / 12 * 2 * .pi; c.paintBox(V3(sin(a) * 1.05, y, cos(a) * 1.05), V3(0.265, 0.29, 0.16), hex(0x96979A), turn: V3(0, a, 0), soft: 0.004) }
            for y in [Float(1.62), 3.55] { c.ring(V3(0, y, 0), 1.10 * sqrt(1 - pow((y - 2.7) / 2.75, 2)), 0.028, steel, blend: 0.01) }
            c.limb(V3(0, 5.3, 0), V3(0, 6.1, 0), 0.06, 0.018, steel, blend: 0.02); c.ring(V3(0, 5.72, 0), 0.13, 0.018, steel)
            // Landing legs with shock struts and pads.
            for i in 0..<3 {
                let d = around(i, 3, 1, turn: .pi / 3)
                c.limb(d * 0.86 + V3(0, 1.72, 0), d * 1.78 + V3(0, 0.22, 0), 0.115, 0.085, orange, blend: 0.03); c.limb(d * 0.62 + V3(0, 1.16, 0), d * 1.42 + V3(0, 0.75, 0), 0.055, 0.055, steel, blend: 0.02)
                c.drum(d * 1.82 + V3(0, 0.08, 0), radius: 0.34, top: 0.20, height: 0.14, round: 0.03, dark, blend: 0.02)
            }
            // Fuel spheres between the legs, and the engine bells.
            for i in 0..<3 { let p = around(i, 3, 0.98, 1.42, turn: 0); if i != 0 { c.ball(p, 0.46, Paint.bronze, blend: 0.02); c.ring(p, 0.465, 0.026, hull, blend: 0.006) } }
            for i in 0..<3 { let p = around(i, 3, 0.42, 0.86, turn: .pi / 3); c.drum(p, radius: 0.33, top: 0.17, height: 0.46, round: 0.02, steel, blend: 0.02); c.carve(p - V3(0, 0.30, 0), V3(0.28, 0.34, 0.28), hex(0x1C2226)) }
            // Hatch, bridge windows and a ladder.
            c.drum(V3(0, 2.0, 1.02), radius: 0.40, height: 0.14, round: 0.04, steel, turn: V3(.pi / 2, 0, 0), blend: 0.02)
            c.carve(V3(0, 2.0, 1.24), V3(0.32, 0.32, 0.16), hex(0x1F2A32))
            for i in 0..<5 { let a = (Float(i) - 2) * 0.36; let r: Float = 0.905; c.paintBox(V3(sin(a) * r, 4.34, cos(a) * r), V3(0.115, 0.13, 0.22), hex(0x22343F), turn: V3(0, a, 0), soft: 0.006); c.paintBox(V3(sin(a) * r, 4.40, cos(a) * r), V3(0.085, 0.030, 0.22), hex(0x8FD3DA), turn: V3(0, a, 0), soft: 0.006) }
            for s in [Float(1), -1] { c.limb(V3(0.16 * s, 0.1, 1.42), V3(0.16 * s, 1.55, 1.02), 0.026, 0.026, steel, blend: 0.005) }
            for i in 0..<6 { let t = Float(i) / 6; c.limb(V3(-0.16, 0.25 + t * 1.3, 1.38 - t * 0.36), V3(0.16, 0.25 + t * 1.3, 1.38 - t * 0.36), 0.020, 0.020, steel, blend: 0.005) }
            // Repairs by previous owners.
            c.box(V3(-0.74, 3.15, 0.78), V3(0.20, 0.16, 0.015), round: 0.015, hex(0x8C9A92), turn: V3(0, -0.76, 0.06), blend: 0.01); c.box(V3(0.86, 2.15, 0.64), V3(0.15, 0.19, 0.015), round: 0.015, hex(0xC9A25E), turn: V3(0, 0.93, -0.04), blend: 0.01)
            c.speckle(0.10, scale: 3)
        })
        return n
    }

    // MARK: Street furniture

    static func flag(_ player: Int) -> SCNNode {
        let n = SCNNode()
        n.addChildNode(Workshop.node("flagpole", cell: 0.025, finish: "enamel", material: Materials.enamel) { c in
            c.drum(V3(0, 0, 0), radius: 0.13, top: 0.09, height: 0.10, round: 0.02, Paint.dark)
            c.limb(V3(0, 0, 0), V3(0, 1.60, 0), 0.040, 0.030, hex(0xDCE1E3)); c.ball(V3(0, 1.64, 0), 0.05, Paint.bronze, blend: 0.01)
        })
        let cloth = SCNPlane(width: 0.86, height: 0.48)
        cloth.widthSegmentCount = 14
        let m = Materials.clay(Paint.player(player), rough: 0.8, glow: Paint.player(player), grain: .cloth)
        m.emission.intensity = 0.12
        m.isDoubleSided = true
        m.shaderModifiers?[.geometry] = """
        #pragma body
        float x = _geometry.position.x + 0.43;
        _geometry.position.z += sin(x * 6.0 - scn_frame.time * 4.5) * 0.08 * x;
        """
        cloth.materials = [m]
        n.add(SCNNode(geometry: cloth), at: V3(0.46, 1.32, 0))
        return n
    }

    /// Marks the corner of somebody's land, with a light in their colour.
    static func marker(_ player: Int) -> SCNNode {
        let n = Workshop.node("marker", cell: 0.02, finish: "metal", material: { Materials.clay(.white, rough: 0.4, metal: 0.4, grain: .metal) }) { c in
            c.blend = 0.01
            c.drum(V3(0, 0.02, 0), radius: 0.13, top: 0.09, height: 0.12, round: 0.02, Paint.dark); c.limb(V3(0, 0.05, 0), V3(0, 0.36, 0), 0.045, 0.040, Paint.steel); c.drum(V3(0, 0.46, 0), radius: 0.062, height: 0.03, round: 0.012, Paint.dark)
        }
        let g = SCNCylinder(radius: 0.05, height: 0.09); g.materials = [Materials.lamp(Paint.players[player % 4], 1.4)]
        let lamp = SCNNode(geometry: g); lamp.castsShadow = false
        n.add(lamp, at: V3(0, 0.40, 0))
        return n
    }

    static func saleSign() -> SCNNode {
        let n = SCNNode()
        n.addChildNode(Workshop.node("sale-post", cell: 0.025, finish: "enamel", material: Materials.enamel) { c in
            for x in [Float(-0.26), 0.26] { c.limb(V3(x, -0.2, 0), V3(x, 0.95, 0), 0.030, 0.030, Paint.steel) }
            c.box(V3(0, 0.95, 0), V3(0.38, 0.22, 0.02), round: 0.02, Paint.shell); c.paintBox(V3(0, 1.14, 0), V3(0.5, 0.045, 0.1), Paint.signal)
        })
        let c = coin(); c.simdScale = V3(repeating: 1.3); n.add(c, at: V3(0, 0.90, 0.07))
        return n
    }

    static func lamp() -> SCNNode {
        let n = SCNNode()
        n.addChildNode(Workshop.node("lamp", cell: 0.022, finish: "enamel", material: Materials.enamel) { c in
            c.blend = 0.02
            c.drum(V3(0, 0.05, 0), radius: 0.13, top: 0.09, height: 0.1, round: 0.02, Paint.dark)
            c.limb(V3(0, 0.1, 0), V3(0, 1.45, 0), 0.040, 0.028, Paint.shell)
            c.egg(V3(0, 1.64, 0), V3(0.26, 0.035, 0.26), Paint.rust, blend: 0.01)
            for i in 0..<3 { let p = around(i, 3, 0.10, 1.44); c.limb(p * V3(0.3, 1, 0.3), p + V3(0, 0.18, 0), 0.012, 0.012, Paint.dark) }
        })
        let g = SCNSphere(radius: 0.085); g.materials = [Materials.glow(Paint.ns(0xFFE9B4), 1.2)]
        n.add(SCNNode(geometry: g), at: V3(0, 1.54, 0))
        return n
    }

    /// Carries one end of the string of lights over the shops.
    static let mastHeight: Float = 2.62
    static func mast() -> SCNNode {
        let n = SCNNode()
        n.addChildNode(Workshop.node("mast", cell: 0.024, finish: "enamel", material: Materials.enamel) { c in
            c.blend = 0.02
            c.drum(V3(0, 0.07, 0), radius: 0.16, top: 0.11, height: 0.14, round: 0.02, Paint.dark)
            c.limb(V3(0, 0.1, 0), V3(0, mastHeight, 0), 0.050, 0.032, Paint.shell)
            c.paintBox(V3(0, 0.62, 0), V3(0.1, 0.07, 0.1), Paint.signal)
            c.drum(V3(0, mastHeight + 0.02, 0), radius: 0.062, height: 0.05, round: 0.015, Paint.dark)
        })
        n.add(bulb(0.045, 0xFFD58A, 0.9), at: V3(0, mastHeight + 0.12, 0))
        return n
    }

    static func planter(_ kind: Int) -> SCNNode {
        Workshop.node("planter\(kind % 3)", cell: 0.022) { c in
            c.blend = 0.012
            c.drum(V3(0, 0.09, 0), radius: 0.22, top: 0.25, height: 0.17, round: 0.02, Paint.concrete); c.carve(V3(0, 0.22, 0), V3(0.22, 0.07, 0.22), hex(0x6B5038))
            switch kind % 3 {
            case 0: for i in 0..<11 { let a = Float(i) * 2.399, out = 0.26 - Float(i) * 0.016, up = 0.26 + Float(i) * 0.022; c.limb(V3(0, 0.16, 0), V3(sin(a) * out, up, cos(a) * out), 0.045, 0.010, hex(i % 2 == 0 ? 0x5C8A86 : 0x7FA596)) }
            case 1: for (x, z, h) in [(Float(0), Float(0), Float(0.52)), (0.10, 0.05, 0.36), (-0.09, 0.06, 0.30)] { c.limb(V3(x, 0.15, z), V3(x, h, z), 0.06, 0.05, hex(0x6F8F6E)); c.ball(V3(x, h + 0.05, z), 0.03, hex(0xC65B34)) }
            default: for i in 0..<9 { let a = Float(i) * 2.399, r = 0.05 + Float(i % 3) * 0.05, t = V3(sin(a) * r * 1.6, 0.42 + Float(i % 3) * 0.06, cos(a) * r * 1.6); c.limb(V3(sin(a) * r, 0.15, cos(a) * r), t, 0.014, 0.010, hex(0x8C8B57)); c.egg(t, V3(0.026, 0.055, 0.026), hex(0xD88A55)) }
            }
        }
    }

    /// Where the benches round the campfire stand.
    static let benches: [SIMD2<Float>] = (0..<3).map { let a = Float($0) * 2.1 + 0.6; return SIMD2(sin(a), cos(a)) * 1.05 }
    static func campfire() -> SCNNode {
        let n = SCNNode()
        n.addChildNode(Workshop.node("campfire", cell: 0.022) { c in
            c.blend = 0.02
            for i in 0..<9 { c.box(around(i, 9, 0.36, 0.05), V3(0.055, 0.04, 0.05), round: 0.035, hex(i % 2 == 0 ? 0xA97753 : 0x8F6347), turn: V3(0, Float(i), 0.1)) }
            for i in 0..<4 { c.limb(around(i, 4, 0.27, 0.04), V3(0, 0.30, 0), 0.05, 0.04, hex(0x5E4433)) }
        })
        for (d, size) in [(V3(0, 0.05, 0), Float(0.52)), (V3(-0.10, 0.04, 0.05), 0.36), (V3(0.11, 0.04, 0.03), 0.33)] { n.add(Vapour.fire().scaled(size), at: d) }
        n.add(Vapour.glow(0xFF8A3A).scaled(0.9), at: V3(0, 0.35, 0))
        let light = SCNLight(); light.type = .omni; light.color = Paint.ns(0xFF8A3A); light.intensity = 9; light.attenuationEndDistance = 5; light.attenuationFalloffExponent = 2
        let lit = SCNNode(); lit.light = light; n.add(lit, at: V3(0, 1.0, 0))
        // Cargo crates make good benches.
        for (i, p) in benches.enumerated() {
            let crate = Workshop.node("crate", cell: 0.028, finish: "enamel", material: Materials.enamel) { c in
                c.box(V3(0, 0.15, 0), V3(0.34, 0.13, 0.17), round: 0.02, hex(0xC9AE78)); for x in [Float(-0.22), 0.22] { c.box(V3(x, 0.15, 0), V3(0.025, 0.145, 0.185), round: 0.01, Paint.dark) }
                c.paintBox(V3(0, 0.15, 0.19), V3(0.12, 0.05, 0.05), Paint.signal)
            }
            crate.simdEulerAngles = V3(0, Float(i) * 2.1 + 0.6, 0)
            n.add(crate, at: V3(p.x, 0, p.y))
        }
        return n
    }

    /// Where spare haulers stand on charge. The gate, where a post is missing, faces the square.
    static let fence: Float = 1.30
    static func corral() -> SCNNode {
        let n = Workshop.node("corral", cell: 0.03, finish: "enamel", material: Materials.enamel) { c in
            c.blend = 0.012
            let posts = (0..<9).map { i -> V3 in let a = (Float(i) / 5 - 0.3) * .pi; return V3(sin(a), 0, cos(a)) * fence }
            for (i, p) in posts.enumerated() {
                c.drum(p + V3(0, 0.28, 0), radius: 0.045, height: 0.72, round: 0.012, Paint.steel)
                c.paintBox(p + V3(0, 0.50, 0), V3(0.1, 0.06, 0.1), Paint.dark)
                if i + 1 < posts.count { for y in [Float(0.24), 0.44] { c.limb(p + V3(0, y, 0), posts[i + 1] + V3(0, y, 0), 0.026, 0.026, Paint.steel) } }
            }
            // Charging post, cable and crates.
            c.box(V3(0.52, 0.34, -0.62), V3(0.15, 0.34, 0.11), round: 0.03, Paint.shell); c.paintBox(V3(0.52, 0.52, -0.5), V3(0.10, 0.07, 0.05), hex(0x43CFC4)); c.tube([V3(0.52, 0.30, -0.50), V3(0.40, 0.05, -0.30), V3(0.05, 0.04, -0.25), V3(-0.10, 0.22, -0.10)], 0.028, 0.028, Paint.dark)
            c.box(V3(-0.15, 0.13, -0.80), V3(0.17, 0.12, 0.13), round: 0.015, hex(0xC9AE78), turn: V3(0, 0.4, 0))
        }
        for i in stride(from: 0, to: 9, by: 2) { let a = (Float(i) / 5 - 0.3) * .pi; n.add(bulb(0.030, 0xFFC062, 0.8), at: V3(sin(a) * fence, 0.70, cos(a) * fence)) }
        return n
    }

    /// A cable with working lights, hung between two points.
    static func bunting(from a: V3, to b: V3) -> SCNNode {
        let n = SCNNode()
        let count = 26
        func hang(_ t: Float) -> V3 { mix(a, b, t) - V3(0, sin(t * .pi) * 0.75, 0) }
        var cable = Mesh()
        for i in 0..<count {
            let p = hang(Float(i) / Float(count)), q = hang(Float(i + 1) / Float(count)), k = UInt32(cable.positions.count)
            for v in [p, p + V3(0, 0.035, 0), q, q + V3(0, 0.035, 0)] { cable.positions.append(v); cable.normals.append(V3(0, 0, 1)); cable.colors.append(Paint.dark) }
            cable.indices += [k, k + 2, k + 1, k + 1, k + 2, k + 3]
        }
        let m = Materials.clay(.white, rough: 0.7); m.isDoubleSided = true
        n.addChildNode(SCNNode(geometry: cable.geometry(m)))
        let globe = SCNSphere(radius: 0.042); globe.segmentCount = 16; globe.materials = [Materials.lamp(0xFFD9A0, 0.9)]
        for i in 0..<(count / 2) { let l = SCNNode(geometry: globe); l.castsShadow = false; n.add(l, at: hang((Float(i) + 0.5) / Float(count / 2)) - V3(0, 0.07, 0)) }
        return n
    }

    // MARK: Text in the world

    private static var labels: [String: (NSImage, CGSize)] = [:]
    /// An enamel plate with heavy type that always faces the camera.
    static func label(_ text: String, size: Float, ink: UInt32, plate: UInt32?) -> SCNNode {
        let key = "\(text)|\(ink)|\(plate ?? 0)"
        let (image, pixels) = labels[key] ?? {
            let string = NSAttributedString(string: text, attributes: [.font: Lettering.plate(76), .kern: 1.5, .foregroundColor: Paint.ns(ink)])
            let t = string.size()
            let w = Int(t.width) + 64, h = 140
            let image = Canvas.image(w, h, flipped: false) { c, size in
                if let plate {
                    c.saveGState()
                    c.setShadow(offset: CGSize(width: 0, height: -3), blur: 12, color: Paint.ns(0x0E171E, 0.55).cgColor)
                    c.setFillColor(Paint.ns(plate).cgColor)
                    c.addPath(CGPath(roundedRect: CGRect(x: 12, y: 13, width: size.width - 24, height: size.height - 26), cornerWidth: 16, cornerHeight: 16, transform: nil)); c.fillPath()
                    c.restoreGState()
                }
                string.draw(at: CGPoint(x: (size.width - t.width) / 2, y: (size.height - t.height) / 2 + 2))
            }
            return (image, CGSize(width: w, height: h))
        }()
        labels[key] = (image, pixels)
        let plane = SCNPlane(width: CGFloat(size) * pixels.width / pixels.height, height: CGFloat(size))
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = image
        m.diffuse.mipFilter = .linear
        m.readsFromDepthBuffer = false
        m.writesToDepthBuffer = false
        plane.materials = [m]
        let n = SCNNode(geometry: plane)
        n.castsShadow = false
        n.renderingOrder = 50
        let holder = SCNNode()
        n.constraints = [SCNBillboardConstraint()]
        holder.addChildNode(n)
        return holder
    }
}
