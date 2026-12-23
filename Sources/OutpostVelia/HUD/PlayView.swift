import SwiftUI
import GameCore

struct PlayView: View {
    @ObservedObject var game: Game
    var s: GameState
    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                if s.phase != .gameOver && !cinema { TopBar(game: game, s: s) }
                Spacer()
                if showsPlayers { PlayerStrip(game: game, s: s).padding(.bottom, 16) }
            }
            switch s.phase {
            case .briefing: if game.film != nil { FilmView(caption: game.filmCaption.text, fade: game.filmCaption.fade) { game.endFilm() } } else { BriefingView(game: game, s: s) }
            case .landClaim: ClaimView(game: game, s: s)
            case .landAuction, .market: if let f = s.floor { FloorView(game: game, s: s, f: f) }
            case .build: if let t = s.build?.turn { TurnView(game: game, s: s, t: t) }
            case .harvest: if game.harvestStage == .approach { FilmView(caption: game.approachCaption, size: 34) { game.advance() } } else { HarvestView(game: game, s: s) }
            case .ledger: LedgerView(game: game, s: s)
            case .gameOver: if game.departure != nil { FilmView(caption: game.departureCaption, size: 38) { game.finishDeparture() } } else { ZStack { FinaleView(game: game, s: s); if game.asksName { NameView(game: game, s: s) } } }
            }
        }
    }
    /// Nothing but the picture and a line of text.
    private var cinema: Bool { game.film != nil || s.phase == .harvest && game.harvestStage == .approach }
    private var showsPlayers: Bool { !(s.phase == .harvest && [.approach, .event, .summary].contains(game.harvestStage)) && ![.ledger, .gameOver, .briefing, .landClaim].contains(s.phase) }
}

