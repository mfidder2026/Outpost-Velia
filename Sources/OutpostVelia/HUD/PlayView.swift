import SwiftUI
import GameCore

struct PlayView: View {
    @ObservedObject var game: Game
    var s: GameState
    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                if s.phase != .gameOver { TopBar(game: game, s: s) }
                Spacer()
                if showsPlayers { PlayerStrip(game: game, s: s).padding(.bottom, 16) }
            }
            switch s.phase {
            case .briefing: BriefingView(game: game, s: s)
            case .landClaim: ClaimView(game: game, s: s)
            case .landAuction, .market: if let f = s.floor { FloorView(game: game, s: s, f: f) }
            case .build: if let t = s.build?.turn { TurnView(game: game, s: s, t: t) }
            case .harvest: HarvestView(game: game, s: s)
            case .ledger: LedgerView(game: game, s: s)
            case .gameOver: FinaleView(game: game, s: s)
            }
        }
    }
    private var showsPlayers: Bool { !(s.phase == .harvest && [.event, .summary].contains(game.harvestStage)) && ![.ledger, .gameOver, .briefing, .landClaim].contains(s.phase) }
}

/// Round, phase and the way out.
struct TopBar: View {
    @ObservedObject var game: Game
    var s: GameState
    private let phases: [(String, [Phase])] = [("Land", [.landClaim, .landAuction]), ("Build", [.build]), ("Production", [.harvest]), ("Market", [.market]), ("Ledger", [.ledger])]
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            HStack(spacing: 14) {
                (Text("Round \(s.round)").font(.round(26, .black)) + Text(" / \(s.totalRounds)").font(.round(20, .bold)).foregroundColor(.soft)).lineLimit(1).fixedSize()
                // With more people at the table there is only room for what is happening now.
                ForEach(phases.filter { game.humans == 1 || $0.1.contains(s.phase) }, id: \.0) { name, when in
                    let on = when.contains(s.phase)
                    Text(name).font(.round(17, on ? .black : .bold)).foregroundStyle(on ? Color.white : .soft).lineLimit(1).fixedSize()
                        .padding(.horizontal, 13).padding(.vertical, 5).background(Capsule().fill(on ? Color.sky : Color.sand))
                }
            }.padding(.horizontal, 22).padding(.vertical, 11).card(corner: 26)
            Spacer()
            if s.phase != .build && (s.phase != .harvest || game.harvestStage == .summary) { ForEach(0..<game.humans, id: \.self) { ContractCard(p: s.players[$0], people: game.humans) } }
            Button(action: { game.escape() }) { Text("II").font(.round(22, .black)).frame(width: 52, height: 50).card(corner: 18) }.buttonStyle(PlainPress())
        }.padding(.horizontal, 24).padding(.top, 25)
    }
}

