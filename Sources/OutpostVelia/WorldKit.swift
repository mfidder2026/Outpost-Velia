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
        return SCNVector3(x, 0, z)
    }

    static var havenPosition: SCNVector3 {
        let x = CGFloat(3.5) - CGFloat(MapGen.columns - 1) / 2
        let z = CGFloat(2.5) - CGFloat(MapGen.rows - 1) / 2
        return SCNVector3(x, 0, z)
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

    // MARK: Critter haulers (the "ezeltjes")

    /// A cute little four-legged hauler bot, tinted by the resource it works.
    static func critter(type: Resource) -> SCNNode {
        let root = SCNNode()
        let color = resourceColor(type)
        let dark = blend(color, 0.35, .black)

        let body = node(SCNBox(width: 0.24, height: 0.17, length: 0.36, chamferRadius: 0.05), color)
        body.position.y = 0.2
        root.addChildNode(body)

        let head = node(SCNBox(width: 0.15, height: 0.13, length: 0.14, chamferRadius: 0.04), dark)
        head.position = SCNVector3(0, 0.28, 0.22)
        root.addChildNode(head)

        for x in [-0.045, 0.045] {
            let ear = node(SCNCone(topRadius: 0.005, bottomRadius: 0.03, height: 0.09), dark)
            ear.position = SCNVector3(x, 0.38, 0.2)
            root.addChildNode(ear)
        }

        // Eyes.
        for x in [-0.04, 0.04] {
            let eye = node(SCNSphere(radius: 0.018), .white, emission: NSColor.white)
            eye.position = SCNVector3(x, 0.3, 0.29)
            root.addChildNode(eye)
        }

        // Legs.
        for (x, z) in [(-0.08, 0.11), (0.08, 0.11), (-0.08, -0.11), (0.08, -0.11)] {
            let leg = node(SCNCylinder(radius: 0.028, height: 0.14), NSColor(white: 0.25, alpha: 1))
            leg.position = SCNVector3(x, 0.07, z)
            root.addChildNode(leg)
        }

        // Cargo crate glowing in the resource color.
        let cargo = node(SCNBox(width: 0.16, height: 0.1, length: 0.16, chamferRadius: 0.02),
                         color, emission: blend(color, 0.5, .black))
        cargo.position = SCNVector3(0, 0.33, -0.08)
        root.addChildNode(cargo)

        // Tail.
        let tail = node(SCNCylinder(radius: 0.015, height: 0.1), dark)
        tail.position = SCNVector3(0, 0.26, -0.2)
        tail.eulerAngles = SCNVector3(CGFloat.pi / 4, 0, 0)
        root.addChildNode(tail)

        addIdleBob(root, amplitude: 0.015, duration: 0.7)
        return root
    }

    // MARK: Race avatars

    /// ~0.5-unit-tall low-poly colonist per race, with a player-colored
    /// ring and scarf so hotseat players can tell theirs apart.
    static func avatar(race: Race, playerID: Int) -> SCNNode {
        let root = SCNNode()
        let color = playerColor(playerID)
        let skin = raceColor(race)

        // Team ring.
        let ring = node(SCNCylinder(radius: 0.17, height: 0.02), color,
                        emission: blend(color, 0.5, .black))
        ring.position.y = 0.012
        root.addChildNode(ring)

        let body = SCNNode()
        switch race {
        case .bumpkin:
            let belly = node(SCNSphere(radius: 0.14), skin)
            belly.geometry?.firstMaterial?.diffuse.contents = skin
            (belly.geometry as? SCNSphere)?.radius = 0.14
            belly.scale = SCNVector3(1, 0.9, 1)
            belly.position.y = 0.15
            body.addChildNode(belly)
            let hat = node(SCNCone(topRadius: 0.02, bottomRadius: 0.17, height: 0.1),
                           NSColor(red: 0.85, green: 0.72, blue: 0.35, alpha: 1))
            hat.position.y = 0.3
            body.addChildNode(hat)
        case .sage:
            let robe = node(SCNCone(topRadius: 0.03, bottomRadius: 0.13, height: 0.36), skin)
            robe.position.y = 0.19
            body.addChildNode(robe)
            let head = node(SCNSphere(radius: 0.075), NSColor(red: 0.85, green: 0.72, blue: 0.6, alpha: 1))
            head.position.y = 0.42
            body.addChildNode(head)
            let beard = node(SCNBox(width: 0.09, height: 0.08, length: 0.04, chamferRadius: 0.01), .white)
            beard.position = SCNVector3(0, 0.36, 0.055)
            body.addChildNode(beard)
        case .tincan:
            let torso = node(SCNBox(width: 0.18, height: 0.2, length: 0.14, chamferRadius: 0.02), skin)
            torso.position.y = 0.16
            body.addChildNode(torso)
            let head = node(SCNBox(width: 0.15, height: 0.13, length: 0.13, chamferRadius: 0.02),
                            blend(skin, 0.2, .white))
            head.position.y = 0.34
            body.addChildNode(head)
            let antenna = node(SCNCylinder(radius: 0.008, height: 0.09), NSColor(white: 0.4, alpha: 1))
            antenna.position.y = 0.45
            body.addChildNode(antenna)
            let bulb = node(SCNSphere(radius: 0.022), .systemRed, emission: .systemRed)
            bulb.position.y = 0.51
            body.addChildNode(bulb)
            for x in [-0.035, 0.035] {
                let eye = node(SCNSphere(radius: 0.016), NSColor(red: 1, green: 0.8, blue: 0.2, alpha: 1),
                               emission: NSColor(red: 0.8, green: 0.6, blue: 0.1, alpha: 1))
                eye.position = SCNVector3(x, 0.35, 0.068)
                body.addChildNode(eye)
            }
        case .ooze:
            let blob = node(SCNSphere(radius: 0.15), skin)
            blob.geometry?.firstMaterial?.transparency = 0.8
            blob.scale = SCNVector3(1.1, 0.75, 1.1)
            blob.position.y = 0.12
            body.addChildNode(blob)
            let shine = node(SCNSphere(radius: 0.03), .white)
            shine.geometry?.firstMaterial?.transparency = 0.7
            shine.position = SCNVector3(-0.05, 0.2, 0.08)
            body.addChildNode(shine)
        case .stiltling:
            for x in [-0.05, 0.05] {
                let leg = node(SCNCylinder(radius: 0.018, height: 0.26), blend(skin, 0.3, .black))
                leg.position = SCNVector3(x, 0.13, 0)
                body.addChildNode(leg)
            }
            let torso = node(SCNSphere(radius: 0.085), skin)
            torso.scale = SCNVector3(1, 1.2, 1)
            torso.position.y = 0.32
            body.addChildNode(torso)
            let head = node(SCNSphere(radius: 0.06), blend(skin, 0.2, .white))
            head.position.y = 0.46
            body.addChildNode(head)
        case .pouchie:
            let body_ = node(SCNSphere(radius: 0.14), skin)
            body_.scale = SCNVector3(1, 1.05, 0.95)
            body_.position.y = 0.17
            body.addChildNode(body_)
            let pouch = node(SCNSphere(radius: 0.075), blend(skin, 0.3, .black))
            pouch.scale = SCNVector3(1, 0.8, 0.6)
            pouch.position = SCNVector3(0, 0.12, 0.1)
            body.addChildNode(pouch)
            for x in [-0.07, 0.07] {
                let ear = node(SCNCone(topRadius: 0.01, bottomRadius: 0.035, height: 0.1), skin)
                ear.position = SCNVector3(x, 0.32, 0)
                body.addChildNode(ear)
            }
        case .raptor:
            let torso = node(SCNBox(width: 0.13, height: 0.15, length: 0.26, chamferRadius: 0.04), skin)
            torso.position.y = 0.18
            body.addChildNode(torso)
            let head = node(SCNBox(width: 0.1, height: 0.1, length: 0.14, chamferRadius: 0.03),
                            blend(skin, 0.15, .white))
            head.position = SCNVector3(0, 0.3, 0.13)
            body.addChildNode(head)
            let tail = node(SCNCone(topRadius: 0.05, bottomRadius: 0.005, height: 0.22), skin)
            tail.position = SCNVector3(0, 0.2, -0.2)
            tail.eulerAngles = SCNVector3(-CGFloat.pi / 2.4, 0, 0)
            body.addChildNode(tail)
            for x in [-0.045, 0.045] {
                let leg = node(SCNCylinder(radius: 0.022, height: 0.12), blend(skin, 0.3, .black))
                leg.position = SCNVector3(x, 0.06, 0)
                body.addChildNode(leg)
            }
        case .finn:
            let body_ = node(SCNSphere(radius: 0.13), skin)
            body_.scale = SCNVector3(0.9, 1, 1.35)
            body_.position.y = 0.18
            body.addChildNode(body_)
            let tail = node(SCNCone(topRadius: 0.09, bottomRadius: 0.01, height: 0.14),
                            blend(skin, 0.25, .black))
            tail.position = SCNVector3(0, 0.18, -0.2)
            tail.eulerAngles = SCNVector3(CGFloat.pi / 2, 0, 0)
            body.addChildNode(tail)
            let fin = node(SCNCone(topRadius: 0.05, bottomRadius: 0.005, height: 0.1),
                           blend(skin, 0.25, .black))
            fin.position = SCNVector3(0, 0.33, -0.02)
            body.addChildNode(fin)
            for x in [-0.05, 0.05] {
                let eye = node(SCNSphere(radius: 0.022), .white)
                eye.position = SCNVector3(x, 0.22, 0.12)
                body.addChildNode(eye)
            }
        }
        root.addChildNode(body)

        // Player-colored scarf.
        let scarf = node(SCNCylinder(radius: 0.105, height: 0.04), color,
                         emission: blend(color, 0.4, .black))
        scarf.position.y = scarfHeight(race)
        root.addChildNode(scarf)

        addIdleBob(root, amplitude: 0.012, duration: 0.9)
        return root
    }

    private static func scarfHeight(_ race: Race) -> CGFloat {
        switch race {
        case .bumpkin: 0.24
        case .sage: 0.3
        case .tincan: 0.26
        case .ooze: 0.18
        case .stiltling: 0.26
        case .pouchie: 0.26
        case .raptor: 0.26
        case .finn: 0.24
        }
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

    /// A little house: walls, pyramid roof (4-sided cone), door and sign.
    static func house(sign: String, roofColor: NSColor, width: CGFloat = 0.52) -> SCNNode {
        let root = SCNNode()
        let walls = node(SCNBox(width: width, height: 0.4, length: width, chamferRadius: 0.02),
                         NSColor(red: 0.88, green: 0.8, blue: 0.64, alpha: 1))
        walls.position.y = 0.2
        root.addChildNode(walls)

        let roofGeometry = SCNCone(topRadius: 0.015, bottomRadius: width * 0.78, height: 0.28)
        let roof = SCNNode(geometry: roofGeometry)
        roof.geometry?.firstMaterial = material(roofColor)
        roof.position.y = 0.54
        root.addChildNode(roof)

        let door = node(SCNPlane(width: 0.14, height: 0.22), NSColor(red: 0.35, green: 0.22, blue: 0.12, alpha: 1))
        door.position = SCNVector3(0, 0.11, width / 2 + 0.005)
        root.addChildNode(door)

        let signSprite = labelSprite(sign)
        signSprite.position = SCNVector3(0, 0.78, 0)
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

    static func basePlate(columns: Int = MapGen.columns, rows: Int = MapGen.rows) -> SCNNode {
        let plate = node(SCNBox(width: CGFloat(columns) + 0.8, height: 0.5,
                                length: CGFloat(rows) + 0.8, chamferRadius: 0.12),
                         NSColor(white: 0.14, alpha: 1))
        plate.position.y = -0.32
        return plate
    }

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