import SwiftUI
import SceneKit
import GameCore

/// The opening cinematic: the colony ship descends through Velia's sky,
/// lands beside Haven, the hatch opens and four very different aliens hop
/// out and look around their new planet — while the theme plays.
struct IntroView: View {
    var onFinish: () -> Void

    @State private var titleVisible = false
    @State private var promptVisible = false

    var body: some View {
        ZStack {
            IntroCinematicView()
                .ignoresSafeArea()

            VStack {
                Spacer()
                if titleVisible {
                    VStack(spacing: 10) {
                        Text("O U T P O S T")
                            .font(.system(size: 54, weight: .black, design: .monospaced))
                            .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))
                            .shadow(color: .orange.opacity(0.5), radius: 18)
                        Text("The Founding of Velia")
                            .font(.system(size: 20, weight: .light, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.9))
                        Text("the colony has arrived — mind the natives (the Grummle)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                if promptVisible {
                    Button(action: finish) {
                        Text("⏎  Found the Colony")
                            .font(.system(size: 16, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 26)
                            .padding(.vertical, 12)
                            .background(Color.white.opacity(0.14))
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(Color.white.opacity(0.45), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 14)
                    .transition(.opacity)
                }
                Spacer().frame(height: 120)
            }

            VStack {
                HStack {
                    Spacer()
                    Text("click to skip ⏭")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.35))
                        .padding(14)
                }
                Spacer()
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .onAppear {
            MusicEngine.play(.theme)
            withAnimation(.easeOut(duration: 1.1).delay(9.2)) { titleVisible = true }
            withAnimation(.easeOut(duration: 0.7).delay(11.8)) { promptVisible = true }
        }
    }

    private func finish() {
        onFinish()
    }
}

// MARK: - Cinematic

struct IntroCinematicView: NSViewRepresentable {
    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = NSColor(red: 0.01, green: 0.01, blue: 0.05, alpha: 1)
        view.antialiasingMode = .multisampling4X
        context.coordinator.attach(to: view)
        return view
    }

    func updateNSView(_ nsView: SCNView, context: Context) {}

    func makeCoordinator() -> IntroDirector { IntroDirector() }
}

/// Scripted 30 Hz director: ship descent → landing → alien exit →
/// look-around → slow orbit. Camera keyframes are lerped per tick.
final class IntroDirector: NSObject {
    private var scnView: SCNView?
    private var scene: SCNScene?
    private let cameraNode = SCNNode()
    private var shipNode: SCNNode?
    private var aliens: [SCNNode] = []
    private var elapsed: Double = 0
    private var timer: Timer?
    private var firedSounds: Set<String> = []
    private var landed = false
    private var aliensOut = false

    private var cameraSmoothPos = SCNVector3(16, 16, 22)
    private var cameraSmoothLook = SCNVector3(0, 8, 0)

    private let shipPad = WorldKit.landingSitePosition
    private let raceLineup: [(Race, Int)] = [(.bumpkin, 0), (.ooze, 1), (.raptor, 2), (.tincan, 3)]

    // Camera keyframes: (time, position, look-at).
    private let keyframes: [(Double, SCNVector3, SCNVector3)] = [
        (0.0, SCNVector3(17, 17, 23), SCNVector3(0, 9, 0)),
        (3.2, SCNVector3(13, 11, 13), SCNVector3(5.7, 11, -4.1)),
        (6.2, SCNVector3(11.0, 2.8, 1.2), SCNVector3(5.7, 1.4, -4.1)),
        (9.2, SCNVector3(8.6, 2.0, -0.8), SCNVector3(4.8, 0.9, -3.2)),
        (13.5, SCNVector3(9.5, 6.0, 7.5), SCNVector3(1.2, 0.2, -1.0)),
    ]

