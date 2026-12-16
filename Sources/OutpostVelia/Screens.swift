import SwiftUI
import AppKit
import SceneKit
import GameCore

// MARK: - Menu

struct MenuView: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.05, green: 0.02, blue: 0.12),
                                    Color(red: 0.01, green: 0.01, blue: 0.04)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
            VStack(spacing: 18) {
                Spacer()
                // Simple planet graphic.
                ZStack {
                    Circle()
                        .fill(RadialGradient(colors: [Color(red: 0.85, green: 0.55, blue: 0.30),
                                                      Color(red: 0.45, green: 0.22, blue: 0.12)],
                                             center: .init(x: 0.35, y: 0.35),
                                             startRadius: 5, endRadius: 90))
                        .frame(width: 150, height: 150)
                    Circle()
                        .stroke(Color.white.opacity(0.25), lineWidth: 2)
                        .frame(width: 210, height: 60)
                        .rotationEffect(.degrees(-18))
                }
                Text("O U T P O S T")
                    .font(.system(size: 54, weight: .black, design: .monospaced))
                    .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))
                Text("The Founding of Velia")
                    .font(.system(size: 20, weight: .light, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.85))
                Text("A clean-room tribute to the colony-economy classics of 1983")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.4))
                Spacer()
                VStack(spacing: 10) {
                    MenuButton(title: "New Game", systemImage: "sparkles") {
                        viewModel.screen = .setup
                    }
                    MenuButton(title: "Load Game", systemImage: "folder") {
                        viewModel.loadGame()
                    }
                    MenuButton(title: "How to Play", systemImage: "questionmark.circle") {
                        viewModel.showHelp = true
                    }
                    MenuButton(title: "Quit", systemImage: "power") {
                        NSApp.terminate(nil)
                    }
                }
                .frame(width: 260)
                Spacer()
                Text("1–4 settlers share one keyboard · grain, voltite, ferrite, lumite")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.3))
                    .padding(.bottom, 16)
            }
        }
    }
}

/// Full-screen how-to-play overlay, available from menu and in game (❓ or Esc).
struct HelpOverlay: View {
    var onClose: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.8).ignoresSafeArea()
                .onTapGesture { onClose() }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("HOW TO PLAY")
                        .font(.system(size: 20, weight: .black, design: .monospaced))
                        .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))
                    Group {
                        Text("Goal: end the game richest — but keep the whole colony alive, or everyone loses.")
                        Text("Each round: ① LAND CLAIM — a frame sweeps the 44 plots; press SPACE when it's on a plot you want. ② LAND AUCTIONS — SPACE bids +$25, E passes. ③ BUILD — walk your settler through 3D Haven (WASD/arrows): buy & equip critter haulers at the Corral 🦾, carry one to an empty plot and press SPACE to install it; Survey 🔭 finds hidden lumite, Deeds 📜 lists land for auction, the Saloon 🍺 ends your turn early with drink money, and a Grummle 👾 on the mountains pays a bounty. Grain decides how much time you get. ④ HARVEST — same-resource neighbours give +1; 3/6/9 plots of one crop give +1; every non-volt hauler eats 1 Voltite or stalls. ⑤ MARKET — pick Buy/Sell/Skip, then walk your figure into another to trade at their price; sellers nudge the price with Q/E (P1) or ,/. (P2). The Depot 🏪 always trades inside its band. Two humans touching + both pressing Fire = private deal 🤝.")
                        Text("Resources: 🌾 Grain (eat it or lose time) · ⚡ Voltite (powers haulers) · ⛏️ Ferrite (the Depot needs it to build critters at $100 — starve it and prices hit $1000) · 💎 Lumite (tournament only, export gold).")
                        Text("The leader is never lucky and the last placer is never doomed — the colony balances itself. Squeeze rivals with shortages; monopolies pay best.")
                        Text("Controls — P1: WASD or arrows (solo) + Space + E, Q/E ask price · P2: arrows + Return, . / , · P3: TFGH + Y, U · P4: IJKL + O, P · M: music · Esc: close panels. Mouse works everywhere too.")
                    }
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.85))
                }
                .padding(24)
                .frame(maxWidth: 640)
            }
            .background(Color(red: 0.08, green: 0.06, blue: 0.14))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.2), lineWidth: 1))
            .frame(maxWidth: 720, maxHeight: 560)
            VStack {
                Spacer()
                Button("Close (Esc)", action: onClose)
                    .font(.system(size: 12, design: .monospaced))
                    .padding(8)
                    .background(Color.white.opacity(0.1))
                    .clipShape(Capsule())
                    .padding(.bottom, 24)
            }
        }
    }
}