/// Round, phase and the way out.
struct TopBar: View {
    @ObservedObject var game: Game
    var s: GameState
    private let phases: [(String, [Phase])] = [("Land", [.landClaim, .landAuction]), ("Build", [.build]), ("Production", [.harvest]), ("Market", [.market]), ("Ledger", [.ledger])]
    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            HStack(spacing: 14) {
                (Text("Round \(s.round)").font(.sign(24)) + Text("  of \(s.totalRounds)").font(.text(18, .bold)).foregroundColor(.soft)).lineLimit(1).fixedSize().padding(.trailing, 4)
                // With more people at the table there is only room for what is happening now.
                ForEach(phases.filter { game.humans == 1 || $0.1.contains(s.phase) }, id: \.0) { name, when in
                    let on = when.contains(s.phase)
                    Text(name).font(.text(18, on ? .black : .bold)).foregroundStyle(on ? Color.ink : .soft).lineLimit(1).fixedSize()
                        .padding(.horizontal, 4).frame(height: 34).overlay(alignment: .bottom) { if on { Capsule().fill(Color.rust).frame(height: 3) } }
                }
            }.padding(.horizontal, 22).padding(.vertical, 8).card()
            Spacer()
            if s.phase != .build && (s.phase != .harvest || game.harvestStage == .summary) { ForEach(0..<game.humans, id: \.self) { ContractCard(p: s.players[$0], people: game.humans) } }
            Button(action: { game.escape() }) { Image(systemName: "pause.fill").font(.system(size: 19)).frame(width: 50, height: 50).card() }.buttonStyle(PlainPress())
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
                Dot(player: p.id)
                Text((c.done ? "✓ " : "") + c.text + (!c.done && c.target > 1 ? "  \(min(c.target, c.progress(of: p)))/\(c.target)" : "")).font(.text(15, .bold)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                Text("+$\(c.reward)").font(.text(16, .black)).foregroundStyle(Color.go).fixedSize()
            }.padding(.horizontal, 12).frame(width: people == 3 ? 290 : 238, height: 50).card(c.done ? Color(hex: 0xDCE8DC) : .cream)
        } else if let c = p.contract {
            HStack(spacing: 10) {
                if many { Dot(player: p.id) }
                Image(systemName: c.done ? "checkmark.seal.fill" : "doc.text").font(.system(size: 18, weight: .medium)).foregroundStyle(c.done ? Color.go : .brass)
                Text(c.text).font(.text(18, .bold)).strikethrough(c.done).lineLimit(1).fixedSize()
                if !c.done && c.target > 1 { Text("\(min(c.target, c.progress(of: p)))/\(c.target)").font(.text(18, .black)).foregroundStyle(Color.soft) }
                Text("+$\(c.reward)").font(.text(18, .black)).foregroundStyle(Color.go)
            }.padding(.horizontal, 16).padding(.vertical, 12).card(c.done ? Color(hex: 0xDCE8DC) : .cream)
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
    private func amount(_ r: Resource) -> (text: String, color: Color) {
        guard harvest else { let have = p.amount(r); return ("\(have)", have < s.need(of: r, playerID: p.id) ? .stop : .ink) }
        if let n = stolen[r], n > 0 { return ("−\(n)", .stop) }
        let n = gathered?[r] ?? 0
        return n > 0 ? ("+\(n)", .go) : ("–", .soft)
    }
    /// One size for the whole row, small enough for the longest harvest.
    private var size: CGFloat { min(20, 113 / (0.62 * CGFloat(max(1, Resource.allCases.reduce(0) { $0 + amount($1).text.count })))) }
    var body: some View {
        HStack(spacing: 10) {
            Face(race: p.race, player: p.id, size: 70)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(p.name).font(.text(19, .black)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Text(money(p.money)).font(.text(22)).monospacedDigit().foregroundStyle(Color.go).fixedSize()
                }
                HStack(spacing: 5) {
                    ForEach(Resource.allCases) { r in
                        let t = amount(r)
                        HStack(spacing: 1) {
                            Goods(r: r, size: 23)
                            Text(t.text).font(.text(size, .black)).monospacedDigit().foregroundStyle(t.color)
                        }.fixedSize()
                    }
                    Spacer(minLength: 0)
                }
            }
        }.padding(.leading, 11).padding(.trailing, 16).padding(.vertical, 9).frame(width: 344)
            .card(active ? .cream : Color(hex: 0xDAD6CC), edge: active ? .player(p.id) : nil)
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
                    .padding(4).background(Circle().fill(Color.cream)).shadow(color: .ink.opacity(0.35), radius: 14, y: 6)
                VStack(alignment: .leading, spacing: 10) {
                    Text(chapter.title).font(.sign(33)).foregroundStyle(Color.rust)
                    ZStack(alignment: .topLeading) {
                        Text(chapter.lines[min(game.line, chapter.lines.count - 1)]).font(.text(25, .bold)).lineSpacing(3).opacity(0)
                        Text(game.visibleLine).font(.text(25, .bold)).lineSpacing(3)
                    }.fixedSize(horizontal: false, vertical: true).frame(width: 830, alignment: .topLeading).frame(minHeight: 100, alignment: .topLeading)
                    HStack {
                        ForEach(0..<chapter.lines.count, id: \.self) { i in Capsule().fill(i <= game.line ? Color.rust : .ink.opacity(0.14)).frame(width: 26, height: 4) }
                        Spacer()
                        Push(title: last ? "Begin" : "Next", key: "SPACE", size: 24) { game.advance() }
                    }
                }.frame(width: 860).padding(.horizontal, 32).padding(.vertical, 22).card(corner: 12)
            }.arrive(0.15)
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
                    if waiting.isEmpty { Text("Claim registered").font(.sign(30)) }
                    else {
                        HStack(spacing: 14) {
                            Text("Unclaimed land.  Press").font(.text(25))
                            ForEach(waiting, id: \.self) { i in HStack(spacing: 6) { KeyCap(text: Controls.fireKey(i), size: 24); if game.humans > 1 { Dot(player: i) } } }
                            Text("on the plot you want").font(.text(25))
                        }
                    }
                    LandFacts(t: plot.terrain, vein: plot.surveyed ? plot.lumiteQuality : nil, crater: plot.crater == true)
                }.padding(.horizontal, 30).padding(.vertical, 14).card(corner: 12)
                HStack(spacing: 10) { ForEach(s.players) { p in Face(race: p.race, player: p.id, size: 46).opacity(lc.claimed[p.id] == nil ? 1 : 0.35).overlay { if lc.claimed[p.id] != nil { Image(systemName: "checkmark").font(.system(size: 24, weight: .bold)).foregroundStyle(.white).shadow(color: .ink, radius: 3) } } } }
            }
        }.padding(.bottom, 14)
    }
}

