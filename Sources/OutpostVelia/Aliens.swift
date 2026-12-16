import SceneKit
import AppKit
import GameCore

/// Detailed cartoon alien settlers, critter haulers and the colony ship.
/// Everything is procedural low-poly geometry — chunky proportions,
/// big eyes, Star Wars-ish variety between the eight races.
enum Aliens {

    // MARK: - Helpers

    private static func band(radius: CGFloat, height: CGFloat, y: CGFloat,
                             playerID: Int) -> SCNNode {
        let color = WorldKit.playerColor(playerID)
        let node = WorldKit.node(SCNCylinder(radius: radius, height: height), color,
                                 emission: WorldKit.blend(color, 0.45, .black))
        node.position.y = y
        return node
    }

    /// Two big cartoon eyes with pupils and a sparkle, facing +z.
    private static func addEyes(to parent: SCNNode, y: CGFloat, z: CGFloat,
                                spacing: CGFloat, size: CGFloat) {
        for side in [-1.0, 1.0] {
            let white = WorldKit.node(SCNSphere(radius: size), .white)
            white.position = SCNVector3(side * spacing / 2, y, z)
            parent.addChildNode(white)
            let pupil = WorldKit.node(SCNSphere(radius: size * 0.48),
                                      NSColor(red: 0.08, green: 0.06, blue: 0.12, alpha: 1))
            pupil.position = SCNVector3(side * spacing / 2, y, z + size * 0.62)
            parent.addChildNode(pupil)
            let sparkle = WorldKit.node(SCNSphere(radius: size * 0.16), .white,
                                        emission: .white)
            sparkle.position = SCNVector3(side * spacing / 2 - size * 0.18,
                                          y + size * 0.24, z + size * 0.78)
            parent.addChildNode(sparkle)
        }
    }

    private static func skin(_ race: Race) -> NSColor { WorldKit.raceColor(race) }

    // MARK: - Public builder

    /// A full cartoon settler, ~1.0 world units tall, facing +z.
    static func build(race: Race, playerID: Int) -> SCNNode {
        let root = SCNNode()
        let color = skin(race)

        let body: SCNNode
        switch race {
        case .bumpkin: body = bumpkin(color, playerID)
        case .sage: body = sage(color, playerID)
        case .tincan: body = tincan(color, playerID)
        case .ooze: body = ooze(color, playerID)
        case .stiltling: body = stiltling(color, playerID)
        case .pouchie: body = pouchie(color, playerID)
        case .raptor: body = raptor(color, playerID)
        case .finn: body = finn(color, playerID)
        }

        root.addChildNode(body)
        WorldKit.addIdleBob(root, amplitude: 0.02, duration: 0.9)
        return root
    }

    // MARK: - The eight races

    /// Round pot-bellied farm hand with a straw hat and overalls.
    private static func bumpkin(_ color: NSColor, _ playerID: Int) -> SCNNode {
        let root = SCNNode()
        let body = WorldKit.node(SCNSphere(radius: 0.27), color)
        body.scale = SCNVector3(1.12, 0.98, 1.0)
        body.position.y = 0.32
        root.addChildNode(body)

        // Belly patch.
        let belly = WorldKit.node(SCNSphere(radius: 0.16),
                                  WorldKit.blend(color, 0.35, .white))
        belly.scale = SCNVector3(1, 0.9, 0.5)
        belly.position = SCNVector3(0, 0.28, 0.17)
        root.addChildNode(belly)

        // Head (merged with body, slightly narrower).
        let head = WorldKit.node(SCNSphere(radius: 0.21), color)
        head.scale = SCNVector3(1, 0.95, 0.95)
        head.position.y = 0.66
        root.addChildNode(head)
        addEyes(to: root, y: 0.68, z: 0.16, spacing: 0.15, size: 0.062)

        // Rosy cheeks + smile.
        for side in [-1.0, 1.0] {
            let cheek = WorldKit.node(SCNSphere(radius: 0.035),
                                      NSColor(red: 0.95, green: 0.5, blue: 0.45, alpha: 1))
            cheek.position = SCNVector3(side * 0.13, 0.6, 0.14)
            root.addChildNode(cheek)
        }
        let mouth = WorldKit.node(SCNBox(width: 0.07, height: 0.015, length: 0.02, chamferRadius: 0.005),
                                  NSColor(red: 0.4, green: 0.2, blue: 0.15, alpha: 1))
        mouth.position = SCNVector3(0, 0.56, 0.19)
        root.addChildNode(mouth)

        // Straw hat: brim + crown.
        let straw = NSColor(red: 0.88, green: 0.74, blue: 0.38, alpha: 1)
        let brim = WorldKit.node(SCNCylinder(radius: 0.28, height: 0.025), straw)
        brim.position.y = 0.82
        root.addChildNode(brim)
        let crown = WorldKit.node(SCNCone(topRadius: 0.1, bottomRadius: 0.16, height: 0.14), straw)
        crown.position.y = 0.9
        root.addChildNode(crown)

        // Overalls strap (player color) + buttons.
        root.addChildNode(band(radius: 0.25, height: 0.09, y: 0.42, playerID: playerID))
        for side in [-1.0, 1.0] {
            let button = WorldKit.node(SCNSphere(radius: 0.022), .systemYellow)
            button.position = SCNVector3(side * 0.1, 0.44, 0.22)
            root.addChildNode(button)
        }

        // Stubby arms + legs.
        for side in [-1.0, 1.0] {
            let arm = WorldKit.node(SCNCapsule(capRadius: 0.045, height: 0.14), color)
            arm.position = SCNVector3(side * 0.28, 0.36, 0.02)
            arm.eulerAngles.z = side * 0.5
            root.addChildNode(arm)
            let leg = WorldKit.node(SCNCylinder(radius: 0.05, height: 0.12),
                                    WorldKit.blend(color, 0.3, .black))
            leg.position = SCNVector3(side * 0.1, 0.06, 0)
            root.addChildNode(leg)
        }
        return root
    }

