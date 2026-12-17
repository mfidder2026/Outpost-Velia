import SceneKit
import AppKit
import simd
import Forge
import GameCore

/// A posable clay character: joints for walking, eyes that blink, and loose
/// bits (antennae, gills, tentacles) that keep moving on their own.
final class Creature {

    enum Mood { case idle, cheer, sad, talk }

    struct Limb { let node: SCNNode; let phase: Float; let swing: Float; var rest: V3 }
    struct Loose { let node: SCNNode; let axis: V3; let reach: Float; let pace: Float; let phase: Float; let rest: V3 }

    let root = SCNNode()
    /// Everything that bobs; children of this are placed in model space.
    let body = SCNNode()
    var legs: [Limb] = []
    var arms: [Limb] = []
    var loose: [Loose] = []
    var lids: [(node: SCNNode, open: Float)] = []
    var screen: SCNMaterial?
    /// Height of the top of the head, for name tags and speech bubbles.
    var height: Float = 1.8

    /// 0 = standing, 1 = normal walk.
    var speed: Float = 0
    var mood: Mood = .idle
    private var gait: Float = 0
    private var stride: Float = 0
    private var clock: Float
    private var blink: Float = 2
    private var lift: Float = 0

    init(seed: Int = 0) {
        clock = Float(seed) * 1.7
        blink = 1 + Float(seed % 5) * 0.7
        root.addChildNode(body)
    }

    func leg(_ node: SCNNode, at p: V3, phase: Float, swing: Float = 0.7, rest: V3 = .zero) {
        root.add(node, at: p)
        node.simdEulerAngles = rest
        legs.append(.init(node: node, phase: phase, swing: swing, rest: rest))
    }

    func arm(_ node: SCNNode, at p: V3, phase: Float, swing: Float = 0.5, rest: V3 = .zero) {
        body.add(node, at: p)
        node.simdEulerAngles = rest
        arms.append(.init(node: node, phase: phase, swing: swing, rest: rest))
    }

    func sway(_ node: SCNNode, axis: V3, reach: Float, pace: Float, phase: Float = 0) {
        loose.append(.init(node: node, axis: axis, reach: reach, pace: pace, phase: phase, rest: node.simdEulerAngles))
    }

    func update(_ dt: Float) {
        clock += dt
        gait = follow(gait, speed, 10, dt)
        stride += dt * (7.5 + 3 * gait) * (gait > 0.02 ? 1 : 0)
        let walk = min(1, gait)

        // Hop for joy, slump when sad, breathe otherwise.
        var y: Float = sin(clock * 2.1) * 0.012
        var squash: Float = 1 + sin(clock * 2.1) * 0.012
        y += abs(sin(stride)) * 0.07 * walk
        var tilt = V3(0.06 * walk, 0, sin(stride) * 0.05 * walk)
        var armsUp: Float = 0
        switch mood {
        case .idle: break
        case .cheer:
            let hop = abs(sin(clock * 5.2))
            y += hop * 0.28
            squash += (hop - 0.4) * 0.09
            armsUp = 1
            tilt.z += sin(clock * 5.2) * 0.07
        case .sad:
            squash -= 0.05
            tilt.x += 0.16
        case .talk:
            y += abs(sin(clock * 7)) * 0.03
            tilt.z += sin(clock * 3.3) * 0.04
        }
        lift = follow(lift, armsUp, 9, dt)
        body.simdPosition = V3(0, y, 0)
        body.simdScale = V3(1 / sqrt(max(0.5, squash)), squash, 1 / sqrt(max(0.5, squash)))
        body.simdEulerAngles = tilt

        for limb in legs {
            let s = sin(stride + limb.phase)
            limb.node.simdEulerAngles = limb.rest + V3(s * limb.swing * walk, 0, 0)
            let raise = max(0, cos(stride + limb.phase)) * 0.06 * walk
            limb.node.simdPosition.y += (raise + (mood == .cheer ? y * 0.8 : 0) - limb.node.simdPivotLift)
            limb.node.simdPivotLift = raise + (mood == .cheer ? y * 0.8 : 0)
        }
        for limb in arms {
            let s = sin(stride + limb.phase)
            var e = limb.rest + V3(s * limb.swing * walk + sin(clock * 1.7 + limb.phase) * 0.05, 0, 0)
            let side: Float = limb.node.simdPosition.x < 0 ? -1 : 1
            e.z += side * lift * (2.1 + sin(clock * 10 + limb.phase) * 0.25)
            if mood == .talk { e.x -= 0.35 + sin(clock * 5 + limb.phase) * 0.3 }
            limb.node.simdEulerAngles = e
        }
        for bit in loose {
            let drive = sin(clock * bit.pace + bit.phase) * bit.reach * (1 + walk * 0.7)
            bit.node.simdEulerAngles = bit.rest + bit.axis * drive
        }

        blink -= dt
        if blink < -0.14 { blink = 1.6 + Float.random(in: 0...3.2) }
        for lid in lids {
            let shut: Float = blink < 0 ? 1 : 0
            let sleepy: Float = mood == .sad ? 0.45 : 0
            let angle = mix(lid.open, 0.95, max(shut, sleepy))
            lid.node.simdEulerAngles.x = follow(lid.node.simdEulerAngles.x, angle, 40, dt)
        }
    }

