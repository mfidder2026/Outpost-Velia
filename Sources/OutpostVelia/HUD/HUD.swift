import SwiftUI
import GameCore

/// Everything flat that is drawn over the 3D stage. Laid out for 1440 x 900
/// and scaled to the window, so it reads the same on every screen.
struct HUD: View {
    @ObservedObject var game: Game
    var body: some View {
        GeometryReader { g in
            let scale = max(0.5, min(g.size.width / 1440, g.size.height / 900))
            ZStack {
                content
                if let t = game.toast, game.overlay == nil {
                    VStack { Text(t.text).font(.text(24)).foregroundStyle(.white).padding(.horizontal, 28).padding(.vertical, 12).card(t.good ? .go : .stop); Spacer() }
                        .padding(.top, 186).opacity(Double(min(1, (2.6 - t.age) * 4)))
                }
                if game.curtain > 0 { Rectangle().fill(Color(hex: 0x0B1319)).padding(-40).opacity(Double(smooth(game.curtain))) }
                if game.overlay == .pause { PauseView(game: game) }
                if game.overlay == .help { HelpView(game: game) }
                if game.overlay == .scores { ScoresView(game: game) }
            }
            .frame(width: g.size.width / scale, height: g.size.height / scale)
            .scaleEffect(scale)
            .frame(width: g.size.width, height: g.size.height)
        }
        .ignoresSafeArea()
        .foregroundStyle(Color.ink)
        .environment(\.colorScheme, .light)
    }

    @ViewBuilder private var content: some View {
        switch game.screen {
        case .title: TitleView(game: game)
        case .setup: SetupView(game: game)
        case .cast: CastView(game: game)
        case .prologue: PrologueView(game: game)
        case .play: if let s = game.state { PlayView(game: game, s: s) }
        }
    }
}

// MARK: - Before the game

struct Logo: View {
    var body: some View {
        VStack(spacing: 4) {
            Text("OUTPOST").font(.custom("Futura-Medium", fixedSize: 33)).tracking(30).padding(.leading, 30)
            Text("VELIA").font(.custom("Futura-Medium", fixedSize: 150)).tracking(34).padding(.leading, 34).frame(height: 138)
            // Three fine stripes, as on every good paperback of the seventies.
            HStack(spacing: 6) { ForEach([UInt32(0xC4501F), 0xE0A63A, 0x2E8C80], id: \.self) { Rectangle().fill(Color(hex: $0)).frame(width: 196, height: 3) } }
        }.foregroundStyle(Color.cream).shadow(color: .ink.opacity(0.45), radius: 14, y: 2)
    }
}

struct TitleView: View {
    @ObservedObject var game: Game
    var body: some View {
        ZStack {
        // The sky deepens towards the top, so the name of the game stands out.
        VStack { LinearGradient(colors: [Color(hex: 0x10222E, 0.78), Color(hex: 0x10222E, 0.42), .clear], startPoint: .top, endPoint: .bottom).frame(height: 470); Spacer() }.padding(-40)
        VStack(spacing: 0) {
            Logo().padding(.top, 46).arrive()
            Text("Twelve months. Four settlers. One world nobody was watching.").font(.text(22, .bold)).tracking(0.4).foregroundStyle(Color.cream).shadow(color: .ink.opacity(0.7), radius: 6, y: 1).padding(.top, 20).arrive(0.25)
            Spacer()
            if let n = game.notice { Text(n).font(.text(19, .bold)).padding(.horizontal, 24).padding(.vertical, 12).card(Color(hex: 0xF0D3C4)).padding(.bottom, 16) }
            HStack(spacing: 22) {
                Push(title: "New game", key: "SPACE", size: 29) { game.newGame() }
                if game.hasSave { Push(title: "Continue", color: .sky, size: 29) { game.resume() } }
                Push(title: "High scores", color: .soft, size: 29) { game.overlay = .scores }
                Push(title: "How to play", color: .soft, size: 29) { game.overlay = .help }
            }.padding(.bottom, 52).arrive(0.45)
        }
        }
    }
}