    /// Tall robed mystic with antenna-orbs, beard and a glow staff.
    private static func sage(_ color: NSColor, _ playerID: Int) -> SCNNode {
        let root = SCNNode()
        let robe = WorldKit.node(SCNCone(topRadius: 0.06, bottomRadius: 0.24, height: 0.66), color)
        robe.position.y = 0.34
        root.addChildNode(robe)
        root.addChildNode(band(radius: 0.2, height: 0.05, y: 0.14, playerID: playerID))

        let head = WorldKit.node(SCNSphere(radius: 0.17),
                                 NSColor(red: 0.82, green: 0.78, blue: 0.72, alpha: 1))
        head.scale = SCNVector3(1, 1.1, 0.95)
        head.position.y = 0.79
        root.addChildNode(head)
        addEyes(to: root, y: 0.81, z: 0.13, spacing: 0.13, size: 0.05)

        // Beard.
        let beard = WorldKit.node(SCNCone(topRadius: 0.09, bottomRadius: 0.02, height: 0.2), .white)
        beard.position = SCNVector3(0, 0.64, 0.1)
        beard.eulerAngles.x = 0.25
        root.addChildNode(beard)

        // Antennae with glowing orbs.
        for side in [-1.0, 1.0] {
            let stalk = WorldKit.node(SCNCylinder(radius: 0.012, height: 0.18),
                                      WorldKit.blend(color, 0.4, .black))
            stalk.position = SCNVector3(side * 0.08, 0.98, 0)
            stalk.eulerAngles.z = side * 0.35
            root.addChildNode(stalk)
            let orb = WorldKit.node(SCNSphere(radius: 0.035),
                                    NSColor(red: 0.5, green: 0.9, blue: 1.0, alpha: 1),
                                    emission: NSColor(red: 0.3, green: 0.8, blue: 1.0, alpha: 1))
            orb.position = SCNVector3(side * 0.14, 1.08, 0)
            root.addChildNode(orb)
        }

        // Sleeves + hands.
        for side in [-1.0, 1.0] {
            let sleeve = WorldKit.node(SCNCone(topRadius: 0.05, bottomRadius: 0.03, height: 0.24), color)
            sleeve.position = SCNVector3(side * 0.2, 0.5, 0.02)
            sleeve.eulerAngles.z = side * 0.9
            root.addChildNode(sleeve)
        }
        // Glow staff in the right hand.
        let staff = WorldKit.node(SCNCylinder(radius: 0.018, height: 0.8),
                                  NSColor(red: 0.45, green: 0.3, blue: 0.18, alpha: 1))
        staff.position = SCNVector3(0.26, 0.42, 0.06)
        root.addChildNode(staff)
        let staffOrb = WorldKit.node(SCNSphere(radius: 0.05),
                                     NSColor(red: 0.6, green: 1.0, blue: 0.8, alpha: 1),
                                     emission: NSColor(red: 0.3, green: 0.9, blue: 0.6, alpha: 1))
        staffOrb.position = SCNVector3(0.26, 0.85, 0.06)
        root.addChildNode(staffOrb)
        return root
    }

