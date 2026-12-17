import SwiftUI
import SceneKit
import simd
import Forge
import GameCore

/// Runs the show: turns key presses into moves, moves the rules engine along,
/// and tells the stages what to act out. `step` can be called by a display
/// link or, in tests, by hand.
final class Game: ObservableObject {

    enum Screen: Equatable { case title, setup, cast, prologue, play }
    enum Overlay: Equatable { case pause, help }
    enum Place { case world, exchange, space }

    struct Prompt: Equatable { var key: String; var title: String; var detail: String; var allowed = true; var second: String?; var secondKey: String? }
    struct Toast: Equatable { var text: String; var good: Bool; var age: Float = 0 }

    // What the screen shows.
    private(set) var state: GameState?
    private(set) var screen: Screen = .title
    var overlay: Overlay?
    private(set) var place: Place = .world
    private(set) var curtain: Float = 1
    private(set) var prompt: Prompt?
    private(set) var toast: Toast?
    private(set) var notice: String?
    @Published private(set) var beat = 0

    // New game.
    var mode: GameMode = .beginner
    var difficulty: AIDifficulty = .easy
    var humans = 1
    private(set) var picks: [Race] = []
    private(set) var browsing = 0

    // Progress within a phase.
    private(set) var line = 0
    private(set) var typed: Float = 0
    private(set) var captionTime: Float = 0
    private(set) var waitingToStart = false
    private(set) var harvestStage = HarvestStage.intro
    /// The good being counted right now, and how much of it there is so far.
    private(set) var wave: (resource: Resource, total: Int)?
    /// The event on stage, and later on the one to mention in the results.
    private(set) var event: GlobalEvent?
    private(set) var hurrying = false
    private(set) var counted: [Int: [Resource: Int]] = [:]
    private(set) var ledgerTime: Float = 0
    private(set) var claimNote: (player: Int, plot: Int)?
    enum HarvestStage { case intro, event, gather, summary }

    let world: World
    let exchange: Exchange
    private lazy var space = Space()
    private let box = Jukebox.shared
    private var controls = Controls()
    private var wantedPlace: Place = .world
    private var enter: (() -> Void)?
    private var lastPhase: Phase?
    private var phaseTime: Float = 0
    private var since: Float = 0
    private var clock: Float = 0
    private var lastPlot = -1
    private var claims = 0
    private var lastSecond = -1
    private var turnOwner: Int?
    private var between: Float = 0
    private var aiGoal: (action: AIBrain.BuildAction, spot: SIMD2<Float>, pause: Float)?
    private var waves: [(resource: Resource, plots: [RulesEngine.PlotYield])] = []
    private var waveTime: Float = 0
    private var units = 0
    private var waveClosed = false
    private var stageTime: Float = 0
    private var eventLength: Float = 0
    private var contractsDone: Set<Int> = []
    private var stepSound: Float = 0
    private var lastFloorKind: TradingFloor.Kind?
    private var lastStage: TradingFloor.Stage?
    private var seed: UInt64?
    private var starsShown = 0
    private var grummleSeen = false
    private var castRow: [Creature] = []
    private var prologueShot = -1

    init(seed: UInt64? = nil) {
        self.seed = seed
        world = World(state: nil)
        exchange = Exchange()
        exchange.onTrade = { [weak self] trade in self?.box.play(.trade(min(12, trade.streak))) }
        showTitle()
        curtain = 0.6
    }

    var scene: SCNScene { switch place { case .world: world.scene; case .exchange: exchange.scene; case .space: space.scene } }
    var camera: SCNNode { switch place { case .world: world.camera; case .exchange: exchange.camera; case .space: space.camera } }

    private func refresh() { since = 0; beat &+= 1 }

    // MARK: - Saved games

