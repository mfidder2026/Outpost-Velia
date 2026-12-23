import SceneKit
import simd
import Forge
import GameCore

/// The long, quiet parts of the story.
final class Space {
    let scene = SCNScene()
    let camera = Light.camera(fov: 40)
    private let planets = SCNNode(), office = SCNNode(), voyage = SCNNode()
    /// On its way to Velia: a rock, raiders or old freighters.
    private let visitors = SCNNode(), rock = SCNNode()
    private var raiders: [Creature] = [], freighters: [SCNNode] = []
    private let ship = Props.ship()
    private var clock: Float = 0
    private var shot = 0
    private var trail: [SCNNode] = []

    init() {
        scene.rootNode.addChildNode(camera)
        camera.camera!.screenSpaceAmbientOcclusionIntensity = 0 // leaves dots on big round planets
        scene.background.contents = Self.sky
        scene.lightingEnvironment.contents = Light.sky(Light.aurora)
        scene.lightingEnvironment.intensity = 0.9
        let sun = SCNNode(); sun.light = SCNLight(); sun.light!.type = .directional; sun.light!.intensity = 1300; sun.light!.color = Paint.ns(0xFFF0D8)
        sun.simdEulerAngles = V3(-0.5, 0.8, 0); scene.rootNode.addChildNode(sun)
        for n in [planets, office, voyage, visitors] { scene.rootNode.addChildNode(n) }

        let palettes: [[UInt32]] = [[0xC9653A, 0xE8B878, 0x8E3F2A], [0x3D8C93, 0xB9DAD0, 0x1F5660], [0x8A5C8F, 0xD9B9C9, 0x4E3160], [0x8C9A5B, 0xD9D3A0, 0x55683F], [0xD9A23F, 0xF3DFA8, 0xA8652C], [0xB0553F, 0xEBC3A0, 0x6E2F35]]
        for i in 0..<16 {
            let a = Float(i) * 2.399
            let p = Self.planet(palettes[i % 6], seed: i, ring: i % 3 == 1, far: i > 4)
            let depth = -8 - Float(i) * 3.2
            p.simdScale = V3(repeating: 0.8 + Float((i * 7) % 5) * 0.55)
            planets.add(p, at: V3(sin(a) * (3.5 + Float(i) * 0.9), cos(a) * (2.2 + Float(i) * 0.45), depth))
        }
        buildOffice()
        let velia = Self.planet([0xD8B06A, 0x9FB283, 0x2F8A93], seed: 4, ring: false, .velia)
        velia.simdScale = V3(repeating: 9); velia.name = "velia"
        voyage.add(velia, at: V3(11, -3, -30))
        let sister = Self.planet([0xC98652, 0xF0D9AE, 0x8E4E3A], seed: 9, ring: true)
        sister.simdScale = V3(repeating: 4); voyage.add(sister, at: V3(-16, 8, -48))
        ship.simdScale = V3(repeating: 0.8)
        let tilt = SCNNode(); tilt.addChildNode(ship); tilt.name = "tilt"
        ship.simdPosition = V3(0, -2.2, 0)
        tilt.simdEulerAngles = V3(0.25, 0, -1.15)
        voyage.addChildNode(tilt)
        for i in 0..<14 {
            let n = Vapour.glow([0xFFE9C8, 0xFFB860, 0xE0692B, 0x9C3A26][min(3, i / 3)], core: i < 4)
            n.opacity = CGFloat(0.95 - Float(i) / 15)
            tilt.addChildNode(n); trail.append(n)
        }
        buildVisitors()
        show(0)
    }