    func attach(to view: SCNView) {
        scnView = view
        buildScene()
        let timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    deinit {
        timer?.invalidate()
    }

    // MARK: Scene

    private func buildScene() {
        let scene = SCNScene()
        scene.background.contents = NSColor(red: 0.01, green: 0.01, blue: 0.05, alpha: 1)
        WorldKit.addStarfield(to: scene)
        WorldKit.addLighting(to: scene)
        scene.rootNode.addChildNode(WorldKit.planetBody(ship: .none))
        WorldKit.addHaven(to: scene)

        // Colony ship, high above the future landing pad.
        let ship = Aliens.ship(landed: false, flying: true)
        ship.position = SCNVector3(shipPad.x, shipPad.y + 16, shipPad.z)
        ship.eulerAngles.y = -2.3
        shipNode = ship
        scene.rootNode.addChildNode(ship)

        // The four settlers, still inside the ship.
        for (race, id) in raceLineup {
            let alien = WorldKit.avatar(race: race, playerID: id)
            alien.opacity = 0
            alien.position = ship.position
            aliens.append(alien)
            scene.rootNode.addChildNode(alien)
        }

        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zFar = 300
        cameraNode.position = cameraSmoothPos
        cameraNode.look(at: cameraSmoothLook)
        scene.rootNode.addChildNode(cameraNode)

        self.scene = scene
        scnView?.scene = scene
    }

    // MARK: Timeline

    private func tick() {
        elapsed += 1.0 / 30.0
        let t = elapsed

        fire("whoosh", at: 0.4)
        fire("thud", at: 6.2)
        fire("hatch", at: 6.9)
        fire("chatter", at: 7.9)

        updateShip(t: t)
        if !aliensOut && t >= 7.0 { exitShip() }
        updateCamera(t: t)
    }

    private func fire(_ name: String, at time: Double) {
        guard elapsed >= time, !firedSounds.contains(name) else { return }
        firedSounds.insert(name)
        SoundFX.play(name)
    }

    private func updateShip(t: Double) {
        guard let ship = shipNode else { return }
        let descentStart = 0.6, descentEnd = 6.2
        if t < descentStart {
            // Orbital hover.
            ship.position.y = shipPad.y + 16 + CGFloat(sin(t * 1.6) * 0.35)
        } else if t < descentEnd {
            let p = (t - descentStart) / (descentEnd - descentStart)
            let eased = p * p // accelerating descent
            ship.position.y = shipPad.y + 16 - CGFloat(eased) * 15.94
            ship.eulerAngles.z = CGFloat(sin(t * 7)) * 0.03
        } else if !landed {
            landed = true
            ship.position = SCNVector3(shipPad.x, shipPad.y + 0.06, shipPad.z)
            ship.eulerAngles.z = 0
            spawnDust()
            // Shut down the engines.
            for partName in ["engineGlow", "engineLight"] {
                if let part = ship.childNode(withName: partName, recursively: true) {
                    part.runAction(SCNAction.sequence([
                        SCNAction.fadeOpacity(to: 0, duration: 0.6),
                        SCNAction.run { _ in part.removeFromParentNode() },
                    ]))
                }
            }
        }
    }

    private func spawnDust() {
        guard let scene else { return }
        for i in 0..<7 {
            let angle = Double(i) / 7.0 * .pi * 2
            let puff = WorldKit.node(SCNSphere(radius: 0.16 + CGFloat(i % 3) * 0.05),
                                     NSColor(white: 0.72, alpha: 0.75))
            puff.geometry?.firstMaterial?.transparency = 0.75
            puff.position = SCNVector3(shipPad.x + CGFloat(cos(angle)) * 0.5,
                                       shipPad.y + 0.15,
                                       shipPad.z + CGFloat(sin(angle)) * 0.5)
            puff.runAction(SCNAction.group([
                SCNAction.moveBy(x: CGFloat(cos(angle)) * 1.0, y: 0.3,
                                 z: CGFloat(sin(angle)) * 1.0, duration: 1.2),
                SCNAction.fadeOpacity(to: 0, duration: 1.2),
            ]))
            scene.rootNode.addChildNode(puff)
            let puffRef = puff
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                puffRef.removeFromParentNode()
            }
        }
    }

