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
        let renderer = ImageRenderer(content: HUD(game: game).frame(width: size.width, height: size.height))
        let front = renderer.nsImage
        return Canvas.image(Int(small.width), Int(small.height), flipped: false) { _, s in
            back.draw(in: CGRect(origin: .zero, size: s)); front?.draw(in: CGRect(origin: .zero, size: s))
        }
    }

    func run(_ seconds: Float) { var t: Float = 0; while t < seconds { step(); t += 1 / 60 } }
    private func step() { game.step(1 / 60); time += 1 / 60; for k in cool.keys { cool[k]! -= 1 / 60 } }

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
            if game.visibleLine.count > 60 { photo("05-briefing-\(s.round)") }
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
            case .event: if let e = game.event, game.eventOutcome != nil { photo("08-b-\(e)") }
            case .gather: if let w = game.wave, w.total > 4 { photo("08-c-\(w.resource)\(round)") }
            case .summary: if game.phaseSeconds > 1 { photo("08-d-results\(round)"); if game.event != nil { photo("08-d-results-\(game.event!)") }; tap(0, .fire, rest: 1.5) }
            }
        case .landAuction, .market: floor(s)
        case .ledger: hold([]); if game.ledgerTime > 2 { photo("10-ledger"); if s.round > 3 { photo("10-ledger-late") } }; if game.ledgerTime > 2.2 { tap(0, .fire, rest: 1) }
        case .gameOver: break
        }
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
                if game.harvestStage == .event {
                    if !seen { seen = true; began = time }
                    if time - began > 0.55 + Float(pictures.count) * 1.0 && pictures.count < 8 { pictures.append(picture(size)) }
                } else if seen && game.harvestStage == .gather && pictures.count < 11 && game.wave!.total > 3 { pictures.append(picture(size)); run(0.9) }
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
                if t.phase == .harvest, t.lastHarvest?.globalEvent == event, event != .meteorImpact && event != .gammaBurst || t.lastHarvest?.struckPlot != nil { return (s, t) }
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
        if game.waitingToStart { hold([]); photo(t.mailID == nil ? "07-ready" : "07-ready-mail"); tap(humans > 1 ? p : 0, .fire, rest: 1); return }
        let here = game.world.place(of: p)
        let action = AIBrain.nextBuildAction(s)
        var goal: SIMD2<Float>, reach: Float = 0.75
        switch action {
        case .buy(let r): goal = game.world.spots.first { $0.kind == .outfitter(r) }!.door
        case .install(let id), .survey(let id): goal = game.world.plotCentre(id); reach = 1.4
        case .saloon: goal = game.world.spots.first { $0.kind == .saloon }!.door
        }
        if t.pendingHauler != nil && simd_length(here) > 6 { photo("07-lead") }
        if game.world.grummlePosition != nil { photo("07-grummle") }
        if simd_distance(goal, here) < reach {
            hold([])
            if game.prompt != nil { photo("07-prompt-\(action.name)") }
            if case .survey = action { tap(p, .second, rest: 0.6) } else { tap(p, .fire, rest: 0.6) }
            return
        }
        if simd_distance(here, lastSpot) < 0.02 { stuck += 1 / 60; stuckTotal += 1 / 60 } else { stuck = 0 }
        lastSpot = here
        var gap = goal - here
        if stuck > 0.25 { detour = (SIMD2(-gap.y, gap.x) * (Int(time) % 2 == 0 ? 1 : -1), 0.45); stuck = 0 }
        if let d = detour { gap = d.0; detour!.1 -= 1 / 60; if d.1 <= 0 { detour = nil } }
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