struct MenuButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: systemImage)
                Text(title).fontWeight(.semibold)
            }
            .font(.system(size: 16, design: .monospaced))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(hovering ? Color.white.opacity(0.15) : Color.white.opacity(0.07))
            .foregroundStyle(.white)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8)
                .stroke(Color.white.opacity(hovering ? 0.5 : 0.2), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

// MARK: - Setup

struct SetupView: View {
    @ObservedObject var viewModel: GameViewModel

    private let modeBlurbs: [GameMode: String] = [
        .beginner: "6 rounds · fixed hauler prices · no auctions · extra food & time",
        .standard: "12 rounds · land auctions · raiders steal ferrite",
        .tournament: "12 rounds · hidden lumite seams · survey office · raiders steal lumite",
    ]

    var body: some View {
        ZStack {
            Color(red: 0.03, green: 0.02, blue: 0.08).ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Founding Orders")
                        .font(.system(size: 30, weight: .black, design: .monospaced))
                        .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))

                    // Mode
                    Text("Charter")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(.secondary)
                    ForEach(GameMode.allCases, id: \.self) { mode in
                        Button {
                            viewModel.setupMode = mode
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(mode.displayName).fontWeight(.bold)
                                    Text(modeBlurbs[mode] ?? "")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if viewModel.setupMode == mode {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                }
                            }
                            .padding(10)
                            .background(viewModel.setupMode == mode ? Color.white.opacity(0.12) : Color.white.opacity(0.04))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }

                    // Players
                    Text("Settlers")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Stepper("Human players: \(viewModel.humanCount)",
                            value: $viewModel.humanCount, in: 1...4)
                    .font(.system(size: 14, design: .monospaced))

                    ForEach(0..<viewModel.humanCount, id: \.self) { index in
                        HStack(alignment: .top, spacing: 12) {
                            AvatarPreviewView(race: viewModel.humanRaces[index],
                                              playerID: index)
                                .frame(width: 110, height: 110)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10)
                                    .stroke(Color.white.opacity(0.15), lineWidth: 1))
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Circle().fill(ColorView.color(for: index)).frame(width: 12, height: 12)
                                    Text("Player \(index + 1) — \(viewModel.humanRaces[index].displayName)")
                                        .fontWeight(.bold)
                                        .font(.system(size: 13, design: .monospaced))
                                    Spacer()
                                }
                                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 6) {
                                    ForEach(Race.allCases, id: \.self) { race in
                                        Button {
                                            viewModel.humanRaces[index] = race
                                        } label: {
                                            Text(race.displayName)
                                                .font(.system(size: 11, design: .monospaced))
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 6)
                                                .background(viewModel.humanRaces[index] == race
                                                            ? Color.white.opacity(0.18) : Color.white.opacity(0.05))
                                                .foregroundStyle(.white)
                                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                Text(viewModel.humanRaces[index].blurb)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(10)
                        .background(Color.white.opacity(0.04))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }

                    // AI difficulty
                    Text("Computer Settlers (fill the rest, always Tincans)")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Picker("AI skill", selection: $viewModel.aiDifficulty) {
                        ForEach(AIDifficulty.allCases, id: \.self) { difficulty in
                            Text(difficulty.rawValue.capitalized).tag(difficulty)
                        }
                    }
                    .pickerStyle(.segmented)
                    .frame(maxWidth: 320)

                    HStack(spacing: 12) {
                        MenuButton(title: "Launch Colony", systemImage: "rocket.fill") {
                            viewModel.startNewGame()
                        }
                        MenuButton(title: "Back", systemImage: "chevron.left") {
                            viewModel.screen = .menu
                        }
                    }
                    .frame(width: 420)
                    .padding(.top, 8)
                }
                .padding(28)
                .frame(maxWidth: 640)
            }
        }
    }
}

enum ColorView {
    static func color(for player: Int) -> Color {
        let colors: [NSColor] = MapView3D.playerColors
        let ns = colors[min(player, colors.count - 1)]
        return Color(ns)
    }
}

