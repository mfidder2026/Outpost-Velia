import SceneKit
import AppKit
import GameCore

/// SCNVector3 has no arithmetic operators out of the box.
func + (lhs: SCNVector3, rhs: SCNVector3) -> SCNVector3 {
    SCNVector3(lhs.x + rhs.x, lhs.y + rhs.y, lhs.z + rhs.z)
}

/// Shared 3D building blocks for the Velia world: terrain tiles, the town
/// of Haven, race avatars, critter haulers and little helpers. Everything
/// is procedural low-poly geometry — no external art assets.
enum WorldKit {

    // MARK: Colors

    static let playerColors: [NSColor] = [
        NSColor(red: 0.72, green: 0.30, blue: 0.90, alpha: 1), // purple
        NSColor(red: 0.30, green: 0.55, blue: 0.95, alpha: 1), // blue
        NSColor(red: 0.35, green: 0.80, blue: 0.40, alpha: 1), // green
        NSColor(red: 0.95, green: 0.60, blue: 0.20, alpha: 1), // orange
    ]

    static func playerColor(_ id: Int) -> NSColor {
        playerColors[min(id, playerColors.count - 1)]
    }

    static func resourceColor(_ resource: Resource) -> NSColor {
        switch resource {
        case .grain: NSColor(red: 0.90, green: 0.76, blue: 0.25, alpha: 1)
        case .voltite: NSColor(red: 0.30, green: 0.85, blue: 0.95, alpha: 1)
        case .ferrite: NSColor(red: 0.78, green: 0.38, blue: 0.20, alpha: 1)
        case .lumite: NSColor(red: 0.72, green: 0.42, blue: 0.98, alpha: 1)
        }
    }

    static func raceColor(_ race: Race) -> NSColor {
        switch race {
        case .bumpkin: NSColor(red: 0.82, green: 0.66, blue: 0.42, alpha: 1)
        case .sage: NSColor(red: 0.55, green: 0.58, blue: 0.72, alpha: 1)
        case .tincan: NSColor(red: 0.72, green: 0.74, blue: 0.76, alpha: 1)
        case .ooze: NSColor(red: 0.45, green: 0.85, blue: 0.40, alpha: 0.8)
        case .stiltling: NSColor(red: 0.68, green: 0.52, blue: 0.36, alpha: 1)
        case .pouchie: NSColor(red: 0.90, green: 0.62, blue: 0.62, alpha: 1)
        case .raptor: NSColor(red: 0.55, green: 0.62, blue: 0.32, alpha: 1)
        case .finn: NSColor(red: 0.42, green: 0.62, blue: 0.80, alpha: 1)
        }
    }

    // MARK: Basic materials

    /// NSColor.blended(withFraction:of:) returns an optional in current SDKs.
    static func blend(_ color: NSColor, _ fraction: CGFloat, _ other: NSColor) -> NSColor {
        color.blended(withFraction: fraction, of: other) ?? color
    }

    static func material(_ color: NSColor, emission: NSColor? = nil) -> SCNMaterial {
        let material = SCNMaterial()
        material.diffuse.contents = color
        if let emission { material.emission.contents = emission }
        material.lightingModel = .lambert
        return material
    }

    static func node(_ geometry: SCNGeometry, _ color: NSColor, emission: NSColor? = nil) -> SCNNode {
        let node = SCNNode(geometry: geometry)
        node.geometry?.firstMaterial = material(color, emission: emission)
        return node
    }

    // MARK: Terrain

    static func plotPosition(row: Int, col: Int) -> SCNVector3 {
        let x = CGFloat(col) - CGFloat(MapGen.columns - 1) / 2
        let z = CGFloat(row) - CGFloat(MapGen.rows - 1) / 2
        return SCNVector3(x, surfaceY(x: x, z: z) + 0.02, z)
    }

    static var havenPosition: SCNVector3 {
        let x = CGFloat(3.5) - CGFloat(MapGen.columns - 1) / 2
        let z = CGFloat(2.5) - CGFloat(MapGen.rows - 1) / 2
        return SCNVector3(x, surfaceY(x: x, z: z) + 0.02, z)
    }

