import SceneKit
import AppKit
import simd
import Forge
import GameCore

/// Something that follows with weight: it lags, overshoots a little and rests.
struct Spring {
    var value: Float = 0, pace: Float = 0
    /// `stiff` is how fast it answers, `damp` 1 is no overshoot at all.
    mutating func pull(to goal: Float, stiff: Float, damp: Float, _ dt: Float) {
        // Small steps, so a slow frame never makes it explode.
        let n = max(1, Int((dt * stiff / 0.35).rounded(.up))), h = dt / Float(n)
        for _ in 0..<n { pace += ((goal - value) * stiff * stiff - 2 * damp * stiff * pace) * h; value += pace * h }
    }
}

/// A posable character: jointed limbs that carry its weight, eyes that look
/// about, and loose bits (antennae, gills, tentacles) that trail behind.
final class Creature {

    enum Mood { case idle, cheer, sad, talk }

    struct Limb {
        let node: SCNNode; let phase: Float; let swing: Float; var rest: V3
        /// Where it hangs from, and how long it is.
        let home: V3
        /// The knee or elbow, and which way it folds.
        var joint: SCNNode?, fold: Float = 1
        var before: Float = 0
    }
    struct Loose { let node: SCNNode; let axis: V3; let reach: Float; let pace: Float; let phase: Float; let rest: V3; var lag = Spring() }

    let root = SCNNode()
    /// Scales the whole model without touching where it stands.
    let figure = SCNNode()
    /// Hips: sinks and rises with every step, and carries the legs.
    private let hips = SCNNode()
    /// The trunk and all that is on it; children are placed in model space.
    let body = SCNNode()
    var legs: [Limb] = []
    var arms: [Limb] = []
    var loose: [Loose] = []
    var lids: [(node: SCNNode, open: Float)] = []
    private var balls: [SCNNode] = []
    /// Height of the top of the head, for name tags and speech bubbles.
    var height: Float = 1.8
    /// Where the face is, and how much around it belongs in a portrait.
    var face: (y: Float, reach: Float) = (1.2, 0.8)

    /// 0 = standing, 1 = normal walk. Only a hint: the stride follows how fast
    /// the feet really travel.
    var speed: Float = 0
    var mood: Mood = .idle { didSet { if mood != oldValue { felt = 0 } } }
    /// A point in the world that has its attention.
    var watch: V3?
    /// Called when a foot comes down, with its place in the world and the force.
    var onStep: ((V3, Float) -> Void)?
    /// Hovers instead of walking.
    var floats = false

    private var clock: Float
    private var felt: Float = 0
    private var gait: Float = 0
    private var run: Float = 0
    private var stride: Float = 0
    private var last: V3?
    private var lastHeading: Float = 0
    private var pace: Float = 0
    private var lean = Spring(), bank = Spring(), twist = Spring(), crouch = Spring(), shift = Spring(), lift = Spring(), bow = Spring()
    private var stance: Float = 0, nextStance: Float = 2
    private var glance = SIMD2<Float>(0, 0), eyeing = SIMD2<Float>(0, 0), nextGlance: Float = 1
    private var blink: Float = 2
    private var dice: UInt64

    init(seed: Int = 0) {
        clock = Float(seed) * 1.7
        blink = 1 + Float(seed % 5) * 0.7
        dice = UInt64(seed + 1) &* 0x9E37_79B9_7F4A_7C15
        root.addChildNode(figure)
        figure.addChildNode(hips)
        hips.addChildNode(body)
    }
    /// Its own little die, so a replay looks the same.
    private func roll(_ a: Float, _ b: Float) -> Float {
        dice = dice &* 6364136223846793005 &+ 1442695040888963407
        return a + (b - a) * Float((dice >> 33) % 10_000) / 10_000
    }

    /// `knee` is where it bends, in the limb's own space; `fold` +1 folds the
    /// lower half backwards, -1 forwards.
    func leg(_ node: SCNNode, at p: V3, phase: Float, swing: Float = 0.7, rest: V3 = .zero, knee: V3? = nil, fold: Float = 1) {
        hips.add(node, at: p)
        node.simdEulerAngles = rest
        legs.append(.init(node: node, phase: phase / (2 * .pi), swing: swing, rest: rest, home: p, joint: knee.map { Joint.make(in: node, at: $0) }, fold: fold))
    }