struct LandFacts: View {
    var t: Terrain
    /// Lumite in the ground, once somebody has surveyed the plot.
    var vein: Int?
    var crater = false
    var body: some View {
        HStack(spacing: 20) {
            Text(crater ? "Crater" : t.displayName).font(.text(20)).foregroundStyle(.white).padding(.horizontal, 16).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill([.plains: Color(hex: 0x86702A), .river: Color(hex: 0x1F7480), .mountain: Color(hex: 0xA04D32)][t]!)).frame(width: 150)
            ForEach([Resource.grain, .voltite, .ferrite] + (vein == nil ? [] : [.lumite])) { r in
                let q = crater && r == .ferrite ? 3 : RulesEngine.baseQuality(r, terrain: t, lumiteQuality: vein ?? 0)
                HStack(spacing: 5) { Goods(r: r, size: 32); HStack(spacing: 3) { ForEach(0..<3) { i in Capsule().fill(i < q ? Color.resource(r) : .ink.opacity(0.14)).frame(width: 8, height: 20) } } }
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
                    HStack(spacing: 12) { Face(race: p.race, player: p.id, size: 42); Text("\(p.name) is building").font(.text(23, .black)); KeyCap(text: "SPACE", size: 16); Text("skip").font(.text(18, .bold)) }
                        .padding(.horizontal, 16).padding(.vertical, 6).card().padding(.bottom, 126)
                }
            }.padding(.horizontal, 24).padding(.top, 96)
            if game.waitingToStart { ready(p) }
            else if !p.isAI { VStack { Spacer(); if let q = game.prompt { prompt(q) } else { tip(p) } }.padding(.bottom, 134) }
        }
    }

    private func clock(_ p: Player) -> some View {
        let left = t.timeRemaining / max(1, t.timeTotal)
        return HStack(spacing: 14) {
            Text("\(max(0, Int(t.timeRemaining.rounded(.up))))").font(.sign(40)).monospacedDigit().foregroundStyle(t.timeRemaining < 10 ? Color.stop : .ink).frame(width: 58)
            VStack(alignment: .leading, spacing: 8) {
                Meter(value: left, color: t.timeRemaining < 10 ? .stop : (left < 0.5 ? .sun : .go), height: 9).frame(width: 300)
                if let h = t.pendingHauler { HStack(spacing: 6) { Goods(r: h.type, size: 26); Text("Leading a \(h.type.displayName) hauler").font(.text(17, .bold)) } }
                else { ContractLine(p: p) }
            }
        }.padding(.horizontal, 20).padding(.vertical, 10).card()
    }

    private func prompt(_ q: Game.Prompt) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 16) {
                if q.allowed { KeyCap(text: q.key, size: 24) }
                Text(q.title).font(.text(26)).foregroundStyle(q.allowed ? Color.ink : .soft)
                if !q.detail.isEmpty { Text(q.detail).font(.text(24, .black)).foregroundStyle(q.detail.hasPrefix("+") ? Color.go : !q.allowed ? .stop : q.detail.hasPrefix("$") ? Color(hex: 0xB3401A) : .soft) }
            }
            if let x = q.second, let k = q.secondKey { HStack(spacing: 10) { KeyCap(text: k, size: 16); Text(x).font(.text(19, .bold)).foregroundStyle(Color.soft) } }
        }.padding(.horizontal, 28).padding(.vertical, 14).card(corner: 12)
    }

    @ViewBuilder private func tip(_ p: Player) -> some View {
        if s.round <= 2 {
            let empty = s.plotsOf(p.id).contains { $0.hauler == nil }
            let text = t.pendingHauler != nil ? "Follow the flag: lead your hauler to a plot with your colour"
                : empty ? "You have empty land. Walk into a shop and buy a hauler" : "All set. Survey any plot for Lumite, or head for the Saloon: the sooner, the more it pays"
            HStack(spacing: 12) { KeyCap(text: Controls.moveKeys(p.id, humans: game.humans), size: 17); Text(text).font(.text(22, .bold)) }.padding(.horizontal, 24).padding(.vertical, 12).card()
        }
    }

    private func ready(_ p: Player) -> some View {
        let mail = t.mailID.flatMap { EventTable.mail($0) }
        return VStack(spacing: 16) {
            HStack(spacing: 18) { Face(race: p.race, player: p.id, size: 92); Text(game.humans > 1 ? "\(p.name), your turn" : "Time to build").font(.sign(40)) }
            HStack(spacing: 10) {
                Goods(r: .grain, size: 40)
                Text(t.grainEaten >= t.grainNeeded ? "Well fed: a full shift of \(Int(t.timeTotal.rounded(.up))) seconds" : "Only \(t.grainEaten) of \(t.grainNeeded) Grain to eat: a short shift of \(Int(t.timeTotal.rounded(.up))) seconds")
                    .font(.text(22, .bold)).foregroundStyle(t.grainEaten >= t.grainNeeded ? Color.ink : .stop)
            }
            if let mail {
                VStack(spacing: 6) {
                    Text(mail.text).font(.text(22, .bold)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                    Text(t.mailMoney != 0 ? (t.mailMoney > 0 ? "+$\(t.mailMoney)" : "-$\(-t.mailMoney)") : mail.effect).font(.sign(26)).foregroundStyle(mail.positive ? Color.go : .stop)
                }.padding(18).frame(width: 600).background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(mail.positive ? Color(hex: 0xDCE8DC) : Color(hex: 0xF1DDD3)))
            }
            Push(title: "Start the clock", key: Controls.fireKey(game.humans > 1 ? p.id : 0), size: 28) { game.advance() }
        }.padding(34).card(corner: 14, edge: .player(p.id)).arrive()
    }
}