    private func buildVisitors() {
        let velia = Self.planet([0xD8B06A, 0x9FB283, 0x2F8A93], seed: 4, ring: false, .velia)
        velia.simdScale = V3(repeating: 9); visitors.add(velia, at: V3(9, -4, -26))
        let stone = Props.tuft(2).scaled(5); stone.name = "stone"; rock.addChildNode(stone)
        rock.add(Vapour.glow(0xFF9A3D).scaled(2.6), at: V3(0, 0.4, 0))
        for i in 0..<12 { let n = Vapour.glow([0xFFE0A8, 0xFFA64A, 0xD8582B, 0x7A3A2A][min(3, i / 3)], core: i < 3); n.simdPosition = V3(-Float(i) * 0.55, 0.4 + Float(i) * 0.24, 0); n.simdScale = V3(repeating: 2.2 - Float(i) * 0.13); n.opacity = CGFloat(0.9 - Float(i) * 0.07); rock.addChildNode(n) }
        visitors.addChildNode(rock)
        for i in 0..<3 { let c = HarvestShow.magpie(); c.root.simdScale = V3(repeating: i == 0 ? 0.95 : 0.62); visitors.addChildNode(c.root); raiders.append(c) }
        for _ in 0..<3 {
            let hull = Props.ship(), tilt = SCNNode(); hull.simdPosition = V3(0, -2, 0); tilt.addChildNode(hull)
            for k in 0..<5 { let g = Vapour.glow([0xFFE9C8, 0xFFB860, 0xE0692B][min(2, k)], core: k == 0); g.simdPosition = V3(0, -2.2 - Float(k) * 0.4, 0); g.simdScale = V3(repeating: 0.9 - Float(k) * 0.1); tilt.addChildNode(g) }
            tilt.simdScale = V3(repeating: 0.6); visitors.addChildNode(tilt); freighters.append(tilt)
        }
    }


    private static let sky = Canvas.image(2048, 1024) { c, size in
        Canvas.gradient(c, [(0, Paint.ns(0x0C1E2B)), (0.5, Paint.ns(0x17404E)), (1, Paint.ns(0x2B5F66))], from: .zero, to: CGPoint(x: 0, y: size.height))
        var rng = RNG(seed: 21)
        func r(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * CGFloat(rng.next(int: 10000)) / 10000 }
        for i in 0..<26 {
            let p = CGPoint(x: r(0, size.width), y: r(size.height * 0.2, size.height * 0.8)), radius = r(120, 330)
            let color = Paint.ns([0xE8894A, 0x3FA6A6, 0xD9A860, 0x7A5A90][i % 4])
            Canvas.gradient(c, [(0, color.withAlphaComponent(0.20)), (1, color.withAlphaComponent(0))], radial: p, radius)
        }
        for _ in 0..<2600 {
            let s = r(0.5, 2.1)
            c.setFillColor(NSColor.white.withAlphaComponent(r(0.3, 1)).cgColor)
            c.fillEllipse(in: CGRect(x: r(0, size.width), y: r(0, size.height), width: s, height: s))
        }
    }

    /// What a planet is made of.
    enum World { case rock, gas, velia }