    static func tile(for plot: Plot, textured: Bool = true) -> SCNNode {
        let box = SCNBox(width: 0.92, height: 0.12, length: 0.92, chamferRadius: 0.02)
        if textured {
            let material = SCNMaterial()
            material.diffuse.contents = PixelTextures.tile(for: plot.terrain)
            material.diffuse.wrapS = .repeat
            material.diffuse.wrapT = .repeat
            box.firstMaterial = material
        } else {
            let color: NSColor
            switch plot.terrain {
            case .plains: color = NSColor(red: 0.42, green: 0.58, blue: 0.30, alpha: 1)
            case .river: color = NSColor(red: 0.20, green: 0.42, blue: 0.78, alpha: 1)
            case .mountain: color = NSColor(red: 0.52, green: 0.45, blue: 0.38, alpha: 1)
            }
            box.firstMaterial = material(color)
        }
        let tileRoot = SCNNode(geometry: box)
        if plot.terrain == .river { tileRoot.position.y = -0.04 }
        if plot.terrain == .mountain {
            let peak = node(SCNCone(topRadius: 0.02, bottomRadius: 0.3, height: 0.46),
                            NSColor(white: 0.38, alpha: 1))
            peak.position.y = 0.28
            tileRoot.addChildNode(peak)
        }
        if plot.forSale {
            let sign = node(SCNBox(width: 0.16, height: 0.26, length: 0.04, chamferRadius: 0.01),
                            .systemRed, emission: NSColor(red: 0.4, green: 0, blue: 0, alpha: 1))
            sign.position = SCNVector3(-0.32, 0.28, -0.32)
            tileRoot.addChildNode(sign)
        }
        return tileRoot
    }

    static func ownerFlag(plot: Plot, playerID: Int) -> SCNNode {
        let pole = node(SCNBox(width: 0.05, height: 0.55, length: 0.05, chamferRadius: 0),
                        NSColor(white: 0.85, alpha: 1))
        pole.position = SCNVector3(0.34, 0.35, 0.34)
        let flag = node(SCNBox(width: 0.24, height: 0.14, length: 0.02, chamferRadius: 0),
                        playerColor(playerID),
                        emission: blend(playerColor(playerID), 0.4, .black))
        flag.position = SCNVector3(0.46, 0.55, 0.34)
        let root = SCNNode()
        root.addChildNode(pole)
        root.addChildNode(flag)
        root.position = plotPosition(row: plot.row, col: plot.col)
        return root
    }

    // MARK: Critter haulers & avatars (detailed models live in Aliens.swift)

    static func critter(type: Resource) -> SCNNode {
        Aliens.critter(type: type)
    }

    static func avatar(race: Race, playerID: Int) -> SCNNode {
        Aliens.build(race: race, playerID: playerID)
    }

    // MARK: The planet

    /// Velia is a small planet: the 44 plots sit on its curved upper crust,
    /// decorations and the colony ship around it.
    public static let planetRadius: CGFloat = 13
    public static let planetCenterY: CGFloat = -13.16

    /// Height of the planet surface above the "sea level" datum at (x, z).
    public static func surfaceY(x: CGFloat, z: CGFloat) -> CGFloat {
        let r2 = x * x + z * z
        guard r2 < planetRadius * planetRadius else { return planetCenterY + 0.05 }
        return planetCenterY + (planetRadius * planetRadius - r2).squareRoot()
    }

    /// The whole planet: sphere body, atmosphere glow, surface decorations
    /// (rocks, crystals, alien flora, craters) and the landing site with
    /// the parked colony ship.
    static func planetBody(ship: ShipPlacement = .parked) -> SCNNode {
        let root = SCNNode()

        // Body.
        let sphere = SCNNode(geometry: SCNSphere(radius: planetRadius))
        sphere.geometry?.firstMaterial?.diffuse.contents =
            NSColor(red: 0.38, green: 0.34, blue: 0.21, alpha: 1)
        sphere.geometry?.firstMaterial?.lightingModel = .lambert
        sphere.position.y = planetCenterY
        root.addChildNode(sphere)

        // Atmosphere halo.
        let atmosphere = SCNNode(geometry: SCNSphere(radius: planetRadius + 0.7))
        atmosphere.geometry?.firstMaterial?.diffuse.contents = NSColor.black
        atmosphere.geometry?.firstMaterial?.emission.contents =
            NSColor(red: 0.35, green: 0.55, blue: 1.0, alpha: 1)
        atmosphere.geometry?.firstMaterial?.emission.intensity = 0.4
        atmosphere.geometry?.firstMaterial?.transparency = 0.08
        atmosphere.geometry?.firstMaterial?.writesToDepthBuffer = false
        atmosphere.position.y = planetCenterY
        root.addChildNode(atmosphere)

        addDecorations(to: root)
        if ship == .parked {
            addLandingSite(to: root)
        }
        return root
    }