    func arm(_ node: SCNNode, at p: V3, phase: Float, swing: Float = 0.5, rest: V3 = .zero, elbow: V3? = nil) {
        body.add(node, at: p)
        node.simdEulerAngles = rest
        arms.append(.init(node: node, phase: phase, swing: swing, rest: rest, home: p, joint: elbow.map { Joint.make(in: node, at: $0) }, fold: -1))
    }

    func sway(_ node: SCNNode, axis: V3, reach: Float, pace: Float, phase: Float = 0) {
        loose.append(.init(node: node, axis: axis, reach: reach, pace: pace, phase: phase, rest: node.simdEulerAngles))
    }

    private func drift(_ speed: Float, _ lane: Float) -> Float { Noise.value(V3(clock * speed, lane * 7.3, 0.5)) }

    func update(_ dt: Float) {
        guard dt > 0 else { return }
        clock += dt; felt += dt

        // How fast are we really going, and which way?
        let size = max(0.01, root.simdScale.x * figure.simdScale.x), at = root.simdPosition, heading = root.simdEulerAngles.y
        var move = last.map { (at - $0) / size } ?? .zero
        last = at
        if simd_length(move) > 2.5 { move = .zero } // put down somewhere else
        var turned = (heading - lastHeading).truncatingRemainder(dividingBy: 2 * .pi)
        if turned > .pi { turned -= 2 * .pi }; if turned < -.pi { turned += 2 * .pi }
        lastHeading = heading
        let forward = (move.x * sin(heading) + move.z * cos(heading)) / dt, over = simd_length(SIMD2(move.x, move.z)) / dt
        let reach = max(0.25, legs.map(\.home.y).max() ?? 0.45)
        // Told to walk but not going anywhere: walk on the spot.
        let wanted = over > 0.12 ? (forward < -0.35 * over ? -over : over) : (speed > 0.05 && !floats ? speed * reach * 3 : 0)
        let before = pace
        pace = follow(pace, wanted, 14, dt)
        let going = abs(pace) > 0.10
        gait = follow(gait, going ? 1 : 0, going ? 12 : 8, dt)
        run = follow(run, smooth((abs(pace) / reach - 5) / 9), 8, dt)

        // Steps as long as the legs allow, then quicker ones.
        let cadence = simd_clamp(abs(pace) / (reach * 2.9), 0.75, 2.55), ground = mix(0.60, 0.40, run)
        if gait > 0.01 { stride += dt * cadence * (pace < 0 ? -1 : 1); stride -= stride.rounded(.down) }
        let open = asin(simd_clamp(abs(pace) * ground / (2 * reach * cadence), 0.10, 0.70))

        var drop: Float = 0, held = 0
        for i in legs.indices {
            let leg = legs[i]
            var p = stride + leg.phase; p -= p.rounded(.down)
            let most = min(open, leg.swing * 1.15)
            var angle: Float, fold: Float = 0
            if p < ground {
                let s = p / ground
                angle = -most * (1 - 2 * s)                                   // planted: the body passes over it
                fold = sin(s * .pi) * mix(0.10, 0.34, run)
                drop += reach * (cos(angle) - 1) - fold * reach * 0.12; held += 1
            } else {
                let s = (p - ground) / (1 - ground)
                angle = -most * (smooth(s) * 2 - 1)                           // and swings through to the next
                fold = sin(min(1, s * 1.12) * .pi) * mix(0.85, 1.55, run)
            }
            if p < leg.before - 0.5, gait > 0.6, pace > 0, let onStep { onStep(leg.node.simdWorldPosition - V3(0, leg.home.y * size, 0), mix(0.4, 1, run)) }
            legs[i].before = p
            // Toes up and knees soft when it has something to celebrate or mourn.
            let sink = max(0, -crouch.value) * 2.4
            leg.node.simdEulerAngles = leg.rest + V3(angle * gait - sink * 0.5 * leg.fold, 0, 0)
            if let joint = leg.joint { joint.simdEulerAngles = V3((fold * gait + sink) * leg.fold, 0, 0); leg.node.simdPosition = leg.home }
            else { leg.node.simdPosition = leg.home + V3(0, fold * 0.085 * gait, 0) }
        }
        if held > 0 { drop /= Float(held) }
        let beat = stride * 2 * .pi
        let flight = run * max(0, sin(beat * 2 - 0.9)) * reach * 0.13

        // Weight shifts from one foot to the other every now and then.
        nextStance -= dt
        if nextStance < 0 { stance = roll(-1, 1); nextStance = roll(3.5, 8) }
        shift.pull(to: gait > 0.3 ? 0 : stance, stiff: 2.6, damp: 0.9, dt)

        // The mood, in gestures that begin, peak and settle.
        var rise: Float = 0, hang: Float = 0, up: Float = 0, down: Float = 0, hands: Float = 0
        switch mood {
        case .idle: break
        case .cheer:
            // Fists up with a dip before it, held, lowered; again after a while.
            let t = felt.truncatingRemainder(dividingBy: 4.6)
            up = smooth((t - 0.10) / 0.30) * (1 - smooth((t - 2.1) / 0.8))
            down = t < 0.16 ? 0.10 : 0
            rise = sin(simd_clamp((t - 0.16) / 0.5, 0, 1) * .pi) * 0.07 + sin(simd_clamp((t - 0.80) / 0.45, 0, 1) * .pi) * 0.035
            hang = -0.07 * up
        case .sad:
            hang = 0.24 + 0.03 * drift(0.5, 3); down = 0.045 + 0.02 * max(0, sin(felt * 1.1))
        case .talk:
            hands = 0.6 + 0.4 * drift(0.9, 5); hang = 0.05 * drift(1.3, 6)
        }
        lift.pull(to: up, stiff: 11, damp: 0.55, dt)
        bow.pull(to: hang, stiff: 6, damp: 0.8, dt)
        crouch.pull(to: -down, stiff: 14, damp: 0.7, dt)

        // Lean into speed, brace when stopping, bank through corners.
        let push = simd_clamp((pace - before) / dt, -40, 40)
        lean.pull(to: simd_clamp(pace / reach * 0.012, -0.10, 0.20) * gait + push * 0.0035, stiff: 9, damp: 0.6, dt)
        bank.pull(to: simd_clamp(-turned / dt * 0.030, -0.22, 0.22) * gait, stiff: 8, damp: 0.6, dt)
        twist.pull(to: simd_clamp(turned / dt * 0.06, -0.4, 0.4) * (1 - gait * 0.6), stiff: 8, damp: 0.6, dt)

        // Where the eyes go, the head wants to follow.
        nextGlance -= dt
        if nextGlance < 0 {
            let far = roll(0, 1) < 0.35
            glance = far ? SIMD2(roll(-0.50, 0.50), roll(-0.16, 0.12)) : SIMD2(roll(-0.14, 0.14), roll(-0.06, 0.06))
            nextGlance = far ? roll(0.5, 1.6) : roll(0.9, 3.4)
        }
        var aim = glance
        if let watch {
            let d = watch - (at + V3(0, face.y * size, 0)), flat = simd_length(SIMD2(d.x, d.z))
            var yaw = (atan2(d.x, d.z) - heading).truncatingRemainder(dividingBy: 2 * .pi)
            if yaw > .pi { yaw -= 2 * .pi }; if yaw < -.pi { yaw += 2 * .pi }
            if abs(yaw) < 1.9 { aim = SIMD2(simd_clamp(yaw, -0.62, 0.62), simd_clamp(-atan2(d.y, flat), -0.35, 0.35)) + glance * 0.18 }
        }
        eyeing += (aim - eyeing) * (1 - exp(-26 * dt))
        for ball in balls { ball.simdEulerAngles = V3(eyeing.y, eyeing.x * 0.8, 0) }

        let breath = sin(clock * 1.75), calm = 1 - gait
        let bob = floats ? sin(clock * 1.5) * 0.045 + drift(0.6, 9) * 0.03 : drop * gait + flight * gait
        hips.simdPosition = V3(sin(beat) * -0.030 * gait * (1 - run) + shift.value * 0.030 * calm, bob + crouch.value + rise * 0.7, 0)
        hips.simdEulerAngles = V3(0, 0, shift.value * -0.012 * calm)
        body.simdPosition = V3(0, breath * 0.005 + rise * 0.3, 0)
        // The chest fills; the rest keeps its size.
        body.simdScale = V3(1 + breath * 0.004, 1 + breath * 0.006, 1 + breath * 0.012)
        body.simdEulerAngles = V3(lean.value + bow.value + sin(beat * 2) * 0.020 * gait + drift(0.35, 1) * 0.016 * calm,
                                  twist.value + eyeing.x * 0.20 * calm + sin(beat) * 0.085 * gait * (1 - 0.3 * run) + drift(0.25, 2) * 0.05 * calm,
                                  bank.value + sin(beat) * 0.035 * gait + shift.value * 0.030 * calm)

        for i in arms.indices {
            let arm = arms[i], side: Float = arm.home.x < 0 ? -1 : 1, lane = Float(i)
            let s = sin(beat + arm.phase), big = mix(1, 1.45, run)
            var e = arm.rest, bend = 0.12 + 0.05 * drift(0.5, 20 + lane)
            e.x += s * arm.swing * gait * big - lean.value * 0.8 + drift(0.45, 10 + lane) * 0.05 * calm + breath * 0.008
            e.z += side * (breath * 0.010 + abs(bank.value) * 0.25 + run * 0.06)
            bend += gait * (mix(0.22, 1.25, run) + max(0, -s) * mix(0.30, 0.35, run))
            if hands > 0 {
                // One hand makes the point, the other waits for its turn.
                let turn = smooth(0.5 + 0.9 * Noise.value(V3(clock * 0.55 + lane * 11, 3.1, lane)))
                e.x -= hands * (0.20 + 0.55 * turn + 0.10 * sin(clock * 5.1 + lane * 2)); e.z += side * hands * 0.12 * turn
                bend += hands * (0.35 + 0.75 * turn + 0.18 * sin(clock * 6.3 + lane))
            }
            if lift.value != 0 {
                let mine = lift.value * (i % 2 == 0 ? 1 : 0.72)
                // Straight up and wide, clear of the face.
                e.x -= mine * 2.75; e.z = mix(e.z, -side * 0.42, min(1, mine)); bend = mix(bend, 0.30 + 0.16 * sin(felt * 9) * max(0, 1 - felt * 0.7), min(1, mine))
            }
            arm.node.simdEulerAngles = e
            arm.joint?.simdEulerAngles = V3(-bend, 0, 0)
        }
        let shove = -push * 0.010 - drop * gait * 1.5 + twist.value * 0.4
        for i in loose.indices {
            loose[i].lag.pull(to: simd_clamp(shove, -1, 1) * 1.6, stiff: 7 + loose[i].pace * 2, damp: 0.28, dt)
            let bit = loose[i]
            let idle = Noise.value(V3(clock * bit.pace * 0.55, bit.phase * 3.7, 1.5)) * 1.3 + 0.35 * sin(clock * bit.pace + bit.phase)
            bit.node.simdEulerAngles = bit.rest + bit.axis * bit.reach * (idle * (1 + gait * 0.4) + bit.lag.value * 1.4)
        }

        blink -= dt
        if blink < -0.15 { blink = roll(1.4, 5.2) }
        for lid in lids {
            let shut: Float = blink < 0 ? 1 : 0, sleepy: Float = mood == .sad ? 0.42 : 0
            // The lids ride along with the eye.
            let angle = mix(lid.open + eyeing.y * 0.6, 0.95, max(shut, sleepy))
            lid.node.simdEulerAngles.x = follow(lid.node.simdEulerAngles.x, angle, shut > 0 ? 44 : 22, dt)
        }
    }