    static func planet(_ colors: [UInt32], seed: Int, ring: Bool, _ kind: World? = nil, far: Bool = false) -> SCNNode {
        let n = SCNNode(), shades = colors.map { Paint.hex($0) }, off = Float(seed) * 3.7, kind = kind ?? (seed % 2 == 1 ? .gas : .rock)
        func surface(_ p: V3) -> V3 {
            switch kind {
            case .gas:
                // Jet streams: broad belts, thin belts, and the curls where they rub against each other.
                let curl = Noise.fbm(V3(p.x * 2.6, p.y * 7, p.z * 2.6) + off, 4), lat = p.y + curl * 0.07
                let broad = Noise.fbm(V3(off, lat * 4.6, 1), 3) * 0.9 + 0.5, fine = Noise.fbm(V3(p.x * 1.2, lat * 24, p.z * 1.2 + off), 3)
                let k = simd_clamp(broad + fine * 0.32, 0, 1)
                var c = mix(mix(shades[2], shades[0], smooth(k * 2.2)), shades[1], smooth(k * 2 - 0.95))
                let eye = V3(p.x - 0.75, (p.y + 0.34) * 2.1, p.z - 0.55), storm = smooth(1 - simd_length(eye) / 0.36)
                c = mix(c, mix(shades[2], shades[1], 0.5 + 0.5 * sin(simd_length(eye) * 40 + curl * 6)), storm * 0.75)
                return mix(c, V3(repeating: 0.55), smooth((abs(p.y) - 0.72) * 4) * 0.35)
            case .rock:
                let h = Noise.fbm(p * 1.5 + off, 5), grit = Noise.fbm(p * 11 + off, 3)
                var c = mix(shades[2], shades[0], smooth(h * 1.5 + 0.55)); c = mix(c, shades[1], smooth(h * 2.2 - 0.35 + grit * 0.3) * 0.8)
                // Old scars.
                for i in 0..<9 {
                    let a = Float(i) * 2.399 + off, y = 1 - 2 * (Float(i) + 0.5) / 9, q = V3(cos(a) * sqrt(1 - y * y), y, sin(a) * sqrt(1 - y * y)), r = 0.10 + 0.16 * Float((i * 5 + seed) % 4) / 3
                    let d = simd_length(p - q) / r + grit * 0.12
                    c *= 1 - 0.34 * smooth((1 - d) * 4); c *= 1 + 0.30 * smooth(1 - abs(d - 1.05) * 6)
                }
                return c * (0.92 + grit * 0.35)
            case .velia:
                let h = Noise.fbm(p * 1.35 + off, 6) + 0.12, grit = Noise.fbm(p * 9 + off, 4), dry = Noise.fbm(p * 2.2 + off + 9, 4)
                let sea = mix(Paint.hex(0x0F4C5C), Paint.hex(0x2F8A93), smooth(1 + h * 7))
                var land = mix(Paint.hex(0xD3AA68), Paint.hex(0xA9613A), smooth(h * 3.4 - 0.15 + grit * 0.5)); land = mix(land, Paint.hex(0x7F9560), smooth(dry * 3 - 0.1) * 0.75)
                var c = mix(sea, mix(Paint.hex(0xE7D3A0), land, smooth(h * 22)), smooth(h * 60 + 0.5)) * (1 + grit * 0.22)
                c = mix(c, Paint.hex(0xF2EFE6), smooth((abs(p.y) + grit * 0.10 - 0.90) * 14))
                let swirl = Noise.fbm(p * 1.3 + 31, 3), cloud = Noise.fbm(V3(p.x * 2 + swirl * 1.6, p.y * 4.4 + swirl, p.z * 2) + 17, 6)
                return mix(c, V3(repeating: 0.95), smooth(cloud * 3.4 - 0.15) * 0.88)
            }
        }
        let wide = kind == .velia ? 1536 : far ? 512 : 1024
        let g = SCNSphere(radius: 1); g.segmentCount = 96
        let m = SCNMaterial(); m.lightingModel = .physicallyBased; m.roughness.contents = 0.85; m.metalness.contents = 0.0
        m.diffuse.contents = Canvas.paint(wide, wide / 2) { x, y in
            let a = x * 2 * .pi, b = y * .pi
            return simd_clamp(surface(V3(cos(a) * sin(b), cos(b), sin(a) * sin(b))), V3(repeating: 0), V3(repeating: 1))
        }
        m.diffuse.maxAnisotropy = 8; m.diffuse.mipFilter = .linear
        g.materials = [m]
        let globe = SCNNode(geometry: g); n.addChildNode(globe)
        // A thin skin of air that catches the light at the edge.
        let air = SCNSphere(radius: kind == .rock ? 1.012 : 1.035); air.segmentCount = 96
        let haze = SCNMaterial(); haze.lightingModel = .constant; haze.blendMode = .add; haze.writesToDepthBuffer = false
        let glow = kind == .velia ? V3(0.42, 0.78, 0.92) : mix(shades[1], V3(0.7, 0.85, 1), 0.35)
        haze.diffuse.contents = screen(glow, 1)
        haze.shaderModifiers = [.fragment: """
        #pragma body
        float3 nn = normalize(_surface.normal);
        float facing = saturate(dot(nn, normalize(_surface.view)));
        float3 toSun = normalize((scn_frame.viewTransform * float4(0.63, 0.48, 0.61, 0.0)).xyz);
        float sunny = smoothstep(-0.25, 0.7, dot(nn, toSun));
        _output.color = float4(_surface.diffuse.rgb * pow(1.0 - facing, 2.6) * smoothstep(0.0, 0.22, facing) * sunny * \(kind == .rock ? 0.35 : 1.25), 0.0);
        """]
        air.materials = [haze]
        let skin = SCNNode(geometry: air); skin.renderingOrder = 5; n.addChildNode(skin)
        if ring {
            let plane = SCNPlane(width: 4.5, height: 4.5), rm = SCNMaterial()
            rm.lightingModel = .constant; rm.isDoubleSided = true; rm.writesToDepthBuffer = false
            rm.diffuse.contents = rings(shades, off); rm.diffuse.mipFilter = .linear; rm.diffuse.maxAnisotropy = 16
            plane.materials = [rm]
            let tilt = SCNNode(); tilt.simdEulerAngles = V3(0.42, 0, 0.28); n.addChildNode(tilt)
            let disc = SCNNode(geometry: plane); disc.simdEulerAngles = V3(-.pi / 2, 0, 0); disc.renderingOrder = 4; disc.castsShadow = false; tilt.addChildNode(disc)
        }
        globe.runAction(.repeatForever(.rotateBy(x: 0, y: 0.35, z: 0, duration: 12)))
        return n
    }