    /// Retro tin robot: dome head, cyclops eye, chest stripes, claw arms.
    private static func tincan(_ color: NSColor, _ playerID: Int) -> SCNNode {
        let root = SCNNode()
        let tin = WorldKit.blend(color, 0.15, .white)

        let torso = WorldKit.node(SCNBox(width: 0.34, height: 0.36, length: 0.24,
                                         chamferRadius: 0.04), tin)
        torso.position.y = 0.42
        root.addChildNode(torso)

        // Chest panel + player-color stripe + glowing buttons.
        let panel = WorldKit.node(SCNBox(width: 0.2, height: 0.14, length: 0.02,
                                         chamferRadius: 0.01),
                                  WorldKit.blend(color, 0.5, .black))
        panel.position = SCNVector3(0, 0.46, 0.125)
        root.addChildNode(panel)
        let stripe = WorldKit.node(SCNBox(width: 0.3, height: 0.045, length: 0.02,
                                          chamferRadius: 0.008),
                                   WorldKit.playerColor(playerID),
                                   emission: WorldKit.blend(WorldKit.playerColor(playerID), 0.4, .black))
        stripe.position = SCNVector3(0, 0.32, 0.125)
        root.addChildNode(stripe)
        for (i, c) in [NSColor.systemGreen, NSColor.systemYellow, NSColor.systemRed].enumerated() {
            let button = WorldKit.node(SCNSphere(radius: 0.018), c, emission: c)
            button.position = SCNVector3(-0.05 + CGFloat(i) * 0.05, 0.46, 0.14)
            root.addChildNode(button)
        }

        // Dome head + cyclops eye.
        let head = WorldKit.node(SCNSphere(radius: 0.16), WorldKit.blend(color, 0.3, .white))
        head.scale = SCNVector3(1, 0.9, 1)
        head.position.y = 0.72
        root.addChildNode(head)
        let lens = WorldKit.node(SCNSphere(radius: 0.07),
                                 NSColor(red: 0.2, green: 0.9, blue: 1.0, alpha: 1),
                                 emission: NSColor(red: 0.1, green: 0.7, blue: 0.9, alpha: 1))
        lens.position = SCNVector3(0, 0.73, 0.12)
        root.addChildNode(lens)
        let lensRing = WorldKit.node(SCNCylinder(radius: 0.085, height: 0.02),
                                     WorldKit.blend(color, 0.5, .black))
        lensRing.position = SCNVector3(0, 0.73, 0.11)
        lensRing.eulerAngles.x = .pi / 2
        root.addChildNode(lensRing)

        // Antenna.
        let antenna = WorldKit.node(SCNCylinder(radius: 0.012, height: 0.16),
                                    WorldKit.blend(color, 0.5, .black))
        antenna.position.y = 0.92
        root.addChildNode(antenna)
        let bulb = WorldKit.node(SCNSphere(radius: 0.03), .systemRed,
                                 emission: NSColor(red: 1, green: 0.2, blue: 0.2, alpha: 1))
        bulb.position.y = 1.02
        bulb.runAction(SCNAction.repeatForever(SCNAction.sequence([
            SCNAction.fadeOpacity(to: 0.3, duration: 0.4),
            SCNAction.fadeOpacity(to: 1.0, duration: 0.4),
        ])))
        root.addChildNode(bulb)

        // Claw arms.
        for side in [-1.0, 1.0] {
            let arm = WorldKit.node(SCNCapsule(capRadius: 0.035, height: 0.2), tin)
            arm.position = SCNVector3(side * 0.23, 0.44, 0)
            arm.eulerAngles.z = side * 0.25
            root.addChildNode(arm)
            let claw = WorldKit.node(SCNCone(topRadius: 0.01, bottomRadius: 0.04, height: 0.08),
                                     WorldKit.blend(color, 0.4, .black))
            claw.position = SCNVector3(side * 0.27, 0.3, 0)
            root.addChildNode(claw)
        }

        // Legs + feet.
        for side in [-1.0, 1.0] {
            let leg = WorldKit.node(SCNCylinder(radius: 0.04, height: 0.16),
                                    WorldKit.blend(color, 0.4, .black))
            leg.position = SCNVector3(side * 0.09, 0.16, 0)
            root.addChildNode(leg)
            let foot = WorldKit.node(SCNBox(width: 0.12, height: 0.05, length: 0.18,
                                            chamferRadius: 0.015),
                                     WorldKit.blend(color, 0.5, .black))
            foot.position = SCNVector3(side * 0.09, 0.03, 0.03)
            root.addChildNode(foot)
        }
        return root
    }