/// Spinning 3D portrait of the chosen race, built from the same procedural
/// avatar models you play with in game.
struct AvatarPreviewView: NSViewRepresentable {
    let race: Race
    let playerID: Int

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = NSColor(red: 0.07, green: 0.06, blue: 0.12, alpha: 1)
        view.antialiasingMode = .multisampling4X
        configure(view)
        return view
    }

    func updateNSView(_ nsView: SCNView, context: Context) {
        configure(nsView)
    }

    private func configure(_ view: SCNView) {
        let scene = SCNScene()
        scene.background.contents = NSColor(red: 0.07, green: 0.06, blue: 0.12, alpha: 1)
        WorldKit.addLighting(to: scene)

        let avatar = WorldKit.avatar(race: race, playerID: playerID)
        avatar.runAction(SCNAction.repeatForever(
            SCNAction.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 7)))
        scene.rootNode.addChildNode(avatar)

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.position = SCNVector3(0, 0.55, 1.15)
        camera.look(at: SCNVector3(0, 0.25, 0))
        scene.rootNode.addChildNode(camera)

        view.scene = scene
    }
}

// MARK: - Harvest report

struct HarvestView: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        guard let state = viewModel.state, let report = state.lastHarvest else {
            return AnyView(Color.black)
        }
        return AnyView(
            ZStack {
                Color(red: 0.04, green: 0.03, blue: 0.09).ignoresSafeArea()
                VStack(spacing: 14) {
                    Text("Harvest — Round \(report.round)")
                        .font(.system(size: 26, weight: .black, design: .monospaced))
                        .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))

                    if let event = report.globalEvent,
                       let spec = EventTable.globalSpecs.first(where: { $0.event == event }) {
                        Text("⚠ \(spec.title): \(spec.text)")
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(Color.orange)
                            .multilineTextAlignment(.center)
                            .padding(10)
                            .background(Color.orange.opacity(0.1))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    } else if report.round == state.totalRounds {
                        Text("The colony ship returns soon…")
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }

                    ScrollView {
                        VStack(spacing: 10) {
                            ForEach(report.perPlayer, id: \.playerID) { harvest in
                                PlayerHarvestCard(harvest: harvest, state: state,
                                                  events: report.playerEvents[harvest.playerID] ?? [])
                            }
                        }
                    }

                    MenuButton(title: "To the Market", systemImage: "cart") {
                        viewModel.continueFromHarvest()
                    }
                    .frame(width: 300)
                }
                .padding(24)
            }
        )
    }
}

struct PlayerHarvestCard: View {
    let harvest: RulesEngine.PlayerHarvest
    let state: GameState
    let events: [String]

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Circle()
                .fill(ColorView.color(for: harvest.playerID))
                .frame(width: 14, height: 14)
                .padding(.top, 3)
            VStack(alignment: .leading, spacing: 4) {
                Text(state.players[harvest.playerID].name + (state.players[harvest.playerID].isAI ? " (AI)" : ""))
                    .fontWeight(.bold)
                HStack(spacing: 10) {
                    ForEach(Resource.allCases, id: \.self) { resource in
                        let amount = harvest.produced[resource] ?? 0
                        Text("\(icon(resource)) \(amount)")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(amount > 0 ? .white : .secondary)
                    }
                }
                if harvest.energyDeficit > 0 {
                    Text("⚡ voltite shortage: \(harvest.stalledHaulers.count) hauler(s) stalled")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Color.cyan)
                }
                let spoiled = harvest.spoiled.reduce("") { partial, pair in
                    partial + "\(icon(pair.key))−\(pair.value) "
                }
                if !spoiled.isEmpty {
                    Text("spoiled: \(spoiled)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                ForEach(events, id: \.self) { eventId in
                    if let spec = EventTable.playerEvent(eventId) {
                        Text(spec.positive ? "✦" : "✧") + Text(" " + spec.text)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(spec.positive ? Color.green : Color.red.opacity(0.8))
                    }
                }
            }
            Spacer()
        }
        .padding(10)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}

func icon(_ resource: Resource) -> String {
    switch resource {
    case .grain: "🌾"
    case .voltite: "⚡"
    case .ferrite: "⛏️"
    case .lumite: "💎"
    }
}

// MARK: - Ledger