    private static func screen(_ c: V3, _ alpha: Float) -> NSColor {
        NSColor(srgbRed: CGFloat(powf(max(0, c.x), 1 / 2.2)), green: CGFloat(powf(max(0, c.y), 1 / 2.2)), blue: CGFloat(powf(max(0, c.z), 1 / 2.2)), alpha: CGFloat(alpha))
    }

    /// Ice and dust in hundreds of fine grooves, with a gap or two.
    private static func rings(_ shades: [V3], _ off: Float) -> NSImage {
        Canvas.image(1400, 1400) { c, size in
            let middle = CGPoint(x: size.width / 2, y: size.height / 2), unit = size.width / 4.5
            var r: Float = 1.28
            while r < 2.18 {
                let groove = simd_clamp(Noise.fbm(V3(r * 26, off, 2), 4) * 0.9 + 0.55, 0, 1), broad = Noise.fbm(V3(r * 5, off, 7), 2) * 0.8 + 0.6
                let edge = smooth((r - 1.28) * 14) * smooth((2.18 - r) * 12), gap = 1 - 0.92 * smooth(1 - abs(r - 1.86) * 34)
                let tone = mix(shades[0], mix(shades[1], V3(repeating: 0.9), 0.25), groove) * 0.82
                c.setStrokeColor(screen(tone, simd_clamp(broad * (0.35 + 0.65 * groove) * edge * gap, 0, 0.92)).cgColor)
                c.setLineWidth(unit * 0.0052)
                c.strokeEllipse(in: CGRect(x: middle.x - CGFloat(r) * unit, y: middle.y - CGFloat(r) * unit, width: CGFloat(2 * r) * unit, height: CGFloat(2 * r) * unit))
                r += 0.005
            }
        }
    }

    /// Charter Company headquarters: one rock, far too many filing cabinets.
    private func buildOffice() {
        office.addChildNode(Workshop.node("office", cell: 0.034) { c in
            c.blend = 0.12
            c.egg(V3(0, -1.5, 0), V3(2.6, 1.15, 1.9), Paint.hex(0x9A8C78)); c.ball(V3(1.5, -1.3, 0.6), 0.8, Paint.hex(0x86796A)); c.ball(V3(-1.5, -1.6, 0.5), 0.9, Paint.hex(0xAA9C86))
            for p in [V3(0.9, -0.9, 1.5), V3(-1.3, -0.95, 1.35), V3(1.9, -1.0, 1.1)] { c.carve(p, V3(0.3, 0.2, 0.3), Paint.hex(0x6B5F52), blend: 0.08) }
        })
        office.addChildNode(Workshop.node("office-towers", cell: 0.030, finish: "enamel", material: Materials.enamel) { c in
            c.limb(V3(0.2, 1.4, -0.1), V3(0.2, 2.15, -0.1), 0.022, 0.012, Paint.steel, blend: 0.004); c.limb(V3(-1.3, 0.6, -0.1), V3(-1.3, 1.15, -0.1), 0.018, 0.010, Paint.steel, blend: 0.004)
            for (x, h, w) in [(Float(0), Float(1.9), Float(0.62)), (-1.15, 1.15, 0.45), (1.15, 1.4, 0.48)] {
                c.box(V3(x, -0.55 + h / 2, 0), V3(w - 0.08, h / 2, 0.45), round: 0.025, Paint.shell, blend: 0.02)
                // A ledge under every floor, plant on the roof.
                for k in 1..<Int((h + 0.2) / 0.4) { c.box(V3(x, -0.45 + Float(k) * 0.40, 0), V3(w - 0.045, 0.014, 0.485), round: 0.008, Paint.hex(0xC9BFA8), blend: 0.004) }
                c.box(V3(x - w * 0.4, -0.36 + h, -0.1), V3(0.13, 0.11, 0.16), round: 0.015, Paint.hex(0x8B9499), blend: 0.004); c.drum(V3(x + w * 0.35, -0.33 + h, 0.05), radius: 0.075, height: 0.16, round: 0.01, Paint.steel, blend: 0.004)
                c.box(V3(x, -0.50 + h, 0), V3(w, 0.035, 0.50), round: 0.015, Paint.dark, blend: 0.006)
            }
        })
        var lit = 0
        for (x, h, w) in [(Float(0), Float(1.9), 3), (-1.15, 1.15, 2), (1.15, 1.4, 2)] {
            var y: Float = -0.25
            while y < h - 0.75 {
                for k in 0..<w {
                    let on = lit == 11
                    let b = SCNBox(width: 0.23, height: 0.21, length: 0.03, chamferRadius: 0.006)
                    b.materials = [on ? Materials.glow(Paint.ns(0xFFD98A), 1.4) : Materials.clay(Paint.ns(0x2B4450), rough: 0.2)]
                    let n = SCNNode(geometry: b)
                    if on { n.runAction(.repeatForever(.sequence([.wait(duration: 0.7), .fadeOpacity(to: 0.35, duration: 0.08), .fadeOpacity(to: 1, duration: 0.08)]))) }
                    office.add(n, at: V3(x + (Float(k) - Float(w - 1) / 2) * 0.36, y, 0.478))
                    lit += 1
                }
                y += 0.40
            }
        }
        let sign = Props.label("THE CHARTER COMPANY", size: 0.42, ink: 0xF6EEDC, plate: 0x8E2F1E)
        office.add(sign, at: V3(0, 2.35, 0))
    }