struct ContractCard: View {
    var p: Player
    var people = 1
    private var many: Bool { people > 1 }
    var body: some View {
        if let c = p.contract, people > 2 {
            HStack(spacing: 8) {
                Circle().fill(Color.player(p.id)).overlay(Circle().strokeBorder(Color.ink, lineWidth: 2)).frame(width: 20, height: 20)
                Text((c.done ? "✓ " : "") + c.text + (!c.done && c.target > 1 ? "  \(min(c.target, c.progress(of: p)))/\(c.target)" : "")).font(.round(15, .bold)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                Text("+$\(c.reward)").font(.round(16, .black)).foregroundStyle(Color.go).fixedSize()
            }.padding(.horizontal, 12).frame(width: people == 3 ? 290 : 238, height: 50).card(c.done ? Color(hex: 0xDDF6DF) : .cream, corner: 18)
        } else if let c = p.contract {
            HStack(spacing: 10) {
                if many { Circle().fill(Color.player(p.id)).overlay(Circle().strokeBorder(Color.ink, lineWidth: 2)).frame(width: 22, height: 22) }
                Text(c.done ? "✓" : "★").font(.round(22, .black)).foregroundStyle(c.done ? Color.go : Color(hex: 0xE0A100))
                Text(c.text).font(.round(18, .bold)).strikethrough(c.done).lineLimit(1).fixedSize()
                if !c.done && c.target > 1 { Text("\(min(c.target, c.progress(of: p)))/\(c.target)").font(.round(18, .black)).foregroundStyle(Color.soft) }
                Text("+$\(c.reward)").font(.round(18, .black)).foregroundStyle(Color.go)
            }.padding(.horizontal, 16).padding(.vertical, 12).card(c.done ? Color(hex: 0xDDF6DF) : .cream, corner: 20)
        }
    }
}

/// Four settlers, always in the same place.
struct PlayerStrip: View {
    @ObservedObject var game: Game
    var s: GameState
    var body: some View {
        HStack(spacing: 14) { ForEach(s.players) { p in PlayerCard(s: s, p: p, active: active(p.id), gathered: game.counted[p.id], stolen: game.stolen(p.id), harvest: s.phase == .harvest) } }
    }
    private func active(_ id: Int) -> Bool {
        if s.phase == .build { return s.build?.turn?.playerID == id }
        if let f = s.floor { return f.roles[id] != .out }
        if s.phase == .landClaim { return s.landClaim?.claimed[id] != nil }
        return true
    }
}

struct PlayerCard: View {
    var s: GameState
    var p: Player
    var active: Bool
    var gathered: [Resource: Int]?
    var stolen: [Resource: Int] = [:]
    var harvest: Bool
    var body: some View {
        HStack(spacing: 12) {
            Face(race: p.race, player: p.id, size: 76)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(p.name).font(.round(19, .black)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Text(money(p.money)).font(.round(22, .black)).foregroundStyle(Color.go).fixedSize()
                }
                HStack(spacing: 7) {
                    ForEach(Resource.allCases.filter { $0 != .lumite || s.mode.hasLumite }) { r in
                        let have = p.amount(r), need = s.need(of: r, playerID: p.id)
                        HStack(spacing: 1) {
                            Goods(r: r, size: 29)
                            if harvest, let n = stolen[r], n > 0 {
                                Text("−\(n)").font(.round(22, .black)).foregroundStyle(Color.stop)
                            } else if harvest {
                                Text((gathered?[r] ?? 0) > 0 ? "+\(gathered![r]!)" : "–").font(.round(19, .black)).foregroundStyle((gathered?[r] ?? 0) > 0 ? Color.go : .soft)
                            } else {
                                Text("\(have)").font(.round(20, .black)).foregroundStyle(have < need ? Color.stop : .ink)
                            }
                        }.fixedSize()
                    }
                    Spacer(minLength: 0)
                }
            }
        }.padding(.leading, 11).padding(.trailing, 16).padding(.vertical, 9).frame(width: 334)
            .card(active ? .cream : Color(hex: 0xE9DDC6), edge: active ? .player(p.id) : .ink)
    }
}

// MARK: - Briefing

struct BriefingView: View {
    @ObservedObject var game: Game
    var s: GameState
    var body: some View {
        let chapter = Story.chapter(round: s.round, mode: s.mode)
        let last = game.line >= chapter.lines.count - 1
        VStack(spacing: 18) {
            Spacer()
            HStack(alignment: .bottom, spacing: 18) {
                Image(nsImage: Portraits.pip()).resizable().frame(width: 190, height: 190).clipShape(Circle())
                    .overlay(Circle().strokeBorder(Color(hex: 0xFF8A3D), lineWidth: 10)).overlay(Circle().strokeBorder(Color.ink, lineWidth: 3.5))
                VStack(alignment: .leading, spacing: 10) {
                    Text(chapter.title).font(.round(36, .black)).foregroundStyle(Color(hex: 0xD9480F))
                    ZStack(alignment: .topLeading) {
                        Text(chapter.lines[min(game.line, chapter.lines.count - 1)]).font(.round(27, .bold)).opacity(0)
                        Text(game.visibleLine).font(.round(27, .bold))
                    }.fixedSize(horizontal: false, vertical: true).frame(width: 830, alignment: .topLeading).frame(minHeight: 100, alignment: .topLeading)
                    HStack {
                        ForEach(0..<chapter.lines.count, id: \.self) { i in Circle().fill(i <= game.line ? Color(hex: 0xFF8A3D) : .sand).frame(width: 13, height: 13) }
                        Spacer()
                        Chunky(title: last ? "Off we go!" : "Next", key: "SPACE", size: 24) { game.advance() }
                    }
                }.frame(width: 860).padding(.horizontal, 32).padding(.vertical, 20).card(corner: 34)
            }
        }.padding(.bottom, 36)
    }
}

// MARK: - Land

