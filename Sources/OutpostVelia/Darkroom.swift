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
        let scene = SCNScene()
        Light.install(Light.day, in: scene, reach: 7)
        for (race, player, p, size) in [(Race.hummock, 0, V3(0, 0, 0.6), Float(1)), (.lumoth, 2, V3(-1.25, 0.55, -0.9), 0.95), (.octari, 3, V3(1.3, 0.45, -0.9), 0.95)] {
            let c = Aliens.make(race, playerID: player)
            for _ in 0..<12 { c.update(0.04) }
            c.mood = .cheer; c.update(0.04)
            c.root.simdScale = V3(repeating: size); c.root.simdEulerAngles = V3(0, -p.x * 0.18, 0)
            scene.rootNode.add(c.root, at: p)
        }
        let camera = Light.camera(fov: 24)
        camera.simdPosition = V3(0, 1.75, 8.6); camera.gaze(V3(0, 1.22, 0))
        scene.rootNode.addChildNode(camera)
        scene.background.contents = Canvas.image(512, 512) { c, s in Canvas.gradient(c, [(0, Paint.ns(0x2E9BEA)), (0.55, Paint.ns(0x8FDCF8)), (1, Paint.ns(0xFFE9A8))], from: .zero, to: CGPoint(x: 0, y: s.height)) }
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
        floor.geometry!.firstMaterial = Materials.clay(Paint.ns(0xCDE8B5))
        scene.rootNode.add(floor, at: V3(0, -0.05, 0))
        for _ in 0..<20 { creature.update(0.05) }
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
            pictures.append(show({ let n = SCNNode(); n.add(Props.cloud(0), at: V3(0, 1.5, 0)); return n }(), 3))
            sheet(pictures, columns: 4, cell, to: directory + "/props.png")
        }
    }
}