    /// Translucent goo with bubbles, googly eyes and an energy collar.
    private static func ooze(_ color: NSColor, _ playerID: Int) -> SCNNode {
        let root = SCNNode()
        let gel = color
        let body = WorldKit.node(SCNSphere(radius: 0.3), gel)
        body.scale = SCNVector3(1.15, 0.88, 1.1)
        body.position.y = 0.28
        body.geometry?.firstMaterial?.transparency = 0.82
        root.addChildNode(body)

        // Bubbles inside.
        for (i, offset) in [(-0.1, 0.3), (0.08, 0.36), (0.02, 0.2)].enumerated() {
            let bubble = WorldKit.node(SCNSphere(radius: 0.04 + CGFloat(i) * 0.012),
                                       WorldKit.blend(gel, 0.5, .white),
                                       emission: WorldKit.blend(gel, 0.3, .white))
            bubble.geometry?.firstMaterial?.transparency = 0.6
            bubble.position = SCNVector3(offset.0, offset.1, 0.05)
            root.addChildNode(bubble)
        }

        //googly eyes on stalks of gel.
        addEyes(to: root, y: 0.4, z: 0.2, spacing: 0.17, size: 0.075)

        // Silly mouth.
        let mouth = WorldKit.node(SCNBox(width: 0.1, height: 0.03, length: 0.02, chamferRadius: 0.005),
                                  NSColor(red: 0.1, green: 0.3, blue: 0.1, alpha: 0.9))
        mouth.position = SCNVector3(0, 0.28, 0.28)
        root.addChildNode(mouth)

        // Energy collar (player color) floating above.
        let collar = WorldKit.node(SCNCylinder(radius: 0.16, height: 0.03),
                                   WorldKit.playerColor(playerID),
                                   emission: WorldKit.blend(WorldKit.playerColor(playerID), 0.3, .black))
        collar.geometry?.firstMaterial?.transparency = 0.85
        collar.position.y = 0.68
        collar.runAction(SCNAction.repeatForever(SCNAction.sequence([
            SCNAction.moveBy(x: 0, y: 0.04, z: 0, duration: 1.1),
            SCNAction.moveBy(x: 0, y: -0.04, z: 0, duration: 1.1),
        ])))
        root.addChildNode(collar)

        // Little drip.
        let drip = WorldKit.node(SCNSphere(radius: 0.035), WorldKit.blend(gel, 0.3, .black))
        drip.scale = SCNVector3(1, 1.4, 1)
        drip.position = SCNVector3(0.16, 0.05, 0.18)
        root.addChildNode(drip)
        return root
    }

    /// Tiny body, HUGE head, endless springy legs.
    private static func stiltling(_ color: NSColor, _ playerID: Int) -> SCNNode {
        let root = SCNNode()
        let dark = WorldKit.blend(color, 0.35, .black)

        // Springy legs.
        for side in [-1.0, 1.0] {
            let leg = WorldKit.node(SCNCylinder(radius: 0.028, height: 0.52), dark)
            leg.position = SCNVector3(side * 0.07, 0.28, 0)
            root.addChildNode(leg)
            let knee = WorldKit.node(SCNSphere(radius: 0.04), color)
            knee.position = SCNVector3(side * 0.07, 0.3, 0)
            root.addChildNode(knee)
            let foot = WorldKit.node(SCNBox(width: 0.09, height: 0.04, length: 0.14,
                                            chamferRadius: 0.015), dark)
            foot.position = SCNVector3(side * 0.07, 0.02, 0.03)
            root.addChildNode(foot)
        }

        // Small torso high up.
        let torso = WorldKit.node(SCNSphere(radius: 0.12), color)
        torso.scale = SCNVector3(1, 1.15, 0.9)
        torso.position.y = 0.62
        root.addChildNode(torso)
        root.addChildNode(band(radius: 0.11, height: 0.04, y: 0.66, playerID: playerID))

        // ENORMOUS head.
        let head = WorldKit.node(SCNSphere(radius: 0.21), WorldKit.blend(color, 0.2, .white))
        head.scale = SCNVector3(1.05, 0.95, 1)
        head.position.y = 0.92
        root.addChildNode(head)
        addEyes(to: root, y: 0.94, z: 0.15, spacing: 0.17, size: 0.085)

        // Big listener ears.
        for side in [-1.0, 1.0] {
            let ear = WorldKit.node(SCNCone(topRadius: 0.01, bottomRadius: 0.06, height: 0.2), color)
            ear.position = SCNVector3(side * 0.2, 1.0, -0.02)
            ear.eulerAngles.z = side * 1.1
            root.addChildNode(ear)
        }

        // Little arms.
        for side in [-1.0, 1.0] {
            let arm = WorldKit.node(SCNCapsule(capRadius: 0.025, height: 0.12), color)
            arm.position = SCNVector3(side * 0.14, 0.58, 0.02)
            arm.eulerAngles.z = side * 0.7
            root.addChildNode(arm)
        }
        return root
    }

