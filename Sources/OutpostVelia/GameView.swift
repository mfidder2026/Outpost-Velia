import SwiftUI
import GameCore

/// Root view: intro → menu → setup → game (phase-driven screens).
struct GameView: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        ZStack {
            switch viewModel.screen {
            case .intro:
                IntroView {
                    withAnimation(.easeInOut(duration: 0.5)) {
                        viewModel.screen = .menu
                    }
                    MusicEngine.play(.theme)
                }
            case .menu:
                MenuView(viewModel: viewModel)
            case .setup:
                SetupView(viewModel: viewModel)
            case .game:
                GameScreen(viewModel: viewModel)
            }

            if viewModel.showHelp {
                HelpOverlay { viewModel.showHelp = false }
            }
        }
    }
}

/// Routes the visible screen per game phase and draws the shared HUD
/// (top bar, toast, log strip).
struct GameScreen: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        guard let state = viewModel.state else {
            return AnyView(Color.black)
        }
        return AnyView(
            ZStack {
                switch state.phase {
                case .landClaim:
                    MapView3D(viewModel: viewModel)
                    claimHUD(state)
                case .landAuction:
                    MapView3D(viewModel: viewModel)
                    auctionHUD(state)
                case .build:
                    BuildView(viewModel: viewModel)
                case .harvest:
                    HarvestView(viewModel: viewModel)
                case .market:
                    MarketView(viewModel: viewModel)
                case .ledger:
                    LedgerView(viewModel: viewModel)
                case .gameOver:
                    EndingView(viewModel: viewModel)
                }

                // Toast + log overlay.
                VStack {
                    if let toast = viewModel.toast {
                        Text(toast)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Color.black.opacity(0.75))
                            .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))
                            .clipShape(Capsule())
                            .padding(.top, 8)
                    }
                    Spacer()
                    logStrip(state)
                }
            }
        )
    }

    // MARK: Land claim HUD

    @ViewBuilder
    private func claimHUD(_ state: GameState) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            VStack {
                topBar(state)
                Spacer()
            }
            if let lc = state.landClaim {
                // Objective card (left).
                VStack(alignment: .leading, spacing: 5) {
                    Text("🎯 LAND CLAIM — \(lc.distributionsLeft) plot(s) to give away")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))
                    ForEach(state.players) { player in
                        HStack(spacing: 6) {
                            Circle().fill(ColorView.color(for: player.id)).frame(width: 9, height: 9)
                            Text(player.name)
                                .font(.system(size: 11, design: .monospaced))
                            Text(lc.claimedBy.contains(player.id) ? "✓ claimed" : "waiting…")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(lc.claimedBy.contains(player.id) ? .green : .secondary)
                        }
                    }
                    Text("Press SPACE when the yellow frame\nis on a plot you want")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.top, 2)
                }
                .padding(12)
                .background(Color.black.opacity(0.72))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.leading, 14)
                .padding(.top, 64)

                // Quick guide (right).
                VStack(alignment: .leading, spacing: 4) {
                    Text("QUICK GUIDE")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Text("🌊 river → 🌾 grain (best)")
                    Text("⛰️ mountain → ⛏️ ferrite")
                    Text("🌿 plains → ⚡ voltite")
                    if state.mode.hasLumite {
                        Text("💎 lumite hides here — survey!")
                    }
                    Text("same crop next to each other: +1")
                    Text("3/6/9 plots of one crop: +1 more")
                }
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(.white.opacity(0.85))
                .padding(10)
                .background(Color.black.opacity(0.6))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 14)
                .padding(.top, 64)
            }
        }
    }

    // MARK: Auction HUD

    @ViewBuilder
    private func auctionHUD(_ state: GameState) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear
            VStack {
                topBar(state)
                Spacer()
            }
            if let au = state.auction, let current = au.current {
                let plot = state.plots[current]
                VStack(alignment: .leading, spacing: 5) {
                    Text("🔨 LAND AUCTION")
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))
                    Text("plot \(current) · \(plot.terrain.displayName) (\(plot.row),\(plot.col))")
                        .font(.system(size: 11, design: .monospaced))
                    Text("Bid: $\(au.currentBid)" +
                         (au.highestBidder.map { " — highest: \(state.players[$0].name)" } ?? ""))
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.white.opacity(0.15))
                            Capsule().fill(Color.orange)
                                .frame(width: geo.size.width * max(0, min(1, au.timer / Double(Rules.auctionSeconds))))
                        }
                    }
                    .frame(height: 6)
                    ForEach(state.players.filter({ !$0.isAI })) { player in
                        HStack(spacing: 6) {
                            Circle().fill(ColorView.color(for: player.id)).frame(width: 9, height: 9)
                            Text("$\(player.money)")
                                .font(.system(size: 11, design: .monospaced))
                            Text(au.passed.contains(player.id) ? "passed"
                                 : (au.highestBidder == player.id ? "highest!" : "in"))
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(au.highestBidder == player.id ? .green : .secondary)
                        }
                    }
                    Text("SPACE = bid +$\(Rules.auctionStep) · E = pass\n\(au.queue.count) plot(s) left in this auction")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.7))
                        .padding(.top, 2)
                }
                .padding(12)
                .background(Color.black.opacity(0.75))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.leading, 14)
                .padding(.top, 64)
            }
        }
    }

    // MARK: Shared

    @ViewBuilder
    private func topBar(_ state: GameState) -> some View {
        HStack {
            Text("OUTPOST · VELIA")
                .font(.system(size: 12, weight: .black, design: .monospaced))
                .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))
            Text("round \(state.round)/\(state.totalRounds) · \(state.mode.displayName)")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
            Spacer()
            Button(viewModel.isMuted ? "🔇" : "🔊") {
                viewModel.isMuted.toggle()
                MusicEngine.setMuted(viewModel.isMuted)
            }
            .font(.system(size: 12))
            Button("❓") { viewModel.showHelp = true }
                .font(.system(size: 12))
            Button("Save") { viewModel.saveGame() }
                .font(.system(size: 10, design: .monospaced))
            Button("Menu") { viewModel.backToMenu() }
                .font(.system(size: 10, design: .monospaced))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.55))
    }

    @ViewBuilder
    private func logStrip(_ state: GameState) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(state.log.suffix(3).enumerated()), id: \.offset) { _, line in
                Text(line)
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.55))
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.black.opacity(0.35))
    }
}