    public enum ShipPlacement { case parked, none }

    /// Deterministic surface scatter: rocks, glow-crystals, alien flora
    /// and craters in the ring around the farmland grid.
    private static func addDecorations(to root: SCNNode) {
        var seed: UInt64 = 0xBEE5
        func rnd() -> Int {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return Int((seed >> 33) % 100)
        }
        func ringPosition() -> (x: CGFloat, z: CGFloat) {
            let radius = CGFloat(570 + rnd() % 480) / 100 // 5.7 ... 10.4
            let angle = CGFloat(rnd() % 360) * .pi / 180
            return (cos(angle) * radius, sin(angle) * radius)
        }
        let shipSpot = landingSitePosition

        for _ in 0..<54 {
            let pos = ringPosition()
            // Keep the landing pad clear.
            let dx = pos.x - shipSpot.x, dz = pos.z - shipSpot.z
            if (dx * dx + dz * dz).squareRoot() < 2.0 { continue }
            let y = surfaceY(x: pos.x, z: pos.z)
            let kind = rnd() % 10

            switch kind {
            case 0...3: // rocks
                let rock = node(SCNSphere(radius: 0.12 + CGFloat(rnd() % 20) / 100),
                                NSColor(white: 0.32 + CGFloat(rnd() % 15) / 100, alpha: 1))
                rock.scale = SCNVector3(1, 0.55 + CGFloat(rnd() % 4) / 10, 0.8 + CGFloat(rnd() % 4) / 10)
                rock.position = SCNVector3(pos.x, y + 0.06, pos.z)
                rock.eulerAngles.y = CGFloat(rnd() % 360) * .pi / 180
                root.addChildNode(rock)
            case 4...5: // glow crystals
                let hue = rnd() % 2 == 0
                    ? NSColor(red: 0.4, green: 0.9, blue: 1.0, alpha: 0.85)
                    : NSColor(red: 0.8, green: 0.5, blue: 1.0, alpha: 0.85)
                let crystal = node(SCNCone(topRadius: 0.01,
                                           bottomRadius: 0.05 + CGFloat(rnd() % 4) / 100,
                                           height: 0.3 + CGFloat(rnd() % 40) / 100), hue,
                                   emission: hue)
                crystal.geometry?.firstMaterial?.transparency = 0.85
                crystal.position = SCNVector3(pos.x, y + 0.18, pos.z)
                crystal.eulerAngles.z = CGFloat(rnd() % 30 - 15) * .pi / 180
                root.addChildNode(crystal)
            case 6...8: // alien flora: glowing mushrooms
                let stem = node(SCNCylinder(radius: 0.025, height: 0.16 + CGFloat(rnd() % 10) / 100),
                                NSColor(red: 0.85, green: 0.8, blue: 0.7, alpha: 1))
                stem.position = SCNVector3(pos.x, y + 0.08, pos.z)
                root.addChildNode(stem)
                let capColor = rnd() % 2 == 0
                    ? NSColor(red: 0.55, green: 0.95, blue: 0.55, alpha: 1)
                    : NSColor(red: 1.0, green: 0.55, blue: 0.75, alpha: 1)
                let cap = node(SCNCone(topRadius: 0.02, bottomRadius: 0.1, height: 0.08),
                               capColor, emission: WorldKit.blend(capColor, 0.5, .black))
                cap.position = SCNVector3(pos.x, y + 0.2, pos.z)
                root.addChildNode(cap)
            default: // crater
                let crater = node(SCNCylinder(radius: 0.4 + CGFloat(rnd() % 50) / 100, height: 0.03),
                                  NSColor(red: 0.22, green: 0.19, blue: 0.13, alpha: 1))
                crater.geometry?.firstMaterial?.transparency = 0.75
                crater.position = SCNVector3(pos.x, y + 0.015, pos.z)
                root.addChildNode(crater)
            }
        }
    }