    /// Round marsupial with a pouch — and a baby peeking out of it.
    private static func pouchie(_ color: NSColor, _ playerID: Int) -> SCNNode {
        let root = SCNNode()

        let body = WorldKit.node(SCNSphere(radius: 0.26), color)
        body.scale = SCNVector3(1.05, 1.0, 0.95)
        body.position.y = 0.34
        root.addChildNode(body)

        // Pouch.
        let pouch = WorldKit.node(SCNSphere(radius: 0.13), WorldKit.blend(color, 0.3, .black))
        pouch.scale = SCNVector3(1, 0.85, 0.6)
        pouch.position = SCNVector3(0, 0.26, 0.16)
        root.addChildNode(pouch)

        // Baby head peeking out.
        let baby = WorldKit.node(SCNSphere(radius: 0.065), WorldKit.blend(color, 0.45, .white))
        baby.position = SCNVector3(0, 0.34, 0.2)
        root.addChildNode(baby)
        addEyes(to: root, y: 0.35, z: 0.25, spacing: 0.055, size: 0.028)

        // Mother's face.
        let head = WorldKit.node(SCNSphere(radius: 0.17), WorldKit.blend(color, 0.12, .white))
        head.position.y = 0.62
        root.addChildNode(head)
        addEyes(to: root, y: 0.64, z: 0.13, spacing: 0.13, size: 0.055)
        let nose = WorldKit.node(SCNSphere(radius: 0.025),
                                 NSColor(red: 0.85, green: 0.45, blue: 0.45, alpha: 1))
        nose.position = SCNVector3(0, 0.57, 0.16)
        root.addChildNode(nose)

        // Big ears.
        for side in [-1.0, 1.0] {
            let ear = WorldKit.node(SCNSphere(radius: 0.09), color)
            ear.scale = SCNVector3(0.5, 1, 0.8)
            ear.position = SCNVector3(side * 0.14, 0.8, -0.02)
            ear.eulerAngles.z = side * 0.4
            root.addChildNode(ear)
            let inner = WorldKit.node(SCNSphere(radius: 0.05),
                                      NSColor(red: 0.95, green: 0.7, blue: 0.7, alpha: 1))
            inner.scale = SCNVector3(0.5, 1, 0.6)
            inner.position = SCNVector3(side * 0.15, 0.8, 0.03)
            inner.eulerAngles.z = side * 0.4
            root.addChildNode(inner)
        }

        // Bandana (player color).
        root.addChildNode(band(radius: 0.16, height: 0.05, y: 0.5, playerID: playerID))

        // Tail + feet.
        let tail = WorldKit.node(SCNCone(topRadius: 0.06, bottomRadius: 0.01, height: 0.16), color)
        tail.position = SCNVector3(0, 0.22, -0.26)
        tail.eulerAngles.x = -.pi / 2.5
        root.addChildNode(tail)
        for side in [-1.0, 1.0] {
            let foot = WorldKit.node(SCNSphere(radius: 0.06), WorldKit.blend(color, 0.3, .black))
            foot.scale = SCNVector3(1, 0.6, 1.3)
            foot.position = SCNVector3(side * 0.1, 0.04, 0.04)
            root.addChildNode(foot)
        }
        return root
    }

