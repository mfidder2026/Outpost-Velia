import SceneKit
import SwiftUI
import Forge
import GameCore

/// Little photographs of the models, for use in the interface.
enum Portraits {
    private static var faces: [String: NSImage] = [:]
    private static var icons: [Resource: NSImage] = [:]
    private static var pipImage: NSImage?

    static func prepare(_ cast: [(Race, Int)]) { for (r, p) in cast { _ = face(r, p) }; for r in Resource.allCases { _ = icon(r) } }

    private static func shoot(_ subject: SCNNode, eye: V3, at: V3, fov: CGFloat, size: CGFloat, background: NSColor) -> NSImage {
        let scene = SCNScene()
        Light.install(Light.day, in: scene, reach: 6)
        scene.background.contents = background
        scene.rootNode.childNode(withName: "sun", recursively: false)?.simdPosition = V3(20, 50, 60)
        scene.rootNode.childNode(withName: "sun", recursively: false)?.gaze(.zero)
        scene.rootNode.addChildNode(subject)
        let camera = Light.camera(fov: fov)
        if background.alphaComponent < 1 { camera.camera!.wantsHDR = false; camera.camera!.bloomIntensity = 0; camera.camera!.screenSpaceAmbientOcclusionIntensity = 0 }
        camera.simdPosition = eye; camera.gaze(at)
        scene.rootNode.addChildNode(camera)
        let r = SCNRenderer(device: nil, options: nil)
        r.scene = scene; r.pointOfView = camera
        SCNTransaction.flush()
        return r.snapshot(atTime: 0, with: CGSize(width: size, height: size), antialiasingMode: .multisampling4X)
    }

    static func face(_ race: Race, _ player: Int) -> NSImage {
        let key = "\(race.rawValue)\(player)"
        if let ready = faces[key] { return ready }
        let c = Aliens.make(race, playerID: player)
        for _ in 0..<12 { c.update(0.04) }
        // Where the face is, and how big.
        let (y, r): (Float, Float) = switch race {
        case .hummock: (1.12, 0.80); case .lumoth: (1.42, 0.62); case .crustok: (1.12, 0.80); case .octari: (1.22, 0.78)
        case .tincan: (1.30, 0.58); case .petalin: (1.30, 0.68); case .axolu: (1.20, 0.70); case .stiltling: (2.08, 0.52) }
        c.root.simdEulerAngles = V3(0, 0.22, 0)
        let image = shoot(c.root, eye: V3(0, y + 0.25, 6 * r), at: V3(0, y, 0), fov: 21, size: 256,
                          background: Paint.player(player).blended(withFraction: 0.62, of: .white)!)
        faces[key] = image
        return image
    }

    static func pip() -> NSImage {
        if let pipImage { return pipImage }
        let c = Critters.pip(); for _ in 0..<12 { c.update(0.04) }
        c.root.simdEulerAngles = V3(0, 0.2, 0)
        let image = shoot(c.root, eye: V3(0, 0.75, 4.6), at: V3(0, 0.62, 0), fov: 17, size: 360, background: Paint.ns(0xFFE0B8))
        pipImage = image
        return image
    }

    static func icon(_ r: Resource) -> NSImage {
        if let ready = icons[r] { return ready }
        let n = SCNNode(); n.add(Props.goods(r), at: .zero)
        n.simdEulerAngles = V3(0.1, 0.5, r == .grain ? -0.12 : 0)
        let image = shoot(n, eye: V3(0, 0.45, 2.4), at: V3(0, r == .grain ? 0.03 : 0, 0), fov: r == .ferrite ? 16 : 19, size: 128, background: .clear)
        icons[r] = image
        return image
    }
}