struct ContractLine: View {
    var p: Player
    var body: some View {
        if let c = p.contract { Text("\(c.done ? "Done: " : "")\(c.text)  +$\(c.reward)").font(.text(17, .bold)).foregroundStyle(c.done ? Color.go : .soft).lineLimit(1).fixedSize() }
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
                let r = rect(p.row, p.col), base: Color = [.plains: Color(hex: 0xDCCBA0), .river: Color(hex: 0x7FB0B4), .mountain: Color(hex: 0xBB8B6C)][p.terrain]!
                c.fill(Path(roundedRect: r, cornerRadius: 2), with: .color(base))
                if let o = p.owner { c.stroke(Path(roundedRect: r.insetBy(dx: 2, dy: 2), cornerRadius: 1), with: .color(.player(o)), lineWidth: 4) }
                if let h = p.hauler { let d = CGRect(x: r.midX - 5.5, y: r.midY - 5.5, width: 11, height: 11); c.fill(Path(ellipseIn: d), with: .color(.resource(h.type))); c.stroke(Path(ellipseIn: d), with: .color(.white), lineWidth: 1.5) }
            }
            let town = CGRect(x: 3 * cell, y: 2 * cell, width: 2 * cell, height: 2 * cell).insetBy(dx: 2, dy: 2)
            c.fill(Path(roundedRect: town, cornerRadius: 4), with: .color(Color(hex: 0xEDE3CF))); c.stroke(Path(roundedRect: town, cornerRadius: 4), with: .color(.ink.opacity(0.35)), lineWidth: 1)
            c.draw(Text("Haven").font(.text(15)).foregroundColor(.ink), at: CGPoint(x: town.midX, y: town.maxY - 11))
            if let g = game.world.grummlePosition {
                let q = CGPoint(x: CGFloat(g.x + 20) / 5 * cell, y: CGFloat(g.y + 15) / 5 * cell), d = CGRect(x: q.x - 11, y: q.y - 11, width: 22, height: 22)
                c.fill(Path(ellipseIn: d), with: .color(Color(hex: 0x7A3E1E))); c.stroke(Path(ellipseIn: d), with: .color(.white), lineWidth: 1.5)
                c.draw(Text("!").font(.text(17, .black)).foregroundColor(.white), at: q)
            }
            if game.world.settlers.indices.contains(active) {
                let p = game.world.place(of: active), q = CGPoint(x: CGFloat(p.x + 20) / 5 * cell, y: CGFloat(p.y + 15) / 5 * cell)
                let d = CGRect(x: q.x - 9, y: q.y - 9, width: 18, height: 18)
                c.fill(Path(ellipseIn: d), with: .color(.white)); c.fill(Path(ellipseIn: d.insetBy(dx: 4, dy: 4)), with: .color(.player(active))); c.stroke(Path(ellipseIn: d), with: .color(.white), lineWidth: 1.5)
            }
        }.frame(width: cell * 8, height: cell * 6).padding(11).card()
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
            case .approach, .event: EmptyView()
            case .gather: if let w = game.wave { counter(w).padding(.top, 88) }
            case .summary: Text("The harvest is in").font(.sign(42)).titled().padding(.top, 88).arrive()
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
        return VStack(spacing: 4) {
            Text("PRODUCTION").font(.sign(68)).tracking(22).padding(.leading, 22)
            Text(n == 0 ? "Nobody has a hauler at work yet" : n == 1 ? "One hauler goes to work" : "\(n) haulers go to work").font(.text(26, .bold))
        }.titled().padding(.top, 150).arrive()
    }

    private func counter(_ w: (resource: Resource, total: Int)) -> some View {
        HStack(spacing: 18) {
            Goods(r: w.resource, size: 56)
            Text(w.resource.displayName).font(.sign(34))
            Text("\(w.total)").font(.sign(44)).monospacedDigit().foregroundStyle(Color.go).frame(minWidth: 64)
        }.padding(.horizontal, 30).padding(.vertical, 6).card(corner: 12)
    }

    /// A headline along the bottom, so the map stays free for the disaster itself.
    private func news(_ e: GlobalEvent) -> some View {
        let spec = EventTable.spec(e), good = [.solarFlare, .tradeConvoy, .strays].contains(e), mixed = [.causticShowers, .meteorImpact].contains(e)
        return HStack(alignment: .center, spacing: 24) {
            VStack(alignment: .leading, spacing: 3) {
                Text(spec.title).font(.sign(36)).foregroundStyle(good ? Color.brass : Color.rust).lineLimit(1).fixedSize()
                Text(spec.text).font(.text(21, .bold)).foregroundStyle(Color.soft).frame(width: 640, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            }
            Text(game.eventOutcome ?? spec.effect).font(.text(23)).foregroundStyle(.white).multilineTextAlignment(.center).frame(width: 350).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 18).padding(.vertical, 14).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(game.eventOutcome == nil ? Color.ink : (good ? .go : mixed ? Color(hex: 0x9A6312) : .stop)))
            faster
        }.padding(.leading, 30).padding(.trailing, 20).padding(.vertical, 18).card(corner: 12).arrive()
    }

    private var faster: some View {
        Push(title: game.hurrying ? "Hurrying" : "Faster", key: game.hurrying ? nil : "SPACE", color: .soft, size: 20) { game.advance() }
    }

    // MARK: Results

    private var results: some View {
        VStack(spacing: 14) {
            if let line = game.eventOutcome, let e = game.event {
                (Text(EventTable.spec(e).title).foregroundColor(.sun) + Text("   " + line).foregroundColor(.white)).font(.text(21, .black)).lineLimit(1)
                    .padding(.horizontal, 24).padding(.vertical, 9).card(.ink)
            }
            HStack(alignment: .bottom, spacing: 14) { ForEach(s.players) { p in column(p).arrive(0.10 * Double(p.id)) } }
            Push(title: "To the market", key: "SPACE", size: 27) { game.advance() }
        }
    }

    private func column(_ p: Player) -> some View {
        let h = s.lastHarvest?.perPlayer.first { $0.playerID == p.id }
        let goods = Resource.allCases
        let stalled = h?.stalledHaulers.count ?? 0
        return VStack(spacing: 7) {
            HStack(spacing: 11) {
                Face(race: p.race, player: p.id, size: 54)
                Text(p.name).font(.text(21, .black)).lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                Caption("in stock")
            }
            ForEach(goods) { r in
                let made = h?.produced[r] ?? 0, have = p.amount(r), short = have < s.need(of: r, playerID: p.id)
                HStack(spacing: 8) {
                    Goods(r: r, size: 34)
                    Text(made > 0 ? "+\(made)" : "–").font(.text(25)).monospacedDigit().foregroundStyle(made > 0 ? Color.go : .soft).lineLimit(1).fixedSize().frame(width: 58, alignment: .leading)
                    Text(losses(h, r)).font(.text(16, .bold)).foregroundStyle((h?.stolen?[r] ?? 0) + (h?.spoiled[r] ?? 0) > 0 ? Color.stop : .soft).lineLimit(1).minimumScaleFactor(0.85)
                    Spacer(minLength: 0)
                    Text("\(have)").font(.text(23, .black)).foregroundStyle(short ? .white : Color.ink).frame(minWidth: 30).padding(.horizontal, 8).padding(.vertical, 2)
                        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(short ? Color.stop : .ink.opacity(0.07)))
                }.frame(height: 37)
            }
            Text(stalled > 0 ? "\(stalled) hauler\(stalled == 1 ? "" : "s") without power" : " ").font(.text(16, .black)).foregroundStyle(Color.stop)
        }.padding(.horizontal, 15).padding(.top, 16).padding(.bottom, 8).frame(width: 334).card(edge: .player(p.id))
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
                Text("\(r.displayName) market").font(.sign(28))
                if f.stage == .closed { Text(f.tradeCount == 0 ? "nothing sold" : "\(f.tradeCount) sold").font(.text(24, .bold)).foregroundStyle(Color.soft) }
            } else if case .land(let id) = f.kind {
                Text(f.stage == .closed ? (f.winner.map { "Sold to \(s.players[$0].name)" } ?? "No buyers") : "Land auction").font(.sign(28)).lineLimit(1).fixedSize()
                LandFacts(t: s.plots[id].terrain, vein: s.plots[id].surveyed ? s.plots[id].lumiteQuality : nil, crater: s.plots[id].crater == true).frame(height: 44)
            }
            if f.stage != .closed {
                Meter(value: f.timer / max(0.1, f.timerTotal), color: f.timer < 5 ? .stop : .go, height: 9).frame(width: 200)
                if let r = f.resource, r != .lumite {
                    let left = f.depotSells == nil ? 0 : s.depotStock[r] ?? 0
                    Text(left == 0 ? "Depot sold out" : "Depot has \(left)").font(.text(19, .black)).foregroundStyle(left == 0 ? Color.stop : .ink).monospacedDigit().fixedSize()
                }
                if f.resource == nil, f.stage == .trading { Text(f.timer > TradingFloor.lastCall ? (f.bestBuyer().map { "\(s.players[$0].name) leads" } ?? "no bids yet") : f.bestBuyer() == nil ? "last chance" : f.timer > 2.6 ? "Going once" : f.timer > 1.3 ? "Going twice" : "Last call").font(.text(19, .black)).foregroundStyle(f.timer > TradingFloor.lastCall ? Color.soft : .stop).lineLimit(1).frame(width: 190, alignment: .leading) }
                if f.resource != nil { Text(f.stage == .declare ? "choose your side" : (f.sinceTrade < 0.8 ? "slow motion" : "until closing")).font(.text(17, .bold)).foregroundStyle(Color.soft).frame(width: 140, alignment: .leading) }
            }
        }.padding(.horizontal, 24).padding(.vertical, 8).card()
    }

    private var choices: some View {
        HStack(spacing: 18) { ForEach(0..<game.humans, id: \.self) { choice(s.players[$0]) } }
    }

    private func choice(_ p: Player) -> some View {
        let r = f.resource ?? .grain, have = p.amount(r), need = f.need[p.id], keys = Controls.sideKeys(p.id, humans: game.humans), small = game.humans > 2
        func side(_ role: TradingFloor.Role, _ title: String, _ key: String, _ color: Color, _ ok: Bool) -> some View {
            let on = f.roles[p.id] == role
            return Button(action: { game.choose(p.id, role) }) {
                HStack(spacing: 10) { if !small || on { KeyCap(text: key, size: small ? 15 : 18, light: on) }; Text(title).font(.text(small ? 18 : 25)).lineLimit(1).fixedSize().foregroundStyle(on ? .white : (ok ? Color.ink : Color.soft.opacity(0.6))) }
                    .padding(.horizontal, small ? 9 : 22).padding(.vertical, 10).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(on ? color : .white.opacity(0.7))).overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.ink.opacity(on ? 0 : 0.15), lineWidth: 1))
            }.buttonStyle(PlainPress())
        }
        let advice = have < need ? "You need \(need - have) more for next round" : have > need ? (need > 0 ? "\(have - need) to spare, keep \(need)" : "You can sell all \(have)") : (need == 0 ? "You don't need any" : "Exactly enough")
        return VStack(spacing: 12) {
            HStack(spacing: 14) { Face(race: p.race, player: p.id, size: 58); VStack(alignment: .leading) { Text("You have \(have) \(r.displayName)").font(.text(small ? 19 : 25, .black)); Text(advice).font(.text(small ? 16 : 20, .bold)).foregroundStyle(have < need ? Color.stop : .soft) } }
            HStack(spacing: 10) {
                side(.buy, "Buy", keys.0, Color.go, r != .lumite)
                side(.out, "Watch", Controls.secondKey(p.id), Color(hex: 0x56626A, 0.999), true)
                side(.sell, "Sell", keys.1, Color.rust, have > 0)
            }
            if f.ready[p.id] { Text("Ready").font(.text(24, .black)).foregroundStyle(Color.go).frame(height: 54) } else { Push(title: "Ready", key: Controls.fireKey(p.id), size: small ? 18 : 24) { game.ready(p.id) } }
        }.padding(22).card(corner: 12, edge: .player(p.id)).arrive()
    }

    private var hints: some View {
        HStack(spacing: 14) {
            ForEach((0..<game.humans).filter { f.roles[$0] != .out }, id: \.self) { i in
                let p = s.players[i], keys = Controls.sideKeys(i, humans: game.humans), buying = f.roles[i] == .buy
                HStack(spacing: 12) {
                    Dot(player: i, size: 18)
                    if let r = f.resource { stock(p, r) }
                    if f.guarding[i] { Text("You need the rest yourself. Let go and press \(keys.0) again to sell it anyway").font(.text(19, .black)).foregroundStyle(Color.stop) }
                    else if !buying, let r = f.resource, p.amount(r) == 0 { Text("all sold").font(.text(20, .black)).foregroundStyle(Color.go) }
                    else {
                        KeyCap(text: buying ? keys.1 : keys.0, size: 18); Text(buying ? "offer more" : "ask less").font(.text(20, .bold))
                        if game.humans < 3 { KeyCap(text: buying ? keys.0 : keys.1, size: 18); Text("step back").font(.text(20, .bold)).foregroundStyle(Color.soft) }
                    }
                }.padding(.horizontal, 20).padding(.top, 13).padding(.bottom, 9).card(edge: .player(i))
            }
        }
    }

    /// One pip per unit; underlined is what you need yourself.
    private func stock(_ p: Player, _ r: Resource) -> some View {
        let have = p.amount(r), need = f.need[p.id]
        return HStack(spacing: 3) {
            ForEach(0..<min(14, max(have, need)), id: \.self) { i in
                RoundedRectangle(cornerRadius: 3, style: .continuous).fill(i < have ? Color.resource(r) : .ink.opacity(0.12)).frame(width: 12, height: 22).overlay(alignment: .bottom) { if i < need { Capsule().fill(Color.stop).frame(height: 3).offset(y: 6) } }
            }
            Text("\(have)").font(.text(22, .black)).padding(.leading, 4)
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
                Text(game.humans > 1 ? "\(l.entries[0].name) leads" : ["You are in the lead", "Second place", "Third place", "Last place: you build first next round"][place])
                    .font(.sign(42)).titled().padding(.top, 92).arrive()
                Spacer()
                HStack(alignment: .bottom, spacing: 14) { ForEach(Array(l.entries.enumerated()), id: \.offset) { i, e in entry(i, e).arrive(0.10 * Double(i)) } }
                HStack(spacing: 26) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Colony \(Int(Float(l.colonyScore) * grown).formatted(.number.locale(Locale(identifier: "en_US"))))").font(.text(25, .black))
                        if let x = l.shortage { Text("Careful: \(x.displayName) is running out on all of Velia").font(.text(19, .bold)).foregroundStyle(Color.stop) }
                        else { Text(townNews).font(.text(19, .bold)).foregroundStyle(Color.soft) }
                    }
                    Push(title: s.isFinalRound ? "The ship is here" : "Next month", key: "SPACE", size: 26) { game.advance() }
                }.padding(.horizontal, 28).padding(.vertical, 14).card(corner: 12).padding(.top, 12).padding(.bottom, 24)
            }
        }
    }
    private var grown: Float { min(1, max(0, (game.ledgerTime - 0.2) / 1.4)) }
    private var townNews: String { ["Haven is four shops and a campfire", "Haven has a fountain now", "Street lights in Haven", "Haven opens an observatory", "Haven is a city, by local standards"][s.townLevel] }
    private func entry(_ rank: Int, _ e: ScoreEntry) -> some View {
        let p = s.players[e.playerID]
        func row(_ name: String, _ v: Int) -> some View { HStack { Text(name).font(.text(17, .bold)).foregroundStyle(Color.soft); Spacer(); Text(money(v)).font(.text(18, .black)) } }
        return VStack(spacing: 5) {
            HStack(spacing: 10) {
                Text("\(rank + 1)").font(.sign(34)).foregroundStyle(rank == 0 ? Color.brass : .soft)
                Face(race: e.race, player: e.playerID, size: 58)
                VStack(alignment: .leading, spacing: 0) { Text(e.name).font(.text(18)).lineLimit(1).fixedSize(); Text(Int(Float(e.score) * grown).formatted(.number.locale(Locale(identifier: "en_US")))).font(.sign(30)).monospacedDigit() }
                Spacer(minLength: 0)
            }
            row("Cash", e.money); row("Land (\(e.plotCount))", e.plotCount * Rules.landScorePerPlot); row("Haulers", e.haulerInvestment); row("Goods", e.goodsValue)
            if !p.isAI, let c = p.contract { Text(c.done ? "Contract done  +$\(c.reward)" : "Contract missed").font(.text(17)).foregroundStyle(c.done ? Color.go : .soft).padding(.top, 2) }
        }.padding(15).padding(.top, 3).frame(width: 320).card(edge: .player(e.playerID))
    }
}