struct ClaimView: View {
    @ObservedObject var game: Game
    var s: GameState
    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            if let lc = s.landClaim {
                let plot = s.plots[lc.currentPlotID]
                let waiting = (0..<game.humans).filter { lc.claimed[$0] == nil }
                VStack(spacing: 8) {
                    if waiting.isEmpty { Text("Nice spot!").font(.round(32, .black)) }
                    else {
                        HStack(spacing: 14) {
                            Text("Free land!  Press").font(.round(30, .black))
                            ForEach(waiting, id: \.self) { i in HStack(spacing: 6) { KeyCap(text: Controls.fireKey(i), size: 24); if game.humans > 1 { Circle().fill(Color.player(i)).frame(width: 18, height: 18) } } }
                            Text("on the plot you want").font(.round(30, .black))
                        }
                    }
                    LandFacts(t: plot.terrain, lumite: s.mode.hasLumite)
                }.padding(.horizontal, 32).padding(.vertical, 12).card(corner: 30)
                HStack(spacing: 10) { ForEach(s.players) { p in Face(race: p.race, player: p.id, size: 46).opacity(lc.claimed[p.id] == nil ? 1 : 0.35).overlay(Text(lc.claimed[p.id] == nil ? "" : "✓").font(.round(30, .black)).foregroundStyle(.white).outlined(2)) } }
            }
        }.padding(.bottom, 14)
    }
}

struct LandFacts: View {
    var t: Terrain
    var lumite: Bool
    var body: some View {
        HStack(spacing: 20) {
            Text(t.displayName).font(.round(23, .black)).foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 4)
                .background(Capsule().fill([.plains: Color(hex: 0x4FA83D), .river: Color(hex: 0x1C93C9), .mountain: Color(hex: 0x9A6BB8)][t]!)).frame(width: 150)
            ForEach([Resource.grain, .voltite, .ferrite]) { r in
                let q = RulesEngine.baseQuality(r, terrain: t, lumiteQuality: 0)
                HStack(spacing: 5) { Goods(r: r, size: 32); HStack(spacing: 3) { ForEach(0..<3) { i in Circle().fill(i < q ? Color.resource(r) : .sand).overlay(Circle().strokeBorder(Color.ink, lineWidth: 2)).frame(width: 17, height: 17) } } }
            }
        }
    }
}

// MARK: - Building

struct TurnView: View {
    @ObservedObject var game: Game
    var s: GameState
    var t: BuildTurn
    var body: some View {
        let p = s.players[t.playerID]
        ZStack {
            VStack(spacing: 12) {
                HStack(alignment: .top) {
                    if !p.isAI { clock(p); Spacer(); Minimap(game: game, s: s, active: p.id) }
                }
                Spacer()
                if p.isAI {
                    HStack(spacing: 12) { Face(race: p.race, player: p.id, size: 42); Text("\(p.name) is building").font(.round(23, .black)); KeyCap(text: "SPACE", size: 16); Text("skip").font(.round(18, .bold)) }
                        .padding(.horizontal, 16).padding(.vertical, 5).card(corner: 28).padding(.bottom, 122)
                }
            }.padding(.horizontal, 24).padding(.top, 96)
            if game.waitingToStart { ready(p) }
            else if !p.isAI { VStack { Spacer(); if let q = game.prompt { prompt(q) } else { tip(p) } }.padding(.bottom, 134) }
        }
    }

    private func clock(_ p: Player) -> some View {
        let left = t.timeRemaining / max(1, t.timeTotal)
        return HStack(spacing: 14) {
            Text("\(max(0, Int(t.timeRemaining.rounded(.up))))").font(.round(38, .black)).monospacedDigit().foregroundStyle(t.timeRemaining < 10 ? Color.stop : .ink).frame(width: 58)
            VStack(alignment: .leading, spacing: 6) {
                Meter(value: left, color: t.timeRemaining < 10 ? .stop : (left < 0.5 ? .sun : .go), height: 25).frame(width: 300)
                if let h = t.pendingHauler { HStack(spacing: 6) { Goods(r: h.type, size: 26); Text("Leading a \(h.type.displayName) hauler").font(.round(17, .bold)) } }
                else { ContractLine(p: p) }
            }
        }.padding(.horizontal, 20).padding(.vertical, 12).card(corner: 26)
    }