    /// Sharp-toothed dinosaur alien with a head crest and swaying tail.
    private static func raptor(_ color: NSColor, _ playerID: Int) -> SCNNode {
        let root = SCNNode()
        let dark = WorldKit.blend(color, 0.35, .black)

        let torso = WorldKit.node(SCNSphere(radius: 0.21), color)
        torso.scale = SCNVector3(0.9, 0.95, 1.25)
        torso.position.y = 0.44
        root.addChildNode(torso)

        // Back stripes.
        for i in 0..<3 {
            let stripe = WorldKit.node(SCNBox(width: 0.05, height: 0.02, length: 0.09,
                                              chamferRadius: 0.008), dark)
            stripe.position = SCNVector3(0, 0.62 - CGFloat(i) * 0.02, -0.12 + CGFloat(i) * 0.1)
            root.addChildNode(stripe)
        }

        // Neck + head with snout.
        let neck = WorldKit.node(SCNCapsule(capRadius: 0.07, height: 0.12), color)
        neck.position = SCNVector3(0, 0.62, 0.12)
        neck.eulerAngles.x = 0.5
        root.addChildNode(neck)
        let head = WorldKit.node(SCNSphere(radius: 0.14), color)
        head.scale = SCNVector3(0.85, 0.9, 1.1)
        head.position = SCNVector3(0, 0.76, 0.2)
        root.addChildNode(head)
        let snout = WorldKit.node(SCNBox(width: 0.12, height: 0.08, length: 0.12,
                                         chamferRadius: 0.025), WorldKit.blend(color, 0.2, .white))
        snout.position = SCNVector3(0, 0.72, 0.32)
        root.addChildNode(snout)
        addEyes(to: root, y: 0.8, z: 0.24, spacing: 0.15, size: 0.05)
        // Nostrils.
        for side in [-1.0, 1.0] {
            let nostril = WorldKit.node(SCNSphere(radius: 0.012), dark)
            nostril.position = SCNVector3(side * 0.03, 0.74, 0.38)
            root.addChildNode(nostril)
        }

        // Head crest (three spikes).
        for i in 0..<3 {
            let spike = WorldKit.node(SCNCone(topRadius: 0.005, bottomRadius: 0.03,
                                              height: 0.1 + CGFloat(i) * 0.02),
                                      NSColor(red: 0.95, green: 0.75, blue: 0.3, alpha: 1))
            spike.position = SCNVector3(0, 0.9 + CGFloat(i) * 0.01, 0.12 - CGFloat(i) * 0.06)
            spike.eulerAngles.x = -0.3
            root.addChildNode(spike)
        }

        // Belt (player color).
        root.addChildNode(band(radius: 0.19, height: 0.05, y: 0.38, playerID: playerID))

        // Tail.
        let tail = WorldKit.node(SCNCone(topRadius: 0.09, bottomRadius: 0.012, height: 0.42), color)
        tail.position = SCNVector3(0, 0.42, -0.34)
        tail.eulerAngles.x = .pi / 2.2
        root.addChildNode(tail)

        // Arms with tiny claws.
        for side in [-1.0, 1.0] {
            let arm = WorldKit.node(SCNCapsule(capRadius: 0.03, height: 0.12), dark)
            arm.position = SCNVector3(side * 0.16, 0.44, 0.1)
            arm.eulerAngles.z = side * 0.4
            root.addChildNode(arm)
        }

        // Powerful legs.
        for side in [-1.0, 1.0] {
            let leg = WorldKit.node(SCNCapsule(capRadius: 0.055, height: 0.16), dark)
            leg.position = SCNVector3(side * 0.1, 0.16, -0.02)
            root.addChildNode(leg)
            let foot = WorldKit.node(SCNBox(width: 0.1, height: 0.045, length: 0.16,
                                            chamferRadius: 0.015), dark)
            foot.position = SCNVector3(side * 0.1, 0.025, 0.04)
            root.addChildNode(foot)
        }
        return root
    }

    /// Friendly amphibian with a big head, dorsal fin and gill slits.
    private static func finn(_ color: NSColor, _ playerID: Int) -> SCNNode {
        let root = SCNNode()
        let dark = WorldKit.blend(color, 0.3, .black)

        let body = WorldKit.node(SCNSphere(radius: 0.24), color)
        body.scale = SCNVector3(1, 1.05, 1.05)
        body.position.y = 0.36
        root.addChildNode(body)

        // Belly.
        let belly = WorldKit.node(SCNSphere(radius: 0.15), WorldKit.blend(color, 0.5, .white))
        belly.scale = SCNVector3(1, 1, 0.5)
        belly.position = SCNVector3(0, 0.3, 0.14)
        root.addChildNode(belly)

        // Huge head-top eyes.
        addEyes(to: root, y: 0.56, z: 0.14, spacing: 0.19, size: 0.085)

        // Wide mouth.
        let mouth = WorldKit.node(SCNBox(width: 0.16, height: 0.02, length: 0.02, chamferRadius: 0.005), dark)
        mouth.position = SCNVector3(0, 0.36, 0.23)
        root.addChildNode(mouth)
        for side in [-1.0, 1.0] {
            let gill = WorldKit.node(SCNBox(width: 0.015, height: 0.07, length: 0.03, chamferRadius: 0.005), dark)
            gill.position = SCNVector3(side * 0.2, 0.4, 0.06)
            root.addChildNode(gill)
        }

        // Dorsal fin.
        let fin = WorldKit.node(SCNCone(topRadius: 0.01, bottomRadius: 0.09, height: 0.18), dark)
        fin.scale = SCNVector3(0.4, 1, 1)
        fin.position = SCNVector3(0, 0.66, -0.06)
        root.addChildNode(fin)

        // Side fins.
        for side in [-1.0, 1.0] {
            let sideFin = WorldKit.node(SCNCone(topRadius: 0.01, bottomRadius: 0.06, height: 0.14), dark)
            sideFin.scale = SCNVector3(0.35, 1, 1)
            sideFin.position = SCNVector3(side * 0.24, 0.34, 0)
            sideFin.eulerAngles.z = side * 1.3
            root.addChildNode(sideFin)
        }

        // Tail fin.
        let tail = WorldKit.node(SCNCone(topRadius: 0.01, bottomRadius: 0.1, height: 0.2), dark)
        tail.scale = SCNVector3(0.35, 1, 1)
        tail.position = SCNVector3(0, 0.3, -0.28)
        tail.eulerAngles.x = .pi / 2.4
        root.addChildNode(tail)

        // Collar (player color).
        root.addChildNode(band(radius: 0.19, height: 0.045, y: 0.5, playerID: playerID))

        // Stubby feet.
        for side in [-1.0, 1.0] {
            let foot = WorldKit.node(SCNSphere(radius: 0.06), dark)
            foot.scale = SCNVector3(1, 0.55, 1.4)
            foot.position = SCNVector3(side * 0.1, 0.035, 0.05)
            root.addChildNode(foot)
        }
        return root
    }