struct SetupView: View {
    @ObservedObject var game: Game
    private func option<T: Equatable>(_ value: T, _ current: T, _ title: String, _ detail: String, width: CGFloat, _ pick: @escaping () -> Void) -> some View {
        Button(action: { pick(); Jukebox.shared.play(.button); game.objectWillChange.send() }) {
            let on = value == current, shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
            VStack(spacing: 5) {
                Text(title).font(.text(24)).foregroundStyle(on ? Color.white : .ink)
                Text(detail).font(.text(17, .semibold)).foregroundStyle(on ? Color.white.opacity(0.86) : .soft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }.padding(.horizontal, 14).frame(width: width, height: 112)
                .background(shape.fill(on ? Color.sky : .white.opacity(0.75))).overlay(shape.strokeBorder(Color.ink.opacity(on ? 0 : 0.14), lineWidth: 1))
        }.buttonStyle(PlainPress())
    }
    var body: some View {
        VStack(spacing: 20) {
            Text("A new colony").font(.sign(46))
            HStack(spacing: 18) {
                option(GameMode.beginner, game.mode, "Short charter", "6 rounds, about 20 minutes.\nCheap haulers, some land auctions.", width: 300) { game.mode = .beginner }
                option(GameMode.standard, game.mode, "Full year", "12 rounds, about 45 minutes.\nLand auctions every month.", width: 300) { game.mode = .standard }
                option(GameMode.tournament, game.mode, "Lumite rush", "12 rounds. More Lumite,\nand raiders who want it.", width: 300) { game.mode = .tournament }
            }
            HStack(spacing: 34) {
                VStack(spacing: 10) {
                    Caption("Players at this Mac")
                    HStack(spacing: 12) { ForEach(1..<5) { n in option(n, game.humans, "\(n)", ["you vs 3", "+ 2 rivals", "+ 1 rival", "just you"][n - 1], width: 112) { game.humans = n } } }
                }
                VStack(spacing: 10) {
                    Caption("Computer rivals")
                    HStack(spacing: 12) {
                        option(AIDifficulty.easy, game.difficulty, "Lenient", "still learning", width: 122) { game.difficulty = .easy }
                        option(AIDifficulty.normal, game.difficulty, "Shrewd", "a fair fight", width: 122) { game.difficulty = .normal }
                        option(AIDifficulty.hard, game.difficulty, "Ruthless", "good luck", width: 152) { game.difficulty = .hard }
                    }
                }
            }
            HStack(spacing: 22) {
                Push(title: "Back", key: "ESC", color: .soft) { game.backToTitle() }
                Push(title: "Choose your settler", key: "SPACE") { game.chooseCast() }
            }.padding(.top, 8)
        }.padding(.horizontal, 48).padding(.vertical, 34).card(corner: 14).arrive()
    }
}

struct CastView: View {
    @ObservedObject var game: Game
    var body: some View {
        let race = Race.allCases[game.browsing]
        ZStack {
            VStack {
                Text(game.humans > 1 ? "Player \(game.picks.count + 1): choose your settler" : "Choose your settler").font(.sign(42)).titled().padding(.top, 34)
                Spacer()
                HStack(spacing: 16) {
                    Push(symbol: "chevron.left", color: .soft, size: 29) { game.browse(-1) }
                    Push(title: "Sign on", key: "SPACE", size: 29) { game.pick() }
                    Push(symbol: "chevron.right", color: .soft, size: 29) { game.browse(1) }
                }.padding(.bottom, 40)
            }
            HStack {
                Spacer()
                VStack(alignment: .leading, spacing: 12) {
                    Text(race.settlerName).font(.sign(44)).lineLimit(1).minimumScaleFactor(0.6)
                    Caption("the \(race.displayName)", color: .rust)
                    Text(race.blurb).font(.text(22, .semibold)).fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(race.talentName).font(.text(22))
                        Text(race.talent).font(.text(20, .semibold)).fixedSize(horizontal: false, vertical: true)
                    }.padding(18).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.ink.opacity(0.06)))
                }.padding(30).frame(width: 450).card(corner: 12).padding(.trailing, 70)
            }
        }
    }
}

