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
                    VStack { Text(t.text).font(.round(26, .black)).foregroundStyle(.white).padding(.horizontal, 30).padding(.vertical, 12).card(t.good ? .go : .stop, corner: 30); Spacer() }
                        .padding(.top, 186).opacity(Double(min(1, (2.6 - t.age) * 4)))
                }
                if game.curtain > 0 { Rectangle().fill(Color(hex: 0x3B2A6B)).padding(-40).opacity(Double(game.curtain)) }
                if game.overlay == .pause { PauseView(game: game) }
                if game.overlay == .help { HelpView(game: game) }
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
        VStack(spacing: -14) {
            Text("OUTPOST").font(.system(size: 54, weight: .black, design: .rounded)).tracking(22).foregroundStyle(Color.cream).outlined(3).padding(.leading, 22)
            Text("VELIA").font(.system(size: 176, weight: .black, design: .rounded)).tracking(4)
                .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFFE66D), Color(hex: 0xFF9F45), Color(hex: 0xFF5C7A)], startPoint: .top, endPoint: .bottom)).outlined(5)
        }
    }
}

struct TitleView: View {
    @ObservedObject var game: Game
    var body: some View {
        VStack(spacing: 0) {
            Logo().padding(.top, 28)
            Text("A planet, four aliens and a lot of stubborn robots").font(.round(25, .bold)).foregroundStyle(.white).outlined(2)
            Spacer()
            if let n = game.notice { Text(n).font(.round(19, .bold)).padding(.horizontal, 24).padding(.vertical, 12).card(Color(hex: 0xFFE1DC)).padding(.bottom, 16) }
            HStack(spacing: 22) {
                Chunky(title: "New game", key: "SPACE", size: 32) { game.newGame() }
                if game.hasSave { Chunky(title: "Continue", color: .sky, size: 32) { game.resume() } }
                Chunky(title: "How to play", color: Color(hex: 0xFF8A3D), size: 32) { game.overlay = .help }
            }.padding(.bottom, 46)
        }
    }
}

struct SetupView: View {
    @ObservedObject var game: Game
    private func option<T: Equatable>(_ value: T, _ current: T, _ title: String, _ detail: String, width: CGFloat, _ pick: @escaping () -> Void) -> some View {
        Button(action: { pick(); Jukebox.shared.play(.button); game.objectWillChange.send() }) {
            VStack(spacing: 5) {
                Text(title).font(.round(25, .black))
                Text(detail).font(.round(17, .semibold)).foregroundStyle(value == current ? Color.ink : .soft).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }.padding(.horizontal, 14).frame(width: width, height: 112).card(value == current ? .sun : .white, corner: 20)
        }.buttonStyle(PlainPress())
    }
    var body: some View {
        VStack(spacing: 20) {
            Text("A new colony").font(.round(52, .black))
            HStack(spacing: 18) {
                option(GameMode.beginner, game.mode, "First steps", "6 rounds, about 20 minutes.\nCheap haulers, more time.", width: 300) { game.mode = .beginner }
                option(GameMode.standard, game.mode, "Full year", "12 rounds, about 45 minutes.\nLand auctions every month.", width: 300) { game.mode = .standard }
                option(GameMode.tournament, game.mode, "Crystal rush", "12 rounds, with hidden\nLumite to find and sell.", width: 300) { game.mode = .tournament }
            }
            HStack(spacing: 34) {
                VStack(spacing: 10) {
                    Text("Players at this Mac").font(.round(21))
                    HStack(spacing: 12) { ForEach(1..<5) { n in option(n, game.humans, "\(n)", ["you vs 3", "+ 2 rivals", "+ 1 rival", "just you"][n - 1], width: 112) { game.humans = n } } }
                }
                VStack(spacing: 10) {
                    Text("Computer rivals").font(.round(21))
                    HStack(spacing: 12) {
                        option(AIDifficulty.easy, game.difficulty, "Kind", "learning", width: 122) { game.difficulty = .easy }
                        option(AIDifficulty.normal, game.difficulty, "Clever", "fair fight", width: 122) { game.difficulty = .normal }
                        option(AIDifficulty.hard, game.difficulty, "Ruthless", "good luck", width: 152) { game.difficulty = .hard }
                    }
                }
            }
            HStack(spacing: 22) {
                Chunky(title: "Back", key: "ESC", color: .soft) { game.backToTitle() }
                Chunky(title: "Choose your settler", key: "SPACE") { game.chooseCast() }
            }.padding(.top, 8)
        }.padding(.horizontal, 44).padding(.vertical, 30).card(corner: 36)
    }
}

struct CastView: View {
    @ObservedObject var game: Game
    var body: some View {
        let race = Race.allCases[game.browsing]
        ZStack {
            VStack {
                Text(game.humans > 1 ? "Player \(game.picks.count + 1), who are you?" : "Who are you?").font(.round(46, .black)).foregroundStyle(.white).outlined(3).padding(.top, 34)
                Spacer()
                HStack(spacing: 20) {
                    Chunky(title: "◀", color: .sky) { game.browse(-1) }
                    Chunky(title: "That's me!", key: "SPACE", size: 32) { game.pick() }
                    Chunky(title: "▶", color: .sky) { game.browse(1) }
                }.padding(.bottom, 40)
            }
            HStack {
                Spacer()
                VStack(alignment: .leading, spacing: 12) {
                    Text(race.settlerName).font(.round(50, .black)).lineLimit(1).minimumScaleFactor(0.6)
                    Text("the \(race.displayName)").font(.round(25, .bold)).foregroundStyle(Color.soft)
                    Text(race.blurb).font(.round(22, .semibold)).fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(race.talentName).font(.round(24, .black))
                        Text(race.talent).font(.round(20, .semibold)).fixedSize(horizontal: false, vertical: true)
                    }.padding(18).frame(maxWidth: .infinity, alignment: .leading).background(RoundedRectangle(cornerRadius: 18).fill(Color.sun.opacity(0.55)))
                }.padding(30).frame(width: 450).card(corner: 32).padding(.trailing, 70)
            }
        }
    }
}