    /// Aliens hop out of the ship and spread toward Haven.
    private func exitShip() {
        aliensOut = true
        guard let ship = shipNode else { return }

        // Direction from the pad toward the town.
        let towardTown = SCNVector3(-shipPad.x, 0, -shipPad.z)
        let length = (towardTown.x * towardTown.x + towardTown.z * towardTown.z).squareRoot()
        let dirX = towardTown.x / length, dirZ = towardTown.z / length
        let yaw = atan2(dirX, dirZ)

        for (i, alien) in aliens.enumerated() {
            let lateral = CGFloat(i) - 1.5 * 0.55
            let targetX = shipPad.x + dirX * 1.7 - dirZ * lateral
            let targetZ = shipPad.z + dirZ * 1.7 + dirX * lateral
            let targetY = WorldKit.surfaceY(x: targetX, z: targetZ)

            alien.opacity = 1
            alien.position = SCNVector3(ship.position.x, ship.position.y + 0.5, ship.position.z)
            alien.eulerAngles.y = yaw + CGFloat(i) - 1.5 * 0.25

            let delay = Double(i) * 0.32
            let hop = SCNAction.sequence([
                SCNAction.wait(duration: delay),
                SCNAction.moveBy(x: 0, y: 0.35, z: 0, duration: 0.18),
                SCNAction.group([
                    SCNAction.moveBy(x: targetX - ship.position.x,
                                     y: targetY - ship.position.y - 0.35,
                                     z: targetZ - ship.position.z, duration: 0.5),
                    SCNAction.sequence([
                        SCNAction.moveBy(x: 0, y: -0.1, z: 0, duration: 0.25),
                        SCNAction.moveBy(x: 0, y: 0.1, z: 0, duration: 0.25),
                    ]),
                ]),
            ])
            alien.runAction(hop)
        }

        // Once out: look around (turn heads toward the new world).
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.6) { [weak self] in
            guard let self else { return }
            for (i, alien) in self.aliens.enumerated() {
                let lookRight = SCNAction.sequence([
                    SCNAction.wait(duration: Double(i) * 0.2),
                    SCNAction.rotateBy(x: 0, y: 0.6, z: 0, duration: 1.0),
                    SCNAction.wait(duration: 0.8),
                    SCNAction.rotateBy(x: 0, y: -1.1, z: 0, duration: 1.4),
                    SCNAction.wait(duration: 0.6),
                    SCNAction.rotateBy(x: 0, y: 0.5, z: 0, duration: 1.0),
                    SCNAction.wait(duration: 1.2),
                ])
                alien.runAction(SCNAction.repeatForever(lookRight))
            }
        }
    }

    private func updateCamera(t: Double) {
        let targetPos: SCNVector3
        let targetLook: SCNVector3

        if t < 13.5 {
            // Lerp between keyframes with smoothstep.
            var index = 0
            for (i, kf) in keyframes.enumerated() where kf.0 <= t { index = i }
            let from = keyframes[index]
            let to = keyframes[min(index + 1, keyframes.count - 1)]
            let span = max(0.001, to.0 - from.0)
            var p = min(1, max(0, (t - from.0) / span))
            p = p * p * (3 - 2 * p) // smoothstep
            targetPos = lerpVec(from.1, to.1, p)
            targetLook = lerpVec(from.2, to.2, p)
        } else {
            // Slow victory orbit around the new colony.
            let angle = (t - 13.5) * 0.11 + 0.9
            targetPos = SCNVector3(CGFloat(sin(angle)) * 13, 6.5, CGFloat(cos(angle)) * 13)
            targetLook = SCNVector3(0, 0.3, 0)
        }

        let smoothing: CGFloat = 0.06
        cameraSmoothPos = SCNVector3(
            cameraSmoothPos.x + (targetPos.x - cameraSmoothPos.x) * smoothing,
            cameraSmoothPos.y + (targetPos.y - cameraSmoothPos.y) * smoothing,
            cameraSmoothPos.z + (targetPos.z - cameraSmoothPos.z) * smoothing)
        cameraSmoothLook = SCNVector3(
            cameraSmoothLook.x + (targetLook.x - cameraSmoothLook.x) * smoothing,
            cameraSmoothLook.y + (targetLook.y - cameraSmoothLook.y) * smoothing,
            cameraSmoothLook.z + (targetLook.z - cameraSmoothLook.z) * smoothing)
        cameraNode.position = cameraSmoothPos
        cameraNode.look(at: cameraSmoothLook)
    }

    private func lerpVec(_ a: SCNVector3, _ b: SCNVector3, _ p: Double) -> SCNVector3 {
        SCNVector3(a.x + (b.x - a.x) * CGFloat(p),
                   a.y + (b.y - a.y) * CGFloat(p),
                   a.z + (b.z - a.z) * CGFloat(p))
    }
}