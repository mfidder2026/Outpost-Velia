import SwiftUI
import SceneKit
import GameCore

/// The 3D overview diorama of Velia, used during land claim and auctions:
/// plots, owner flags, critter haulers, Haven, the roaming claim cursor,
/// the auction highlight, surveyed lumite seams and the Grummle.
struct MapView3D: NSViewRepresentable {
    @ObservedObject var viewModel: GameViewModel

    static let playerColors: [NSColor] = WorldKit.playerColors

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.allowsCameraControl = true
        view.backgroundColor = NSColor(red: 0.02, green: 0.02, blue: 0.07, alpha: 1)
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
        scene.background.contents = NSColor(red: 0.02, green: 0.02, blue: 0.07, alpha: 1)

        WorldKit.addStarfield(to: scene)
        WorldKit.addLighting(to: scene)
        scene.rootNode.addChildNode(WorldKit.planetBody())

        for plot in state.plots {
            let tile = WorldKit.tile(for: plot)
            tile.position = WorldKit.plotPosition(row: plot.row, col: plot.col)
            scene.rootNode.addChildNode(tile)

            if let owner = plot.owner {
                scene.rootNode.addChildNode(WorldKit.ownerFlag(plot: plot, playerID: owner))
            }
            if let hauler = plot.hauler {
                let critter = WorldKit.critter(type: hauler.type)
                critter.position = WorldKit.plotPosition(row: plot.row, col: plot.col)
                    + SCNVector3(0, 0.06, 0)
                scene.rootNode.addChildNode(critter)
            }
            if state.mode.hasLumite && plot.surveyed && plot.lumiteQuality > 0 {
                let glow = WorldKit.node(SCNSphere(radius: plot.lumiteQuality >= 3 ? 0.11 : 0.07),
                                         NSColor(red: 0.8, green: 0.5, blue: 1.0, alpha: 0.9),
                                         emission: NSColor(red: 0.5, green: 0.25, blue: 0.8, alpha: 1))
                glow.position = WorldKit.plotPosition(row: plot.row, col: plot.col)
                    + SCNVector3(0.32, 0.22, 0.32)
                glow.runAction(SCNAction.repeatForever(
                    SCNAction.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 2.5)))
                scene.rootNode.addChildNode(glow)
            }
        }

        // Town of Haven.
        WorldKit.addHaven(to: scene)

        // Human settlers gather around the plaza.
        let humans = state.players.filter { !$0.isAI }
        for (i, player) in humans.enumerated() {
            let avatar = WorldKit.avatar(race: player.race, playerID: player.id)
            let offset = CGFloat(i - (humans.count - 1) / 2) * 0.55
            let spot = WorldKit.havenPosition + SCNVector3(offset, 0, 1.45)
            avatar.position = SCNVector3(spot.x,
                                         WorldKit.surfaceY(x: spot.x, z: spot.z),
                                         spot.z)
            scene.rootNode.addChildNode(avatar)
        }

        // Land claim cursor.
        if state.phase == .landClaim, let lc = state.landClaim {
            let plot = state.plots[lc.cursorIndex]
            let cursor = WorldKit.cursorHighlight(color: .systemYellow)
            cursor.position = WorldKit.plotPosition(row: plot.row, col: plot.col)
            scene.rootNode.addChildNode(cursor)
        }

        // Auction highlight.
        if state.phase == .landAuction, let current = state.auction?.current {
            let plot = state.plots[current]
            let highlight = WorldKit.cursorHighlight(color: .systemOrange)
            highlight.position = WorldKit.plotPosition(row: plot.row, col: plot.col)
            scene.rootNode.addChildNode(highlight)
        }

        // Grummle.
        if let grummlePlot = state.build?.grummlePlot {
            let plot = state.plots[grummlePlot]
            let wampus = WorldKit.node(SCNSphere(radius: 0.17),
                                       NSColor(red: 0.2, green: 0.06, blue: 0.26, alpha: 1),
                                       emission: NSColor(red: 0.55, green: 0.12, blue: 0.75, alpha: 1))
            wampus.position = WorldKit.plotPosition(row: plot.row, col: plot.col)
                + SCNVector3(0, 0.4, 0)
            wampus.runAction(SCNAction.repeatForever(SCNAction.sequence([
                SCNAction.scale(to: 1.3, duration: 0.3),
                SCNAction.scale(to: 0.85, duration: 0.3),
            ])))
            scene.rootNode.addChildNode(wampus)
        }

        addCamera(to: scene)
        return scene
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