    private func prompt(_ q: Game.Prompt) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 16) {
                if q.allowed { KeyCap(text: q.key, size: 24) }
                Text(q.title).font(.round(28, .black)).foregroundStyle(q.allowed ? Color.ink : .soft)
                if !q.detail.isEmpty { Text(q.detail).font(.round(24, .black)).foregroundStyle(q.detail.hasPrefix("+") ? Color.go : !q.allowed ? .stop : q.detail.hasPrefix("$") ? Color(hex: 0xC2410C) : .soft) }
            }
            if let x = q.second, let k = q.secondKey { HStack(spacing: 10) { KeyCap(text: k, size: 16); Text(x).font(.round(19, .bold)).foregroundStyle(Color.soft) } }
        }.padding(.horizontal, 28).padding(.vertical, 14).card(corner: 30)
    }

    @ViewBuilder private func tip(_ p: Player) -> some View {
        if s.round <= 2 {
            let empty = s.plotsOf(p.id).contains { $0.hauler == nil }
            let text = t.pendingHauler != nil ? "Follow the flag: lead your hauler to a plot with your colour"
                : empty ? "You have empty land. Walk into a shop and buy a hauler" : "All set! Walk to the Saloon with the beer mug to earn some money"
            HStack(spacing: 12) { KeyCap(text: Controls.moveKeys(p.id, humans: game.humans), size: 17); Text(text).font(.round(22, .bold)) }.padding(.horizontal, 24).padding(.vertical, 12).card(corner: 28)
        }
    }

    private func ready(_ p: Player) -> some View {
        let mail = t.mailID.flatMap { EventTable.mail($0) }
        return VStack(spacing: 16) {
            HStack(spacing: 18) { Face(race: p.race, player: p.id, size: 92); Text(game.humans > 1 ? "\(p.name), your turn!" : "Time to build!").font(.round(44, .black)) }
            HStack(spacing: 10) {
                Goods(r: .grain, size: 40)
                Text(t.grainEaten >= t.grainNeeded ? "Breakfast was lovely: a full \(Int(t.timeTotal.rounded(.up))) seconds" : "Only \(t.grainEaten) of \(t.grainNeeded) Grain to eat. Hungry feet get \(Int(t.timeTotal.rounded(.up))) seconds")
                    .font(.round(22, .bold)).foregroundStyle(t.grainEaten >= t.grainNeeded ? Color.ink : .stop)
            }
            if let mail {
                VStack(spacing: 6) {
                    Text(mail.text).font(.round(22, .bold)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    Text(t.mailMoney != 0 ? (t.mailMoney > 0 ? "+$\(t.mailMoney)" : "-$\(-t.mailMoney)") : mail.effect).font(.round(26, .black)).foregroundStyle(mail.positive ? Color.go : .stop)
                }.padding(18).frame(width: 600).background(RoundedRectangle(cornerRadius: 20).fill(mail.positive ? Color(hex: 0xDDF6DF) : Color(hex: 0xFFE1DC)))
            }
            Chunky(title: "Start the clock", key: Controls.fireKey(game.humans > 1 ? p.id : 0), size: 28) { game.advance() }
        }.padding(34).card(corner: 36, edge: .player(p.id))
    }
}

struct ContractLine: View {
    var p: Player
    var body: some View {
        if let c = p.contract { Text("\(c.done ? "✓" : "★") \(c.text)  +$\(c.reward)").font(.round(17, .bold)).foregroundStyle(c.done ? Color.go : .soft).lineLimit(1).fixedSize() }
    }
}

struct Minimap: View {
    @ObservedObject var game: Game
    var s: GameState
    var active: Int
    var body: some View {
        let cell: CGFloat = 31
        SwiftUI.Canvas { c, _ in
            func rect(_ row: Int, _ col: Int) -> CGRect { CGRect(x: CGFloat(col) * cell, y: CGFloat(row) * cell, width: cell, height: cell).insetBy(dx: 1.5, dy: 1.5) }
            for p in s.plots {
                let r = rect(p.row, p.col), base: Color = [.plains: Color(hex: 0x9AD96A), .river: Color(hex: 0x5CC6EE), .mountain: Color(hex: 0xC9A6D8)][p.terrain]!
                c.fill(Path(roundedRect: r, cornerRadius: 6), with: .color(base))
                if let o = p.owner { c.stroke(Path(roundedRect: r.insetBy(dx: 2, dy: 2), cornerRadius: 5), with: .color(.player(o)), lineWidth: 5) }
                if let h = p.hauler { let d = CGRect(x: r.midX - 5.5, y: r.midY - 5.5, width: 11, height: 11); c.fill(Path(ellipseIn: d), with: .color(.resource(h.type))); c.stroke(Path(ellipseIn: d), with: .color(.ink), lineWidth: 2) }
            }
            let town = CGRect(x: 3 * cell, y: 2 * cell, width: 2 * cell, height: 2 * cell).insetBy(dx: 2, dy: 2)
            c.fill(Path(roundedRect: town, cornerRadius: 12), with: .color(Color(hex: 0xF7DDB0))); c.stroke(Path(roundedRect: town, cornerRadius: 12), with: .color(.ink), lineWidth: 2.5)
            c.draw(Text("Haven").font(.round(15, .black)).foregroundColor(.ink), at: CGPoint(x: town.midX, y: town.maxY - 11))
            if let g = game.world.grummlePosition {
                let q = CGPoint(x: CGFloat(g.x + 20) / 5 * cell, y: CGFloat(g.y + 15) / 5 * cell), d = CGRect(x: q.x - 11, y: q.y - 11, width: 22, height: 22)
                c.fill(Path(ellipseIn: d), with: .color(Color(hex: 0x9B3FE0))); c.stroke(Path(ellipseIn: d), with: .color(.ink), lineWidth: 2.5)
                c.draw(Text("!").font(.round(17, .black)).foregroundColor(.white), at: q)
            }
            if game.world.settlers.indices.contains(active) {
                let p = game.world.place(of: active), q = CGPoint(x: CGFloat(p.x + 20) / 5 * cell, y: CGFloat(p.y + 15) / 5 * cell)
                let d = CGRect(x: q.x - 9, y: q.y - 9, width: 18, height: 18)
                c.fill(Path(ellipseIn: d), with: .color(.white)); c.fill(Path(ellipseIn: d.insetBy(dx: 4, dy: 4)), with: .color(.player(active))); c.stroke(Path(ellipseIn: d), with: .color(.ink), lineWidth: 2.5)
            }
        }.frame(width: cell * 8, height: cell * 6).padding(11).card(corner: 22)
    }
}

