import SceneKit
import simd
import Forge
import GameCore

/// Trees, crops, goods, houses and the odd spaceship.
enum Props {
    private static func hex(_ v: UInt32) -> V3 { Paint.hex(v) }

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
                    c.limb(V3(sin(a) * q * 0.10, -0.26, cos(a) * q * 0.10), V3(sin(a) * q * 0.05, -0.04, cos(a) * q * 0.05), 0.022, 0.018, hex(0xE0A92C))
                    c.limb(V3(sin(a) * q * 0.05, -0.04, cos(a) * q * 0.05), top, 0.018, 0.018, hex(0xF2C03A))
                    for j in 0..<4 { c.egg(top + V3(sin(a) * q * 0.02 * Float(j), Float(j) * 0.042, cos(a) * q * 0.02 * Float(j)), V3(0.036, 0.032, 0.036), hex(0xFFD24A), blend: 0.006) }
                }
                c.ring(V3(0, -0.05, 0), 0.085, 0.030, hex(0xE8503A))
            }
        case .voltite:
            let n = SCNNode()
            n.addChildNode(Workshop.node("goods-voltite", cell: 0.012, finish: "metal", material: { Materials.clay(.white, rough: 0.3, metal: 0.3) }) { c in
                for y in [Float(-0.20), 0.20] { c.drum(V3(0, y, 0), radius: 0.15, height: 0.07, round: 0.02, hex(0x4A5070)) }
                c.drum(V3(0, 0.26, 0), radius: 0.06, height: 0.05, round: 0.012, hex(0xFFCB45))
                for i in 0..<3 { let a = Float(i) / 3 * 2 * .pi; c.limb(V3(sin(a) * 0.145, -0.2, cos(a) * 0.145), V3(sin(a) * 0.145, 0.2, cos(a) * 0.145), 0.014, 0.014, hex(0xC7CEDB)) }
            })
            let core = SCNCylinder(radius: 0.115, height: 0.36)
            core.materials = [Materials.lamp(0x2FE3D0)]
            n.addChildNode(SCNNode(geometry: core))
            return n
        case .ferrite:
            return Workshop.node("goods-ferrite", cell: 0.013, finish: "ore", material: { Materials.clay(.white, rough: 0.34, metal: 0.35) }) { c in
                c.blend = 0.01
                func bar(_ p: V3, _ turn: Float, _ col: UInt32) {
                    c.box(p, V3(0.20, 0.045, 0.085), round: 0.022, hex(col), turn: V3(0, turn, 0))
                    c.paint(p + V3(0, 0.06, 0), V3(0.15, 0.03, 0.05), hex(0xFFB385), turn: V3(0, turn, 0), soft: 0.012)
                }
                bar(V3(0, -0.15, 0.11), 0, 0xE06A35); bar(V3(0, -0.15, -0.11), 0, 0xC9562A); bar(V3(0, -0.005, 0), 0.12, 0xF07F46)
            }
        case .lumite:
            let n = SCNNode()
            n.add(Critters.crystals(scale: 0.75), at: V3(0, -0.28, 0))
            return n
        }
    }

    static func coin() -> SCNNode {
        Workshop.node("coin", cell: 0.010, finish: "gold", material: { Materials.clay(.white, rough: 0.22, metal: 0.55) }) { c in
            c.drum(.zero, radius: 0.13, height: 0.03, round: 0.012, hex(0xFFC93A), turn: V3(.pi / 2, 0, 0))
            c.ring(.zero, 0.115, 0.022, hex(0xFFDD6B), turn: V3(.pi / 2, 0, 0), blend: 0.005)
            for z in [Float(0.028), -0.028] { c.box(V3(0, 0, z), V3(0.014, 0.055, 0.004), round: 0.006, hex(0xFFE99A), blend: 0.004) }
        }
    }

    // MARK: Plants

    /// The sculpted mesh behind a prop, for planting whole forests at once.
    static func treeMesh(_ kind: Int) -> Mesh {
        _ = tree(kind)
        let (key, cell): (String, Float) = [("tree-puff", 0.05), ("tree-spiral", 0.045), ("tree-shroom", 0.045), ("tree-umbrella", 0.05), ("tree-coral", 0.04)][kind % 5]
        return Workshop.mesh(key, cell: cell) { _ in }
    }
    static func tuftMesh(_ kind: Int) -> Mesh {
        _ = tuft(kind)
        let (key, cell): (String, Float) = [("tuft-grass", 0.03), ("tuft-daisy", 0.025), ("tuft-rock", 0.04), ("tuft-bells", 0.025)][kind % 4]
        return Workshop.mesh(key, cell: cell) { _ in }
    }
    static func cropMesh(_ r: Resource) -> Mesh {
        if r == .lumite { return Workshop.mesh("crop-lumite", cell: 0.022) { c in
            c.blend = 0.01
            for (p, h, lean) in [(V3(0, 0, 0), Float(0.62), V3(0.03, 0, 0)), (V3(0.15, 0, 0.05), 0.40, V3(0.16, 0, 0.04)), (V3(-0.15, 0, 0.04), 0.46, V3(-0.17, 0, 0.05)), (V3(0.03, 0, 0.16), 0.30, V3(0.02, 0, 0.16))] {
                c.limb(p - V3(0, 0.1, 0), p + lean + V3(0, h, 0), 0.085, 0.07, hex(0xB866FF)); c.limb(p + lean + V3(0, h, 0), p + lean * 1.25 + V3(0, h + 0.13, 0), 0.065, 0.008, hex(0xE9B8FF))
            }
        } }
        _ = crop(r, 0)
        let (key, cell): (String, Float) = switch r { case .grain: ("crop-grain", 0.022); case .voltite: ("crop-voltite", 0.022); default: ("crop-ferrite", 0.028) }
        return Workshop.mesh(key, cell: cell) { _ in }
    }
    static func cropMaterial(_ r: Resource) -> SCNMaterial {
        switch r {
        case .grain: return Materials.clay(.white, rough: 0.7)
        case .voltite: return Materials.clay(.white, rough: 0.3, metal: 0.15)
        case .ferrite: return Materials.clay(.white, rough: 0.45, metal: 0.2)
        case .lumite:
            let m = Materials.clay(.white, rough: 0.12, glow: Paint.ns(0x7A2FD0)); m.emission.intensity = 0.4; return m
        }
    }

    static func tree(_ kind: Int) -> SCNNode {
        switch kind % 5 {
        case 0: // Puffball tree
            return Workshop.node("tree-puff", cell: 0.05) { c in
                c.blend = 0.12
                c.tube([V3(0, -0.2, 0), V3(0.08, 0.7, 0), V3(-0.04, 1.5, 0.04)], 0.19, 0.11, hex(0xA8704A))
                for (p, r) in [(V3(0, 2.0, 0), Float(0.72)), (V3(0.52, 1.75, 0.15), 0.46), (V3(-0.50, 1.82, -0.1), 0.50), (V3(0.06, 2.48, -0.1), 0.46), (V3(0.0, 1.75, 0.5), 0.40)] { c.ball(p, r, hex(0xFF8FB8), blend: 0.16) }
                for i in 0..<16 { let a = Float(i) * 2.4; let y = 1.65 + Float(i % 6) * 0.17; c.paint(V3(sin(a) * 0.72, y, cos(a) * 0.66), V3(repeating: 0.12), hex(0xFFC2D8), soft: 0.05) }
                c.roughen(0.035, scale: 5)
            }
        case 1: // Spiral fern
            return Workshop.node("tree-spiral", cell: 0.045) { c in
                c.blend = 0.05
                var points: [V3] = [V3(0, -0.2, 0), V3(0.05, 0.8, 0), V3(0, 1.6, 0)]
                for i in 0..<12 { let a = Float(i) * 0.62, r = 0.62 * (1 - Float(i) / 12.5); points.append(V3(0.62 - cos(a) * r, 2.15 + sin(a) * r, 0)) }
                c.tube(points, 0.17, 0.045, hex(0x3FB8A0))
                for i in 0..<6 { c.ball(V3(0.03, 0.35 + Float(i) * 0.24, 0.12 - Float(i) * 0.008), 0.055, hex(0xA4F0D5), blend: 0.03) }
                c.paint(V3(0.62, 2.15, 0), V3(0.34, 0.34, 0.3), hex(0x8FE8C8), soft: 0.08)
            }
        case 2: // Giant mushroom
            return Workshop.node("tree-shroom", cell: 0.045) { c in
                c.blend = 0.05
                c.egg(V3(0, 1.55, 0), V3(0.85, 0.52, 0.85), hex(0xFF7A4D))
                c.carve(V3(0, 1.10, 0), V3(0.95, 0.38, 0.95), hex(0xFFE5C9), blend: 0.05)
                c.tube([V3(0, -0.2, 0), V3(0.06, 0.6, 0.03), V3(0, 1.45, 0)], 0.25, 0.15, hex(0xFFF3DE), blend: 0.06)
                c.ring(V3(0.03, 0.92, 0.02), 0.19, 0.055, hex(0xFFE3C0))
                for i in 0..<9 { let a = Float(i) * 2.399, r = 0.66 * sqrt(Float(i) / 9); c.paint(V3(sin(a) * r, 1.55 + 0.52 * sqrt(1 - r * r / 0.73), cos(a) * r), V3(repeating: 0.13 - r * 0.04), hex(0xFFF6DA), soft: 0.02) }
            }
        case 3: // Layered umbrella tree
            return Workshop.node("tree-umbrella", cell: 0.05) { c in
                c.blend = 0.06
                c.limb(V3(0, -0.2, 0), V3(0, 2.3, 0), 0.15, 0.07, hex(0x8D5F8E))
                for (y, r, col) in [(Float(0.95), Float(0.80), UInt32(0x4FBF5B)), (1.50, 0.64, 0x6FD36A), (2.0, 0.46, 0x97E57A), (2.42, 0.26, 0xC5F28C)] { c.egg(V3(0, y, 0), V3(r, 0.17, r), hex(col), blend: 0.04); c.carve(V3(0, y - 0.19, 0), V3(r * 0.92, 0.12, r * 0.92), hex(0x2F8B4D), blend: 0.03) }
                c.limb(V3(0, -0.2, 0), V3(0, 2.3, 0), 0.14, 0.06, hex(0x8D5F8E))
            }
        default: // Coral bush
            return Workshop.node("tree-coral", cell: 0.04) { c in
                c.blend = 0.06
                for i in 0..<9 {
                    let a = Float(i) / 9 * 2 * .pi, lean = i % 2 == 0 ? Float(0.50) : 0.26
                    let mid = V3(sin(a) * lean * 0.5, 0.45, cos(a) * lean * 0.5), top = V3(sin(a) * lean, 0.85 + Float(i % 3) * 0.16, cos(a) * lean)
                    c.tube([V3(0, -0.1, 0), mid, top], 0.10, 0.062, hex(0x9C7BFF))
                    c.ball(top, 0.095, hex(0xFFE27A), blend: 0.02)
                }
            }
        }
    }

    static func tuft(_ kind: Int) -> SCNNode {
        switch kind % 4 {
        case 0:
            return Workshop.node("tuft-grass", cell: 0.03) { c in
                c.blend = 0.03
                for i in 0..<7 { let a = Float(i) * 0.9; c.tube([V3(sin(a) * 0.05, -0.05, cos(a) * 0.05), V3(sin(a) * 0.10, 0.17, cos(a) * 0.10), V3(sin(a) * 0.23, 0.28 + Float(i % 3) * 0.05, cos(a) * 0.23)], 0.035, 0.010, hex(i % 2 == 0 ? 0x57B957 : 0x86D65E)) }
            }
        case 1:
            return Workshop.node("tuft-daisy", cell: 0.025) { c in
                c.blend = 0.012
                for (j, q) in [V3(0, 0, 0), V3(0.20, 0, 0.09), V3(-0.15, 0, 0.16)].enumerated() {
                    let h = 0.26 - Float(j) * 0.05
                    c.limb(q - V3(0, 0.05, 0), q + V3(0, h, 0), 0.016, 0.014, hex(0x5BB44E))
                    for i in 0..<6 { let a = Float(i) / 6 * 2 * .pi; c.egg(q + V3(sin(a) * 0.075, h + 0.01, cos(a) * 0.075), V3(0.048, 0.016, 0.048), hex([0xFFFFFF, 0xFFD6EA, 0xD9E8FF][j])) }
                    c.ball(q + V3(0, h + 0.015, 0), 0.040, hex(0xFFC52E))
                }
            }
        case 2:
            return Workshop.node("tuft-rock", cell: 0.04) { c in
                c.blend = 0.05
                c.egg(V3(0, 0.08, 0), V3(0.27, 0.19, 0.22), hex(0xC9B9D6)); c.egg(V3(0.24, 0.04, 0.10), V3(0.14, 0.11, 0.13), hex(0xB3A2C6)); c.egg(V3(-0.12, 0.05, 0.19), V3(0.10, 0.08, 0.09), hex(0xDACCE4))
                c.paint(V3(-0.02, 0.25, 0), V3(0.18, 0.07, 0.15), hex(0x8CCB6A), soft: 0.04)
                c.roughen(0.03, scale: 7)
            }
        default:
            return Workshop.node("tuft-bells", cell: 0.025) { c in
                c.blend = 0.02
                for i in 0..<3 {
                    let a = Float(i) * 2.1
                    let tip = V3(sin(a) * 0.17, 0.30 + Float(i) * 0.05, cos(a) * 0.17)
                    c.tube([V3(0, -0.05, 0), V3(sin(a) * 0.04, 0.24, cos(a) * 0.04), tip], 0.020, 0.014, hex(0x4DA86B))
                    c.drum(tip - V3(0, 0.045, 0), radius: 0.062, top: 0.026, height: 0.075, round: 0.012, hex(0x54B4FF))
                    c.ball(tip - V3(0, 0.10, 0), 0.020, hex(0xFFE066))
                }
            }
        }
    }

    static func cloud(_ kind: Int) -> SCNNode {
        Workshop.node("cloud\(kind % 3)", cell: 0.11, finish: "cloud", material: {
            let m = Materials.clay(.white, rough: 1, glow: Paint.ns(0xE9F1FF)); m.emission.intensity = 0.35; return m
        }) { c in
            c.blend = 0.5
            var seed = Float(kind % 3) * 3.1
            for i in 0..<7 { seed += 1.7; c.egg(V3((Float(i) - 3) * 0.75, sin(seed) * 0.22, cos(seed) * 0.4), V3(0.85, 0.55 + abs(sin(seed * 2)) * 0.35, 0.65)) }
            c.egg(V3(0, -0.28, 0), V3(2.3, 0.28, 0.75))
        }
    }

    // MARK: Crops, as they stand on a working plot

    static func crop(_ r: Resource, _ index: Int) -> SCNNode {
        switch r {
        case .grain:
            return Workshop.node("crop-grain", cell: 0.022) { c in
                c.blend = 0.012
                for i in 0..<5 {
                    let a = Float(i) * 1.3, q = V3(sin(a) * 0.11, -0.05, cos(a) * 0.11), top = q + V3(sin(a) * 0.07, 0.55, cos(a) * 0.07)
                    c.limb(q, top, 0.020, 0.016, hex(0xA9C846))
                    for j in 0..<5 { c.egg(top + V3(0, Float(j) * 0.045, 0), V3(0.048, 0.038, 0.048), hex(j == 4 ? 0xFFE58A : 0xFFC83D), blend: 0.008) }
                }
            }
        case .voltite:
            let n = SCNNode()
            n.addChildNode(Workshop.node("crop-voltite", cell: 0.022, finish: "metal", material: { Materials.clay(.white, rough: 0.3, metal: 0.2) }) { c in
                c.blend = 0.012
                c.limb(V3(0, -0.05, 0), V3(0, 0.52, 0), 0.035, 0.028, hex(0xDCE3EF))
                for i in 0..<5 {
                    let a = Float(i) / 5 * 2 * .pi
                    c.egg(V3(sin(a) * 0.20, 0.60, cos(a) * 0.20), V3(0.10, 0.018, 0.145), hex(0x2B6FD6), turn: V3(-0.45, a, 0))
                    c.paint(V3(sin(a) * 0.21, 0.64, cos(a) * 0.21), V3(0.06, 0.06, 0.10), hex(0x63C1FF), turn: V3(-0.45, a, 0), soft: 0.01)
                }
                c.ball(V3(0, 0.62, 0), 0.095, hex(0x4DF2DE))
            })
            return n
        case .ferrite:
            return Workshop.node("crop-ferrite", cell: 0.028, finish: "ore", material: { Materials.clay(.white, rough: 0.45, metal: 0.2) }) { c in
                c.blend = 0.04
                c.egg(V3(0, 0.06, 0), V3(0.30, 0.22, 0.27), hex(0x8A6A72)); c.egg(V3(0.19, 0.02, 0.15), V3(0.17, 0.14, 0.15), hex(0x765A66))
                for p in [V3(0.02, 0.26, 0.05), V3(-0.15, 0.17, 0.14), V3(0.18, 0.14, 0.20), V3(0.10, 0.18, -0.13)] { c.ball(p, 0.075, hex(0xFF8A45), blend: 0.015) }
                c.roughen(0.03, scale: 9)
            }
        case .lumite:
            return Critters.crystals(scale: 0.95)
        }
    }

    // MARK: Haven

    enum House: String, CaseIterable { case grain, voltite, ferrite, lumite, saloon, survey, deed }

    /// Shops are little characters themselves: the sign says it all.
    static func house(_ h: House) -> SCNNode {
        let n = SCNNode()
        func shop(_ wall: UInt32, _ roof: UInt32, _ trim: UInt32) {
            n.addChildNode(Workshop.node("house-\(h.rawValue)", cell: 0.027) { c in
                c.blend = 0.03
                let wallColor = hex(wall), roofColor = hex(roof), trimColor = hex(trim), wood = hex(0xA8704A)
                // Soft, sagging roof over a round cottage.
                c.egg(V3(0, 1.66, 0), V3(1.20, 0.66, 1.20), roofColor)
                c.carveBox(V3(0, 1.15, 0), V3(1.5, 0.34, 1.5), round: 0, trimColor, blend: 0.05)
                for i in 0..<7 { // shingles
                    let a = Float(i) / 7 * 2 * .pi + 0.2
                    c.paint(V3(sin(a) * 0.80, 1.98, cos(a) * 0.80), V3(0.16, 0.16, 0.16), trimColor, soft: 0.02)
                }
                c.drum(V3(0, 0.76, 0), radius: 0.86, top: 0.78, height: 1.5, round: 0.09, wallColor)
                for i in 0..<9 { // timber frame
                    let a = Float(i) / 9 * 2 * .pi + .pi / 9
                    c.limb(V3(sin(a) * 0.95, 0.05, cos(a) * 0.95), V3(sin(a) * 0.87, 1.48, cos(a) * 0.87), 0.040, 0.036, wood, blend: 0.012)
                }
                for i in 0..<20 { // scalloped eaves
                    let a = Float(i) / 20 * 2 * .pi
                    c.ball(V3(sin(a) * 1.16, 1.50, cos(a) * 1.16), 0.135, i % 2 == 0 ? roofColor : trimColor, blend: 0.012)
                }
                // Round door, step and crooked chimney.
                c.box(V3(0, 0.46, 0.88), V3(0.25, 0.44, 0.05), round: 0.10, trimColor, blend: 0.02)
                c.carveBox(V3(0, 0.44, 1.06), V3(0.20, 0.40, 0.14), round: 0.08, hex(0x5A3A63), blend: 0.008)
                c.box(V3(0, 0.0, 1.16), V3(0.36, 0.03, 0.16), round: 0.035, hex(0xE7D3B4))
                c.limb(V3(0.60, 1.85, -0.35), V3(0.70, 2.42, -0.35), 0.13, 0.14, hex(0xD9B49A))
                c.ring(V3(0.70, 2.44, -0.35), 0.13, 0.050, hex(0xB08770))
                c.roughen(0.010, scale: 5)
                c.speckle(0.08, scale: 5)
            })
            for s in [Float(1), -1] {
                let a = 0.66 * s
                let window = Workshop.node("window-\(h.rawValue)", cell: 0.018) { c in
                    c.blend = 0.008
                    c.ring(V3(0, 0, 0), 0.175, 0.035, hex(trim), turn: V3(.pi / 2, 0, 0))
                    c.drum(.zero, radius: 0.16, height: 0.02, round: 0.01, hex(0xFFE27A), turn: V3(.pi / 2, 0, 0))
                    c.limb(V3(0, -0.16, 0.02), V3(0, 0.16, 0.02), 0.014, 0.014, hex(trim)); c.limb(V3(-0.16, 0, 0.02), V3(0.16, 0, 0.02), 0.014, 0.014, hex(trim))
                    c.box(V3(0, -0.25, 0.06), V3(0.17, 0.04, 0.05), round: 0.02, hex(0xA8704A))
                    for i in 0..<4 { c.ball(V3(Float(i) * 0.10 - 0.15, -0.17, 0.07), 0.052, hex([0xFF5A7A, 0xFFD23F, 0xFFFFFF, 0xFF8FC0][i])) }
                }
                n.add(window, at: V3(sin(a) * 0.945, 0.98, cos(a) * 0.945))
                window.simdEulerAngles = V3(0, a, 0)
            }
        }
        func sign(_ model: SCNNode, _ scale: Float) {
            model.simdScale = V3(repeating: scale)
            n.add(model, at: V3(0, 2.62, 0.25))
            model.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 7)))
        }
        switch h {
        case .grain: shop(0xFFE9B8, 0x7CBF4B, 0xFFD15C); sign(goods(.grain), 1.5)
        case .voltite: shop(0xD6F5F0, 0x2BB7C4, 0xFFFFFF); sign(goods(.voltite), 1.5)
        case .ferrite: shop(0xF6CDB0, 0xD95B3B, 0xFFC46B); sign(goods(.ferrite), 1.6)
        case .lumite: shop(0xEBD7FF, 0x8A4FE0, 0xFFB8F0); sign(goods(.lumite), 1.4)
        case .saloon:
            shop(0xFFC9D6, 0xC93F73, 0xFFE27A)
            sign(Workshop.node("sign-mug", cell: 0.022) { c in
                c.drum(V3(0, -0.02, 0), radius: 0.23, height: 0.46, round: 0.04, hex(0xFFB52E))
                c.ring(V3(0.28, -0.02, 0), 0.14, 0.045, hex(0xFFE7B0), turn: V3(.pi / 2, 0, 0))
                for i in 0..<8 { let a = Float(i) / 8 * 2 * .pi; c.ball(V3(sin(a) * 0.17, 0.25, cos(a) * 0.17), 0.11, Paint.white, blend: 0.05) }
                c.ball(V3(0, 0.30, 0), 0.15, Paint.white, blend: 0.05)
            }, 1.1)
        case .survey:
            shop(0xDCE6FF, 0x4C6FE0, 0xFFD98A)
            sign(Workshop.node("sign-scope", cell: 0.020, finish: "metal", material: { Materials.clay(.white, rough: 0.35, metal: 0.25) }) { c in
                c.blend = 0.01
                c.limb(V3(-0.30, -0.10, 0), V3(0.12, 0.10, 0), 0.10, 0.13, hex(0xF2B134)); c.drum(V3(0.28, 0.175, 0), radius: 0.17, height: 0.16, round: 0.02, hex(0x4C6FE0), turn: V3(0, 0, -1.12))
                for a in [Float(-0.5), 0.5] { c.limb(V3(-0.05, 0, 0), V3(sin(a) * 0.3, -0.40, cos(a) * 0.15), 0.03, 0.025, hex(0x8D5F3E)) }
                c.limb(V3(-0.05, 0, 0), V3(0, -0.40, -0.25), 0.03, 0.025, hex(0x8D5F3E))
            }, 1.2)
        case .deed:
            shop(0xFFF0DC, 0x9A6BD0, 0xFFCF6B)
            sign(Workshop.node("sign-scroll", cell: 0.018) { c in
                c.blend = 0.01
                c.box(V3(0, 0, 0), V3(0.20, 0.25, 0.012), round: 0.012, hex(0xFFF3D0)); c.limb(V3(-0.25, 0.27, 0), V3(0.25, 0.27, 0), 0.055, 0.055, hex(0xF2D9A0)); c.limb(V3(-0.25, -0.27, 0), V3(0.25, -0.27, 0), 0.055, 0.055, hex(0xF2D9A0))
                for i in 0..<3 { c.box(V3(0, 0.12 - Float(i) * 0.09, 0), V3(0.13, 0.010, 0.026), round: 0.004, hex(0x8D6B4A)) }
                c.ball(V3(0.10, -0.17, 0.02), 0.055, hex(0xE23B3B))
            }, 1.2)
        }
        return n
    }

    static func fountain() -> SCNNode {
        let n = SCNNode()
        n.addChildNode(Workshop.node("fountain", cell: 0.035) { c in
            c.blend = 0.04
            c.drum(V3(0, 0.16, 0), radius: 0.95, height: 0.30, round: 0.06, hex(0xFFE9D0))
            c.carve(V3(0, 0.42, 0), V3(0.82, 0.24, 0.82), hex(0xF1D2B4))
            c.drum(V3(0, 0.50, 0), radius: 0.13, height: 0.9, round: 0.04, hex(0xFFE9D0))
            c.egg(V3(0, 0.98, 0), V3(0.42, 0.12, 0.42), hex(0xFFD9B5)); c.carve(V3(0, 1.10, 0), V3(0.36, 0.10, 0.36), hex(0xF1D2B4))
            // Somebody carved a Grummle on top.
            c.ball(V3(0, 1.20, 0), 0.19, hex(0xB79CE8)); c.limb(V3(0.08, 1.36, 0), V3(0.16, 1.50, 0), 0.035, 0.012, hex(0xFFE7B8)); c.limb(V3(-0.08, 1.36, 0), V3(-0.16, 1.50, 0), 0.035, 0.012, hex(0xFFE7B8))
            for s in [Float(1), -1] { c.ball(V3(0.06 * s, 1.27, 0.14), 0.038, hex(0xFFD23F), blend: 0.006) }
        })
        let water = SCNCylinder(radius: 0.82, height: 0.02); water.materials = [Materials.clay(Paint.ns(0x4FD3F0), rough: 0.08)]
        n.add(SCNNode(geometry: water), at: V3(0, 0.28, 0))
        return n
    }

    /// The second-hand colony ship: part teapot, part whale.
    static func ship() -> SCNNode {
        let n = SCNNode()
        n.addChildNode(Workshop.node("ship", cell: 0.036, finish: "metal", material: { Materials.clay(.white, rough: 0.35, metal: 0.18) }) { c in
            c.blend = 0.14
            let cream = hex(0xFFF4E0), red = hex(0xF0503C), teal = hex(0x2BB7C4), steel = hex(0x59607C), gold = hex(0xFFC145)
            c.egg(V3(0, 2.5, 0), V3(1.25, 1.95, 1.25), cream)
            c.egg(V3(0, 4.1, 0), V3(0.62, 0.85, 0.62), red, blend: 0.10)
            c.limb(V3(0, 4.8, 0), V3(0, 5.5, 0), 0.07, 0.03, steel); c.ball(V3(0, 5.5, 0), 0.12, gold, blend: 0.02)
            c.paintBox(V3(0, 1.75, 0), V3(2, 0.11, 2), red, soft: 0.02); c.paintBox(V3(0, 1.45, 0), V3(2, 0.06, 2), teal, soft: 0.02)
            for i in 0..<3 {
                let a = Float(i) / 3 * 2 * .pi + .pi / 3
                let d = V3(sin(a), 0, cos(a))
                c.tube([d * 0.95 + V3(0, 1.6, 0), d * 1.65 + V3(0, 1.0, 0), d * 1.9 + V3(0, 0.10, 0)], 0.26, 0.14, red)
                c.egg(d * 1.9 + V3(0, 0.08, 0), V3(0.30, 0.09, 0.30), steel, blend: 0.04)
            }
            c.drum(V3(0, 0.62, 0), radius: 0.62, top: 0.42, height: 0.45, round: 0.04, steel, blend: 0.03)
            c.carve(V3(0, 0.36, 0), V3(0.50, 0.30, 0.50), hex(0x2A2438))
            // Hatch and portholes.
            c.drum(V3(0, 2.0, 1.17), radius: 0.40, height: 0.12, round: 0.05, gold, turn: V3(.pi / 2, 0, 0), blend: 0.02)
            c.carve(V3(0, 2.0, 1.36), V3(0.33, 0.33, 0.14), hex(0x3A2A50))
            for (x, y) in [(Float(0.42), Float(3.1)), (-0.42, 3.1), (0, 3.42)] {
                let z = 1.25 * sqrt(max(0, 1 - pow(x / 1.25, 2) - pow((y - 2.5) / 1.95, 2)))
                c.ring(V3(x, y, z), 0.19, 0.055, steel, turn: V3(.pi / 2 - (y - 2.5) * 0.35, x * 0.8, 0), blend: 0.02)
                c.paint(V3(x, y, z), V3(0.165, 0.165, 0.12), hex(0x7FE9FF), soft: 0.015)
            }
            // Patches from previous owners.
            c.box(V3(-0.86, 2.55, 0.90), V3(0.22, 0.18, 0.02), round: 0.03, teal, turn: V3(0, -0.76, 0.2), blend: 0.02)
            c.box(V3(0.99, 2.2, 0.73), V3(0.16, 0.20, 0.02), round: 0.03, gold, turn: V3(0, 0.93, -0.15), blend: 0.02)
        })
        return n
    }

    // MARK: Street furniture

    static func flag(_ player: Int) -> SCNNode {
        let n = SCNNode()
        n.addChildNode(Workshop.node("flagpole", cell: 0.025) { c in
            c.limb(V3(0, -0.2, 0), V3(0, 1.55, 0), 0.045, 0.035, hex(0xFFF3DC)); c.ball(V3(0, 1.62, 0), 0.08, hex(0xFFCB45), blend: 0.01)
        })
        let cloth = SCNPlane(width: 0.86, height: 0.52)
        cloth.widthSegmentCount = 14
        let m = Materials.clay(Paint.player(player), rough: 0.8, glow: Paint.player(player))
        m.emission.intensity = 0.18
        m.isDoubleSided = true
        m.shaderModifiers?[.geometry] = """
        #pragma body
        float x = _geometry.position.x + 0.43;
        _geometry.position.z += sin(x * 7.0 - scn_frame.time * 6.0) * 0.10 * x;
        _geometry.position.y *= 1.0 - x * 0.55;
        """
        cloth.materials = [m]
        n.add(SCNNode(geometry: cloth), at: V3(0.46, 1.28, 0))
        return n
    }

    static func saleSign() -> SCNNode {
        let n = SCNNode()
        n.addChildNode(Workshop.node("sale-post", cell: 0.025) { c in
            c.limb(V3(0, -0.2, 0), V3(0, 0.85, 0), 0.045, 0.045, hex(0xA8704A)); c.box(V3(0, 0.95, 0), V3(0.36, 0.20, 0.02), round: 0.04, hex(0xFFF3DC))
        })
        let c = coin(); c.simdScale = V3(repeating: 1.3); n.add(c, at: V3(0, 0.95, 0.07))
        return n
    }

    static func lamp() -> SCNNode {
        let n = SCNNode()
        n.addChildNode(Workshop.node("lamp", cell: 0.022) { c in
            c.blend = 0.02
            c.drum(V3(0, 0.05, 0), radius: 0.13, top: 0.09, height: 0.1, round: 0.02, hex(0x47506B))
            c.tube([V3(0, 0.1, 0), V3(0, 1.2, 0), V3(0.10, 1.48, 0), V3(0.28, 1.46, 0)], 0.04, 0.03, hex(0x47506B))
            c.drum(V3(0.30, 1.38, 0), radius: 0.13, top: 0.05, height: 0.08, round: 0.015, hex(0xFF8A3D))
        })
        let g = SCNSphere(radius: 0.095); g.materials = [Materials.glow(Paint.ns(0xFFF2B0), 1.25)]
        n.add(SCNNode(geometry: g), at: V3(0.30, 1.28, 0))
        return n
    }

    static func planter(_ kind: Int) -> SCNNode {
        Workshop.node("planter\(kind % 3)", cell: 0.022) { c in
            c.blend = 0.012
            c.drum(V3(0, 0.10, 0), radius: 0.16, top: 0.20, height: 0.2, round: 0.03, hex(0xE98A5E))
            c.egg(V3(0, 0.22, 0), V3(0.19, 0.09, 0.19), hex(0x5BB44E))
            for i in 0..<7 { let a = Float(i) * 2.399, r = 0.15 * sqrt(Float(i) / 7); c.ball(V3(sin(a) * r, 0.32, cos(a) * r), 0.058, hex([0xFF5A7A, 0xFFD23F, 0xB58CFF][kind % 3])) }
        }
    }

    static func campfire() -> SCNNode {
        let n = SCNNode()
        n.addChildNode(Workshop.node("campfire", cell: 0.022) { c in
            c.blend = 0.02
            for i in 0..<8 { let a = Float(i) / 8 * 2 * .pi; c.ball(V3(sin(a) * 0.36, 0.05, cos(a) * 0.36), 0.10, hex(0xC9B9D6)) }
            for i in 0..<4 { let a = Float(i) / 4 * 2 * .pi; c.limb(V3(sin(a) * 0.27, 0.04, cos(a) * 0.27), V3(0, 0.30, 0), 0.05, 0.04, hex(0x8D5F3E)) }
        })
        for (i, color) in [UInt32(0xFF7A2E), 0xFFC23D, 0xFFF0A8].enumerated() {
            let f = SCNSphere(radius: CGFloat(0.19 - Float(i) * 0.05)); f.materials = [Materials.glow(Paint.ns(color), 1.1)]
            let flame = SCNNode(geometry: f); flame.simdScale = V3(1, 1.7, 1); flame.castsShadow = false
            flame.runAction(.repeatForever(.sequence([.scale(to: 1.18, duration: 0.12 + Double(i) * 0.05), .scale(to: 0.9, duration: 0.15 + Double(i) * 0.03)])))
            n.add(flame, at: V3(0, 0.34 - Float(i) * 0.05, Float(i) * 0.06))
        }
        for i in 0..<3 {
            let a = Float(i) * 2.1 + 0.6
            let log = Workshop.node("log", cell: 0.03) { c in c.limb(V3(-0.42, 0.13, 0), V3(0.42, 0.13, 0), 0.14, 0.14, hex(0xA8704A)); for s in [Float(1), -1] { c.paint(V3(0.54 * s, 0.13, 0), V3(0.06, 0.12, 0.12), hex(0xF0CFA0), soft: 0.01) } }
            log.simdEulerAngles = V3(0, a, 0)
            n.add(log, at: V3(sin(a) * 1.05, 0, cos(a) * 1.05))
        }
        return n
    }

    static func corral() -> SCNNode {
        let n = Workshop.node("corral", cell: 0.03) { c in
            c.blend = 0.015
            let wood = hex(0xC98A56), dark = hex(0xA8704A)
            let posts = (0..<9).map { i -> V3 in let a = Float(i) / 10 * 2 * .pi + 0.95 * .pi; return V3(sin(a) * 1.35, 0, cos(a) * 1.25) }
            for (i, p) in posts.enumerated() {
                c.limb(p - V3(0, 0.1, 0), p + V3(0, 0.62, 0), 0.075, 0.065, dark); c.ball(p + V3(0, 0.68, 0), 0.085, hex(0xFFE27A))
                if i + 1 < posts.count { for y in [Float(0.25), 0.48] { c.limb(p + V3(0, y, 0), posts[i + 1] + V3(0, y + 0.02, 0), 0.042, 0.042, wood) } }
            }
            for i in 0..<9 { let a = Float(i) * 2.4; c.egg(V3(sin(a) * 0.22 + 0.5, 0.10 + Float(i) * 0.015, cos(a) * 0.2 - 0.6), V3(0.2, 0.10, 0.16), hex(0xFFD15C), turn: V3(0, a, 0)) }
        }
        return n
    }

    static func bunting(from a: V3, to b: V3) -> SCNNode {
        let n = SCNNode()
        let colors: [UInt32] = [0xFF5A4F, 0xFFB800, 0x2F8FFF, 0x55D06A, 0x9B5CFF, 0xFF8FC0]
        let count = 22
        for i in 0..<count {
            let t = (Float(i) + 0.5) / Float(count), p = mix(a, b, t) - V3(0, sin(t * .pi) * 0.75, 0)
            let g = SCNPyramid(width: 0.30, height: 0.34, length: 0.03); g.materials = [Materials.clay(Paint.ns(colors[i % 6]), rough: 0.8)]
            let f = SCNNode(geometry: g); f.simdEulerAngles = V3(.pi, 0, 0)
            f.runAction(.repeatForever(.sequence([.rotateBy(x: 0.3, y: 0, z: 0, duration: 0.5 + Double(i % 4) * 0.07), .rotateBy(x: -0.3, y: 0, z: 0, duration: 0.5 + Double(i % 3) * 0.06)])))
            n.add(f, at: p)
        }
        return n
    }

    // MARK: Text in the world

    private static var labels: [String: (NSImage, CGSize)] = [:]
    /// A rounded plate with heavy type that always faces the camera.
    static func label(_ text: String, size: Float, ink: UInt32, plate: UInt32?) -> SCNNode {
        let key = "\(text)|\(ink)|\(plate ?? 0)"
        let (image, pixels) = labels[key] ?? {
            let base = NSFont.systemFont(ofSize: 92, weight: .black)
            let font = NSFont(descriptor: base.fontDescriptor.withDesign(.rounded)!, size: 92)!
            let string = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: Paint.ns(ink)])
            let t = string.size()
            let w = Int(t.width) + 76, h = 140
            let image = Canvas.image(w, h, flipped: false) { c, size in
                if let plate {
                    c.setFillColor(Paint.ns(0x2B2140, 0.9).cgColor)
                    c.addPath(CGPath(roundedRect: CGRect(x: 2, y: 2, width: size.width - 4, height: size.height - 4), cornerWidth: 46, cornerHeight: 46, transform: nil)); c.fillPath()
                    c.setFillColor(Paint.ns(plate).cgColor)
                    c.addPath(CGPath(roundedRect: CGRect(x: 10, y: 10, width: size.width - 20, height: size.height - 20), cornerWidth: 38, cornerHeight: 38, transform: nil)); c.fillPath()
                }
                string.draw(at: CGPoint(x: (size.width - t.width) / 2, y: (size.height - t.height) / 2))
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
