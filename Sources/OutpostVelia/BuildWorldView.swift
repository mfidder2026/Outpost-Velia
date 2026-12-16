import SwiftUI
import SceneKit
import GameCore

/// What the settler is currently standing next to in the 3D build world.
enum WorldProximity: Equatable {
    case none
    case building(String)    // corral / survey / deed / saloon
    case plot(Int, Bool)     // plot id, has hauler
    case grummle(Int)        // plot id with the Grummle

    static func == (lhs: WorldProximity, rhs: WorldProximity) -> Bool {
        switch (lhs, rhs) {
        case (.none, .none): true
        case let (.building(a), .building(b)): a == b
        case let (.plot(a, aH), .plot(b, bH)): a == b && aH == bH
        case let (.grummle(a), .grummle(b)): a == b
        default: false
        }
    }
}

/// The 3D build-phase world: a walkable diorama of Haven + all 44 plots.
/// Your avatar strolls around, enters buildings and hauls critters to
/// the plots of your choice — one continuous little planet.
struct BuildWorldView: NSViewRepresentable {
    @ObservedObject var viewModel: GameViewModel

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = NSColor(red: 0.02, green: 0.02, blue: 0.07, alpha: 1)
        view.antialiasingMode = .multisampling4X
        context.coordinator.attach(to: view)
        return view
    }

    func updateNSView(_ nsView: SCNView, context: Context) {
        MainActor.assumeIsolated {
            context.coordinator.syncIfNeeded(with: viewModel.state)
        }
    }

    func makeCoordinator() -> WorldController { WorldController(viewModel: viewModel) }
}

/// Owns the build-world scene, avatar movement, follow camera and
/// proximity detection. All entry points run on the main thread; access
/// to the MainActor-isolated view model goes through assumeIsolated.
final class WorldController: NSObject {

    private weak var viewModel: GameViewModel?
    private var scnView: SCNView?
    private var scene: SCNScene?
    private var cameraNode: SCNNode?
    private var avatarNode: SCNNode?
    private var pendingCritter: SCNNode?
    private var buildings: [(id: String, position: SCNVector3)] = []
    private var avatarPosition = SCNVector3(0, WorldKit.surfaceY(x: 0, z: 1.6), 1.6)
    private var cameraSmooth = SCNVector3(0, 6, 8)
    private var lastSignature = ""
    private var lastProximity: WorldProximity = .none
    private var timer: Timer?

    init(viewModel: GameViewModel) {
        self.viewModel = viewModel
    }