    // MARK: Eyes

    /// A wet eyeball looking along +z, with a lid in the skin colour.
    /// `open`: lid angle when relaxed; -1.2 is wide open, 0 is half shut.
    @discardableResult
    func eye(in parent: SCNNode, at p: V3, radius: Float, iris: UInt32, skin: V3, open: Float = -0.75,
             look: V3 = .zero, slit: Bool = false, tilt: Float = 0, white: UInt32 = 0xEDE4CE) -> SCNNode {
        let holder = parent.add(SCNNode(), at: p)
        holder.simdEulerAngles = look
        let ball = SCNSphere(radius: CGFloat(radius))
        ball.segmentCount = 40
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = Self.eyeTexture(iris: iris, slit: slit, white: white)
        m.emission.contents = m.diffuse.contents
        m.emission.intensity = 0.16
        m.roughness.contents = 0.08
        ball.materials = [m]
        let globe = SCNNode(geometry: ball)
        holder.addChildNode(globe); balls.append(globe)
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
            c.addEllipse(in: disc(112)); c.clip()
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
            c.fillEllipse(in: slit ? CGRect(x: mid.x - 70, y: mid.y - 16, width: 140, height: 32) : disc(42))
            c.setFillColor(NSColor.white.withAlphaComponent(0.85).cgColor)
            c.fillEllipse(in: disc(13, CGPoint(x: mid.x - 38, y: mid.y - 42)))
        }
        eyes[key] = image
        return image
    }
}

