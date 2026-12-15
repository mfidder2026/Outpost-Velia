import SwiftUI
import SceneKit
import GameCore

/// SCNVector3 has no arithmetic operators out of the box.
private func + (lhs: SCNVector3, rhs: SCNVector3) -> SCNVector3 {
    SCNVector3(lhs.x + rhs.x, lhs.y + rhs.y, lhs.z + rhs.z)
}

/// The 3D diorama of Velia: 44 plots, the town of Haven, claim cursor,
/// auction highlight, haulers, lumite seams and the Grummle.
struct MapView3D: NSViewRepresentable {
    @ObservedObject var viewModel: GameViewModel

    static let playerColors: [NSColor] = [
        NSColor(red: 0.72, green: 0.30, blue: 0.90, alpha: 1), // purple
        NSColor(red: 0.30, green: 0.55, blue: 0.95, alpha: 1), // blue
        NSColor(red: 0.35, green: 0.80, blue: 0.40, alpha: 1), // green
        NSColor(red: 0.95, green: 0.60, blue: 0.20, alpha: 1), // orange
    ]

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.allowsCameraControl = true
        view.backgroundColor = .black
        view.antialiasingMode = .multisampling4X
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: SCNView, context: Context) {
        guard let state = viewModel.state else { return }
        let signature = Self.signature(of: state)
        guard signature != context.coordinator.signature else { return }
        context.coordinator.signature = signature
        view.scene = Self.makeScene(from: state)
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var signature: String = ""
    }

    /// Cheap change detector so we only rebuild the scene when it matters.
    static func signature(of state: GameState) -> String {
        var parts: [String] = [state.phase.rawValue, "\(state.round)"]
        if let lc = state.landClaim {
            parts.append("cursor:\(lc.cursorIndex):\(lc.distributionsLeft)")
        }
        if let au = state.auction {
            parts.append("auction:\(au.current ?? -1):\(au.currentBid):\(au.highestBidder ?? -1):\(au.queue.count)")
        }
        if let b = state.build {
            parts.append("grummle:\(b.grummlePlot ?? -1)")
        }
        for plot in state.plots {
            parts.append("\(plot.owner ?? -1)\(plot.hauler?.type.rawValue ?? "-")\(plot.forSale ? 1 : 0)\(plot.surveyed ? 1 : 0)")
        }
        return parts.joined(separator: "|")
    }

    // MARK: - Scene building

    static func makeScene(from state: GameState) -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = NSColor(white: 0.02, alpha: 1)

        addLighting(to: scene)
        addCamera(to: scene)
        addBasePlate(to: scene)
        addHaven(to: scene)

        for plot in state.plots {
            let tile = makeTile(for: plot)
            tile.position = plotPosition(row: plot.row, col: plot.col)
            scene.rootNode.addChildNode(tile)

            if let owner = plot.owner {
                scene.rootNode.addChildNode(ownerFlag(plot: plot, playerID: owner))
            }
            if let hauler = plot.hauler {
                let marker = makeHaulerMarker(type: hauler.type)
                marker.position = plotPosition(row: plot.row, col: plot.col) + SCNVector3(0, 0.35, 0)
                // Gentle bobbing so working haulers feel alive.
                let bob = 0.7 + Double(plot.id % 5) * 0.09
                marker.runAction(SCNAction.repeatForever(SCNAction.sequence([
                    SCNAction.moveBy(x: 0, y: 0.08, z: 0, duration: bob),
                    SCNAction.moveBy(x: 0, y: -0.08, z: 0, duration: bob),
                ])))
                scene.rootNode.addChildNode(marker)
            }
            if state.mode.hasLumite && plot.surveyed && plot.lumiteQuality > 0 {
                let glow = makeLumiteGlow(quality: plot.lumiteQuality)
                glow.position = plotPosition(row: plot.row, col: plot.col) + SCNVector3(0.3, 0.25, 0.3)
                glow.runAction(SCNAction.repeatForever(
                    SCNAction.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 2.5)))
                scene.rootNode.addChildNode(glow)
            }
        }

        // Land claim cursor.
        if state.phase == .landClaim, let lc = state.landClaim {
            let plot = state.plots[lc.cursorIndex]
            let cursor = makeCursorHighlight(color: NSColor.systemYellow)
            cursor.position = plotPosition(row: plot.row, col: plot.col)
            scene.rootNode.addChildNode(cursor)
        }

        // Auction highlight.
        if state.phase == .landAuction, let current = state.auction?.current {
            let plot = state.plots[current]
            let highlight = makeCursorHighlight(color: NSColor.systemOrange)
            highlight.position = plotPosition(row: plot.row, col: plot.col)
            scene.rootNode.addChildNode(highlight)
        }

        // Grummle.
        if let grummlePlot = state.build?.grummlePlot {
            let plot = state.plots[grummlePlot]
            let wampus = SCNNode(geometry: SCNSphere(radius: 0.16))
            wampus.geometry?.firstMaterial?.diffuse.contents = NSColor(red: 0.15, green: 0.05, blue: 0.2, alpha: 1)
            wampus.geometry?.firstMaterial?.emission.contents = NSColor(red: 0.5, green: 0.1, blue: 0.7, alpha: 1)
            wampus.position = plotPosition(row: plot.row, col: plot.col) + SCNVector3(0, 0.45, 0)
            wampus.runAction(SCNAction.repeatForever(SCNAction.sequence([
                SCNAction.scale(to: 1.3, duration: 0.3),
                SCNAction.scale(to: 0.85, duration: 0.3),
            ])))
            scene.rootNode.addChildNode(wampus)
        }

        return scene
    }

    static func plotPosition(row: Int, col: Int) -> SCNVector3 {
        let x = CGFloat(col) - CGFloat(VeliaColumns - 1) / 2
        let z = CGFloat(row) - CGFloat(VeliaRows - 1) / 2
        return SCNVector3(Float(x), 0, Float(z))
    }

    /// Position of the center of the town block (between rows 2-3, cols 3-4).
    static var havenPosition: SCNVector3 {
        let x = CGFloat(3.5) - CGFloat(VeliaColumns - 1) / 2
        let z = CGFloat(2.5) - CGFloat(VeliaRows - 1) / 2
        return SCNVector3(Float(x), 0, Float(z))
    }

    static let VeliaColumns = MapGen.columns
    static let VeliaRows = MapGen.rows

    private static func makeTile(for plot: Plot) -> SCNNode {
        let box = SCNBox(width: 0.92, height: 0.12, length: 0.92, chamferRadius: 0.02)
        let material = SCNMaterial()
        material.diffuse.contents = PixelTextures.tile(for: plot.terrain)
        material.diffuse.wrapS = .repeat
        material.diffuse.wrapT = .repeat
        box.firstMaterial = material
        let node = SCNNode(geometry: box)
        if plot.terrain == .river { node.position.y = -0.04 }
        if plot.terrain == .mountain {
            let cone = SCNCone(topRadius: 0.02, bottomRadius: 0.32, height: 0.5)
            cone.firstMaterial?.diffuse.contents = NSColor(white: 0.35, alpha: 1)
            let peak = SCNNode(geometry: cone)
            peak.position.y = 0.3
            node.addChildNode(peak)
        }
        if plot.forSale {
            let sign = SCNNode(geometry: SCNBox(width: 0.16, height: 0.3, length: 0.04, chamferRadius: 0.01))
            sign.geometry?.firstMaterial?.diffuse.contents = NSColor.systemRed
            sign.position = SCNVector3(-0.32, 0.3, -0.32)
            node.addChildNode(sign)
        }
        return node
    }

    private static func ownerFlag(plot: Plot, playerID: Int) -> SCNNode {
        let color = playerColors[min(playerID, playerColors.count - 1)]
        let pole = SCNNode(geometry: SCNBox(width: 0.05, height: 0.55, length: 0.05, chamferRadius: 0))
        pole.geometry?.firstMaterial?.diffuse.contents = NSColor(white: 0.8, alpha: 1)
        pole.position = SCNVector3(0.34, 0.35, 0.34)
        let flag = SCNNode(geometry: SCNBox(width: 0.24, height: 0.14, length: 0.02, chamferRadius: 0))
        flag.geometry?.firstMaterial?.diffuse.contents = color
        flag.position = SCNVector3(0.46, 0.55, 0.34)
        let node = SCNNode()
        node.addChildNode(pole)
        node.addChildNode(flag)
        node.position = plotPosition(row: plot.row, col: plot.col)
        return node
    }

    private static func makeHaulerMarker(type: Resource) -> SCNNode {
        let node: SCNNode
        switch type {
        case .grain:
            node = SCNNode(geometry: SCNBox(width: 0.3, height: 0.18, length: 0.3, chamferRadius: 0.03))
            node.geometry?.firstMaterial?.diffuse.contents = NSColor(red: 0.90, green: 0.78, blue: 0.25, alpha: 1)
        case .voltite:
            node = SCNNode(geometry: SCNCylinder(radius: 0.12, height: 0.34))
            node.geometry?.firstMaterial?.diffuse.contents = NSColor(red: 0.30, green: 0.85, blue: 0.95, alpha: 1)
        case .ferrite:
            node = SCNNode(geometry: SCNBox(width: 0.28, height: 0.24, length: 0.2, chamferRadius: 0.02))
            node.geometry?.firstMaterial?.diffuse.contents = NSColor(red: 0.75, green: 0.35, blue: 0.20, alpha: 1)
        case .lumite:
            node = SCNNode(geometry: SCNCone(topRadius: 0.0, bottomRadius: 0.16, height: 0.34))
            node.geometry?.firstMaterial?.diffuse.contents = NSColor(red: 0.70, green: 0.40, blue: 0.95, alpha: 1)
            node.geometry?.firstMaterial?.emission.contents = NSColor(red: 0.35, green: 0.15, blue: 0.5, alpha: 1)
        }
        return node
    }

    private static func makeLumiteGlow(quality: Int) -> SCNNode {
        let sphere = SCNNode(geometry: SCNSphere(radius: quality >= 3 ? 0.12 : 0.07))
        sphere.geometry?.firstMaterial?.diffuse.contents = NSColor(red: 0.8, green: 0.5, blue: 1.0, alpha: 0.9)
        sphere.geometry?.firstMaterial?.emission.contents = NSColor(red: 0.6, green: 0.3, blue: 0.9, alpha: 1)
        return sphere
    }

    private static func makeCursorHighlight(color: NSColor) -> SCNNode {
        let ring = SCNNode()
        let thickness: CGFloat = 0.08
        let size: CGFloat = 1.06
        let specs: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (size, thickness, 0, -size / 2 + thickness / 2),
            (size, thickness, 0, size / 2 - thickness / 2),
            (thickness, size, -size / 2 + thickness / 2, 0),
            (thickness, size, size / 2 - thickness / 2, 0),
        ]
        for (w, h, x, z) in specs {
            let bar = SCNNode(geometry: SCNBox(width: w, height: 0.06, length: h, chamferRadius: 0))
            bar.geometry?.firstMaterial?.diffuse.contents = color
            bar.geometry?.firstMaterial?.emission.contents = color
            bar.position = SCNVector3(Float(x), 0.16, Float(z))
            ring.addChildNode(bar)
        }
        // Gentle pulse.
        let pulse = SCNAction.sequence([
            SCNAction.scale(to: 1.08, duration: 0.5),
            SCNAction.scale(to: 1.0, duration: 0.5),
        ])
        ring.runAction(SCNAction.repeatForever(pulse))
        return ring
    }

    private static func addHaven(to scene: SCNScene) {
        let haven = SCNNode()
        haven.position = havenPosition

        let plaza = SCNBox(width: 1.9, height: 0.14, length: 1.9, chamferRadius: 0.03)
        let plazaMaterial = SCNMaterial()
        plazaMaterial.diffuse.contents = PixelTextures.plaza()
        plazaMaterial.diffuse.wrapS = .repeat
        plazaMaterial.diffuse.wrapT = .repeat
        plaza.firstMaterial = plazaMaterial
        haven.addChildNode(SCNNode(geometry: plaza))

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
        let plate = SCNBox(width: CGFloat(VeliaColumns) + 0.6, height: 0.5,
                           length: CGFloat(VeliaRows) + 0.6, chamferRadius: 0.1)
        plate.firstMaterial?.diffuse.contents = NSColor(white: 0.14, alpha: 1)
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