    func attach(to view: SCNView) {
        scnView = view
        let initialState = MainActor.assumeIsolated { viewModel?.state }
        rebuild(state: initialState, force: true)
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    deinit {
        timer?.invalidate()
    }

    // MARK: Scene rebuilding

    func syncIfNeeded(with state: GameState?) {
        rebuild(state: state, force: false)
    }

    private func rebuild(state provided: GameState?, force: Bool) {
        guard let viewModel else { return }
        let (state, selectedPlot) = MainActor.assumeIsolated {
            (viewModel.state, viewModel.selectedPlot)
        }
        guard let state else { return }
        guard force || signature(of: state, selectedPlot: selectedPlot) != lastSignature else { return }
        lastSignature = signature(of: state, selectedPlot: selectedPlot)

        let scene = SCNScene()
        scene.background.contents = NSColor(red: 0.02, green: 0.02, blue: 0.07, alpha: 1)
        self.scene = scene
        WorldKit.addStarfield(to: scene)
        WorldKit.addLighting(to: scene)
        scene.rootNode.addChildNode(WorldKit.planetBody())

        // Plots.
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

        // Town of Haven: plaza + four buildings.
        buildings = WorldKit.addHaven(to: scene)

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
            let eyes = WorldKit.labelSprite("👀", size: 32)
            eyes.position = SCNVector3(0, 0.05, 0.16)
            wampus.addChildNode(eyes)
            scene.rootNode.addChildNode(wampus)
        }

        // Selection ring.
        if let selected = selectedPlot,
           state.plots[selected].owner == state.build?.turn?.playerID {
            let ring = WorldKit.cursorHighlight(color: .systemYellow)
            ring.position = WorldKit.plotPosition(row: state.plots[selected].row,
                                                  col: state.plots[selected].col)
            scene.rootNode.addChildNode(ring)
        }

        // Avatars: the active settler walks; everyone else hangs around town.
        var idleIndex = 0
        for player in state.players {
            let avatar = WorldKit.avatar(race: player.race, playerID: player.id)
            if let turn = state.build?.turn, turn.playerID == player.id, !player.isAI {
                avatar.position = avatarPosition
                avatarNode = avatar
            } else {
                let angle = CGFloat(idleIndex) / CGFloat(max(1, state.players.count)) * .pi * 2
                let ix = cos(angle) * 1.5
                let iz = 1.7 + sin(angle) * 0.4
                avatar.position = SCNVector3(ix, WorldKit.surfaceY(x: ix, z: iz), iz)
                idleIndex += 1
            }
            scene.rootNode.addChildNode(avatar)
        }

        // Pending critter follows the active avatar.
        if let pending = state.build?.turn?.pendingHauler {
            let critter = WorldKit.critter(type: pending.type)
            critter.position = avatarPosition + SCNVector3(0, 0, 0.7)
            pendingCritter = critter
            scene.rootNode.addChildNode(critter)
        } else {
            pendingCritter = nil
        }

        // Camera.
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.zFar = 200
        camera.position = SCNVector3(avatarPosition.x, avatarPosition.y + 5.6, avatarPosition.z + 6.2)
        cameraSmooth = camera.position
        cameraNode = camera
        scene.rootNode.addChildNode(camera)

        scnView?.scene = scene
    }

    private func signature(of state: GameState, selectedPlot: Int?) -> String {
        var parts: [String] = [
            "\(state.round)",
            "\(state.build?.turn?.playerID ?? -1)",
            "\(state.build?.turn?.pendingHauler?.type.rawValue ?? "-")",
            "\(state.build?.grummlePlot ?? -1)",
            "\(selectedPlot ?? -1)",
        ]
        for plot in state.plots {
            parts.append("\(plot.owner ?? -1)\(plot.hauler?.type.rawValue ?? "-")\(plot.forSale ? 1 : 0)\(plot.surveyed ? 1 : 0)")
        }
        return parts.joined(separator: "|")
    }

    // MARK: Per-frame simulation (main thread)