// MARK: - Harvest

struct HarvestView: View {
    @ObservedObject var game: Game
    var s: GameState
    var body: some View {
        VStack(spacing: 0) {
            switch game.harvestStage {
            case .intro: intro
            case .event: EmptyView()
            case .gather: if let w = game.wave { counter(w).padding(.top, 88) }
            case .summary: Text("The harvest is in!").font(.round(46, .black)).foregroundStyle(.white).outlined(3.5).padding(.top, 84)
            }
            Spacer()
            if game.harvestStage == .summary { results.padding(.bottom, 22) }
            else if game.harvestStage == .event { if let e = game.event { news(e).padding(.bottom, 22) } }
            else if game.harvestStage == .gather {
                faster.padding(.bottom, 132)
            }
        }
    }

    private var intro: some View {
        let n = s.lastHarvest?.yields.count ?? 0
        return VStack(spacing: 2) {
            Text("Production!").font(.round(96, .black)).foregroundStyle(Color.sun).outlined(5)
            Text(n == 0 ? "Nobody has a hauler at work yet" : n == 1 ? "One brave hauler goes to work" : "\(n) haulers go to work").font(.round(32, .black)).foregroundStyle(.white).outlined(3)
        }.padding(.top, 150)
    }

    private func counter(_ w: (resource: Resource, total: Int)) -> some View {
        HStack(spacing: 18) {
            Goods(r: w.resource, size: 62)
            Text(w.resource.displayName).font(.round(38, .black))
            Text("\(w.total)").font(.round(46, .black)).foregroundStyle(Color.go).frame(minWidth: 64)
        }.padding(.horizontal, 30).padding(.vertical, 6).card(corner: 32)
    }