    /// Where the colony ship lands (and stays parked during the game).
    static var landingSitePosition: SCNVector3 {
        let x: CGFloat = 5.7, z: CGFloat = -4.1
        return SCNVector3(x, surfaceY(x: x, z: z), z)
    }

    /// Landing pad + parked colony ship, southeast of Haven.
    static func addLandingSite(to root: SCNNode) {
        let spot = landingSitePosition

        let pad = node(SCNCylinder(radius: 1.15, height: 0.06),
                       NSColor(white: 0.28, alpha: 1))
        pad.position = SCNVector3(spot.x, spot.y + 0.03, spot.z)
        root.addChildNode(pad)

        // Pad corner lights.
        for i in 0..<4 {
            let angle = CGFloat(i) * .pi / 2 + .pi / 4
            let light = node(SCNSphere(radius: 0.045),
                             NSColor(red: 1.0, green: 0.85, blue: 0.3, alpha: 1),
                             emission: NSColor(red: 1.0, green: 0.75, blue: 0.2, alpha: 1))
            light.position = SCNVector3(spot.x + cos(angle) * 1.05, spot.y + 0.12,
                                        spot.z + sin(angle) * 1.05)
            root.addChildNode(light)
        }

        let ship = Aliens.ship(landed: true)
        ship.position = SCNVector3(spot.x, spot.y + 0.06, spot.z)
        ship.eulerAngles.y = -2.3 // nose toward Haven
        root.addChildNode(ship)
    }

    // MARK: Haven buildings

    /// Builds the town of Haven (plaza + four signalled houses) and returns
    /// the world positions of the buildings, keyed by their id.
    @discardableResult
    static func addHaven(to scene: SCNScene) -> [(id: String, position: SCNVector3)] {
        let haven = SCNNode()
        haven.position = havenPosition

        let plaza = SCNNode(geometry: SCNBox(width: 1.94, height: 0.1, length: 1.94, chamferRadius: 0.03))
        let plazaMaterial = SCNMaterial()
        plazaMaterial.diffuse.contents = PixelTextures.plaza()
        plazaMaterial.diffuse.wrapS = .repeat
        plazaMaterial.diffuse.wrapT = .repeat
        plaza.geometry?.firstMaterial = plazaMaterial
        haven.addChildNode(plaza)

        let houseSpecs: [(id: String, sign: String, roof: NSColor, pos: SCNVector3)] = [
            ("corral", "🦾", NSColor(red: 0.75, green: 0.45, blue: 0.20, alpha: 1),
             SCNVector3(-0.72, 0, -0.72)),
            ("survey", "🔭", NSColor(red: 0.30, green: 0.50, blue: 0.75, alpha: 1),
             SCNVector3(0.72, 0, -0.72)),
            ("deed", "📜", NSColor(red: 0.55, green: 0.35, blue: 0.60, alpha: 1),
             SCNVector3(-0.72, 0, 0.72)),
            ("saloon", "🍺", NSColor(red: 0.70, green: 0.25, blue: 0.25, alpha: 1),
             SCNVector3(0.72, 0, 0.72)),
        ]
        var buildings: [(id: String, position: SCNVector3)] = []
        for spec in houseSpecs {
            let house = house(sign: spec.sign, roofColor: spec.roof)
            house.position = spec.pos
            haven.addChildNode(house)
            buildings.append((spec.id, haven.position + spec.pos))
        }
        scene.rootNode.addChildNode(haven)
        return buildings
    }

    /// A little cartoon house: fat walls, big overhanging roof, glowing
    /// windows, door and a floating emoji sign.
    static func house(sign: String, roofColor: NSColor, width: CGFloat = 0.52) -> SCNNode {
        let root = SCNNode()
        let walls = node(SCNBox(width: width, height: 0.42, length: width, chamferRadius: 0.04),
                         NSColor(red: 0.93, green: 0.85, blue: 0.68, alpha: 1))
        walls.position.y = 0.21
        root.addChildNode(walls)

        let roofGeometry = SCNCone(topRadius: 0.02, bottomRadius: width * 1.02, height: 0.34)
        let roof = SCNNode(geometry: roofGeometry)
        roof.geometry?.firstMaterial = material(roofColor)
        roof.position.y = 0.59
        root.addChildNode(roof)

        let door = node(SCNPlane(width: 0.15, height: 0.24), NSColor(red: 0.35, green: 0.22, blue: 0.12, alpha: 1))
        door.position = SCNVector3(0, 0.12, width / 2 + 0.005)
        root.addChildNode(door)

        // Glowing windows.
        for side in [-1.0, 1.0] {
            let window = node(SCNPlane(width: 0.1, height: 0.1),
                              NSColor(red: 1.0, green: 0.85, blue: 0.4, alpha: 1),
                              emission: NSColor(red: 0.9, green: 0.7, blue: 0.25, alpha: 1))
            window.position = SCNVector3(side * width * 0.28, 0.26, width / 2 + 0.006)
            root.addChildNode(window)
        }

        let signSprite = labelSprite(sign)
        signSprite.position = SCNVector3(0, 0.92, 0)
        root.addChildNode(signSprite)
        return root
    }