struct PrologueView: View {
    @ObservedObject var game: Game
    var body: some View {
        VStack {
            HStack { Spacer(); Chunky(title: "Skip", key: "ESC", color: .soft, size: 20) { game.finishPrologue() } }.padding(28)
            Spacer()
            Text(Story.prologue[min(game.line, Story.prologue.count - 1)])
                .font(.round(34, .bold)).foregroundStyle(.white).multilineTextAlignment(.center).outlined(2.5, Color(hex: 0x2B1C5A))
                .frame(maxWidth: 1180).opacity(Double(min(1, game.captionTime * 1.6))).padding(.bottom, 44)
        }
    }
}

// MARK: - Pause and help

struct PauseView: View {
    @ObservedObject var game: Game
    private func volume(_ name: String, _ value: Binding<Float>) -> some View {
        HStack(spacing: 12) {
            Text(name).font(.round(22)).frame(width: 96, alignment: .leading)
            ForEach(0..<6) { i in
                Button(action: { value.wrappedValue = Float(i) / 5; Jukebox.shared.play(.button) }) {
                    RoundedRectangle(cornerRadius: 8).fill(i > 0 && Float(i) / 5 <= value.wrappedValue + 0.01 ? Color.go : Color.sand)
                        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color.ink, lineWidth: 2.5)).frame(width: 34, height: 30)
                        .overlay(Text(i == 0 ? "×" : "").font(.round(20, .black)))
                }.buttonStyle(PlainPress())
            }
        }
    }
    var body: some View {
        ZStack {
            Color.ink.opacity(0.45).padding(-40)
            VStack(spacing: 18) {
                Text("Paused").font(.round(50, .black))
                volume("Music", game.volumes.music); volume("Sounds", game.volumes.effects)
                Chunky(title: "Keep playing", key: "ESC") { game.escape() }.padding(.top, 8)
                Chunky(title: "How to play", color: .sky) { game.overlay = .help }
                Chunky(title: "Leave for the title screen", color: .stop) { game.showTitle() }
                Text("Your game is saved at the start of every round.").font(.round(17, .semibold)).foregroundStyle(Color.soft)
            }.padding(44).card(corner: 36)
        }
    }
}

struct HelpView: View {
    @ObservedObject var game: Game
    private func step(_ n: String, _ title: String, _ text: String, _ color: Color) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Text(n).font(.round(26, .black)).foregroundStyle(.white).frame(width: 46, height: 46).background(Circle().fill(color)).overlay(Circle().strokeBorder(Color.ink, lineWidth: 3))
            VStack(alignment: .leading, spacing: 3) { Text(title).font(.round(23, .black)); Text(text).font(.round(18, .semibold)).fixedSize(horizontal: false, vertical: true) }
        }.frame(width: 560, alignment: .leading)
    }
    var body: some View {
        ZStack {
            Color.ink.opacity(0.45).padding(-40)
            VStack(spacing: 22) {
                Text("How to play").font(.round(46, .black))
                HStack(alignment: .top, spacing: 40) {
                    VStack(alignment: .leading, spacing: 18) {
                        step("1", "Claim land", "A frame hops over the map. Press Fire when it is on the plot you want. River land is best for Grain, mountains for Ferrite, plains for Voltite.", .go)
                        step("2", "Build", "Walk into a shop to buy a hauler, lead it to your plot and press Fire. End your turn at the Saloon: the earlier you get there, the more it pays.", .sky)
                        step("3", "Production", "Watch your plots fill up. Haulers need 1 Voltite each, except the Voltite ones. From round 2 on, look out for quakes, meteors and raiders.", Color(hex: 0xFF8A3D))
                    }
                    VStack(alignment: .leading, spacing: 18) {
                        step("4", "Trade by walking", "Where you stand is your price. Buyers walk right to offer more, sellers walk left to ask less. Meet somebody and goods change hands. The Depot waits at both ends.", .stop)
                        step("5", "Keep enough yourself", "No Grain means a short turn. No Voltite means haulers stand still. The bars show what you need next round.", Color(hex: 0x9B5CFF))
                        step("6", "Win together, win alone", "Highest score wins: cash, land, haulers and goods. But if the colony does badly, the ending does too.", Color(hex: 0xE0A100))
                    }
                }
                HStack(spacing: 26) {
                    ForEach(0..<4) { i in VStack(spacing: 8) { Text("Player \(i + 1)").font(.round(18)).foregroundStyle(Color(hex: Paint.players[i])); HStack(spacing: 6) { KeyCap(text: ["WASD / arrows", "Arrows", "TFGH", "IJKL"][i], size: 15); KeyCap(text: Controls.fireKey(i), size: 15); KeyCap(text: Controls.secondKey(i), size: 15) } } }
                }
                Chunky(title: "Got it", key: "ESC") { game.escape() }
            }.padding(38).card(corner: 36)
        }
    }
}
