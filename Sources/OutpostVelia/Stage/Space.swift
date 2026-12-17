import SceneKit
import simd
import Forge
import GameCore

/// The cold, sparkly bits of the story.
final class Space {
    let scene = SCNScene()
    let camera = Light.camera(fov: 40)
    private let planets = SCNNode(), office = SCNNode(), voyage = SCNNode()
    private let ship = Props.ship()
    private var clock: Float = 0
    private var shot = 0
    private var trail: [SCNNode] = []

    init() {
        scene.rootNode.addChildNode(camera)
        camera.camera!.screenSpaceAmbientOcclusionIntensity = 0 // leaves dots on big round planets
        scene.background.contents = Self.sky
        scene.lightingEnvironment.contents = Light.sky(Light.aurora, width: 256, backdrop: false)
        scene.lightingEnvironment.intensity = 0.9
        let sun = SCNNode(); sun.light = SCNLight(); sun.light!.type = .directional; sun.light!.intensity = 1300; sun.light!.color = Paint.ns(0xFFF0D8)
        sun.simdEulerAngles = V3(-0.5, 0.8, 0); scene.rootNode.addChildNode(sun)
        for n in [planets, office, voyage] { scene.rootNode.addChildNode(n) }

        let palettes: [[UInt32]] = [[0xFF9E7A, 0xFFD0A0, 0xE8704F], [0x7FD8F5, 0xBDF2FF, 0x4AA8E0], [0xC79BFF, 0xF0D0FF, 0x9560E8], [0x8FE39A, 0xD8F7B0, 0x4FB86B], [0xFFD86B, 0xFFF0B0, 0xF0A53A], [0xFF9EC8, 0xFFD6E8, 0xE0649F]]
        for i in 0..<16 {
            let a = Float(i) * 2.399
            let p = Self.planet(palettes[i % 6], seed: i, ring: i % 3 == 1)
            let depth = -8 - Float(i) * 3.2
            p.simdScale = V3(repeating: 0.8 + Float((i * 7) % 5) * 0.55)
            planets.add(p, at: V3(sin(a) * (3.5 + Float(i) * 0.9), cos(a) * (2.2 + Float(i) * 0.45), depth))
        }
        buildOffice()
        let velia = Self.planet([0x6FCB5A, 0xB8EC7A, 0x39A9D8], seed: 4, ring: false)
        velia.simdScale = V3(repeating: 9); velia.name = "velia"
        voyage.add(velia, at: V3(11, -3, -30))
        let sister = Self.planet([0xFFC08A, 0xFFE3B8, 0xE88A6A], seed: 9, ring: true)
        sister.simdScale = V3(repeating: 4); voyage.add(sister, at: V3(-16, 8, -48))
        ship.simdScale = V3(repeating: 0.8)
        let tilt = SCNNode(); tilt.addChildNode(ship); tilt.name = "tilt"
        ship.simdPosition = V3(0, -2.2, 0)
        tilt.simdEulerAngles = V3(0.25, 0, -1.15)
        voyage.addChildNode(tilt)
        for i in 0..<14 {
            let g = SCNSphere(radius: CGFloat(0.42 - Float(i) * 0.022)); g.materials = [Materials.glow(Paint.ns([0xFFF2B0, 0xFFC23D, 0xFF8A3D, 0xFF6F91][min(3, i / 3)]), 1.1)]
            let n = SCNNode(geometry: g); n.opacity = CGFloat(1 - Float(i) / 15)
            tilt.addChildNode(n); trail.append(n)
        }
        show(0)
    }

    private static let sky = Canvas.image(2048, 1024) { c, size in
        Canvas.gradient(c, [(0, Paint.ns(0x1B1B5E)), (0.5, Paint.ns(0x3A2C8C)), (1, Paint.ns(0x6A3AA0))], from: .zero, to: CGPoint(x: 0, y: size.height))
        var rng = RNG(seed: 21)
        func r(_ a: CGFloat, _ b: CGFloat) -> CGFloat { a + (b - a) * CGFloat(rng.next(int: 10000)) / 10000 }
        for i in 0..<26 {
            let p = CGPoint(x: r(0, size.width), y: r(size.height * 0.2, size.height * 0.8)), radius = r(120, 330)
            let color = Paint.ns([0xFF7FC2, 0x4FC3FF, 0x9B6BFF, 0x36E0C8][i % 4])
            Canvas.gradient(c, [(0, color.withAlphaComponent(0.20)), (1, color.withAlphaComponent(0))], radial: p, radius)
        }
        for _ in 0..<2600 {
            let s = r(0.5, 2.1)
            c.setFillColor(NSColor.white.withAlphaComponent(r(0.3, 1)).cgColor)
            c.fillEllipse(in: CGRect(x: r(0, size.width), y: r(0, size.height), width: s, height: s))
        }
    }