/// Bends a sculpted limb at one place, smoothly, as skin and cloth do.
private enum Joint {
    private static var weights: [String: (SCNGeometrySource, SCNGeometrySource)] = [:]

    static func make(in limb: SCNNode, at p: V3) -> SCNNode {
        let bone = SCNNode()
        bone.simdPosition = p
        let parts = ([limb] + limb.childNodes).filter { $0.geometry != nil }
        limb.addChildNode(bone)
        for part in parts where part === limb || part.simdTransform == matrix_identity_float4x4 {
            guard let g = part.geometry, let (w, k) = source(g, p) else { continue }
            let back = SCNMatrix4MakeTranslation(CGFloat(-p.x), CGFloat(-p.y), CGFloat(-p.z))
            let skin = SCNSkinner(baseGeometry: g, bones: [limb, bone], boneInverseBindTransforms: [NSValue(scnMatrix4: SCNMatrix4Identity), NSValue(scnMatrix4: back)], boneWeights: w, boneIndices: k)
            part.skinner = skin
        }
        return bone
    }

    /// How much of every vertex belongs to the lower half.
    private static func source(_ g: SCNGeometry, _ p: V3) -> (SCNGeometrySource, SCNGeometrySource)? {
        let key = "\(ObjectIdentifier(g).hashValue)-\(p.y)"
        if let ready = weights[key] { return ready }
        guard let at = g.sources(for: .vertex).first else { return nil }
        let soft: Float = 0.075
        var w = [SIMD2<Float>](); w.reserveCapacity(at.vectorCount)
        at.data.withUnsafeBytes { raw in
            for i in 0..<at.vectorCount {
                let y = raw.loadUnaligned(fromByteOffset: at.dataOffset + i * at.dataStride + 4, as: Float.self)
                let low = smooth((p.y + soft - y) / (2 * soft))
                w.append(SIMD2(1 - low, low))
            }
        }
        let k = [SIMD2<UInt16>](repeating: SIMD2(0, 1), count: w.count)
        let made = (SCNGeometrySource(data: w.withUnsafeBytes { Data($0) }, semantic: .boneWeights, vectorCount: w.count, usesFloatComponents: true, componentsPerVector: 2, bytesPerComponent: 4, dataOffset: 0, dataStride: 8),
                    SCNGeometrySource(data: k.withUnsafeBytes { Data($0) }, semantic: .boneIndices, vectorCount: k.count, usesFloatComponents: false, componentsPerVector: 2, bytesPerComponent: 2, dataOffset: 0, dataStride: 4))
        weights[key] = made
        return made
    }
}