    // MARK: - Critter haulers (the "ezeltjes")

    /// A chunky four-legged hauler bot: big ears, lantern antenna,
    /// glowing cargo crate — tinted by its resource.
    static func critter(type: Resource) -> SCNNode {
        let root = SCNNode()
        let color = WorldKit.resourceColor(type)
        let dark = WorldKit.blend(color, 0.35, .black)

        let body = WorldKit.node(SCNBox(width: 0.32, height: 0.22, length: 0.48,
                                        chamferRadius: 0.07), color)
        body.position.y = 0.26
        root.addChildNode(body)

        // Saddle blanket.
        let saddle = WorldKit.node(SCNBox(width: 0.34, height: 0.05, length: 0.2,
                                          chamferRadius: 0.02),
                                   WorldKit.blend(color, 0.4, .black))
        saddle.position = SCNVector3(0, 0.38, -0.06)
        root.addChildNode(saddle)

        // Head.
        let head = WorldKit.node(SCNBox(width: 0.2, height: 0.18, length: 0.18,
                                        chamferRadius: 0.05), dark)
        head.position = SCNVector3(0, 0.38, 0.3)
        root.addChildNode(head)
        // Snout.
        let snout = WorldKit.node(SCNSphere(radius: 0.06), WorldKit.blend(color, 0.25, .white))
        snout.scale = SCNVector3(1, 0.8, 1)
        snout.position = SCNVector3(0, 0.33, 0.4)
        root.addChildNode(snout)
        // Eyes.
        addEyes(to: root, y: 0.42, z: 0.38, spacing: 0.1, size: 0.038)
        // Big ears.
        for side in [-1.0, 1.0] {
            let ear = WorldKit.node(SCNCone(topRadius: 0.012, bottomRadius: 0.05, height: 0.16), dark)
            ear.position = SCNVector3(side * 0.07, 0.54, 0.26)
            ear.eulerAngles.z = side * 0.3
            root.addChildNode(ear)
        }
        // Lantern antenna.
        let antenna = WorldKit.node(SCNCylinder(radius: 0.01, height: 0.14),
                                    WorldKit.blend(color, 0.5, .black))
        antenna.position = SCNVector3(0, 0.56, 0.24)
        antenna.eulerAngles.x = -0.3
        root.addChildNode(antenna)
        let lantern = WorldKit.node(SCNSphere(radius: 0.03), color,
                                    emission: WorldKit.blend(color, 0.2, .black))
        lantern.position = SCNVector3(0, 0.64, 0.28)
        root.addChildNode(lantern)

        // Glowing cargo crate.
        let cargo = WorldKit.node(SCNBox(width: 0.2, height: 0.13, length: 0.2,
                                         chamferRadius: 0.025),
                                  color, emission: WorldKit.blend(color, 0.45, .black))
        cargo.position = SCNVector3(0, 0.44, -0.08)
        root.addChildNode(cargo)

        // Legs.
        for (x, z) in [(-0.11, 0.15), (0.11, 0.15), (-0.11, -0.15), (0.11, -0.15)] {
            let leg = WorldKit.node(SCNCylinder(radius: 0.035, height: 0.18),
                                    NSColor(white: 0.25, alpha: 1))
            leg.position = SCNVector3(x, 0.09, z)
            root.addChildNode(leg)
            let hoof = WorldKit.node(SCNSphere(radius: 0.04), NSColor(white: 0.15, alpha: 1))
            hoof.scale = SCNVector3(1, 0.6, 1)
            hoof.position = SCNVector3(x, 0.02, z)
            root.addChildNode(hoof)
        }

        // Tail with pompom.
        let tail = WorldKit.node(SCNCylinder(radius: 0.015, height: 0.12), dark)
        tail.position = SCNVector3(0, 0.34, -0.26)
        tail.eulerAngles.x = .pi / 3.5
        root.addChildNode(tail)
        let pom = WorldKit.node(SCNSphere(radius: 0.035), WorldKit.blend(color, 0.5, .white))
        pom.position = SCNVector3(0, 0.4, -0.31)
        root.addChildNode(pom)

        WorldKit.addIdleBob(root, amplitude: 0.02, duration: 0.7)
        return root
    }

