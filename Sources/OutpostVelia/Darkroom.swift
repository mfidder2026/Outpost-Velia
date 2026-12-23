import AppKit
import SceneKit
import Forge
import GameCore

/// Renders scenes to PNG without opening a window, to look at the work.
enum Darkroom {
    static func snap(_ scene: SCNScene, _ camera: SCNNode, _ size: CGSize, to path: String) {
        let r = SCNRenderer(device: nil, options: nil)
        r.scene = scene
        r.pointOfView = camera
        SCNTransaction.flush()
        _ = r.snapshot(atTime: 0, with: CGSize(width: 64, height: 64), antialiasingMode: .none)
        let image = r.snapshot(atTime: 0.1, with: size, antialiasingMode: .multisampling4X)
        write(image, path)
    }

    static func write(_ image: NSImage, _ path: String) {
        let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
        try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
    }

    /// Several renders in one picture.
    static func sheet(_ images: [NSImage], columns: Int, _ cell: CGSize, to path: String) {
        let rows = (images.count + columns - 1) / columns
        write(Canvas.image(Int(cell.width) * columns, Int(cell.height) * rows, flipped: false) { _, size in
            for (i, image) in images.enumerated() {
                image.draw(in: CGRect(x: CGFloat(i % columns) * cell.width, y: size.height - CGFloat(i / columns + 1) * cell.height,
                                      width: cell.width, height: cell.height))
            }
        }, path)
    }

    static func picture(_ scene: SCNScene, _ camera: SCNNode, _ size: CGSize) -> NSImage {
        let r = SCNRenderer(device: nil, options: nil)
        r.scene = scene
        r.pointOfView = camera
        SCNTransaction.flush()
        _ = r.snapshot(atTime: 0, with: CGSize(width: 64, height: 64), antialiasingMode: .none)
        return r.snapshot(atTime: 0.1, with: size, antialiasingMode: .multisampling4X)
    }

    static func wav(_ s: Sound, _ path: String) {
        var data = Data()
        func put<T>(_ v: T) { withUnsafeBytes(of: v) { data.append(contentsOf: $0) } }
        let bytes = UInt32(s.count * 4)
        data.append("RIFF".data(using: .ascii)!); put(UInt32(36) + bytes); data.append("WAVEfmt ".data(using: .ascii)!)
        put(UInt32(16)); put(UInt16(1)); put(UInt16(2)); put(UInt32(44100)); put(UInt32(176400)); put(UInt16(4)); put(UInt16(16))
        data.append("data".data(using: .ascii)!); put(bytes)
        for i in 0..<s.count { put(Int16(max(-1, min(1, s.left[i])) * 32767)); put(Int16(max(-1, min(1, s.right[i])) * 32767)) }
        try? data.write(to: URL(fileURLWithPath: path))
    }

