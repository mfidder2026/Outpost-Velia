import SceneKit
import AppKit
import simd
import Forge

/// Sky, sun and air. One look for every scene, in a few moods.
enum Light {

    struct Look {
        var zenith: UInt32, middle: UInt32, horizon: UInt32, ground: UInt32
        var sun: UInt32, sunPower: CGFloat
        var skyPower: CGFloat
        var elevation: Float, heading: Float
        var stars: CGFloat = 0
        var aurora = false
    }

    static let day = Look(zenith: 0x2E9BEA, middle: 0x7CD3F7, horizon: 0xFFF0D2, ground: 0xB9D98B,
                          sun: 0xFFF1D6, sunPower: 860, skyPower: 0.85, elevation: 0.95, heading: 0.6)
    static let dawn = Look(zenith: 0x5FA8F0, middle: 0xFFC9D6, horizon: 0xFFE9B8, ground: 0xC7D796,
                           sun: 0xFFDDB0, sunPower: 840, skyPower: 0.85, elevation: 0.62, heading: -0.9)
    static let golden = Look(zenith: 0x4B8FE0, middle: 0xFFCF9E, horizon: 0xFFE08A, ground: 0xD2CB7E,
                             sun: 0xFFCF8A, sunPower: 960, skyPower: 0.95, elevation: 0.72, heading: 1.0)
    static let dusk = Look(zenith: 0x5B6BE0, middle: 0xF2A0C8, horizon: 0xFFC59A, ground: 0xBFA5B0,
                           sun: 0xFFC2A0, sunPower: 1050, skyPower: 1.25, elevation: 0.80, heading: 1.3, stars: 0.35)
    static let aurora = Look(zenith: 0x27358F, middle: 0x4C7FD6, horizon: 0x9BE8D8, ground: 0x7FA8B8,
                             sun: 0xDCE6FF, sunPower: 960, skyPower: 1.45, elevation: 0.9, heading: -0.4, stars: 1, aurora: true)

    /// Panorama (2:1) used both as backdrop and as ambient light.
    static func sky(_ look: Look, width: Int = 2048, backdrop: Bool = true) -> NSImage {
        Canvas.image(width, width / 2) { c, size in
            let mid = size.height / 2
            // As a light source the ground is a neutral warm reflector; green
            // bounce light would make every cream surface look seasick.
            let floor = backdrop ? Paint.ns(look.ground) : Paint.ns(look.ground).blended(withFraction: 0.75, of: Paint.ns(0xE8D3C2))!
            Canvas.gradient(c, [(0, Paint.ns(look.zenith)), (0.26, Paint.ns(look.zenith).blended(withFraction: 0.45, of: Paint.ns(look.middle))!),
                                (0.455, Paint.ns(look.middle)), (0.5, Paint.ns(look.horizon)),
                                (0.53, backdrop ? Paint.ns(look.horizon) : floor), (1, backdrop ? Paint.ns(look.middle) : floor.blended(withFraction: 0.2, of: .black)!)],
                            from: .zero, to: CGPoint(x: 0, y: size.height))
            guard backdrop else { return }
            var seed: UInt64 = 7
            func random() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((seed >> 33) % 10000) / 10000 }
            if look.stars > 0 {
                for _ in 0..<900 {
                    let y = random() * mid * 0.86, r = 0.6 + random() * 1.7
                    c.setFillColor(NSColor.white.withAlphaComponent(look.stars * (0.25 + random() * 0.75) * (1 - y / mid * 0.8)).cgColor)
                    c.fillEllipse(in: CGRect(x: random() * size.width, y: y, width: r, height: r))
                }
            }
            if look.aurora {
                for band in 0..<4 {
                    for i in 0..<260 {
                        let x = CGFloat(i) / 260 * size.width
                        let y = mid * (0.46 + 0.10 * sin(CGFloat(i) * 0.048 + CGFloat(band) * 1.7) + CGFloat(band) * 0.06)
                        let color = [Paint.ns(0x6BFFC8), Paint.ns(0x7FE8FF), Paint.ns(0xC79BFF), Paint.ns(0x8CFFB0)][band]
                        let h = mid * (0.26 + 0.10 * sin(CGFloat(i) * 0.11 + CGFloat(band)))
                        c.saveGState()
                        c.clip(to: CGRect(x: x, y: y - h, width: size.width / 260 + 1, height: h))
                        Canvas.gradient(c, [(0, color.withAlphaComponent(0)), (1, color.withAlphaComponent(0.34))], from: CGPoint(x: x, y: y - h), to: CGPoint(x: x, y: y))
                        c.restoreGState()
                    }
                }
            }
        }
    }

    private static var cache: [String: (NSImage, NSImage)] = [:]

    /// Puts sky, ambient light, sun and fog into a scene.
    @discardableResult
    static func install(_ look: Look, in scene: SCNScene, reach: CGFloat = 26, fog: ClosedRange<CGFloat>? = nil,
                        target: V3 = .zero) -> SCNNode {
        let key = "\(look.zenith)-\(look.middle)-\(look.sun)"
        let images = cache[key] ?? (sky(look), sky(look, width: 256, backdrop: false))
        cache[key] = images
        scene.background.contents = images.0
        scene.lightingEnvironment.contents = images.1
        scene.lightingEnvironment.intensity = look.skyPower
        if let fog {
            scene.fogColor = Paint.ns(look.horizon).blended(withFraction: 0.35, of: Paint.ns(look.middle))!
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
        light.shadowRadius = 5
        light.shadowBias = 3
        light.shadowColor = Paint.ns(0x3A2A66, 0.42)
        light.automaticallyAdjustsShadowProjection = false
        light.orthographicScale = reach
        light.zNear = 1
        light.zFar = 160
        sun.light = light
        let d = V3(sin(look.heading) * cos(look.elevation), sin(look.elevation), cos(look.heading) * cos(look.elevation))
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
        camera.exposureOffset = -0.15
        camera.averageGray = 0.18
        camera.whitePoint = 1.0
        camera.bloomIntensity = bloom ? 0.35 : 0
        camera.bloomThreshold = 1.1
        camera.bloomBlurRadius = 10
        camera.saturation = 1.12
        camera.contrast = 0.04
        camera.screenSpaceAmbientOcclusionIntensity = 0.7
        camera.screenSpaceAmbientOcclusionRadius = 0.35
        node.camera = camera
        return node
    }
}