    /// A headline along the bottom, so the map stays free for the disaster itself.
    private func news(_ e: GlobalEvent) -> some View {
        let spec = EventTable.spec(e), good = e == .solarFlare, mixed = e == .causticShowers
        return HStack(alignment: .center, spacing: 24) {
            VStack(alignment: .leading, spacing: 3) {
                Text(spec.title).font(.round(42, .black)).foregroundStyle(good ? Color(hex: 0xC97F00) : Color(hex: 0xD9480F)).lineLimit(1).fixedSize()
                Text(spec.text).font(.round(21, .bold)).foregroundStyle(Color.soft).frame(width: 640, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            }
            Text(game.eventOutcome ?? spec.effect).font(.round(25, .black)).foregroundStyle(.white).multilineTextAlignment(.center).frame(width: 350).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 18).padding(.vertical, 14).background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(game.eventOutcome == nil ? Color.ink : (good ? .go : mixed ? Color(hex: 0xB86E00) : .stop)))
            faster
        }.padding(.leading, 30).padding(.trailing, 20).padding(.vertical, 16).card(corner: 34)
    }

    private var faster: some View {
        Chunky(title: game.hurrying ? "Hurrying" : "Faster", key: game.hurrying ? nil : "SPACE", color: .soft, size: 20) { game.advance() }
    }

    // MARK: Results

    private var results: some View {
        VStack(spacing: 14) {
            if let line = game.eventOutcome, let e = game.event {
                (Text(EventTable.spec(e).title).foregroundColor(.sun) + Text("   " + line).foregroundColor(.white)).font(.round(21, .black)).lineLimit(1)
                    .padding(.horizontal, 24).padding(.vertical, 9).background(Capsule().fill(Color.ink))
            }
            HStack(alignment: .bottom, spacing: 14) { ForEach(s.players) { column($0) } }
            Chunky(title: "To the market", key: "SPACE", size: 27) { game.advance() }
        }
    }

    private func column(_ p: Player) -> some View {
        let h = s.lastHarvest?.perPlayer.first { $0.playerID == p.id }
        let goods = Resource.allCases.filter { $0 != .lumite || s.mode.hasLumite }
        let stalled = h?.stalledHaulers.count ?? 0
        return VStack(spacing: 7) {
            HStack(spacing: 11) {
                Face(race: p.race, player: p.id, size: 54)
                Text(p.name).font(.round(21, .black)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Text("in stock").font(.round(16, .bold)).foregroundStyle(Color.soft).fixedSize()
            }
            ForEach(goods) { r in
                let made = h?.produced[r] ?? 0, have = p.amount(r), short = have < s.need(of: r, playerID: p.id)
                HStack(spacing: 8) {
                    Goods(r: r, size: 34)
                    Text(made > 0 ? "+\(made)" : "–").font(.round(27, .black)).foregroundStyle(made > 0 ? Color.go : .soft).lineLimit(1).fixedSize().frame(width: 58, alignment: .leading)
                    Text(losses(h, r)).font(.round(16, .bold)).foregroundStyle((h?.stolen?[r] ?? 0) + (h?.spoiled[r] ?? 0) > 0 ? Color.stop : .soft).lineLimit(1).minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                    Text("\(have)").font(.round(23, .black)).foregroundStyle(short ? .white : Color.ink).frame(minWidth: 30).padding(.horizontal, 8).padding(.vertical, 2)
                        .background(Capsule().fill(short ? Color.stop : .sand))
                }.frame(height: 37)
            }
            Text(stalled > 0 ? "\(stalled) hauler\(stalled == 1 ? "" : "s") without power" : " ").font(.round(16, .black)).foregroundStyle(Color.stop)
        }.padding(.horizontal, 15).padding(.top, 13).padding(.bottom, 8).frame(width: 334).card(corner: 28, edge: .player(p.id))
    }

    /// Where the rest of it went.
    private func losses(_ h: RulesEngine.PlayerHarvest?, _ r: Resource) -> String {
        guard let h else { return "" }
        var out: [String] = []
        if let n = h.stolen?[r], n > 0 { out.append("−\(n) stolen") }
        if r == .voltite && h.voltiteUsed > 0 { out.append("−\(h.voltiteUsed) used") }
        if let n = h.spoiled[r], n > 0 { out.append("−\(n) spoiled") }
        return out.joined(separator: " ")
    }
}

// MARK: - Trading floor

struct FloorView: View {
    @ObservedObject var game: Game
    var s: GameState
    var f: TradingFloor
    var body: some View {
        VStack(spacing: 12) {
            header
            if f.stage == .declare { Spacer(); choices.padding(.bottom, 138) } else { Spacer(); if f.stage == .trading { hints.padding(.bottom, 122) } }
        }.padding(.top, 82)
    }

    private var header: some View {
        HStack(spacing: 18) {
            if let r = f.resource {
                Goods(r: r, size: 44)
                Text("\(r.displayName) market").font(.round(30, .black))
                if f.stage == .closed { Text(f.tradeCount == 0 ? "nothing sold" : "\(f.tradeCount) sold").font(.round(24, .bold)).foregroundStyle(Color.soft) }
            } else if case .land(let id) = f.kind {
                Text(f.stage == .closed ? (f.winner.map { "Sold to \(s.players[$0].name)!" } ?? "No buyers") : "Land auction").font(.round(30, .black)).lineLimit(1).fixedSize()
                LandFacts(t: s.plots[id].terrain, lumite: s.mode.hasLumite).frame(height: 44)
            }
            if f.stage != .closed {
                Meter(value: f.timer / max(0.1, f.timerTotal), color: f.timer < 5 ? .stop : .go, height: 24).frame(width: 200)
                if f.resource != nil { Text(f.stage == .declare ? "choose your side" : (f.sinceTrade < 0.8 ? "slow motion!" : "until closing")).font(.round(17, .bold)).foregroundStyle(Color.soft).frame(width: 140, alignment: .leading) }
            }
        }.padding(.horizontal, 24).padding(.vertical, 6).card(corner: 28)
    }

    private var choices: some View {
        HStack(spacing: 18) { ForEach(0..<game.humans, id: \.self) { choice(s.players[$0]) } }
    }

