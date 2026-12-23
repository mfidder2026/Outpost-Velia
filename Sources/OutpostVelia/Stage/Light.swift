import SceneKit
import AppKit
import simd
import Forge

/// A camera on a crane: it gathers speed, slows down before it arrives, and is
/// never quite still.
struct Crane {
    private(set) var eye: V3, target: V3
    private var eyePace = V3.zero, targetPace = V3.zero

    init(eye: V3, target: V3) { self.eye = eye; self.target = target }

    mutating func cut(eye: V3, target: V3) { self = Crane(eye: eye, target: target) }

    /// `glide` is how quickly it follows; about 2 to 5.
    mutating func move(eye to: V3, target look: V3, glide: Float, _ dt: Float) {
        let k = glide * 2, n = max(1, Int((dt * k / 0.2).rounded(.up))), h = dt / Float(n)
        for _ in 0..<n {
            eyePace += ((to - eye) * k * k - eyePace * 2 * k) * h; eye += eyePace * h
            targetPace += ((look - target) * k * k - targetPace * 2 * k) * h; target += targetPace * h
        }
    }

    /// The slow breathing of a hand-held camera, smaller than you notice.
    func place(_ camera: SCNNode, clock: Float, shake: V3 = .zero) {
        let far = simd_distance(eye, target), t = clock * 0.16
        let drift = V3(Noise.value(V3(t, 1.5, 0)), Noise.value(V3(t, 5.5, 3)) * 0.6, Noise.value(V3(t, 9.5, 7)) * 0.4) * far * 0.006
        camera.simdPosition = eye + drift + shake
        camera.gaze(target + shake * 0.5)
    }
}

/// Sky, sun and air. One look for every scene, in a few moods.
enum Light {

    struct Look {
        var zenith: UInt32, middle: UInt32, horizon: UInt32, ground: UInt32
        var sun: UInt32, sunPower: CGFloat
        var skyPower: CGFloat
        var elevation: Float, heading: Float
        var stars: CGFloat = 0
        var aurora = false
        /// How cloudy it is, 0...1.
        var cover: Float = 0.8
    }

    static let day = Look(zenith: 0x2468A0, middle: 0x7FB4CC, horizon: 0xDFE3DA, ground: 0xC9B084,
                          sun: 0xFFEBCB, sunPower: 1500, skyPower: 1.12, elevation: 0.74, heading: 0.75)
    static let dawn = Look(zenith: 0x4A7794, middle: 0xD9AE9A, horizon: 0xF3D3A6, ground: 0xC0A67A,
                           sun: 0xFFE2C0, sunPower: 1660, skyPower: 1.80, elevation: 0.46, heading: -0.95, cover: 1)
    static let golden = Look(zenith: 0x3B7089, middle: 0xD6A379, horizon: 0xF2C184, ground: 0xC19C63,
                             sun: 0xFFD09A, sunPower: 1640, skyPower: 1.50, elevation: 0.50, heading: 1.05, cover: 0.9)
    static let dusk = Look(zenith: 0x3A4A7C, middle: 0xB0727F, horizon: 0xEBA37A, ground: 0xA98476,
                           sun: 0xFFD2B4, sunPower: 1720, skyPower: 2.15, elevation: 0.52, heading: 1.3, stars: 0.5, cover: 1)
    static let aurora = Look(zenith: 0x223C74, middle: 0x44809C, horizon: 0xB0D8CA, ground: 0x93AFAA,
                             sun: 0xE2ECFA, sunPower: 1600, skyPower: 2.35, elevation: 0.72, heading: -0.5, stars: 1, aurora: true, cover: 0.35)

    /// From the world towards the sun.
    static func direction(_ look: Look) -> V3 {
        V3(sin(look.heading) * cos(look.elevation), sin(look.elevation), cos(look.heading) * cos(look.elevation))
    }

    /// The sky as a light source (2:1). What you see of it is drawn by `Sky`.
    static func sky(_ look: Look, width: Int = 256) -> NSImage {
        Canvas.image(width, width / 2) { c, size in
            // The ground is a neutral warm reflector; green bounce light would
            // make every cream surface look seasick.
            let floor = Paint.ns(look.ground).blended(withFraction: 0.6, of: Paint.ns(0xDCC8B4))!
            Canvas.gradient(c, [(0, Paint.ns(look.zenith)), (0.33, Paint.ns(look.zenith).blended(withFraction: 0.35, of: Paint.ns(look.middle))!),
                                (0.425, Paint.ns(look.middle)), (0.495, Paint.ns(look.horizon)), (0.515, floor.blended(withFraction: 0.25, of: .black)!), (1, floor.blended(withFraction: 0.55, of: .black)!)],
                            from: .zero, to: CGPoint(x: 0, y: size.height))
        }
    }