    /// The app icon: three settlers squeezed into a photo booth.
    static func icon(_ path: String) {
        // One settler, one ringed planet: it has to read at sixteen pixels.
        let scene = SCNScene()
        Light.install(Light.day, in: scene, reach: 7)
        let settler = Aliens.make(.octari, playerID: 0)
        for _ in 0..<16 { settler.update(0.04) }
        settler.root.simdEulerAngles = V3(0, 0.22, 0)
        scene.rootNode.addChildNode(settler.root)
        let camera = Light.camera(fov: 20)
        camera.simdPosition = V3(0, settler.face.y + 0.05, 6.1); camera.gaze(V3(0, settler.face.y - 0.12, 0))
        scene.rootNode.addChildNode(camera)
        scene.background.contents = Canvas.image(1024, 1024) { c, s in
            Canvas.gradient(c, [(0, Paint.ns(0x17505F)), (0.5, Paint.ns(0x3E8C92)), (1, Paint.ns(0xF2D9A6))], from: .zero, to: CGPoint(x: 0, y: s.height))
            let r: CGFloat = 335, tilt: CGFloat = -0.30
            func ring(front: Bool) {
                c.saveGState(); c.translateBy(x: 512, y: 500); c.rotate(by: tilt)
                c.clip(to: CGRect(x: -700, y: front ? 0 : -400, width: 1400, height: 400))
                for (w, color, line) in [(CGFloat(1.30), UInt32(0xF6E2BE), CGFloat(46)), (1.50, 0xE7A35A, 30)] {
                    c.setStrokeColor(Paint.ns(color).cgColor); c.setLineWidth(line)
                    c.strokeEllipse(in: CGRect(x: -r * w, y: -r * w * 0.24, width: r * w * 2, height: r * w * 0.48))
                }
                c.restoreGState()
            }
            ring(front: false)
            c.saveGState(); c.translateBy(x: 512, y: 500); c.rotate(by: tilt)
            c.addEllipse(in: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)); c.clip()
            for (y, h, color) in [(CGFloat(-1), CGFloat(0.5), UInt32(0xF2B45C)), (-0.5, 0.32, 0xE5823F), (-0.18, 0.40, 0xF6CC7E), (0.22, 0.34, 0xDC6A32), (0.56, 0.5, 0xEFA052)] {
                c.setFillColor(Paint.ns(color).cgColor); c.fill(CGRect(x: -r, y: y * r, width: r * 2, height: h * r + 1))
            }
            c.restoreGState()
            ring(front: true)
        }
        let photo = picture(scene, camera, CGSize(width: 1648, height: 1648))
        write(Canvas.image(1024, 1024, flipped: false) { c, _ in
            let r = CGRect(x: 100, y: 100, width: 824, height: 824), shape = CGPath(roundedRect: r, cornerWidth: 185, cornerHeight: 185, transform: nil)
            c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -12), blur: 26, color: NSColor.black.withAlphaComponent(0.35).cgColor)
            c.addPath(shape); c.setFillColor(NSColor.white.cgColor); c.fillPath(); c.restoreGState()
            c.saveGState(); c.addPath(shape); c.clip(); photo.draw(in: r); c.restoreGState()
        }, path)
    }

    static func portrait(_ creature: Creature, angle: Float, size: CGSize) -> NSImage {
        let scene = SCNScene()
        Light.install(Light.day, in: scene, reach: 5)
        let floor = SCNNode(geometry: SCNCylinder(radius: 30, height: 0.1))
        floor.geometry!.firstMaterial = Materials.clay(Paint.ns(0xD9C294))
        scene.rootNode.add(floor, at: V3(0, -0.05, 0))
        for _ in 0..<16 { creature.update(0.05) }
        scene.rootNode.add(creature.root)
        creature.root.simdEulerAngles = V3(0, angle, 0)
        let camera = Light.camera(fov: 30)
        let h = creature.height
        camera.simdPosition = V3(0, h * 0.75, h * 2.3)
        camera.gaze( V3(0, h * 0.5, 0))
        scene.rootNode.addChildNode(camera)
        return picture(scene, camera, size)
    }

    static func run(directory: String, only: String?) {
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let wanted = { (name: String) in only == nil || only == name }
        let cell = CGSize(width: 460, height: 560)
        if wanted("aliens") {
            let front = Race.allCases.enumerated().map { i, r in portrait(Aliens.make(r, playerID: i % 4), angle: 0.15, size: cell) }
            sheet(front, columns: 4, cell, to: directory + "/aliens.png")
            let side = Race.allCases.enumerated().map { i, r in portrait(Aliens.make(r, playerID: i % 4), angle: 2.4, size: cell) }
            sheet(side, columns: 4, cell, to: directory + "/aliens-back.png")
        }
        if wanted("world") {
            let start = Date()
            var state = GameState(mode: .tournament, humanRaces: [.axolu], aiDifficulty: .normal, seed: 5)
            while state.round < 4 || state.phase != .build { GameSimulator.step(&state, 0.1) }
            let world = World(state: state)
            print("world in", Date().timeIntervalSince(start))
            world.overview(); world.cut()
            for _ in 0..<40 { world.update(0.05) }
            snap(world.scene, world.camera, CGSize(width: 1600, height: 1000), to: directory + "/world.png")
            for r in Resource.allCases { world.price(r, "$\(state.haulerCost(r, playerID: 0))", affordable: r != .lumite) }
            world.stand(0, at: SIMD2(0.3, -0.3)); world.lead(.grain, by: 0)
            world.focus(SIMD2(0.3, 0.2)); world.cut()
            for _ in 0..<10 { world.update(0.05) }
            snap(world.scene, world.camera, CGSize(width: 1600, height: 1000), to: directory + "/town.png")
            world.target = V3(0, 1, -2); world.eye = V3(-9, 4.2, 14); world.cut(); world.update(0.01)
            snap(world.scene, world.camera, CGSize(width: 1600, height: 1000), to: directory + "/low.png")
            world.target = V3(-0.8, 0.5, 3.2); world.eye = V3(-1.5, 2.8, 10.6); world.cut(); world.update(0.01)
            snap(world.scene, world.camera, CGSize(width: 1600, height: 1000), to: directory + "/close.png")
        }
        if wanted("market") {
            var state = GameState(mode: .tournament, humanRaces: [.axolu], aiDifficulty: .normal, seed: 5)
            while state.round < 3 || state.phase != .market { GameSimulator.step(&state, 0.1) }
            let floor = Exchange(); floor.populate(state)
            let size = CGSize(width: 1600, height: 1000)
            for _ in 0..<60 { floor.sync(state, 0.05); floor.update(0.05) }
            snap(floor.scene, floor.camera, size, to: directory + "/declare.png")
            while state.floor?.resource != .grain || state.floor!.tradeCount < 4 { if state.phase != .market { break }; GameSimulator.step(&state, 0.02); floor.sync(state, 0.02); floor.update(0.02) }
            snap(floor.scene, floor.camera, size, to: directory + "/trade.png")
            while state.phase != .ledger { GameSimulator.step(&state, 0.1) }
            floor.showPodium(state.ledger!.entries); floor.party()
            for _ in 0..<60 { floor.update(0.05) }
            snap(floor.scene, floor.camera, size, to: directory + "/podium.png")
            while state.phase != .landAuction { GameSimulator.step(&state, 0.1) }
            for _ in 0..<60 { GameSimulator.step(&state, 0.05); floor.sync(state, 0.05); floor.update(0.05) }
            snap(floor.scene, floor.camera, size, to: directory + "/land.png")
        }
        if only == "timing" {
            func time(_ name: String, _ work: () -> Void) { let t = Date(); work(); print(String(format: "%-10@ %.2f s", name as NSString, Date().timeIntervalSince(t))) }
            let state = GameState(mode: .tournament, humanRaces: [.hummock], aiDifficulty: .normal, seed: 3)
            var world: World!, exchange: Exchange!
            time("world") { world = World(state: nil) }
            time("exchange") { exchange = Exchange() }
            time("space") { _ = Space() }
            time("cast") { for r in Race.allCases { _ = Aliens.make(r, playerID: 0) } }
            time("populate") { world.populate(state); world.sync(state); exchange.populate(state) }
            time("portraits") { Portraits.prepare(state.players.map { ($0.race, $0.id) }); _ = Portraits.pip() }
            for (i, m) in [Story.Mood.dawn, .golden, .dusk, .aurora].enumerated() { time("mood \(i)") { world.set(mood: m) } }
            time("town 4") { world.grow(to: 4) }
            time("haulers") { for r in Resource.allCases { for p in 0..<4 { _ = Critters.hauler(r, playerID: p) } } }
        }
        if only == "sky" {
            // The same sky from inside, looking north, east, south and west.
            let camera = Light.camera(fov: 44)
            let views = [(Light.day, V3(0, 0.16, -1)), (Light.day, V3(1, 0.3, 0)), (Light.dawn, V3(0, 0.16, -1)), (Light.golden, V3(0, 0.16, -1)), (Light.dusk, V3(0, 0.16, -1)), (Light.aurora, V3(0, 0.25, -1))].map { look, d -> NSImage in
                let scene = SCNScene(); Light.install(look, in: scene, reach: 10, seenBy: camera); scene.rootNode.addChildNode(camera)
                camera.gaze(d); return picture(scene, camera, CGSize(width: 800, height: 500))
            }
            sheet(views, columns: 2, CGSize(width: 800, height: 500), to: directory + "/sky-round.png")
        }
        if only == "motion" {
            // Everybody in motion, one per row: four moments of a walk, two of a run, then the moods.
            let small = CGSize(width: 250, height: 300)
            func row(_ make: () -> Creature) -> [NSImage] {
                let scene = SCNScene(); Light.install(Light.day, in: scene, reach: 5)
                let floor = SCNNode(geometry: SCNCylinder(radius: 30, height: 0.1)); floor.geometry!.firstMaterial = Materials.clay(Paint.ns(0xD9C294)); scene.rootNode.add(floor, at: V3(0, -0.05, 0))
                let camera = Light.camera(fov: 30); scene.rootNode.addChildNode(camera)
                let r = SCNRenderer(device: nil, options: nil); r.scene = scene; r.pointOfView = camera
                let c = make(); scene.rootNode.addChildNode(c.root)
                var clock = 0.1
                func shoot(_ heading: Float) -> NSImage {
                    let p = c.root.simdPosition, h = c.height
                    camera.simdPosition = p + V3(0, h * 0.65, h * 2.35); camera.gaze(p + V3(0, h * 0.48, 0))
                    SCNTransaction.flush(); clock += 0.1
                    return r.snapshot(atTime: clock, with: small, antialiasingMode: .multisampling4X)
                }
                func move(_ seconds: Float, _ speed: Float, _ heading: Float) {
                    for _ in 0..<Int(seconds * 60) { c.root.simdEulerAngles = V3(0, heading, 0); c.root.simdPosition += V3(sin(heading), 0, cos(heading)) * speed / 60; c.update(1 / 60) }
                }
                _ = shoot(0)
                var out: [NSImage] = []
                move(1.5, 1.6, 1.2); for _ in 0..<4 { move(0.22, 1.6, 1.2); out.append(shoot(1.2)) }
                move(1, 7, 1.2); for _ in 0..<2 { move(0.13, 7, 1.2); out.append(shoot(1.2)) }
                move(0.12, 0, 1.2); out.append(shoot(1.2))
                move(2, 0, 0.3); c.mood = .cheer; move(1.1, 0, 0.3); out.append(shoot(0.3))
                c.mood = .sad; move(1.6, 0, 0.3); out.append(shoot(0.3))
                c.mood = .talk; move(1.9, 0, 0.3); out.append(shoot(0.3))
                return out
            }
            var all = Race.allCases.enumerated().flatMap { i, r in row { Aliens.make(r, playerID: i % 4) } }
            all += row { Critters.hauler(.grain, playerID: 1) } + row { Critters.grummle() }
            sheet(Array(all.prefix(50)), columns: 10, small, to: directory + "/motion-a.png")
            sheet(Array(all.dropFirst(50)), columns: 10, small, to: directory + "/motion-b.png")
        }
        if only == "vapour" {
            // Fire, light and smoke, side by side.
            let scene = SCNScene(), camera = Light.camera(fov: 30)
            Light.install(Light.day, in: scene, reach: 8, seenBy: camera)
            let floor = SCNNode(geometry: SCNCylinder(radius: 30, height: 0.1)); floor.geometry!.firstMaterial = Materials.clay(Paint.ns(0x8A7A62)); scene.rootNode.add(floor, at: V3(0, -0.05, 0))
            scene.rootNode.add(Vapour.fire(), at: V3(-4, 0, 0)); scene.rootNode.add(Vapour.glow(0xFF8A3A), at: V3(-1.7, 1, 0)); scene.rootNode.add(Vapour.glow(0xFF8A3A, core: true), at: V3(0.4, 1, 0))
            scene.rootNode.add(Vapour.smoke(0x6B645E, 1), at: V3(2.5, 1, 0)); scene.rootNode.add(Vapour.shaft(0xFFC868, top: 0.6, bottom: 0.9, height: 3), at: V3(4.8, 1.5, 0))
            camera.simdPosition = V3(0, 2.2, 10.5); camera.gaze(V3(0, 1.2, 0)); scene.rootNode.addChildNode(camera)
            snap(scene, camera, CGSize(width: 1500, height: 700), to: directory + "/vapour.png")
        }
        if only == "icon" { icon(directory + "/icon.png") }
        if wanted("audio") {
            for song in Score.allCases {
                let t = Date(), s = song.render()
                let half = s.count / 2
                let seam = abs(s.left[0] - s.left[s.count - 1])
                print(String(format: "%-8@ %5.1fs  peak %.2f  rms %.3f  seam %.3f  made in %.2fs", song.rawValue as NSString, Float(s.count) / Sound.rate, s.peak, s.loudness, seam, Date().timeIntervalSince(t)), half > 0 ? "" : "empty")
                wav(s, directory + "/\(song.rawValue).wav")
            }
            let list: [(String, Effect)] = [("trade1", .trade(1)), ("trade8", .trade(8)), ("claim", .claim), ("install", .install), ("fanfare", .fanfare), ("bad", .bad), ("rocket", .rocket), ("step", .step), ("babble0", .babble(0)), ("babble5", .babble(5))]
            for (name, e) in list { let s = e.render(); print(String(format: "%-8@ %4.2fs  peak %.2f  rms %.3f", name as NSString, Float(s.count) / Sound.rate, s.peak, s.loudness)) }
        }
        if wanted("space") {
            let space = Space()
            let pictures = (0..<3).map { i -> NSImage in space.show(i); for _ in 0..<40 { space.update(0.08) }; return picture(space.scene, space.camera, CGSize(width: 800, height: 500)) }
            sheet(pictures, columns: 2, CGSize(width: 800, height: 500), to: directory + "/space.png")
        }
        if wanted("critters") {
            var pictures = Resource.allCases.enumerated().map { i, r in portrait(Critters.hauler(r, playerID: i), angle: 0.7, size: cell) }
            pictures += [Critters.grummle(), Critters.pip(), Critters.sheldon()].map { portrait($0, angle: 0.35, size: cell) }
            let ship = Creature(); ship.height = 5.6; ship.body.addChildNode(Props.ship())
            pictures.append(portrait(ship, angle: 0.3, size: cell))
            sheet(pictures, columns: 4, cell, to: directory + "/critters.png")
        }
        if wanted("props") {
            func show(_ node: SCNNode, _ height: Float) -> NSImage { let k = Creature(); k.height = height; k.body.addChildNode(node); return portrait(k, angle: 0.35, size: cell) }
            var pictures = Props.House.allCases.map { show(Props.house($0), 3.1) }
            pictures.append(show(Props.fountain(), 1.8))
            pictures += (0..<5).map { show(Props.tree($0), 2.8) }
            let mix = SCNNode()
            for i in 0..<4 { mix.add(Props.tuft(i), at: V3(Float(i) * 0.6 - 0.9, 0, 0.2)); mix.add(Props.crop(Resource.allCases[i], 0), at: V3(Float(i) * 0.7 - 1.05, 0, -0.7)) }
            pictures.append(show(mix, 1.5))
            let goods = SCNNode()
            for (i, r) in Resource.allCases.enumerated() { goods.add(Props.goods(r), at: V3(Float(i % 2) * 0.7 - 0.35, 0.35 + Float(i / 2) * 0.75, 0)) }
            goods.add(Props.coin(), at: V3(0, 0.75, 0.3))
            pictures.append(show(goods, 1.6))
            sheet(pictures, columns: 4, cell, to: directory + "/props.png")
        }
    }
}
