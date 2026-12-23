import AppKit
import SwiftUI
import SceneKit
import simd
import Forge
import GameCore

/// Plays the real game without a window: a robot presses the real keys, and
/// pictures are taken along the way, interface included.
@MainActor
final class Rehearsal {
    let game: Game
    let directory: String
    let humans: Int
    var photos = true
    private var taken: Set<String> = []
    private(set) var time: Float = 0
    private var stuck: Float = 0
    private var lastSpot = SIMD2<Float>(0, 0)
    private(set) var stuckTotal: Float = 0
    private var pressed: Set<UInt16> = []
    private var cool: [Int: Float] = [:]
    private(set) var trouble: [String] = []
    private var detour: (SIMD2<Float>, Float)?
    private var sampledRound: [Int: Int] = [:]
    private(set) var surveys = 0
    private var lost = false
    private static let codes: [[Action: UInt16]] = [
        [.up: 13, .down: 1, .left: 0, .right: 2, .fire: 49, .second: 14], [.up: 126, .down: 125, .left: 123, .right: 124, .fire: 36, .second: 47],
        [.up: 17, .down: 5, .left: 3, .right: 4, .fire: 16, .second: 32], [.up: 34, .down: 40, .left: 38, .right: 37, .fire: 31, .second: 35]]

    init(_ game: Game, humans: Int, directory: String) { self.game = game; self.humans = humans; self.directory = directory }

    func photo(_ name: String) {
        guard photos, taken.insert(name).inserted else { return }
        Darkroom.write(picture(CGSize(width: 1440, height: 900)), directory + "/\(name).png")
    }
    private func picture(_ small: CGSize) -> NSImage {
        let size = CGSize(width: 1440, height: 900)
        let back = Darkroom.picture(game.scene, game.camera, size)
        Arrive.instantly = true
        let renderer = ImageRenderer(content: HUD(game: game).frame(width: size.width, height: size.height))
        let front = renderer.nsImage
        return Canvas.image(Int(small.width), Int(small.height), flipped: false) { _, s in
            back.draw(in: CGRect(origin: .zero, size: s)); front?.draw(in: CGRect(origin: .zero, size: s))
        }
    }

    /// The length of one frame. Many Macs draw 120 a second: play at that pace too.
    var frame: Float = 1 / 60
    func run(_ seconds: Float) { var t: Float = 0; while t < seconds { step(); t += frame } }
    private func step() {
        game.step(frame); time += frame
        for k in cool.keys { cool[k]! -= frame }
        watchTrades()
        look -= frame
        if look <= 0 { look = 0.25; lookForTangles() }
    }

    // MARK: Nobody should stand inside anything

    private var look: Float = 0
    private var shapes: [ObjectIdentifier: [V3]] = [:]
    /// Seconds that somebody spent inside an object, by who, what and when.
    private(set) var tangles: [String: Float] = [:]

    private func shape(_ g: SCNGeometry) -> [V3] {
        if let known = shapes[ObjectIdentifier(g)] { return known }
        var out: [V3] = []
        if let s = g.sources(for: .vertex).first, s.usesFloatComponents, s.bytesPerComponent == 4 {
            s.data.withUnsafeBytes { raw in
                for i in 0..<s.vectorCount {
                    let at = s.dataOffset + i * s.dataStride
                    out.append(V3(raw.loadUnaligned(fromByteOffset: at, as: Float.self), raw.loadUnaligned(fromByteOffset: at + 4, as: Float.self), raw.loadUnaligned(fromByteOffset: at + 8, as: Float.self)))
                }
            }
        }
        shapes[ObjectIdentifier(g)] = out
        return out
    }