    /// Emoji sign rendered to a transparent plane (unlit, always readable).
    static func labelSprite(_ text: String, size: CGFloat = 64) -> SCNNode {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let font = NSFont.systemFont(ofSize: size * 0.72)
            let attributes: [NSAttributedString.Key: Any] = [.font: font]
            let attributed = NSAttributedString(string: text, attributes: attributes)
            attributed.draw(in: rect)
            return true
        }
        let plane = SCNPlane(width: 0.3, height: 0.3)
        plane.firstMaterial?.diffuse.contents = image
        plane.firstMaterial?.lightingModel = .constant
        plane.firstMaterial?.emission.contents = NSColor.white
        plane.firstMaterial?.emission.intensity = 0.9
        plane.firstMaterial?.writesToDepthBuffer = false
        let node = SCNNode(geometry: plane)
        node.constraints = [SCNBillboardConstraint()]
        return node
    }

    // MARK: Scene furniture

    static func addLighting(to scene: SCNScene) {
        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 380
        ambient.light?.color = NSColor(white: 0.92, alpha: 1)
        scene.rootNode.addChildNode(ambient)

        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 750
        sun.position = SCNVector3(6, 10, 6)
        sun.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(sun)
    }

    static func addStarfield(to scene: SCNScene) {
        // A few hundred static stars on a big sphere shell.
        let stars = SCNNode()
        var seed: UInt64 = 0xC0101e
        func next() -> UInt64 {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return seed ^ (seed >> 33)
        }
        for _ in 0..<260 {
            let theta = CGFloat(next() % 360) * .pi / 180
            let phi = CGFloat(next() % 180) * .pi / 180
            let radius: CGFloat = 55 + CGFloat(next() % 10)
            let starRadius: CGFloat = 0.12 + CGFloat(next() % 10) * 0.02
            let star = SCNNode(geometry: SCNSphere(radius: starRadius))
            star.geometry?.firstMaterial?.lightingModel = .constant
            star.geometry?.firstMaterial?.diffuse.contents = NSColor(white: 0.9, alpha: 1)
            star.position = SCNVector3(
                radius * CGFloat(sin(Double(phi)) * CGFloat(cos(Double(theta)))),
                radius * CGFloat(cos(Double(phi))),
                radius * CGFloat(sin(Double(phi)) * CGFloat(sin(Double(theta)))))
            stars.addChildNode(star)
        }
        scene.rootNode.addChildNode(stars)
    }

    // MARK: Animation helpers

    static func addIdleBob(_ node: SCNNode, amplitude: CGFloat, duration: Double) {
        let up = SCNAction.moveBy(x: 0, y: amplitude, z: 0, duration: duration)
        let down = SCNAction.moveBy(x: 0, y: -amplitude, z: 0, duration: duration)
        up.timingMode = .easeInEaseOut
        down.timingMode = .easeInEaseOut
        node.runAction(SCNAction.repeatForever(SCNAction.sequence([up, down])))
    }

    static func cursorHighlight(color: NSColor) -> SCNNode {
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
            let bar = node(SCNBox(width: w, height: 0.06, length: h, chamferRadius: 0), color, emission: color)
            bar.position = SCNVector3(x, 0.16, z)
            ring.addChildNode(bar)
        }
        let pulse = SCNAction.sequence([
            SCNAction.scale(to: 1.08, duration: 0.5),
            SCNAction.scale(to: 1.0, duration: 0.5),
        ])
        ring.runAction(SCNAction.repeatForever(pulse))
        return ring
    }
}