    // MARK: Eyes

    /// A glossy eyeball looking along +z, with a lid in the skin colour.
    /// `open`: lid angle when relaxed; -1.2 is wide open, 0 is half shut.
    @discardableResult
    func eye(in parent: SCNNode, at p: V3, radius: Float, iris: UInt32, skin: V3, open: Float = -0.75,
             look: V3 = .zero, slit: Bool = false, tilt: Float = 0, white: UInt32 = 0xFFFDF6) -> SCNNode {
        let holder = parent.add(SCNNode(), at: p)
        holder.simdEulerAngles = look
        let ball = SCNSphere(radius: CGFloat(radius))
        ball.segmentCount = 40
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = Self.eyeTexture(iris: iris, slit: slit, white: white)
        m.emission.contents = m.diffuse.contents
        m.emission.intensity = 0.22
        m.roughness.contents = 0.12
        ball.materials = [m]
        holder.addChildNode(SCNNode(geometry: ball))
        let lid = Workshop.node("lid-\(skin)", cell: 0.035) { c in
            c.ball(.zero, 1.07, skin)
            c.carve(.zero, V3(0.98, 0.98, 0.98), skin)
            c.carveBox(V3(0, -1.1, 0), V3(1.4, 1.1, 1.4), round: 0, skin, blend: 0.08)
        }
        lid.simdScale = V3(repeating: radius)
        let hinge = SCNNode()
        hinge.simdEulerAngles = V3(0, 0, tilt)
        holder.addChildNode(hinge)
        hinge.addChildNode(lid)
        lid.simdEulerAngles.x = open
        lids.append((lid, open))
        return holder
    }

    private static var eyes: [String: NSImage] = [:]
    private static func eyeTexture(iris: UInt32, slit: Bool, white: UInt32) -> NSImage {
        let key = "\(iris)-\(slit)-\(white)"
        if let ready = eyes[key] { return ready }
        let image = Canvas.image(1024, 512) { c, size in
            c.setFillColor(Paint.ns(white).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            let mid = CGPoint(x: size.width / 2, y: size.height / 2)
            func disc(_ r: CGFloat, _ centre: CGPoint? = nil) -> CGRect {
                let p = centre ?? mid
                return CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
            }
            // Iris: dark edge, bright lower half, fine rays.
            c.saveGState()
            c.addEllipse(in: disc(104)); c.clip()
            let base = Paint.ns(iris)
            Canvas.gradient(c, [(0, base.blended(withFraction: 0.55, of: .white)!), (0.62, base),
                                (1, base.blended(withFraction: 0.62, of: .black)!)],
                            radial: CGPoint(x: mid.x, y: mid.y + 34), 128)
            c.setLineWidth(2)
            for i in 0..<56 {
                let a = CGFloat(i) / 56 * .pi * 2
                c.setStrokeColor(NSColor.white.withAlphaComponent(i % 3 == 0 ? 0.30 : 0.12).cgColor)
                c.move(to: CGPoint(x: mid.x + cos(a) * 52, y: mid.y + sin(a) * 52))
                c.addLine(to: CGPoint(x: mid.x + cos(a) * 92, y: mid.y + sin(a) * 92))
                c.strokePath()
            }
            c.restoreGState()
            c.setFillColor(Paint.ns(0x160E22).cgColor)
            c.fillEllipse(in: slit ? CGRect(x: mid.x - 60, y: mid.y - 20, width: 120, height: 40) : disc(54))
            c.setFillColor(NSColor.white.cgColor)
            c.fillEllipse(in: disc(25, CGPoint(x: mid.x - 36, y: mid.y - 40)))
            c.setFillColor(NSColor.white.withAlphaComponent(0.75).cgColor)
            c.fillEllipse(in: disc(11, CGPoint(x: mid.x + 34, y: mid.y + 38)))
        }
        eyes[key] = image
        return image
    }
}

private var pivotLiftKey: UInt8 = 0
private extension SCNNode {
    /// How far the walk cycle has lifted this foot, so it can be undone.
    var simdPivotLift: Float {
        get { (objc_getAssociatedObject(self, &pivotLiftKey) as? NSNumber)?.floatValue ?? 0 }
        set { objc_setAssociatedObject(self, &pivotLiftKey, NSNumber(value: newValue), .OBJC_ASSOCIATION_RETAIN) }
    }
}