struct LedgerView: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        guard let state = viewModel.state, let ledger = state.ledger else {
            return AnyView(Color.black)
        }
        return AnyView(
            ZStack {
                Color(red: 0.04, green: 0.03, blue: 0.09).ignoresSafeArea()
                VStack(spacing: 16) {
                    Text("Ledger — Round \(ledger.round)")
                        .font(.system(size: 26, weight: .black, design: .monospaced))
                        .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))

                    if let shortage = ledger.shortage {
                        Text("The colony has a shortage of \(shortage.displayName.uppercased())!")
                            .font(.system(size: 13, weight: .bold, design: .monospaced))
                            .foregroundStyle(Color.red)
                    }

                    VStack(spacing: 6) {
                        ForEach(Array(ledger.entries.enumerated()), id: \.element.playerID) { pair in
                            LedgerRow(rank: pair.offset, entry: pair.element)
                        }
                    }

                    Text("Colony score: \(ledger.colonyScore)")
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)

                    MenuButton(title: ledger.round >= state.totalRounds ? "The Colony Ship Returns" : "Next Round",
                               systemImage: "arrow.right") {
                        viewModel.nextRound()
                    }
                    .frame(width: 320)
                }
                .padding(24)
                .frame(maxWidth: 760)
            }
        )
    }
}

// MARK: - Ending

struct LedgerRow: View {
    let rank: Int
    let entry: ScoreEntry

    var body: some View {
        HStack(spacing: 10) {
            Text(rank == 0 ? "👑" : "\(rank + 1).")
                .frame(width: 28)
            Circle()
                .fill(ColorView.color(for: entry.playerID))
                .frame(width: 12, height: 12)
            Text(entry.name)
                .frame(width: 90, alignment: .leading)
            Text("(\(entry.race.displayName))")
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.secondary)
                .frame(width: 80, alignment: .leading)
            Text("$\(entry.money)").frame(width: 80, alignment: .trailing)
            Text("\(entry.plotCount)🏞").frame(width: 50, alignment: .trailing)
            Text("$\(entry.goodsValue)📦").frame(width: 80, alignment: .trailing)
            Spacer()
            Text("\(entry.score)").fontWeight(.bold)
                .font(.system(size: 15, design: .monospaced))
                .foregroundStyle(rank == 0 ? Color(red: 0.95, green: 0.85, blue: 0.55) : .white)
                .frame(width: 80, alignment: .trailing)
        }
        .font(.system(size: 12, design: .monospaced))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(rank == 0 ? Color.white.opacity(0.1) : Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

// MARK: - Ending

struct EndingView: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        guard let state = viewModel.state, let ending = state.ending else {
            return AnyView(Color.black)
        }
        let winner = state.winnerID
        let isPrimeFounder = !ending.collapsed && ending.colonyScore >= 60_000 && winner != nil
        return AnyView(
            ZStack {
                LinearGradient(colors: [Color(red: 0.08, green: 0.03, blue: 0.14), Color.black],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
                VStack(spacing: 18) {
                    if isPrimeFounder {
                        Text("👑")
                            .font(.system(size: 54))
                        Text("PLAYER \((winner ?? 0) + 1) IS PRIME FOUNDER OF VELIA")
                            .font(.system(size: 20, weight: .black, design: .monospaced))
                            .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))
                            .multilineTextAlignment(.center)
                    }
                    Text(ending.title)
                        .font(.system(size: 30, weight: .black, design: .monospaced))
                        .foregroundStyle(ending.collapsed ? Color.red : Color.white)
                        .multilineTextAlignment(.center)
                    Text(ending.text)
                        .font(.system(size: 14, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 520)
                    Text("Colony score: \(ending.colonyScore)")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))

                    if let ledger = state.ledger {
                        ForEach(ledger.entries, id: \.playerID) { entry in
                            HStack {
                                Circle().fill(ColorView.color(for: entry.playerID))
                                    .frame(width: 10, height: 10)
                                Text(entry.name).frame(width: 100, alignment: .leading)
                                Spacer()
                                Text("score \(entry.score)")
                            }
                            .font(.system(size: 12, design: .monospaced))
                            .frame(width: 320)
                        }
                    }

                    HStack(spacing: 12) {
                        MenuButton(title: "Found a New Colony", systemImage: "arrow.clockwise") {
                            viewModel.screen = .setup
                            viewModel.state = nil
                        }
                        MenuButton(title: "Menu", systemImage: "house") {
                            viewModel.backToMenu()
                        }
                    }
                    .frame(width: 460)
                }
                .padding(24)
            }
        )
    }
}