    private func tick() {
        guard let viewModel else { return }
        let (state, pressedActions) = MainActor.assumeIsolated {
            (viewModel.state, viewModel.pressedActions)
        }
        guard let state, state.phase == .build,
              let turn = state.build?.turn, let avatar = avatarNode else { return }
        let humans = state.players.filter { !$0.isAI }
        guard humans.contains(where: { $0.id == turn.playerID }) else { return }

        let dt = CGFloat(1.0 / 30.0)
        var dx = 0.0, dz = 0.0
        if pressedActions.contains(.up) { dz -= 1 }
        if pressedActions.contains(.down) { dz += 1 }
        if pressedActions.contains(.left) { dx -= 1 }
        if pressedActions.contains(.right) { dx += 1 }
        let moving = dx != 0 || dz != 0

        if moving {
            let speed = CGFloat(3.1 * Double(dt))
            let length = CGFloat((dx * dx + dz * dz).squareRoot())
            avatarPosition.x += CGFloat(dx / length) * speed
            avatarPosition.z += CGFloat(dz / length) * speed
            clampToPlate(&avatarPosition)
            pushOutOfBuildings(&avatarPosition)
            avatarPosition.y = WorldKit.surfaceY(x: avatarPosition.x, z: avatarPosition.z)
            avatar.position = avatarPosition
            // Face the walking direction (models face +z).
            let targetYaw = atan2(CGFloat(dx), CGFloat(dz))
            avatar.eulerAngles.y = lerpAngle(avatar.eulerAngles.y, targetYaw, 0.25)
        }

        // Camera follows smoothly.
        let desired = SCNVector3(avatarPosition.x, avatarPosition.y + 5.6, avatarPosition.z + 6.2)
        cameraSmooth = SCNVector3(
            cameraSmooth.x + (desired.x - cameraSmooth.x) * 0.09,
            cameraSmooth.y + (desired.y - cameraSmooth.y) * 0.09,
            cameraSmooth.z + (desired.z - cameraSmooth.z) * 0.09)
        cameraNode?.position = cameraSmooth
        cameraNode?.look(at: SCNVector3(avatarPosition.x, avatarPosition.y + 0.4, avatarPosition.z))

        // Pending critter trails behind the avatar.
        if let pendingCritter {
            let behind = SCNVector3(avatarPosition.x, avatarPosition.y + 0.06, avatarPosition.z + 0.65)
            pendingCritter.position = SCNVector3(
                pendingCritter.position.x + (behind.x - pendingCritter.position.x) * 0.18,
                pendingCritter.position.y + (behind.y - pendingCritter.position.y) * 0.18,
                pendingCritter.position.z + (behind.z - pendingCritter.position.z) * 0.18)
            pendingCritter.eulerAngles.y = avatar.eulerAngles.y
        }

        // Interaction proximity.
        let proximity = computeProximity(state, playerID: turn.playerID)
        if proximity != lastProximity {
            lastProximity = proximity
            MainActor.assumeIsolated {
                viewModel.worldProximity = proximity
            }
        }
    }

    private func clampToPlate(_ pos: inout SCNVector3) {
        // Circular walkable area just beyond the farmland grid.
        let maxR: CGFloat = 5.4
        let r = (pos.x * pos.x + pos.z * pos.z).squareRoot()
        if r > maxR {
            pos.x = pos.x / r * maxR
            pos.z = pos.z / r * maxR
        }
        pos.y = WorldKit.surfaceY(x: pos.x, z: pos.z)
    }

    private func pushOutOfBuildings(_ pos: inout SCNVector3) {
        for building in buildings {
            let dx = pos.x - building.position.x
            let dz = pos.z - building.position.z
            let distance = (dx * dx + dz * dz).squareRoot()
            if distance < 0.45, distance > 0.0001 {
                pos.x = building.position.x + dx / distance * 0.45
                pos.z = building.position.z + dz / distance * 0.45
            }
        }
    }

    private func computeProximity(_ state: GameState, playerID: Int) -> WorldProximity {
        func distance(_ target: SCNVector3) -> CGFloat {
            let dx = avatarPosition.x - target.x
            let dz = avatarPosition.z - target.z
            return (dx * dx + dz * dz).squareRoot()
        }
        if let grummle = state.build?.grummlePlot {
            let plot = state.plots[grummle]
            if distance(WorldKit.plotPosition(row: plot.row, col: plot.col)) < 0.85 {
                return .grummle(grummle)
            }
        }
        for building in buildings where distance(building.position) < 1.05 {
            return .building(building.id)
        }
        var nearest: (id: Int, distance: CGFloat)?
        for plot in state.plotsOf(playerID) {
            let d = distance(WorldKit.plotPosition(row: plot.row, col: plot.col))
            if d < 0.8, nearest == nil || d < nearest!.distance {
                nearest = (plot.id, d)
            }
        }
        if let nearest {
            return .plot(nearest.id, state.plots[nearest.id].hauler != nil)
        }
        return .none
    }

    private func lerpAngle(_ from: CGFloat, _ to: CGFloat, _ t: CGFloat) -> CGFloat {
        var delta = to - from
        while delta > .pi { delta -= CGFloat.pi * 2 }
        while delta < -.pi { delta += CGFloat.pi * 2 }
        return from + delta * t
    }
}