    private func choice(_ p: Player) -> some View {
        let r = f.resource ?? .grain, have = p.amount(r), need = f.need[p.id], keys = Controls.sideKeys(p.id, humans: game.humans), small = game.humans > 2
        func side(_ role: TradingFloor.Role, _ title: String, _ key: String, _ color: Color, _ ok: Bool) -> some View {
            let on = f.roles[p.id] == role
            return Button(action: { game.choose(p.id, role) }) {
                HStack(spacing: 10) { if !small || on { KeyCap(text: key, size: small ? 15 : 20) }; Text(title).font(.round(small ? 18 : 30, .black)).lineLimit(1).fixedSize().foregroundStyle(on ? .white : (ok ? Color.ink : Color.soft.opacity(0.6))) }
                    .padding(.horizontal, small ? 9 : 22).padding(.vertical, 10).background(Capsule().fill(on ? color : .sand)).overlay(Capsule().strokeBorder(Color.ink, lineWidth: on ? 3.5 : 2))
            }.buttonStyle(PlainPress())
        }
        let advice = have < need ? "You need \(need - have) more for next round" : have > need ? (need > 0 ? "\(have - need) to spare, keep \(need)" : "You can sell all \(have)") : (need == 0 ? "You don't need any" : "Exactly enough")
        return VStack(spacing: 12) {
            HStack(spacing: 14) { Face(race: p.race, player: p.id, size: 58); VStack(alignment: .leading) { Text("You have \(have) \(r.displayName)").font(.round(small ? 19 : 25, .black)); Text(advice).font(.round(small ? 16 : 20, .bold)).foregroundStyle(have < need ? Color.stop : .soft) } }
            HStack(spacing: 10) {
                side(.buy, "Buy", keys.0, Color(hex: 0x0E9C82), r != .lumite)
                side(.out, "Watch", Controls.secondKey(p.id), .soft, true)
                side(.sell, "Sell", keys.1, Color(hex: 0xE85D12), have > 0)
            }
            if f.ready[p.id] { Text("Ready!").font(.round(24, .black)).foregroundStyle(Color.go).frame(height: 54) } else { Chunky(title: "Ready", key: Controls.fireKey(p.id), size: small ? 18 : 24) { game.ready(p.id) } }
        }.padding(22).card(corner: 30, edge: .player(p.id))
    }

    private var hints: some View {
        HStack(spacing: 14) {
            ForEach((0..<game.humans).filter { f.roles[$0] != .out }, id: \.self) { i in
                let p = s.players[i], keys = Controls.sideKeys(i, humans: game.humans), buying = f.roles[i] == .buy
                HStack(spacing: 12) {
                    Circle().fill(Color.player(i)).overlay(Circle().strokeBorder(Color.ink, lineWidth: 2.5)).frame(width: 24, height: 24)
                    if let r = f.resource { stock(p, r) }
                    if f.guarding[i] { Text("You need the rest yourself. Let go and press \(keys.0) again to sell it anyway").font(.round(19, .black)).foregroundStyle(Color.stop) }
                    else if !buying, let r = f.resource, p.amount(r) == 0 { Text("all sold!").font(.round(20, .black)).foregroundStyle(Color.go) }
                    else {
                        KeyCap(text: buying ? keys.1 : keys.0, size: 18); Text(buying ? "offer more" : "ask less").font(.round(20, .bold))
                        if game.humans < 3 { KeyCap(text: buying ? keys.0 : keys.1, size: 18); Text("step back").font(.round(20, .bold)).foregroundStyle(Color.soft) }
                    }
                }.padding(.horizontal, 20).padding(.vertical, 10).card(corner: 26, edge: .player(i))
            }
        }
    }

    /// One pip per unit; the hatched part is what you need yourself.
    private func stock(_ p: Player, _ r: Resource) -> some View {
        let have = p.amount(r), need = f.need[p.id]
        return HStack(spacing: 3) {
            ForEach(0..<min(14, max(have, need)), id: \.self) { i in
                RoundedRectangle(cornerRadius: 4).fill(i < have ? Color.resource(r) : .sand).overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(i < need ? Color.stop : .ink, lineWidth: i < need ? 3 : 2)).frame(width: 15, height: 26)
            }
            Text("\(have)").font(.round(22, .black)).padding(.leading, 4)
        }
    }
}

// MARK: - Ledger and finale