    static func planet(_ colors: [UInt32], seed: Int, ring: Bool) -> SCNNode {
        let n = SCNNode()
        let g = SCNSphere(radius: 1); g.segmentCount = 72
        let m = Materials.clay(.white, rough: 0.8)
        let shades = colors.map { Paint.hex($0) }, offset = Float(seed) * 3.7, banded = seed % 2 == 1
        m.diffuse.contents = Canvas.paint(1024, 512) { x, y in
            let a = x * 2 * .pi, b = y * .pi
            let p = V3(cos(a) * sin(b), cos(b), sin(a) * sin(b))
            let warp = Noise.fbm(p * 1.8 + offset, 3)
            let k = simd_clamp(banded ? 0.5 + 0.5 * sin(p.y * 9 + warp * 4) : warp * 1.8 + 0.5, 0, 1)
            return mix(mix(shades[0], shades[1], smooth(k * 2)), shades[2], smooth(k * 2 - 1))
        }
        g.materials = [m]
        n.addChildNode(SCNNode(geometry: g))
        if ring {
            let t = SCNTube(innerRadius: 1.35, outerRadius: 2.05, height: 0.015); t.radialSegmentCount = 96
            let rm = Materials.clay(Paint.ns(colors[1]), rough: 0.9); rm.transparency = 0.75; t.materials = [rm]
            let r = SCNNode(geometry: t); r.simdEulerAngles = V3(0.42, 0, 0.28); n.addChildNode(r)
        }
        n.runAction(.repeatForever(.rotateBy(x: 0, y: 0.5, z: 0, duration: 12)))
        return n
    }

    /// Charter Company headquarters: one rock, far too many filing cabinets.
    private func buildOffice() {
        office.addChildNode(Workshop.node("office", cell: 0.05) { c in
            c.blend = 0.12
            c.egg(V3(0, -1.5, 0), V3(2.6, 1.15, 1.9), Paint.hex(0xB49ADB)); c.ball(V3(1.5, -1.3, 0.6), 0.8, Paint.hex(0xA488CE)); c.ball(V3(-1.5, -1.6, 0.5), 0.9, Paint.hex(0xC2ABE6))
            for p in [V3(0.9, -0.9, 1.5), V3(-1.3, -0.95, 1.35), V3(1.9, -1.0, 1.1)] { c.carve(p, V3(0.3, 0.2, 0.3), Paint.hex(0x8B70B8), blend: 0.08) }
            for (x, h, w) in [(Float(0), Float(1.9), Float(0.62)), (-1.15, 1.15, 0.45), (1.15, 1.4, 0.48)] {
                c.box(V3(x, -0.55 + h / 2, 0), V3(w - 0.08, h / 2, 0.45), round: 0.08, Paint.hex(0xFFE9C4), blend: 0.03)
                c.box(V3(x, -0.50 + h, 0), V3(w, 0.05, 0.52), round: 0.06, Paint.hex(0xF0503C), blend: 0.02)
            }
        })
        var lit = 0
        for (x, h, w) in [(Float(0), Float(1.9), 3), (-1.15, 1.15, 2), (1.15, 1.4, 2)] {
            var y: Float = -0.25
            while y < h - 0.75 {
                for k in 0..<w {
                    let on = lit == 11
                    let b = SCNBox(width: 0.22, height: 0.24, length: 0.04, chamferRadius: 0.02)
                    b.materials = [on ? Materials.glow(Paint.ns(0xFFE27A), 1.4) : Materials.clay(Paint.ns(0x5E5A9C), rough: 0.2)]
                    let n = SCNNode(geometry: b)
                    if on { n.runAction(.repeatForever(.sequence([.wait(duration: 0.7), .fadeOpacity(to: 0.35, duration: 0.08), .fadeOpacity(to: 1, duration: 0.08)]))) }
                    office.add(n, at: V3(x + (Float(k) - Float(w - 1) / 2) * 0.36, y, 0.545))
                    lit += 1
                }
                y += 0.40
            }
        }
        let sign = Props.label("THE CHARTER COMPANY", size: 0.42, ink: 0xFFF3DC, plate: 0x3E2C7A)
        office.add(sign, at: V3(0, 1.95, 0))
    }

    func show(_ index: Int) {
        shot = index; clock = 0
        planets.isHidden = index != 0; office.isHidden = index != 1; voyage.isHidden = index != 2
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
        default:
            let t = clock
            voyage.childNode(withName: "tilt", recursively: false)?.simdPosition = V3(-5.5 + t * 1.35, -0.6 + sin(t * 1.6) * 0.18 + t * 0.12, -1)
            camera.simdPosition = V3(0, 0.6, 10.5); camera.gaze(V3(0.4, 0, -2))
            for (i, n) in trail.enumerated() {
                let k = Float(i) * 0.34
                n.simdPosition = V3(sin(t * 9 + k * 2) * 0.05 * k, -2.15 - k, cos(t * 8 + k) * 0.05 * k)
                n.simdScale = V3(repeating: 1 + 0.15 * sin(t * 20 + k * 5))
            }
        }
    }
}