    private func lookForTangles() {
        guard game.place != .space, game.curtain < 0.5, let s = game.state, game.screen == .play, game.film == nil else { return }
        let world = game.world, here = game.place == .world, folk = (here ? world.folk : game.exchange.folk).map(\.root)
        // Arms and legs may brush past things; the trunk may not.
        let cast = (here ? world.settlers : game.exchange.settlers).enumerated().filter { !$0.element.root.isHidden }
        var people: [(String, V3, Float)] = cast.map { i, c in
            let box = c.root.boundingBox, wide = min(Float(box.max.x - box.min.x), Float(box.max.z - box.min.z)) * c.root.simdScale.x * 0.4
            return (s.players[i].race.rawValue + (c.speed > 0 ? " walking" : " standing"), c.root.simdWorldPosition, max(0.2, min(0.45, wide)))
        }
        if here { people.append(("PIP", world.pip.root.simdWorldPosition, 0.3)) }
        func visit(_ n: SCNNode) {
            if n.isHidden || folk.contains(where: { $0 === n }) { return }
            if let g = n.geometry, let name = n.name {
                let ball = n.boundingSphere, centre = n.simdConvertPosition(V3(Float(ball.center.x), Float(ball.center.y), Float(ball.center.z)), to: nil)
                let reach = Float(ball.radius) * n.simdWorldTransform.columns.1.y.magnitude + 0.3
                for (who, p, wide) in people where simd_distance(SIMD2(centre.x, centre.z), SIMD2(p.x, p.z)) < reach + wide {
                    let m = n.simdWorldTransform
                    if shape(g).contains(where: { v in
                        let q = m * SIMD4(v, 1)
                        return q.y > p.y + 0.06 && q.y < p.y + 1.1 && simd_distance(SIMD2(q.x, q.z), SIMD2(p.x, p.z)) < (who.hasSuffix("walking") ? 0.2 : wide)
                    }) { tangles["\(s.phase): \(who) in \(name)", default: 0] += 0.25 }
                }
            }
            n.childNodes.forEach(visit)
        }
        visit(game.scene.rootNode)
        // Between rounds everybody should be in full view.
        if s.phase == .briefing {
            for (who, p, _) in people {
                for hit in game.scene.rootNode.hitTestWithSegment(from: game.camera.worldPosition, to: SCNVector3(p.x, p.y + 0.8, p.z), options: [SCNHitTestOption.searchMode.rawValue: SCNHitTestSearchMode.all.rawValue]) {
                    var n: SCNNode? = hit.node
                    while let at = n, !folk.contains(where: { $0 === at }) { n = at.parent }
                    if n == nil, let name = hit.node.name { tangles["\(s.phase): \(who) hidden behind \(name)", default: 0] += 0.25; break }
                }
            }
        }
        for (i, a) in people.enumerated() { for b in people[(i + 1)...] where simd_distance(a.1, b.1) < (a.2 + b.2) * 0.9 { tangles["\(s.phase): \(a.0) in \(b.0)", default: 0] += 0.25 } }
    }

    private var anchor: (time: Float, spot: SIMD2<Float>, goal: SIMD2<Float>) = (0, .zero, .zero)
    /// Where the robot kept walking without getting anywhere.
    private(set) var snags: [String: Float] = [:]
    private var lastTrade: (Int, Int)?
    /// Units sold, by who to whom, and how often land came under the hammer.
    private(set) var sales: [String: Int] = [:], lots = 0
    private var lot: TradingFloor.Kind?
    private func watchTrades() {
        guard let s = game.state, let f = s.floor else { lot = nil; return }
        if case .land = f.kind, f.kind != lot { lots += 1 }
        lot = f.kind
        guard let t = f.lastTrade, lastTrade?.0 != t.serial || lastTrade?.1 != s.marketQueue.count else { return }
        lastTrade = (t.serial, s.marketQueue.count)
        func who(_ id: Int?) -> String { id.map { s.players[$0].isAI ? "computer" : "robot" } ?? "Depot" }
        sales["\(who(t.seller)) to \(who(t.buyer))", default: 0] += 1
    }