struct PrologueView: View {
    @ObservedObject var game: Game
    var body: some View {
        VStack {
            HStack { Spacer(); Push(title: "Skip", key: "ESC", color: .soft, size: 20) { game.finishPrologue() } }.padding(28)
            Spacer()
            Text(Story.prologue[min(game.line, Story.prologue.count - 1)])
                .font(.text(31, .bold)).lineSpacing(5).foregroundStyle(Color.cream).shadow(color: .black.opacity(0.7), radius: 6, y: 1).multilineTextAlignment(.center)
                .frame(maxWidth: 1080).opacity(Double(min(1, game.captionTime * 1.6))).padding(.bottom, 56)
        }
        .background(VStack { Spacer(); LinearGradient(colors: [.clear, Color(hex: 0x0B1319, 0.60), Color(hex: 0x0B1319, 0.86)], startPoint: .top, endPoint: .bottom).frame(height: 330) }.padding(-40))
    }
}

// MARK: - Pause and help

struct PauseView: View {
    @ObservedObject var game: Game
    private func volume(_ name: String, _ value: Binding<Float>) -> some View {
        HStack(spacing: 12) {
            Text(name).font(.text(22)).frame(width: 96, alignment: .leading)
            ForEach(0..<6) { i in
                Button(action: { value.wrappedValue = Float(i) / 5; Jukebox.shared.play(.button) }) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous).fill(i > 0 && Float(i) / 5 <= value.wrappedValue + 0.01 ? Color.go : .ink.opacity(0.12)).frame(width: 34, height: 26)
                        .overlay { if i == 0 { Image(systemName: "speaker.slash.fill").font(.system(size: 13)).foregroundStyle(Color.soft) } }
                }.buttonStyle(PlainPress())
            }
        }
    }
    var body: some View {
        ZStack {
            Color(hex: 0x0B1319, 0.55).padding(-40)
            VStack(spacing: 18) {
                Text("Paused").font(.sign(44))
                volume("Music", game.volumes.music); volume("Sounds", game.volumes.effects)
                Push(title: "Keep playing", key: "ESC") { game.escape() }.padding(.top, 8)
                Push(title: "How to play", color: .soft) { game.overlay = .help }
                Push(title: "Leave for the title screen", color: .stop) { game.showTitle() }
                Text("Your game is saved at the start of every round.").font(.text(17, .semibold)).foregroundStyle(Color.soft)
            }.padding(44).card(corner: 14).arrive()
        }
    }
}

/// The best results at this Mac, one list for every kind of game.
struct ScoresView: View {
    @ObservedObject var game: Game
    private func list(_ mode: GameMode, _ title: String) -> some View {
        let top = game.scores.top(mode)
        return VStack(spacing: 7) {
            Text(title).font(.sign(27)).foregroundStyle(Color.rust).padding(.bottom, 4)
            ForEach(0..<HighScores.length, id: \.self) { i in
                let e = i < top.count ? top[i] : nil, new = e.map { game.fresh.contains($0.id) } ?? false
                HStack(spacing: 10) {
                    Text("\(i + 1)").font(.sign(22)).foregroundStyle(i == 0 ? Color.brass : .soft).frame(width: 26, alignment: .trailing)
                    if let e {
                        Face(race: e.race, player: 0, size: 38)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(e.name).font(.text(20)).lineLimit(1).minimumScaleFactor(0.75)
                            Text("\(["1st", "2nd", "3rd", "4th"][min(3, max(0, e.place - 1))]) with \(e.race.settlerName)").font(.text(15, .semibold)).foregroundStyle(Color.soft).lineLimit(1).minimumScaleFactor(0.9)
                        }
                        Spacer(minLength: 0)
                        Text(e.score.formatted(.number.locale(Locale(identifier: "en_US")))).font(.text(22)).monospacedDigit().foregroundStyle(Color.go)
                    } else { Text("–").font(.text(20)).foregroundStyle(Color.soft); Spacer(minLength: 0) }
                }.padding(.horizontal, 12).frame(width: 370, height: 54)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(new ? Color(hex: 0xF6E3B4) : .ink.opacity(0.05)))
            }
        }
    }
    var body: some View {
        ZStack {
            Color(hex: 0x0B1319, 0.55).padding(-40)
            VStack(spacing: 20) {
                Text("High scores").font(.sign(42))
                HStack(alignment: .top, spacing: 26) { list(.beginner, "Short charter"); list(.standard, "Full year"); list(.tournament, "Lumite rush") }
                Push(title: "Close", key: "ESC") { game.escape() }
            }.padding(36).card(corner: 14).arrive()
        }
    }
}