    private static var cache: [String: NSImage] = [:]

    /// Puts sky, ambient light, sun and fog into a scene.
    @discardableResult
    static func install(_ look: Look, in scene: SCNScene, reach: CGFloat = 26, fog: ClosedRange<CGFloat>? = nil,
                        target: V3 = .zero, seenBy camera: SCNNode? = nil) -> SCNNode {
        let key = "\(look.zenith)-\(look.middle)-\(look.sun)"
        let image = cache[key] ?? sky(look)
        cache[key] = image
        scene.background.contents = Paint.ns(look.horizon)
        scene.lightingEnvironment.contents = image
        scene.lightingEnvironment.intensity = look.skyPower
        if let camera {
            camera.childNode(withName: "dome", recursively: false)?.removeFromParentNode()
            camera.addChildNode(Sky.dome(look))
        }
        if let fog {
            scene.fogColor = Paint.ns(look.horizon).blended(withFraction: 0.18, of: Paint.ns(look.middle))!
            scene.fogStartDistance = fog.lowerBound
            scene.fogEndDistance = fog.upperBound
            scene.fogDensityExponent = 1.4
        }
        scene.rootNode.childNode(withName: "sun", recursively: false)?.removeFromParentNode()
        let sun = SCNNode()
        sun.name = "sun"
        let light = SCNLight()
        light.type = .directional
        light.color = Paint.ns(look.sun)
        light.intensity = look.sunPower
        light.castsShadow = true
        light.shadowMode = .forward
        light.shadowMapSize = CGSize(width: 4096, height: 4096)
        light.shadowSampleCount = 16
        light.shadowRadius = 3.5
        light.shadowBias = 3
        light.shadowColor = Paint.ns(0x141E33, 0.80)
        light.automaticallyAdjustsShadowProjection = false
        light.orthographicScale = reach
        light.zNear = 1
        light.zFar = 160
        sun.light = light
        let d = direction(look)
        sun.simdPosition = target + d * 70
        sun.simdLook(at: target)
        scene.rootNode.addChildNode(sun)
        return sun
    }

    static func camera(fov: CGFloat = 38, bloom: Bool = true) -> SCNNode {
        let node = SCNNode()
        let camera = SCNCamera()
        camera.fieldOfView = fov
        camera.zNear = 0.1
        camera.zFar = 400
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = false
        camera.exposureOffset = 0.12
        camera.averageGray = 0.18
        camera.whitePoint = 1.0
        camera.bloomIntensity = bloom ? 0.45 : 0
        camera.bloomThreshold = 1.0
        camera.bloomBlurRadius = 14
        camera.screenSpaceAmbientOcclusionIntensity = 1.1
        camera.screenSpaceAmbientOcclusionRadius = 0.45
        camera.screenSpaceAmbientOcclusionBias = 0.02
        camera.colorGrading.contents = grade
        camera.colorGrading.intensity = 1
        camera.vignettingPower = 0.9
        camera.vignettingIntensity = 0.38
        node.camera = camera
        return node
    }

    /// Blurs what is in front of and behind `distance`, as a real lens does.
    static func lens(_ node: SCNNode, focus distance: Float?, stop: CGFloat = 0.3) {
        guard let camera = node.camera else { return }
        camera.wantsDepthOfField = distance != nil
        guard let distance else { return }
        camera.focusDistance = CGFloat(distance)
        camera.fStop = stop
        camera.apertureBladeCount = 7
        camera.focalBlurSampleCount = 20
    }

    /// The print: a gentle film curve, cool shadows, warm light, quiet colour.
    private static let grade: CGImage = {
        let n = 32
        return Canvas.raw(n * n, n) { x, y in
            let r = Float(x % n) / Float(n - 1), b = Float(x / n) / Float(n - 1), g = Float(y) / Float(n - 1)
            var c = V3(r, g, b)
            let light = simd_dot(c, V3(0.2126, 0.7152, 0.0722))
            c = mix(V3(repeating: light), c, 0.80)
            c = c + (c * c * (3 - 2 * c) - c) * 0.20                       // contrast
            c += V3(-0.006, 0.004, 0.022) * (1 - smooth(light * 2.4))       // shadows towards petrol
            c += V3(0.016, 0.006, -0.016) * smooth(light * 1.6 - 0.4)       // light towards straw
            return c
        }
    }()
}