    func show(_ index: Int) {
        shot = index; clock = 0
        planets.isHidden = index != 0; office.isHidden = index != 1; voyage.isHidden = index != 2; visitors.isHidden = index < 3
        rock.isHidden = index != 3; raiders.forEach { $0.root.isHidden = index != 4 }; freighters.forEach { $0.isHidden = index != 5 }
        update(0)
    }

    func update(_ dt: Float) {
        clock += dt
        switch shot {
        case 0:
            camera.simdPosition = V3(sin(clock * 0.2) * 0.8, 0.3, 6 - clock * 1.5); camera.gaze(camera.simdPosition + V3(0.05, -0.02, -1))
        case 1:
            office.simdEulerAngles = V3(0.05, sin(clock * 0.3) * 0.25 - 0.15, 0.02)
            camera.simdPosition = V3(0, 0.6, 9.5 - min(6, clock * 0.7)); camera.gaze(V3(0, 0.25, 0))
        case 3:
            let t = clock
            rock.simdPosition = mix(V3(-5.5, 3.6, 3), V3(5.4, -1.8, -13), smooth(t / 5) * 0.6 + t / 5 * 0.4); rock.simdScale = V3(repeating: 1)
            rock.childNode(withName: "stone", recursively: false)?.simdEulerAngles = V3(t * 1.7, t * 0.9, 0)
            camera.simdPosition = V3(-1.2, 0.8, 11); camera.gaze(V3(0.6, 0, -4))
        case 4:
            let t = clock
            for (i, c) in raiders.enumerated() {
                let side = Float(i == 0 ? 0 : i == 1 ? -1 : 1)
                c.root.simdPosition = V3(-6.5 + t * 2.4 + side * 1.9, 0.6 + sin(t * 1.8 + Float(i)) * 0.15 + (i == 0 ? 0 : 1.1), 1.5 - abs(side) * 2.6 - side * 0.8 - t * 1.2)
                c.root.simdEulerAngles = V3(0.05, 1.95, sin(t * 1.4 + Float(i)) * 0.10 - 0.12); c.update(dt)
            }
            camera.simdPosition = V3(0, 1.3, 10); camera.gaze(V3(0.4, 0.3, -3))
        case 5:
            let t = clock
            for (i, n) in freighters.enumerated() {
                n.simdPosition = V3(-3.6 + t * 0.75 - Float(i) * 2.6 + 2.6, 1.3 - Float(i % 2) * 1.6 + sin(t + Float(i)) * 0.08, 0.5 - Float(i) * 1.8); n.simdEulerAngles = V3(0.15, 0, -.pi / 2 + sin(t * 0.8 + Float(i) * 2) * 0.05)
            }
            camera.simdPosition = V3(0, 0.6, 10.5); camera.gaze(V3(0.4, 0, -2))
        default:
            let t = clock
            voyage.childNode(withName: "tilt", recursively: false)?.simdPosition = V3(-5.5 + t * 1.35, -0.6 + sin(t * 1.6) * 0.18 + t * 0.12, -1)
            camera.simdPosition = V3(0, 0.6, 10.5); camera.gaze(V3(0.4, 0, -2))
            for (i, n) in trail.enumerated() {
                let k = Float(i) * 0.34
                n.simdPosition = V3(sin(t * 9 + k * 2) * 0.05 * k, -2.15 - k, cos(t * 8 + k) * 0.05 * k)
                n.simdScale = V3(repeating: (0.62 + 0.05 * Float(i)) * (1 + 0.10 * sin(t * 20 + k * 5)))
            }
        }
    }
}