/// Sign here: the name that goes on the list.
struct NameView: View {
    @ObservedObject var game: Game
    var s: GameState
    var body: some View {
        if let who = game.signing.first {
            let p = s.players[who.player], rank = game.scores.rank(of: who.entry) ?? 1
            ZStack {
                Color(hex: 0x0B1319, 0.45).padding(-40)
                VStack(spacing: 18) {
                    Text(rank == 1 ? "A new record" : "Number \(rank) on the list").font(.sign(42)).foregroundStyle(Color.rust)
                    HStack(spacing: 16) { Face(race: p.race, player: p.id, size: 84); Text(p.score.formatted(.number.locale(Locale(identifier: "en_US")))).font(.sign(52)).monospacedDigit() }
                    Text(game.humans > 1 ? "\(p.name): type your own name" : "Type your name").font(.text(22, .bold)).foregroundStyle(Color.soft)
                    HStack(spacing: 3) {
                        Text(game.typedName.isEmpty ? p.name : game.typedName).font(.text(34)).foregroundStyle(game.typedName.isEmpty ? Color.soft.opacity(0.5) : .ink).lineLimit(1)
                        Rectangle().fill(Color.rust).frame(width: 3, height: 38).opacity(Int(game.ledgerTime * 2) % 2 == 0 ? 1 : 0.15)
                    }.frame(width: 460, height: 66).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white)).overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.ink.opacity(0.25), lineWidth: 1))
                    Push(title: "Save", key: "RETURN", size: 26) { game.sign() }
                }.padding(40).card(corner: 14, edge: .player(p.id)).arrive()
            }
        }
    }
}

struct HelpView: View {
    @ObservedObject var game: Game
    private func step(_ n: String, _ title: String, _ text: String, _ color: Color) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text(n).font(.sign(34)).foregroundStyle(color).frame(width: 34, alignment: .trailing)
            VStack(alignment: .leading, spacing: 3) { Text(title).font(.text(23, .black)); Text(text).font(.text(18, .semibold)).fixedSize(horizontal: false, vertical: true) }
        }.frame(width: 560, alignment: .leading)
    }
    var body: some View {
        ZStack {
            Color(hex: 0x0B1319, 0.55).padding(-40)
            VStack(spacing: 22) {
                Text("How to play").font(.sign(42))
                HStack(alignment: .top, spacing: 40) {
                    VStack(alignment: .leading, spacing: 18) {
                        step("1", "Claim land", "A light moves over the map. Press Fire when it is on the plot you want. River land is best for Grain, mountains for Ferrite, plains for Voltite.", .go)
                        step("2", "Build", "Walk into a shop to buy a hauler, lead it to your plot and press Fire. Let go on other land and it runs off. Time left? Press E on any plot to survey it for Lumite, or end your turn at the Saloon: the earlier, the more it pays.", .sky)
                        step("3", "Production", "Watch your plots fill up. Haulers need 1 Voltite each, except the Voltite ones. From round 2 on, look out for quakes, meteors and raiders. A meteor crater is the richest ground there is.", .rust)
                    }
                    VStack(alignment: .leading, spacing: 18) {
                        step("4", "Trade by walking", "Where you stand is your price. Buyers walk right to offer more, sellers walk left to ask less. Meet somebody and goods change hands. The Depot waits at both ends.", .stop)
                        step("5", "Keep enough yourself", "No Grain means a short turn. No Voltite means haulers stand still. The bars show what you need next round.", Color(hex: 0x6E4596))
                        step("6", "Win together, win alone", "Highest score wins: cash, land, haulers and goods. But if the colony does badly, the ending does too.", Color(hex: 0x9A7212))
                    }
                }
                HStack(spacing: 26) {
                    ForEach(0..<4) { i in VStack(spacing: 8) { Text("Player \(i + 1)").font(.text(18)).foregroundStyle(Color(hex: Paint.players[i])); HStack(spacing: 6) { KeyCap(text: ["WASD / arrows", "Arrows", "TFGH", "IJKL"][i], size: 15); KeyCap(text: Controls.fireKey(i), size: 15); KeyCap(text: Controls.secondKey(i), size: 15) } } }
                }
                Push(title: "Got it", key: "ESC") { game.escape() }
            }.padding(38).card(corner: 14).arrive()
        }
    }
}