    static let saveURL: URL = {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("OutpostVelia", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("autosave.json")
    }()
    /// Off while rehearsing, so tests never touch a real saved game.
    var savesGames = true
    var hasSave: Bool { savesGames && FileManager.default.fileExists(atPath: Self.saveURL.path) }

    func resume() {
        guard let saved = try? GameState.load(from: Self.saveURL) else {
            // Set it aside rather than throw it away: the older version can still read it.
            notice = "That saved game is from an older version of Velia and can't be opened here. It is kept as autosave-old.json."
            let aside = Self.saveURL.deletingLastPathComponent().appendingPathComponent("autosave-old.json")
            if !FileManager.default.fileExists(atPath: aside.path) { try? FileManager.default.moveItem(at: Self.saveURL, to: aside) }
            box.play(.error); refresh(); return
        }
        box.play(.start)
        begin(saved)
    }

    // MARK: - Title and setup

    func showTitle() {
        screen = .title; state = nil; overlay = nil; notice = nil; prompt = nil
        clearCast()
        world.ship.isHidden = false
        world.town(hidden: false)
        world.set(mood: .golden)
        world.hidePrices()
        box.music(.title)
        go(.world) { [self] in world.glide = 2.0; titleCamera(); world.cut() }
        refresh()
    }

    private func titleCamera() {
        let a = sin(clock * 0.07) * 0.55
        world.target = V3(0, 2.3, -3)
        world.eye = V3(sin(a) * 17, 5.4 + sin(clock * 0.11) * 0.7, cos(a) * 15 + 1)
    }

    func newGame() { box.play(.button); notice = nil; screen = .setup; refresh() }
    func backToTitle() { box.play(.button); showTitle() }

    func chooseCast() {
        box.play(.select)
        picks = []; browsing = 0
        screen = .cast
        clearCast()
        go(.world) { [self] in
            world.set(mood: .day)
            castRow = Race.allCases.enumerated().map { i, race in
                let c = Aliens.make(race, playerID: 0)
                let x = Float(i) * 2.35 - 6.9
                c.root.simdPosition = Terrain3D.ground(SIMD2(x, 7.2)) + V3(0, 0.02, 0)
                world.scene.rootNode.addChildNode(c.root)
                return c
            }
            lookAtCast(); world.cut()
        }
        refresh()
    }

    private func clearCast() { castRow.forEach { $0.root.removeFromParentNode() }; castRow = [] }

    private func lookAtCast() {
        guard castRow.indices.contains(browsing) else { return }
        let p = castRow[browsing].root.simdPosition
        world.glide = 5
        world.target = p + V3(0.95, 1.05, 0)
        world.eye = p + V3(0.75, 1.65, 6.2)
    }

    func browse(_ step: Int) {
        guard screen == .cast else { return }
        let n = Race.allCases.count
        repeat { browsing = (browsing + step + n) % n } while picks.contains(Race.allCases[browsing])
        box.play(.babble(browsing), volume: 0.8)
        refresh()
    }

    func pick() {
        guard screen == .cast else { return }
        picks.append(Race.allCases[browsing])
        box.play(.claim)
        if picks.count >= humans { depart(); return }
        browse(1)
    }

    private func depart() {
        let s = seed ?? UInt64.random(in: 1...UInt64.max)
        state = GameState(mode: mode, humanRaces: picks, aiDifficulty: difficulty, seed: s)
        screen = .prologue
        line = 0; captionTime = 0; prologueShot = -1
        box.music(.night)
        refresh()
    }

    private func begin(_ new: GameState) {
        state = new
        humans = new.players.filter { !$0.isAI }.count
        clearCast()
        world.town(hidden: false)
        world.ship.isHidden = false
        world.populate(new); world.sync(new)
        exchange.populate(new)
        screen = .play
        lastPhase = nil; turnOwner = nil; overlay = nil
        contractsDone = []
        Portraits.prepare(new.players.map { ($0.race, $0.id) })
        refresh()
    }

    // MARK: - Moving between stages

    private func go(_ to: Place, _ then: @escaping () -> Void = {}) {
        wantedPlace = to
        enter = then
        if curtain < 0.02 { curtain = 0.02 }
    }
    private var changing: Bool { enter != nil }

    // MARK: - Keys

    func key(down code: UInt16) {
        if code == 53 { escape(); return }
        if code == 46 && screen != .cast { toggleMusic(); return }
        guard let hit = controls.down(code, humans: screen == .play ? humans : 1) else { return }
        press(hit.player, hit.action)
    }
    func key(up code: UInt16) { controls.up(code) }
    func releaseKeys() { controls.release() }

    func toggleMusic() { box.musicVolume = box.musicVolume > 0.01 ? 0 : 0.6; refresh() }
    var musicOn: Bool { box.musicVolume > 0.01 }
    var volumes: (music: Binding<Float>, effects: Binding<Float>) {
        (Binding(get: { self.box.musicVolume }, set: { self.box.musicVolume = $0; self.refresh() }),
         Binding(get: { self.box.effectVolume }, set: { self.box.effectVolume = $0; self.refresh() }))
    }

    func escape() {
        controls.release()
        switch (overlay, screen) {
        case (.some, _): overlay = nil
        case (_, .setup): showTitle()
        case (_, .cast): clearCast(); showTitle(); screen = .setup
        case (_, .prologue): finishPrologue()
        case (_, .play): overlay = .pause
        default: break
        }
        box.play(.button); refresh()
    }

    func press(_ player: Int, _ action: Action) {
        defer { refresh() }
        if overlay != nil { if action == .fire { overlay = nil; box.play(.button) }; return }
        guard !changing else { return }
        switch screen {
        case .title: if action == .fire { newGame() }
        case .setup: if action == .fire { chooseCast() }
        case .cast:
            if action == .left || action == .up { browse(-1) }
            if action == .right || action == .down { browse(1) }
            if action == .fire { pick() }
        case .prologue: if action == .fire { nextCaption() }
        case .play: play(player, action)
        }
    }

    private func play(_ pid: Int, _ action: Action) {
        // A phase only listens once its stage is set.
        guard let s = state, s.phase == lastPhase else { return }
        switch s.phase {
        case .briefing: if action == .fire { advanceBriefing() }
        case .landClaim:
            if action == .fire, pid < humans { if !state!.claimPlot(playerID: pid) { box.play(.error) } }
        case .build: buildPress(pid, action)
        case .harvest: if action == .fire { advanceHarvest() }
        case .market:
            guard let f = s.floor, f.stage == .declare, pid < humans else { return }
            switch action {
            case .left, .down: choose(pid, .buy)
            case .right, .up: choose(pid, .sell)
            case .second: choose(pid, .out)
            case .fire: state!.setReady(playerID: pid); box.play(.select)
            }
        case .ledger: if action == .fire && ledgerTime > 0.8 { advance() }
        case .gameOver: if action == .fire && ledgerTime > 2 { showTitle() }
        case .landAuction: break
        }
    }

    func choose(_ pid: Int, _ role: TradingFloor.Role) {
        guard state?.floor?.ready[pid] == false else { return }
        box.play(state!.declare(playerID: pid, role: role) ? .button : .error)
        refresh()
    }
    func ready(_ pid: Int) { state?.setReady(playerID: pid); box.play(.select); refresh() }

    /// The one big button on ledger, harvest and briefing.
    func advance() {
        guard let s = state, s.phase == lastPhase, !changing else { return }
        switch s.phase {
        case .briefing: advanceBriefing()
        case .harvest: advanceHarvest()
        case .ledger: box.play(.button); ledgerTime = 0; state!.nextRound()
        case .gameOver: showTitle()
        case .build: if waitingToStart { startTurn() }
        default: break
        }
        refresh()
    }

    // MARK: - The clock

    func step(_ dt: Float) {
        clock += dt
        since += dt
        // Change scenery behind a closed curtain.
        if let then = enter {
            curtain = min(1, curtain + dt * 4.5)
            if curtain >= 1 { place = wantedPlace; enter = nil; then(); refresh() }
        } else if curtain > 0 { curtain = max(0, curtain - dt * 3) }
        if toast != nil { toast!.age += dt; if toast!.age > 2.6 { toast = nil } }

        let paused = overlay != nil
        var rush: Float = 0
        if !paused {
            switch screen {
            case .title, .setup: titleCamera()
            case .cast:
                lookAtCast()
                for (i, c) in castRow.enumerated() {
                    c.mood = i == browsing ? .talk : .idle
                    let front: Float = i == browsing ? 9.0 : 7.2
                    var p = c.root.simdPosition
                    p.z = follow(p.z, front, 7, dt)
                    p.y = Terrain3D.height(p.x, p.z) + 0.02
                    c.root.simdPosition = p
                    c.root.opacity = picks.contains(Race.allCases[i]) ? 0.35 : 1
                    c.update(dt)
                }
            case .prologue: if !changing || place == .space { stepPrologue(dt) }
            case .play: if !changing { rush = stepPlay(dt) }
            }
            switch place {
            case .world: world.update(dt)
            case .exchange: exchange.update(dt)
            case .space: space.update(dt)
            }
        }
        box.update(dt, rush: rush, quiet: paused)
        if since > 1 / 18 { refresh() }
    }

    private func say(_ text: String, good: Bool = true) { toast = Toast(text: text, good: good) }

    // MARK: - Prologue

    private func stepPrologue(_ dt: Float) {
        if prologueShot != line { prologueShot = line; stage(line) }
        captionTime += dt
        if line == 4 {
            // Touchdown.
            let t = min(1, captionTime / 3.4), p = Terrain3D.ground(SIMD2(-4, -19))
            let before = world.ship.simdPosition.y
            world.ship.simdPosition = p + V3(0, (1 - smooth(t)) * (1 - t) * 26, 0)
            if t < 1 { if Int(captionTime * 14) % 2 == 0 && t > 0.35 { world.puff(at: p + V3(sin(clock * 9) * 1.6, 0, cos(clock * 7) * 1.6), count: 3, size: 0.5) } }
            else if before > p.y + 0.0001 { world.ship.simdPosition = p; box.play(.thud); world.rumble(1.2); world.puff(at: p, count: 20, size: 0.8) }
            if t >= 1 {
                for (i, c) in world.settlers.enumerated() {
                    let k = simd_clamp((captionTime - 3.7 - Float(i) * 0.35) / 1.4, 0, 1)
                    c.root.isHidden = k <= 0
                    let a = SIMD2<Float>(-4, -17.2), b = SIMD2(-6.6 + Float(i) * 1.9, -13.6 + (i % 2 == 0 ? 0.2 : 0))
                    let q = a + (b - a) * k
                    c.root.simdPosition = Terrain3D.ground(q)
                    c.speed = k > 0 && k < 1 ? 1 : 0
                    if k >= 1 { c.mood = .cheer; c.root.simdEulerAngles.y = 0 } else { c.root.simdEulerAngles.y = atan2(b.x - a.x, b.y - a.y) }
                }
            }
        }
        if captionTime > [8, 10, 5.5, 8, 10][line] { nextCaption() }
    }

    private func stage(_ shot: Int) {
        captionTime = 0
        switch shot {
        case 0: go(.space) { [self] in clearCast(); space.show(0) }
        case 1: go(.world) { [self] in
            world.set(mood: .aurora); world.town(hidden: true); world.ship.isHidden = true
            world.settlers.forEach { $0.root.isHidden = true }
            world.lonelyPip(true)
            world.glide = 0.5; world.target = V3(0.6, 1.1, 2.4); world.eye = V3(3.2, 2.2, 9.5); world.cut(); world.eye = V3(-1.5, 1.8, 7.4) }
        case 2: go(.space) { [self] in world.lonelyPip(false); space.show(1) }
        case 3: go(.space) { [self] in space.show(2); box.play(.rocket, volume: 0.6) }
        default: go(.world) { [self] in
            guard let s = state else { return }
            world.set(mood: .dawn); world.town(hidden: false); world.ship.isHidden = false
            world.populate(s); world.sync(s); world.settlers.forEach { $0.root.isHidden = true }
            world.ship.simdPosition = Terrain3D.ground(SIMD2(-4, -19)) + V3(0, 26, 0)
            world.glide = 0.6; world.target = V3(-3.4, 3.2, -17); world.eye = V3(-0.5, 2.6, -4.5); world.cut(); world.target = V3(-3.6, 0.9, -16); box.play(.rocket) }
        }
        refresh()
    }

    private func nextCaption() {
        guard screen == .prologue else { return }
        if line + 1 < Story.prologue.count { line += 1; captionTime = 0 } else { finishPrologue() }
    }

    func finishPrologue() {
        guard screen == .prologue, let s = state else { return }
        world.lonelyPip(false)
        world.ship.simdPosition = Terrain3D.ground(SIMD2(-4, -19))
        begin(s)
    }

    // MARK: - Play

    private func stepPlay(_ dt: Float) -> Float {
        guard let s = state else { return 0 }
        if s.phase != lastPhase { lastPhase = s.phase; phaseTime = 0; enterPhase(s.phase) ; if changing { return 0 } }
        phaseTime += dt
        var rush: Float = 0
        switch s.phase {
        case .briefing: typed += dt * 46
        case .landClaim: stepClaim(dt)
        case .landAuction, .market: rush = stepFloor(dt)
        case .build: rush = stepBuild(dt)
        case .harvest: stepHarvest(dt)
        case .ledger, .gameOver: stepLedger(dt)
        }
        watchContracts()
        return rush
    }

    private func enterPhase(_ phase: Phase) {
        guard let s = state else { return }
        let chapter = Story.chapter(round: s.round, mode: s.mode)
        world.set(mood: chapter.mood); exchange.set(mood: chapter.mood)
        prompt = nil
        releaseKeys()
        switch phase {
        case .briefing:
            contractsDone = []
            line = 0; typed = 0
            if savesGames { try? s.save(to: Self.saveURL) }
            box.music(chapter.mood == .aurora ? .night : .title)
            go(.world) { [self] in
                world.hidePrices(); world.lead(nil, by: 0); world.hints([:])
                world.sync(s); world.gather(); world.settlers.forEach { $0.root.isHidden = false }
                world.pip.mood = .talk
                world.glide = 1.2; world.target = V3(-0.8, 0.5, 3.2); world.eye = V3(-2.6, 3.6, 12.4); world.cut()
                world.eye = V3(-1.5, 2.8, 10.6)
                box.play(.babble(8))
            }
        case .landClaim:
            claims = 0; lastPlot = -1; claimNote = nil
            world.pip.mood = .idle
            world.overview(); box.play(.start); box.music(.day)
        case .landAuction, .market:
            lastFloorKind = nil; lastStage = nil
            box.music(.market)
            if place != .exchange { go(.exchange) { [self] in world.harvest.clear(); exchange.sync(state!, 1); exchange.cut() } }
        case .build:
            turnOwner = nil; between = 0.2
            box.music(.day)
            if place != .world { go(.world) { [self] in world.sync(state!); world.gather(); world.overview(); world.cut() } } else { world.overview() }
        case .harvest:
            harvestStage = .intro; stageTime = 0; hurrying = false; event = nil; wave = nil
            counted = [:]; toast = nil
            world.harvest.clear()
            world.hidePrices(); world.lead(nil, by: 0); world.hints([:])
            world.settlers.forEach { $0.root.isHidden = false }; world.gather()
            world.overview()
            waves = [Resource.voltite, .grain, .ferrite, .lumite].compactMap { r in
                let plots = (s.lastHarvest?.yields ?? []).filter { $0.resource == r }
                return plots.isEmpty ? nil : (r, plots)
            }
            box.play(.start)
            box.music(.harvest)
        case .ledger:
            ledgerTime = 0
            box.music(.harvest)
            exchange.showPodium(s.ledger?.entries ?? [])
            box.play(.fanfare)
        case .gameOver:
            ledgerTime = 0; starsShown = 0
            if savesGames { try? FileManager.default.removeItem(at: Self.saveURL) }
            box.music(s.ending?.collapsed == true ? .night : .finale)
            let entries = s.ledger?.entries ?? s.ranking().map { ScoreEntry(playerID: $0, name: s.players[$0].name, race: s.players[$0].race, money: s.players[$0].money, plotCount: s.plotsOf($0).count, haulerInvestment: 0, goodsValue: 0, score: s.players[$0].score) }
            let stage = { [self] in
                exchange.showPodium(entries, finale: true)
                if s.ending?.collapsed != true { exchange.party() }
            }
            if place == .exchange { stage() } else { go(.exchange) { [self] in stage(); exchange.cut() } }
        }
        refresh()
    }

    // MARK: Briefing

    var briefingLines: [String] { state.map { Story.chapter(round: $0.round, mode: $0.mode).lines } ?? [] }
    var visibleLine: String { line < briefingLines.count ? String(briefingLines[line].prefix(Int(typed))) : "" }

    private func advanceBriefing() {
        guard line < briefingLines.count else { return }
        if Int(typed) < briefingLines[line].count { typed = 9999; return }
        if line + 1 < briefingLines.count { line += 1; typed = 0; box.play(.babble(8), volume: 0.7) }
        else { state!.beginRound() }
    }

    // MARK: Land grant

    private func stepClaim(_ dt: Float) {
        if phaseTime > 1.3 { state!.tickLandClaim(Double(dt)) }
        guard let s = state else { return }
        world.sync(s)
        guard let lc = s.landClaim else { return }
        if lc.currentPlotID != lastPlot { lastPlot = lc.currentPlotID; if lc.finishTimer == 0 { box.play(.tick, volume: 0.6) } }
        if lc.claimed.count != claims {
            for (pid, plot) in lc.claimed.sorted(by: { $0.key < $1.key }) where world.lastClaim[pid] != plot {
                world.lastClaim[pid] = plot
                let c = world.plotCentre(plot)
                world.stand(pid, at: c + SIMD2(0, 0.9), heading: 0)
                world.settlers[pid].mood = .cheer
                world.puff(at: Terrain3D.ground(c), color: Paint.players[pid], count: 14, size: 0.4)
                box.play(.claim); box.play(.babble(Race.allCases.firstIndex(of: s.players[pid].race)!), volume: 0.5)
                claimNote = (pid, plot)
            }
            claims = lc.claimed.count
        }
    }

    // MARK: Trading floor

    private func stepFloor(_ dt: Float) -> Float {
        var inputs: [Int: FloorInput] = [:]
        for pid in 0..<humans { inputs[pid] = FloorInput(move: controls.ladder(pid), fire: controls.isHeld(pid, .fire)) }
        guard let before = state?.floor else { return 0 }
        if case .land = before.kind, before.kind != lastFloorKind || phaseTime < 2.0 {
            // Give people a moment to read what is being sold.
            if before.kind != lastFloorKind { lastFloorKind = before.kind; phaseTime = 0; box.play(.gong) }
            exchange.sync(state!, dt); return 0
        }
        if before.kind != lastFloorKind { lastFloorKind = before.kind; box.play(.gong) }
        state!.tickFloor(Double(dt), inputs: inputs)
        guard let f = state?.floor else { return 0 }
        if f.stage != lastStage {
            if f.stage == .trading, lastStage == .declare { box.play(.start) }
            if f.stage == .closed, case .land(let plot) = f.kind {
                if let w = f.winner { box.play(.deal); say("\(state!.players[w].name) buys the land"); _ = plot } else { box.play(.sell); say("Nobody wanted it", good: false) }
            }
            lastStage = f.stage
        }
        exchange.sync(state!, dt)
        if f.stage == .trading {
            let sec = Int(f.timer.rounded(.up))
            if sec != lastSecond { lastSecond = sec; if sec <= 5 { box.play(.tick) } }
            return f.timer < 6 ? 1 : 0
        }
        return 0
    }

    // MARK: Building

    private func stepBuild(_ dt: Float) -> Float {
        guard let b = state?.build else { return 0 }
        world.sync(state!)
        guard let turn = b.turn else {
            between -= dt
            if between <= 0 { between = 0.35; prompt = nil; world.lead(nil, by: 0); world.hints([:]); state!.continueBuild() }
            return 0
        }
        let pid = turn.playerID, player = state!.players[pid]
        if turnOwner != pid {
            turnOwner = pid
            aiGoal = nil; grummleSeen = false
            world.settlers.forEach { $0.root.isHidden = false }
            world.gather()
            world.stand(pid, at: SIMD2(0, -0.55), heading: 0)
            world.settlers[pid].mood = .cheer
            waitingToStart = !player.isAI
            if let mail = turn.mailID.flatMap({ EventTable.mail($0) }), !player.isAI { box.play(mail.positive ? .mail : .trouble) }
            refresh()
        }
        world.lead(turn.pendingHauler?.type, by: pid)
        if player.isAI { stepAI(pid, dt); return 0 }
        showPrices(pid)
        if waitingToStart { world.glide = 2.6; world.focus(SIMD2(0, 0.1)); return 0 }

        world.settlers[pid].mood = .idle
        let pace = Float(player.race.walkFactor) * (turn.pendingHauler == nil ? 1 : 0.88)
        if world.walk(pid, controls.direction(pid), dt, pace: pace, sure: player.race.ignoresTerrain) {
            stepSound += dt
            if stepSound > 0.24 { stepSound = 0; box.play(.step) }
        }
        let here = world.place(of: pid)
        world.glide = 4.5
        world.focus(here * 0.97)
        showHints(pid, turn)
        if (world.grummlePosition != nil) != grummleSeen {
            grummleSeen.toggle()
            if grummleSeen { box.play(.grummle); say("A Grummle! Run into it before it digs in again") }
        }
        if let g = world.grummlePosition, simd_distance(g, here) < 1.35 {
            let bounty = state!.grummleBounty(for: pid)
            if state!.catchGrummle(playerID: pid) {
                box.play(.caught); say("Grummle caught! +$\(bounty)")
                world.float("+$\(bounty)", at: Terrain3D.ground(here) + V3(0, 1.8, 0), plate: 0xFFD23F, size: 1.1)
            }
        }
        prompt = offer(pid, here)
        state!.tickBuild(Double(dt))
        let left = Float(turn.timeRemaining)
        let sec = Int(left.rounded(.up))
        if sec != lastSecond { lastSecond = sec; if sec <= 5 && sec > 0 { box.play(.tick) } }
        if state!.build?.turn == nil && state!.phase == .build {
            box.play(.gong); prompt = nil
            say(turn.pendingHauler != nil ? "Time's up! Your hauler wandered off" : "Time's up!", good: false)
        }
        return left < 10 ? 1 : 0
    }

    private func showPrices(_ pid: Int) {
        let here = world.place(of: pid)
        guard state!.build?.turn?.pendingHauler == nil || nearestSpot(here) != nil, max(abs(here.x), abs(here.y)) < 6.2 else { world.hidePrices(); return }
        for r in Resource.allCases where r != .lumite || state!.mode.hasLumite {
            let leading = state!.build?.turn?.pendingHauler
            let cost = leading == nil ? state!.haulerCost(r, playerID: pid) : state!.players[pid].race.equipmentCost(r)
            world.price(r, leading?.type == r ? r.displayName : "\(r.displayName) $\(cost)", affordable: state!.players[pid].money >= cost)
        }
    }

    /// What each of your free plots would yield with the hauler you lead.
    private func showHints(_ pid: Int, _ turn: BuildTurn) {
        guard let type = turn.pendingHauler?.type else { world.hints([:]); return }
        var hints: [Int: (String, UInt32)] = [:]
        for plot in state!.plotsOf(pid) where plot.hauler?.type != type {
            if type == .lumite && !plot.surveyed { hints[plot.id] = ("?", 0x9B3FE0); continue }
            let q = RulesEngine.baseQuality(type, terrain: plot.terrain, lumiteQuality: plot.lumiteQuality)
            hints[plot.id] = (q == 0 ? "nothing here" : ["poor", "good", "great!"][min(2, q - 1)], q == 0 ? 0xB0506A : [0xD98A2B, 0x3FA34D, 0x0E9C82][min(2, q - 1)])
        }
        world.hints(hints)
    }

    /// What Fire (and the second key) would do right here.
    private func offer(_ pid: Int, _ here: SIMD2<Float>) -> Prompt? {
        guard let s = state, let turn = s.build?.turn else { return nil }
        let key = Controls.fireKey(pid), player = s.players[pid]
        if let spot = nearestSpot(here) {
            switch spot.kind {
            case .outfitter(let r):
                guard r != .lumite || s.mode.hasLumite else { return nil }
                if let led = turn.pendingHauler {
                    if led.type == r { return Prompt(key: key, title: "\(r.displayName) hauler ready", detail: "Lead it to one of your plots", allowed: false) }
                    let cost = player.race.equipmentCost(r)
                    return Prompt(key: key, title: "Refit for \(r.displayName)", detail: "$\(cost)", allowed: player.money >= cost)
                }
                let cost = s.haulerCost(r, playerID: pid)
                return Prompt(key: key, title: "Buy a \(r.displayName) hauler", detail: player.money >= cost ? "$\(cost)" : "$\(cost) — you have $\(player.money)", allowed: player.money >= cost)
            case .saloon:
                return Prompt(key: key, title: "Call it a day at the Saloon", detail: "+$\(s.saloonPayout), ends your turn")
            case .corral:
                guard turn.pendingHauler != nil else { return nil }
                return Prompt(key: key, title: "Sell this hauler", detail: "+$\(Rules.haulerResale)")
            }
        }
        guard let plot = plot(at: here), plot.owner == pid else { return nil }
        let survey = s.mode.hasLumite && !plot.surveyed && plot.terrain != .river
        var p = Prompt(key: key, title: "", detail: "", second: survey ? "Survey for Lumite (4 s)" : (plot.forSale ? "Take down the For Sale sign" : "Put up for auction"), secondKey: Controls.secondKey(pid))
        switch (turn.pendingHauler, plot.hauler) {
        case (let led?, nil): p.title = "Put your \(led.type.displayName) hauler to work"; p.detail = verdict(led.type, plot)
        case (let led?, let old?) where led.type == old.type: p.title = "Already a \(old.type.displayName) hauler here"; p.allowed = false
        case (.some, let old?): p.title = "Swap with the \(old.type.displayName) hauler"; p.detail = turn.pendingHauler.map { verdict($0.type, plot) } ?? ""
        case (nil, let old?): p.title = "Pick up the \(old.type.displayName) hauler"; p.detail = "To move, refit or sell it"
        default: p.title = "Empty \(plot.terrain.displayName)"; p.detail = "Bring a hauler from Haven"; p.allowed = false
        }
        return p
    }

    private func verdict(_ r: Resource, _ plot: Plot) -> String {
        if r == .lumite && !plot.surveyed { return "Never surveyed here: a gamble" }
        let q = RulesEngine.baseQuality(r, terrain: plot.terrain, lumiteQuality: plot.lumiteQuality)
        return "\(plot.terrain.displayName): \(["nothing to find", "poor", "good", "great!"][min(3, q)])"
    }

    private func nearestSpot(_ p: SIMD2<Float>) -> World.Spot? {
        world.spots.filter { simd_distance($0.door, p) < ($0.kind == .corral ? 1.35 : 1.05) }.min { simd_distance($0.door, p) < simd_distance($1.door, p) }
    }
    private func plot(at p: SIMD2<Float>) -> Plot? {
        guard let c = Terrain3D.cell(p) else { return nil }
        return state?.plots.first { $0.row == c.row && $0.col == c.col }
    }

    private func startTurn() { waitingToStart = false; lastSecond = -1; box.play(.start); controls.release() }

    private func buildPress(_ who: Int, _ action: Action) {
        guard let s = state, let turn = s.build?.turn else { return }
        let pid = turn.playerID
        if s.players[pid].isAI {
            if action == .fire { // skip ahead
                AIBrain.runBuildTurn(&state!); aiGoal = nil; box.play(.button); between = 0.2
            }
            return
        }
        if waitingToStart { if action == .fire { startTurn() }; return }
        guard who == pid else { return }
        let here = world.place(of: pid), g = Terrain3D.ground(here)
        if action == .second {
            guard let p = plot(at: here), p.owner == pid, nearestSpot(here) == nil else { return }
            if s.mode.hasLumite && !p.surveyed && p.terrain != .river {
                state!.build!.turn!.timeRemaining -= 4
                state!.survey(playerID: pid, plotID: p.id)
                box.play(p.lumiteQuality > 0 ? .good : .stalled)
                say(p.lumiteQuality == 0 ? "No Lumite in this plot" : ["A trace of Lumite", "A good vein of Lumite!", "Jackpot! Rich Lumite!"][min(2, p.lumiteQuality - 1)], good: p.lumiteQuality > 0)
            } else if state!.toggleForSale(playerID: pid, plotID: p.id) {
                box.play(.select); say(p.forSale ? "Off the market" : "This plot goes to auction next round")
            }
            return
        }
        guard action == .fire else { return }
        if let spot = nearestSpot(here) {
            switch spot.kind {
            case .outfitter(let r):
                let before = state!.players[pid].money
                if state!.buyHauler(playerID: pid, type: r) {
                    box.play(.buy); world.float("-$\(before - state!.players[pid].money)", at: g + V3(0, 1.7, 0), ink: 0xFFFFFF, plate: 0xD6455D)
                } else { box.play(.error) }
            case .saloon:
                let pay = s.saloonPayout
                if state!.enterSaloon(playerID: pid) {
                    box.play(.good); say("\(s.players[pid].name) earns $\(pay) at the Saloon")
                    world.settlers[pid].root.isHidden = true; prompt = nil; between = 0.9
                }
            case .corral:
                if state!.sellHauler(playerID: pid) { box.play(.sell); world.float("+$\(Rules.haulerResale)", at: g + V3(0, 1.7, 0)) } else { box.play(.error) }
            }
            return
        }
        guard let p = plot(at: here), p.owner == pid else { box.play(.error); return }
        if turn.pendingHauler != nil {
            if state!.installHauler(playerID: pid, plotID: p.id) {
                box.play(.install); world.puff(at: Terrain3D.ground(world.plotCentre(p.id)), color: Paint.players[pid], count: 12, size: 0.35)
            } else { box.play(.error) }
        } else if state!.pickupHauler(playerID: pid, plotID: p.id) { box.play(.pickup) } else { box.play(.error) }
    }

    /// Computer settlers walk their errands too, only a lot faster.
    private func stepAI(_ pid: Int, _ dt: Float) {
        world.hidePrices(); world.hints([:])
        world.overview(); prompt = nil
        world.settlers[pid].mood = .idle
        if aiGoal == nil {
            let action = AIBrain.nextBuildAction(state!)
            let spot: SIMD2<Float> = switch action {
            case .survey(let id), .install(let id): world.plotCentre(id) + SIMD2(0, 0.9)
            case .buy(let r): world.spots.first { $0.kind == .outfitter(r) }!.door
            case .saloon: world.spots.first { $0.kind == .saloon }!.door
            }
            aiGoal = (action, spot, 0.16)
        }
        guard var goal = aiGoal else { return }
        let here = world.place(of: pid), gap = goal.spot - here
        if simd_length(gap) > 0.45 && goal.pause > -4 {
            // A wide berth around the fountain and the shops.
            _ = world.walk(pid, gap, dt, pace: 2.5, sure: true)
            goal.pause -= dt * 0.5 // never get stuck behind a house for long
            if goal.pause < -2.2 { world.stand(pid, at: goal.spot) }
            aiGoal = goal
            return
        }
        world.settlers[pid].speed = 0
        goal.pause = min(goal.pause, 0.16) - dt
        aiGoal = goal
        guard goal.pause <= 0 else { return }
        if !AIBrain.perform(goal.action, on: &state!) { state!.endBuildTurn() }
        let g = Terrain3D.ground(here)
        switch goal.action {
        case .buy: box.play(.buy, volume: 0.5)
        case .install: box.play(.install, volume: 0.5); world.puff(at: g, color: Paint.players[pid])
        case .survey: box.play(.pop, volume: 0.5)
        case .saloon: world.settlers[pid].root.isHidden = true; between = 0.25
        }
        aiGoal = nil
    }

    // MARK: Harvest

    /// Intro, then what the planet does, then one good at a time, then what
    /// the raiders do, then the results. A key press hurries the show along;
    /// only the results wait for the player.
    private func stepHarvest(_ dt: Float) {
        let dt = dt * (hurrying && harvestStage != .summary ? 3.5 : 1)
        stageTime += dt
        world.harvest.update(dt)
        switch harvestStage {
        case .intro: if stageTime > 1.7 { leaveIntro() }
        case .event: if stageTime > eventLength { leaveEvent() }
        case .gather: stepGather(dt)
        case .summary: break
        }
    }

    private func leaveIntro() {
        if let e = state!.lastHarvest?.globalEvent, !e.followsHarvest { perform(e) } else { startGather() }
    }

    private func perform(_ e: GlobalEvent) {
        harvestStage = .event; stageTime = 0; event = e; wave = nil
        eventLength = world.harvest.perform(e, state!.lastHarvest!, state!) { [weak self] in self?.box.play($0) }
        refresh()
    }

    private func leaveEvent() {
        world.harvest.finish()
        world.sync(state!)
        world.overview(); world.glide = 3
        if event?.followsHarvest == true { showResults() } else { startGather() }
    }

    private func startGather() {
        world.sync(state!)
        harvestStage = .gather; stageTime = 0; waveTime = 0; units = 0; waveClosed = false
        wave = waves.first.map { ($0.resource, 0) }
        refresh()
    }

    private func stepGather(_ dt: Float) {
        guard let (resource, plots) = waves.first else { afterGather(); return }
        let lead: Float = 0.6, beat: Float = 0.24
        if waveTime == 0 {
            wave = (resource, 0)
            for y in plots where y.stalled { world.harvest.stall(y.plotID) }
            if plots.contains(where: \.stalled) { box.play(.stalled) }
            refresh()
        }
        waveTime += dt
        let most = plots.map(\.amount).max() ?? 0
        while units < most && waveTime > lead + Float(units) * beat {
            for y in plots where y.amount > units {
                world.harvest.drop(y.plotID, resource, units)
                counted[state!.plots[y.plotID].owner ?? 0, default: [:]][resource, default: 0] += 1
                wave!.total += 1
            }
            box.play(.harvest(units), volume: 0.9)
            units += 1
            refresh()
        }
        let end = lead + Float(most) * beat + 0.25
        if !waveClosed && waveTime > end {
            waveClosed = true
            for y in plots { world.harvest.close(y) }
            let change = plots.reduce(0) { $0 + $1.amount - ($1.normal ?? $1.amount) }
            if change != 0 { box.play(change > 0 ? .good : .lost, volume: 0.7) }
        }
        if waveTime > end + 1.1 {
            waves.removeFirst(); waveTime = 0; units = 0; waveClosed = false
            if waves.isEmpty { afterGather() }
        }
    }

    private func afterGather() {
        wave = nil
        if let e = state!.lastHarvest?.globalEvent, e.followsHarvest { perform(e) } else { showResults() }
    }

    private func showResults() {
        harvestStage = .summary; stageTime = 0; hurrying = false; wave = nil
        event = state!.lastHarvest?.globalEvent
        box.play(.contract, volume: 0.6)
        refresh()
    }

    private func advanceHarvest() {
        guard harvestStage == .summary else {
            // A tap left over from the last turn should not hurry anything.
            if phaseTime > 1, !hurrying { hurrying = true; box.play(.button) }
            return
        }
        guard stageTime > 0.6 else { return }
        box.play(.button); state!.startMarketPhase()
    }

    /// What the event did, once everybody has seen it happen.
    var eventOutcome: String? {
        guard let s = state, let report = s.lastHarvest, harvestStage == .summary || world.harvest.revealed else { return nil }
        return EventTable.outcome(report, state: s)
    }
    /// Goods that raiders have taken from a settler by now.
    func stolen(_ id: Int) -> [Resource: Int] {
        guard event == .raiderShip, eventOutcome != nil else { return [:] }
        return state?.lastHarvest?.perPlayer.first { $0.playerID == id }?.stolen ?? [:]
    }

    // MARK: Ledger and finale

    private func stepLedger(_ dt: Float) {
        ledgerTime += dt
        guard state?.phase == .gameOver, let ending = state?.ending else { return }
        let due = min(ending.stars, max(0, Int((ledgerTime - 1.6) / 0.55)))
        if due > starsShown { starsShown = due; box.play(.star(due - 1)); refresh() }
    }
    var stars: Int { starsShown }
    /// Zero until the new phase has been staged.
    var phaseSeconds: Float { state?.phase == lastPhase ? phaseTime : 0 }

    /// A jingle the moment a contract is fulfilled.
    private func watchContracts() {
        guard let s = state, s.phase != .harvest || harvestStage == .summary else { return }
        for pid in 0..<humans where s.players[pid].contract?.done == true && !contractsDone.contains(pid) {
            contractsDone.insert(pid)
            box.play(.contract)
            say("Contract complete! +$\(s.players[pid].contract!.reward)")
        }
    }

    // MARK: - Rehearsal (headless)

    /// Skips the opening and starts a game at once.
    func rehearse(mode: GameMode, races: [Race], seed: UInt64) {
        savesGames = false
        self.mode = mode; humans = races.count
        begin(GameState(mode: mode, humanRaces: races, aiDifficulty: .normal, seed: seed))
    }
    /// Opens the curtain on the harvest of a given game, seen from just before it.
    func rehearse(harvest after: GameState, before: GameState) {
        savesGames = false
        mode = before.mode; humans = before.players.filter { !$0.isAI }.count
        begin(before); world.sync(before); state = after; lastPhase = nil
    }
    var controlsForTest: Controls { get { controls } set { controls = newValue } }
}
