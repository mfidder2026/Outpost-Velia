import AppKit
import SceneKit

/// Terrain kind of a tile on the planet Velia.
enum Terrain {
    case plains
    case river
    case mountain

    var diffuseColor: NSColor {
        switch self {
        case .plains: return NSColor(red: 0.42, green: 0.58, blue: 0.30, alpha: 1)
        case .river: return NSColor(red: 0.20, green: 0.42, blue: 0.78, alpha: 1)
        case .mountain: return NSColor(red: 0.52, green: 0.45, blue: 0.38, alpha: 1)
        }
    }
}

/// Builds the M0 diorama: an 8x6 grid whose central 2x2 cells form the town
/// of Haven, leaving 44 land plots for the settlers.
enum VeliaScene {
    static let columns = 8
    static let rows = 6
    static let plotSpacing: CGFloat = 1.0

    /// The town of Haven occupies this block (0-based, inclusive).
    static let townRows = 2...3
    static let townCols = 3...4

    /// River tiles: best for Grain, unusable for mining.
    static let riverPlots: [(Int, Int)] = [(1, 6), (2, 6), (3, 6), (4, 6)]

    /// Mountain tiles: best for Ferrite mining.
    static let mountainPlots: [(Int, Int)] = [
        (0, 0), (0, 1), (1, 0),
        (5, 0), (5, 1),
        (4, 7), (5, 6), (5, 7),
    ]

    static func makeScene() -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = NSColor(white: 0.03, alpha: 1.0)

        addLighting(to: scene)
        addCamera(to: scene)
        addBasePlate(to: scene)
        addPlots(to: scene)
        addHaven(to: scene)
        return scene
    }

    // MARK: - Layout helpers

    private static func isTown(row: Int, col: Int) -> Bool {
        townRows.contains(row) && townCols.contains(col)
    }

    private static func isListed(_ plots: [(Int, Int)], row: Int, col: Int) -> Bool {
        plots.contains { $0.0 == row && $0.1 == col }
    }

    private static func terrain(row: Int, col: Int) -> Terrain {
        if isListed(riverPlots, row: row, col: col) { return .river }
        if isListed(mountainPlots, row: row, col: col) { return .mountain }
        return .plains
    }

    private static func position(row: CGFloat, col: CGFloat) -> SCNVector3 {
        let x = (col - CGFloat(columns - 1) / 2) * plotSpacing
        let z = (row - CGFloat(rows - 1) / 2) * plotSpacing
        return SCNVector3(Float(x), 0, Float(z))
    }

    // MARK: - Scene pieces

    private static func makeTile(terrain: Terrain) -> SCNNode {
        let box = SCNBox(width: 0.92, height: 0.12, length: 0.92, chamferRadius: 0.02)
        box.firstMaterial?.diffuse.contents = terrain.diffuseColor
        let node = SCNNode(geometry: box)

        if terrain == .river {
            node.position.y = -0.04 // water sits a little lower
        }

        if terrain == .mountain {
            let cone = SCNCone(topRadius: 0.02, bottomRadius: 0.34, height: 0.55)
            cone.firstMaterial?.diffuse.contents = NSColor(white: 0.35, alpha: 1)
            let peak = SCNNode(geometry: cone)
            peak.position.y = 0.33
            node.addChildNode(peak)
        }

        return node
    }

    private static func addPlots(to scene: SCNScene) {
        for row in 0..<rows {
            for col in 0..<columns where !isTown(row: row, col: col) {
                let tile = makeTile(terrain: terrain(row: row, col: col))
                tile.position = position(row: CGFloat(row), col: CGFloat(col))
                scene.rootNode.addChildNode(tile)
            }
        }
    }

    private static func addHaven(to scene: SCNScene) {
        let haven = SCNNode()
        haven.position = position(row: 2.5, col: 3.5) // center of the 2x2 town block

        let plaza = SCNBox(width: 1.9, height: 0.14, length: 1.9, chamferRadius: 0.03)
        plaza.firstMaterial?.diffuse.contents = NSColor(red: 0.76, green: 0.63, blue: 0.42, alpha: 1)
        haven.addChildNode(SCNNode(geometry: plaza))

        // A handful of simple buildings.
        let buildingSpecs: [(x: CGFloat, z: CGFloat, w: CGFloat, h: CGFloat, d: CGFloat)] = [
            (-0.5, -0.5, 0.5, 0.5, 0.5),
            (0.5, -0.4, 0.4, 0.7, 0.4),
            (-0.4, 0.5, 0.45, 0.4, 0.45),
            (0.5, 0.5, 0.5, 0.6, 0.35),
        ]
        for spec in buildingSpecs {
            let box = SCNBox(width: spec.w, height: spec.h, length: spec.d, chamferRadius: 0.02)
            box.firstMaterial?.diffuse.contents = NSColor(red: 0.85, green: 0.77, blue: 0.60, alpha: 1)
            let building = SCNNode(geometry: box)
            building.position = SCNVector3(Float(spec.x), Float(0.07 + spec.h / 2), Float(spec.z))
            haven.addChildNode(building)
        }

        scene.rootNode.addChildNode(haven)
    }

    private static func addBasePlate(to scene: SCNScene) {
        let plate = SCNBox(
            width: CGFloat(columns) + 0.6,
            height: 0.5,
            length: CGFloat(rows) + 0.6,
            chamferRadius: 0.1
        )
        plate.firstMaterial?.diffuse.contents = NSColor(white: 0.16, alpha: 1)
        let node = SCNNode(geometry: plate)
        node.position.y = -0.32
        scene.rootNode.addChildNode(node)
    }

    private static func addLighting(to scene: SCNScene) {
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 350
        ambient.light?.color = NSColor(white: 0.9, alpha: 1)
        scene.rootNode.addChildNode(ambient)

        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 700
        sun.position = SCNVector3(6, 10, 6)
        sun.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(sun)
    }

    private static func addCamera(to scene: SCNScene) {
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.zFar = 200
        camera.position = SCNVector3(0, 9.5, 11)
        camera.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(camera)
    }
}