struct LedgerView: View {
    @ObservedObject var game: Game
    var s: GameState
    var body: some View {
        VStack {
            if let l = s.ledger {
                let place = l.entries.firstIndex { $0.playerID < game.humans } ?? 0
                Text(game.humans > 1 ? "\(l.entries[0].name) leads!" : ["You're in the lead!", "Second place!", "Third place, keep going", "Last place: you build first next round"][place])
                    .font(.round(46, .black)).foregroundStyle(.white).outlined(3.5).padding(.top, 92)
                Spacer()
                HStack(alignment: .bottom, spacing: 14) { ForEach(Array(l.entries.enumerated()), id: \.offset) { i, e in entry(i, e) } }
                HStack(spacing: 26) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Colony \(Int(Float(l.colonyScore) * grown).formatted(.number.locale(Locale(identifier: "en_US"))))").font(.round(25, .black))
                        if let x = l.shortage { Text("Careful: \(x.displayName) is running out on all of Velia").font(.round(19, .bold)).foregroundStyle(Color.stop) }
                        else { Text(townNews).font(.round(19, .bold)).foregroundStyle(Color.soft) }
                    }
                    Chunky(title: s.isFinalRound ? "The ship is here!" : "Next month", key: "SPACE", size: 26) { game.advance() }
                }.padding(.horizontal, 28).padding(.vertical, 14).card(corner: 30).padding(.top, 12).padding(.bottom, 24)
            }
        }
    }
    private var grown: Float { min(1, max(0, (game.ledgerTime - 0.2) / 1.4)) }
    private var townNews: String { ["Haven is still a campfire and four shops", "Haven got its own fountain", "Street lights in Haven!", "Haven opened an observatory", "Haven is a proper little city now"][s.townLevel] }
    private func entry(_ rank: Int, _ e: ScoreEntry) -> some View {
        let p = s.players[e.playerID]
        func row(_ name: String, _ v: Int) -> some View { HStack { Text(name).font(.round(17, .bold)).foregroundStyle(Color.soft); Spacer(); Text(money(v)).font(.round(18, .black)) } }
        return VStack(spacing: 5) {
            HStack(spacing: 10) {
                Text("\(rank + 1)").font(.round(30, .black)).foregroundStyle(rank == 0 ? Color(hex: 0xE0A100) : .soft)
                Face(race: e.race, player: e.playerID, size: 58)
                VStack(alignment: .leading, spacing: 0) { Text(e.name).font(.round(18, .black)).lineLimit(1).minimumScaleFactor(0.7); Text(Int(Float(e.score) * grown).formatted(.number.locale(Locale(identifier: "en_US")))).font(.round(30, .black)).monospacedDigit() }
                Spacer(minLength: 0)
            }
            row("Cash", e.money); row("Land (\(e.plotCount))", e.plotCount * Rules.landScorePerPlot); row("Haulers", e.haulerInvestment); row("Goods", e.goodsValue)
            if !p.isAI, let c = p.contract { Text(c.done ? "✓ Contract +$\(c.reward)" : "Contract missed").font(.round(17, .black)).foregroundStyle(c.done ? Color.go : .soft).padding(.top, 2) }
        }.padding(15).frame(width: 320).card(corner: 26, edge: .player(e.playerID))
    }
}

struct FinaleView: View {
    @ObservedObject var game: Game
    var s: GameState
    var body: some View {
        VStack(spacing: 14) {
            if let e = s.ending {
                VStack(spacing: 12) {
                    HStack(spacing: 14) { ForEach(0..<5) { i in Text("★").font(.system(size: 56, weight: .black)).foregroundStyle(i < game.stars ? Color.sun : Color.sand).shadow(color: i < game.stars ? .ink : .clear, radius: 0, x: 2, y: 3) } }
                    Text(e.title).font(.round(50, .black)).foregroundStyle(Color(hex: 0xD9480F))
                    Text(e.text).font(.round(24, .bold)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }.padding(.horizontal, 40).padding(.vertical, 24).frame(width: 1000).card(corner: 36).padding(.top, 22)
                Spacer()
                HStack(spacing: 14) {
                    ForEach(Array(s.ranking().enumerated()), id: \.offset) { i, id in
                        HStack(spacing: 10) { Text("\(i + 1)").font(.round(26, .black)); Face(race: s.players[id].race, player: id, size: 54); VStack(alignment: .leading, spacing: 0) { Text(s.players[id].name).font(.round(18, .black)).lineLimit(1).minimumScaleFactor(0.7); Text(s.players[id].score.formatted(.number.locale(Locale(identifier: "en_US")))).font(.round(25, .black)) } }
                            .padding(.horizontal, 16).padding(.vertical, 9).frame(width: 286, alignment: .leading).card(i == 0 ? .sun : .cream, corner: 24, edge: .player(id))
                    }
                }
                Chunky(title: "Back to the title screen", key: "SPACE", size: 24) { game.advance() }.padding(.bottom, 24).padding(.top, 8)
            }
        }
    }
}