    // MARK: - Colony ship

    /// Cartoon colony rocket. `landed` adds deployable landing legs;
    /// flying mode adds a pulsing engine glow + light (node named
    /// "engineGlow" for the intro director to fade out).
    static func ship(landed: Bool, flying: Bool = false) -> SCNNode {
        let root = SCNNode()
        let hull = NSColor(red: 0.92, green: 0.93, blue: 0.95, alpha: 1)
        let accent = NSColor(red: 0.95, green: 0.55, blue: 0.2, alpha: 1)

        let body = WorldKit.node(SCNCapsule(capRadius: 0.26, height: 0.85), hull)
        body.position.y = 0.85
        root.addChildNode(body)

        let nose = WorldKit.node(SCNCone(topRadius: 0.02, bottomRadius: 0.26, height: 0.38), accent)
        nose.position.y = 1.46
        root.addChildNode(nose)

        // Hull stripe.
        let stripe = WorldKit.node(SCNCylinder(radius: 0.265, height: 0.1), accent)
        stripe.position.y = 0.95
        root.addChildNode(stripe)

        // Porthole.
        let window = WorldKit.node(SCNSphere(radius: 0.08),
                                   NSColor(red: 0.15, green: 0.25, blue: 0.4, alpha: 1),
                                   emission: NSColor(red: 0.3, green: 0.6, blue: 0.9, alpha: 1))
        window.scale = SCNVector3(1, 1, 0.4)
        window.position = SCNVector3(0, 1.12, 0.22)
        root.addChildNode(window)

        // Fins.
        for i in 0..<3 {
            let angle = CGFloat(i) * .pi * 2 / 3
            let fin = WorldKit.node(SCNBox(width: 0.05, height: 0.34, length: 0.2,
                                           chamferRadius: 0.02), accent)
            fin.position = SCNVector3(sin(angle) * 0.26, 0.42, cos(angle) * 0.26)
            fin.eulerAngles.y = angle
            root.addChildNode(fin)
        }

        // Engine nozzle.
        let nozzle = WorldKit.node(SCNCone(topRadius: 0.14, bottomRadius: 0.2, height: 0.16),
                                   NSColor(white: 0.3, alpha: 1))
        nozzle.position.y = 0.3
        root.addChildNode(nozzle)

        if flying {
            let glow = WorldKit.node(SCNSphere(radius: 0.15),
                                     NSColor(red: 1.0, green: 0.75, blue: 0.3, alpha: 0.9),
                                     emission: NSColor(red: 1.0, green: 0.55, blue: 0.15, alpha: 1))
            glow.name = "engineGlow"
            glow.position.y = 0.16
            glow.runAction(SCNAction.repeatForever(SCNAction.sequence([
                SCNAction.scale(to: 1.35, duration: 0.12),
                SCNAction.scale(to: 0.85, duration: 0.12),
            ])))
            root.addChildNode(glow)
            let light = SCNNode()
            light.light = SCNLight()
            light.light?.type = .omni
            light.light?.color = NSColor(red: 1, green: 0.6, blue: 0.2, alpha: 1)
            light.light?.intensity = 900
            light.position = SCNVector3(0, 0.1, 0)
            light.name = "engineLight"
            root.addChildNode(light)
        }

        if landed {
            for i in 0..<3 {
                let angle = CGFloat(i) * .pi * 2 / 3 + .pi / 3
                let leg = WorldKit.node(SCNCylinder(radius: 0.028, height: 0.34),
                                        NSColor(white: 0.4, alpha: 1))
                leg.position = SCNVector3(sin(angle) * 0.24, 0.16, cos(angle) * 0.24)
                leg.eulerAngles.z = -sin(angle) * 0.45
                leg.eulerAngles.x = cos(angle) * 0.45
                root.addChildNode(leg)
                let foot = WorldKit.node(SCNSphere(radius: 0.045), NSColor(white: 0.25, alpha: 1))
                foot.scale = SCNVector3(1, 0.5, 1)
                foot.position = SCNVector3(sin(angle) * 0.31, 0.02, cos(angle) * 0.31)
                root.addChildNode(foot)
            }
        }
        return root
    }
}