/// A film: one line of text and a way to skip it.
struct FilmView: View {
    var caption: String
    var fade = 1.0
    var size: CGFloat = 32
    var skip: () -> Void
    var body: some View {
        VStack {
            HStack { Spacer(); Push(title: "Skip", key: "SPACE", color: .soft, size: 20, action: skip) }.padding(28)
            Spacer()
            Text(caption).font(.sign(size)).multilineTextAlignment(.center).foregroundStyle(Color.cream).shadow(color: .black.opacity(0.7), radius: 6, y: 1).frame(maxWidth: 1150).opacity(fade).padding(.bottom, 54)
        }
        .frame(maxWidth: .infinity)
        .background(VStack { Spacer(); LinearGradient(colors: [.clear, Color(hex: 0x0B1319, 0.72)], startPoint: .top, endPoint: .bottom).frame(height: 230) }.padding(-40))
    }
}

struct FinaleView: View {
    @ObservedObject var game: Game
    var s: GameState
    var body: some View {
        VStack(spacing: 14) {
            if let e = s.ending {
                VStack(spacing: 12) {
                    HStack(spacing: 14) { ForEach(0..<5) { i in Image(systemName: "star.fill").font(.system(size: 30)).foregroundStyle(i < game.stars ? Color.sun : .ink.opacity(0.13)) } }
                    Text(e.title).font(.sign(44)).foregroundStyle(Color.rust)
                    Text(e.text).font(.text(24, .bold)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                }.padding(.horizontal, 40).padding(.vertical, 24).frame(width: 1000).card(corner: 14).padding(.top, 22).arrive()
                Spacer()
                HStack(spacing: 14) {
                    ForEach(Array(s.ranking().enumerated()), id: \.offset) { i, id in
                        HStack(spacing: 10) { Text("\(i + 1)").font(.sign(26)); Face(race: s.players[id].race, player: id, size: 54); VStack(alignment: .leading, spacing: 0) { Text(s.players[id].name).font(.text(18, .black)).lineLimit(1).minimumScaleFactor(0.7); Text(s.players[id].score.formatted(.number.locale(Locale(identifier: "en_US")))).font(.text(25, .black)) } }
                            .padding(.horizontal, 16).padding(.vertical, 9).frame(width: 286, alignment: .leading).card(i == 0 ? Color(hex: 0xF6E3B4) : .cream, edge: .player(id)).arrive(0.2 + 0.1 * Double(i))
                    }
                }
                Push(title: "Back to the title screen", key: "SPACE", size: 24) { game.advance() }.padding(.bottom, 24).padding(.top, 8)
            }
        }
    }
}