    func report() {
        print("  sold: " + sales.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ") + "; \(lots) plots auctioned")
        for (what, seconds) in snags.sorted(by: { $0.key < $1.key }) { print(String(format: "  stuck %.1f s  ", seconds) + what) }
        for (what, seconds) in tangles.sorted(by: { $0.value > $1.value }) { print(String(format: "  %.1f s  ", seconds) + what) }
        if tangles.isEmpty { print("  nobody stood inside anything") }
    }

    /// Presses Continue on the title and takes a picture of every step of the way.
    func resuming() {
        let size = CGSize(width: 720, height: 450)
        run(2.5)
        var pictures = [picture(size)]
        game.resume()
        for wait in [0, 2, 4, 4, 4, 4, 4, 4, 4, 4, 6, 10, 30, 60] { for _ in 0..<wait { step() }; pictures.append(picture(size)) }
        Darkroom.sheet(pictures, columns: 3, size, to: directory + "/continue.png")
        photo("briefing")
        _ = play(until: { $0.phase != .briefing }, limit: 60)
        run(2); photo("after-briefing")
        _ = play(until: { s in s.build?.turn.map { !s.players[$0.playerID].isAI } ?? false }, limit: 200)
        run(1.5); photo("turn")
    }

    private func hold(_ wanted: Set<UInt16>) {
        for k in pressed.subtracting(wanted) { game.key(up: k) }
        for k in wanted.subtracting(pressed) { game.key(down: k) }
        pressed = wanted
    }
    private func tap(_ player: Int, _ a: Action, rest: Float = 0.35) {
        guard (cool[player] ?? 0) <= 0 else { return }
        cool[player] = rest
        let k = Self.codes[player][a]!
        game.key(down: k); game.key(up: k); pressed.remove(k)
    }

    /// Title to land grant, the way a new player would go.
    func opening() {
        run(2.5); photo("01-title"); game.overlay = .help; photo("12-help"); game.overlay = .pause; photo("12-pause"); game.overlay = nil
        tap(0, .fire); run(1); photo("02-setup")
        tap(0, .fire); run(2.2); photo("03-cast")
        game.browse(1); run(1.2); photo("03-cast-b"); game.browse(1); game.browse(1); run(1.2); photo("03-cast-c")
        tap(0, .fire); run(2.5)
        for i in 0..<5 {
            while game.line == i && game.screen == .prologue { step()
                if game.captionTime > (i == 4 ? 6.5 : 3.5) { photo("04-story-\(i + 1)") }
                if game.captionTime > (i == 4 ? 7.5 : 4) { break } }
            if i == 4 { tap(0, .fire); run(1.5) } else { tap(0, .fire); run(0.8) }
        }
    }

    /// Until the game is over, or `limit` seconds of game time.
    func play(until done: (GameState) -> Bool = { $0.phase == .gameOver }, limit: Float = 6000) -> Bool {
        let begin = time
        while let s = game.state, !done(s) {
            if time - begin > limit { trouble.append("gave up in round \(s.round), \(s.phase)"); return false }
            think(s); step()
        }
        return true
    }

    private func think(_ s: GameState) {
        guard game.phaseSeconds > 0 else { hold([]); return }
        switch s.phase {
        case .briefing:
            if let f = game.film {
                hold([])
                if !photos { tap(0, .fire) } else if f.time > f.length * 0.7 { photo("05-film-\(f.scene)") }
                return
            }
            if game.visibleLine.count > 60, game.curtain < 0.05 { photo("05-briefing-\(s.round)") }
            hold([]); tap(0, .fire, rest: photos ? 1.2 : 0.4)
        case .landClaim:
            guard let lc = s.landClaim else { return }
            if lc.cursorIndex > 8 { photo("06-claim") }
            if lc.claimed.count == 4 { photo("06-claim-done") }
            for p in 0..<humans where lc.claimed[p] == nil && lc.cursorIndex > 10 + p * 5 { tap(p, .fire) }
        case .build: build(s)
        case .harvest:
            hold([])
            let round = s.round > 6 ? "-late" : ""
            switch game.harvestStage {
            case .intro: if game.phaseSeconds > 1 { photo("08-a-intro\(round)") }
            case .approach: if game.phaseSeconds > 3 { photo("08-b-approach-\(game.event!)") }
            case .event: if let e = game.event, game.eventOutcome != nil { photo("08-b-\(e)") }
            case .gather: if let w = game.wave, w.total > 4 { photo("08-c-\(w.resource)\(round)") }
            case .summary: if game.phaseSeconds > 1 { photo("08-d-results\(round)"); if game.event != nil { photo("08-d-results-\(game.event!)") }; tap(0, .fire, rest: 1.5) }
            }
        case .landAuction, .market: floor(s)
        case .ledger: hold([]); if game.ledgerTime > 2 { photo("10-ledger"); if s.round > 3 { photo("10-ledger-late") } }; if game.ledgerTime > 2.2 { tap(0, .fire, rest: 1) }
        case .gameOver: break
        }
    }

    /// The ship leaves; a strip of pictures of how.
    func farewell() {
        let size = CGSize(width: 960, height: 600)
        run(0.6)
        var pictures: [NSImage] = [], next: Float = 0.8
        let start = time
        while game.departure != nil && time - start < 60 {
            step()
            if photos, let t = game.departure, t > next, pictures.count < 15 { next += 1.45; pictures.append(picture(size)) }
        }
        print("  departure: \(String(format: "%.1f", time - start)) s")
        if photos { Darkroom.sheet(pictures, columns: 3, size, to: directory + "/12-departure.png") }
    }

    /// Every film between the rounds, as a strip of pictures.
    func films(only: String?) {
        let size = CGSize(width: 960, height: 600)
        var s = GameState(mode: .standard, humanRaces: [], aiDifficulty: .normal, seed: 3)
        while !(s.round == 6 && s.phase == .ledger) { GameSimulator.step(&s, 0.1) }
        s.nextRound()
        for scene in Story.Scene.allCases where only == nil || scene.rawValue == only {
            game.rehearse(film: scene, in: s)
            var pictures: [NSImage] = [], over = false, next: Float = 0.6
            game.show(scene) { over = true }
            while !over {
                step()
                if let f = game.film, f.time > next, pictures.count < 9 { next += f.length / 9; pictures.append(picture(size)) }
            }
            Darkroom.sheet(pictures, columns: 3, size, to: directory + "/film-\(scene).png")
            print("\(scene) filmed")
        }
    }

    /// Signs the list of high scores, the way a player would.
    func signScores() {
        var left: Float = 8
        while !game.asksName && left > 0 { step(); left -= frame }
        guard game.asksName else { trouble.append("nobody was asked for a name"); return }
        while game.asksName && left > -20 {
            for _ in 0..<HighScores.longestName { game.key(down: 51); game.key(up: 51) }
            for (code, c) in [(UInt16(46), "M"), (0, "a"), (15, "r"), (4, "k"), (47, "."), (51, "")] { game.key(down: code, characters: c); game.key(up: code); run(0.05) }
            photo("11-name"); game.key(down: 36, characters: "\r"); game.key(up: 36); run(0.1); left -= 1
        }
        photo("11-scores")
        if game.scores.entries.first(where: { game.fresh.contains($0.id) })?.name != "Mark" { trouble.append("the name was not kept") }
    }

    /// Every disaster in turn, photographed as it unfolds.
    func disasters(mode: GameMode, only: String?) {
        let size = CGSize(width: 960, height: 600)
        for event in GlobalEvent.allCases where only == nil || event.rawValue == only {
            guard let (before, after) = Self.harvest(with: event, mode: mode) else { trouble.append("no \(event)"); continue }
            game.rehearse(harvest: after, before: before)
            var pictures: [NSImage] = [], began: Float = 0, seen = false
            let start = time
            while time - start < 60 {
                step()
                if game.harvestStage == .approach, game.place == .space, pictures.isEmpty, game.curtain < 0.02 { run(2.2); pictures.append(picture(size)) }
                if game.harvestStage == .event {
                    if !seen { seen = true; began = time }
                    if time - began > 0.55 + Float(pictures.count) * 0.85 && pictures.count < 9 { pictures.append(picture(size)) }
                } else if seen && game.harvestStage == .gather && pictures.count < 12 && game.wave!.total > 3 { pictures.append(picture(size)); run(0.9) }
                if game.harvestStage == .summary { run(1); pictures.append(picture(size)); break }
            }
            print("\(event): \(String(format: "%.1f", time - start)) s in all; \(game.eventOutcome ?? "-")")
            Darkroom.sheet(pictures, columns: 3, size, to: directory + "/\(event).png")
        }
    }

    /// Looks for a game where this event happens in round 4 or later.
    static func harvest(with event: GlobalEvent, mode: GameMode) -> (GameState, GameState)? {
        for seed in UInt64(1)...40 {
            var s = GameState(mode: mode, humanRaces: [], aiDifficulty: .normal, seed: seed)
            while !(s.round >= min(5, s.totalRounds - 1) && s.phase == .build) && s.phase != .gameOver { GameSimulator.step(&s, 0.1) }
            while s.phase == .build && !(s.build?.turn == nil && s.build!.turnIndex >= s.build!.turnOrder.count) { GameSimulator.step(&s, 0.1) }
            guard s.phase == .build else { continue }
            for luck in UInt64(1)...60 {
                var t = s; t.rng = RNG(seed: luck); t.continueBuild()
                if t.phase == .harvest, t.lastHarvest?.globalEvent == event, ![.meteorImpact, .gammaBurst, .strays].contains(event) || t.lastHarvest?.struckPlot != nil { return (s, t) }
            }
        }
        return nil
    }

    private func floor(_ s: GameState) {
        guard let f = s.floor else { hold([]); return }
        let name = f.resource.map { "\($0)" } ?? "land"
        if f.stage == .declare {
            hold([])
            for p in 0..<humans where !f.ready[p] {
                let have = s.players[p].amount(f.resource!), need = f.need[p]
                let role: TradingFloor.Role = have < need ? .buy : have > need ? .sell : .out
                if f.roles[p] != role && f.timerTotal - f.timer < 4 { tap(p, role == .buy ? .left : role == .sell ? .right : .second, rest: 0.5) }
                else if f.timerTotal - f.timer > 1.2 { photo("09-\(name)-declare"); tap(p, .fire) }
            }
            return
        }
        guard f.stage == .trading else { if f.tradeCount > 0 || f.winner != nil { photo("09-\(name)-closed") }; hold([]); return }
        if f.tradeCount > 2 || (f.resource == nil && f.timer < f.timerTotal * 0.5) { photo("09-\(name)-trade") }
        var keys: Set<UInt16> = []
        for p in 0..<humans {
            let have = f.resource.map { s.players[p].amount($0) } ?? 0, need = f.need[p]
            if f.resource == nil { if s.players[p].money > 700 && f.price[p] < 500 { keys.insert(Self.codes[p][.right]!) } ; continue }
            if f.roles[p] == .buy && have < need && s.players[p].money > 60 { keys.insert(Self.codes[p][.right]!) }
            else if f.roles[p] == .buy { keys.insert(Self.codes[p][.left]!) }
            if f.roles[p] == .sell && have > need { keys.insert(Self.codes[p][.left]!) }
            else if f.roles[p] == .sell { keys.insert(Self.codes[p][.right]!) }
        }
        hold(keys)
    }

    private func build(_ s: GameState) {
        guard let t = s.build?.turn else { hold([]); return }
        let p = t.playerID
        if s.players[p].isAI { hold([]); if game.phaseSeconds > 3 { photo("07-ai") }; if game.world.grummlePosition != nil { photo("07-ai-grummle") }; return }
        if game.waitingToStart { hold([]); if photos, game.curtain > 0.05 { return }; photo(t.mailID == nil ? "07-ready" : "07-ready-mail"); tap(humans > 1 ? p : 0, .fire, rest: 1); return }
        let here = game.world.place(of: p)
        var action = AIBrain.nextBuildAction(s)
        // Time to spare? Have a look at land that is nobody's yet, once a turn.
        if sampledRound[p] != s.round, action == .saloon, t.pendingHauler == nil, t.timeRemaining > 16,
           let plot = s.plots.filter({ $0.owner == nil && s.canSurvey(playerID: p, plotID: $0.id) })
               .min(by: { simd_distance(game.world.plotCentre($0.id), here) < simd_distance(game.world.plotCentre($1.id), here) }) { action = .survey(plot.id) }
        var goal: SIMD2<Float>, reach: Float = 0.75
        switch action {
        case .buy(let r): goal = game.world.spots.first { $0.kind == .outfitter(r) }!.door
        case .install(let id), .survey(let id): goal = game.world.plotCentre(id); reach = 1.4
        case .saloon: goal = game.world.spots.first { $0.kind == .saloon }!.door
        }
        if t.pendingHauler != nil && simd_length(here) > 6 { photo("07-lead") }
        // Once in a game: let go on somebody else's land, and watch it leave.
        if !lost, s.round > 1, t.pendingHauler != nil, t.timeRemaining > 20, let id = s.plots.first(where: { let d = abs(game.world.plotCentre($0.id) - here); return max(d.x, d.y) < 1.4 })?.id, s.plots[id].owner != p {
            hold([]); lost = true
            step(); photo("07-wrong-land")
            tap(p, .fire, rest: 1)
            if game.state?.build?.turn?.pendingHauler != nil { trouble.append("the hauler stayed on land of somebody else") }
            run(0.6); photo("07-bolt-1"); run(0.7); photo("07-bolt-2")
            return
        }
        if game.world.grummlePosition != nil { photo("07-grummle") }
        if simd_distance(goal, here) < reach {
            hold([])
            if game.prompt != nil { photo("07-prompt-\(action.name)") }
            if case .survey(let id) = action {
                guard (cool[p] ?? 0) <= 0 else { return } // just pressed something else
                if s.plots[id].owner == nil { photo("07-survey-free"); sampledRound[p] = s.round; surveys += 1 }
                tap(p, .second, rest: 1)
                let found = game.state!.plots[id].lumiteQuality
                if !game.state!.plots[id].surveyed { trouble.append("plot \(id) could not be surveyed") }
                run(0.35); photo("07-survey-result-\(found)")
            } else { tap(p, .fire, rest: 0.6) }
            return
        }
        if simd_distance(here, lastSpot) < 1.2 * frame { stuck += frame; stuckTotal += frame } else { stuck = 0 }
        lastSpot = here
        // Walking on the spot counts too: hardly any ground covered in a second and a half.
        if time - anchor.time > 1.5 {
            if simd_distance(anchor.spot, here) < 0.8, anchor.goal == goal { snags["round \(s.round) near (\(String(format: "%.1f, %.1f", here.x, here.y))) going to (\(String(format: "%.1f, %.1f", goal.x, goal.y)))", default: 0] += 1.5; let g = goal - here; detour = (SIMD2(-g.y, g.x) * (Int(time) % 2 == 0 ? 1 : -1), 0.9) }
            anchor = (time, here, goal)
        }
        var gap = goal - here
        if stuck > 0.25 { detour = (SIMD2(-gap.y, gap.x) * (Int(time) % 2 == 0 ? 1 : -1), 0.45); stuck = 0 }
        if let d = detour { gap = d.0; detour!.1 -= frame; if d.1 <= 0 { detour = nil } }
        var keys: Set<UInt16> = []
        let c = Self.codes[p], m = max(abs(gap.x), abs(gap.y))
        if abs(gap.x) > m * 0.38 { keys.insert(c[gap.x > 0 ? .right : .left]!) }
        if abs(gap.y) > m * 0.38 { keys.insert(c[gap.y > 0 ? .down : .up]!) }
        hold(keys)
    }
}

private extension AIBrain.BuildAction {
    var name: String { switch self { case .buy: "buy"; case .install: "install"; case .survey: "survey"; case .saloon: "saloon" } }
}
