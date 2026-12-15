import SwiftUI
import GameCore

/// Market phase: the trading floor. Sellers (top) and buyers (bottom)
/// approach each other; contact means a deal at the displayed price.
/// The Depot booth in the middle always trades within its price band.
struct MarketView: View {
    @ObservedObject var viewModel: GameViewModel

    var body: some View {
        guard let state = viewModel.state, let m = state.market else {
            return AnyView(Color.black)
        }
        return AnyView(
            ZStack {
                Color(red: 0.05, green: 0.04, blue: 0.10).ignoresSafeArea()
                VStack(spacing: 8) {
                    header(state: state, m: m)
                    floor(state: state, m: m)
                    footer(state: state, m: m)
                }
                .padding(12)

                if let offer = viewModel.collusion {
                    collusionSheet(offer, state: state)
                }
            }
        )
    }

    // MARK: Header

    @ViewBuilder
    private func header(state: GameState, m: MarketState) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(icon(m.resource) + "  \(m.resource.displayName.uppercased()) MARKET")
                    .font(.system(size: 18, weight: .black, design: .monospaced))
                    .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))
                Spacer()
                Text(m.stage == .roleChoice ? "choose roles…" : "trading!")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                Text(String(format: "%.0fs", max(0, m.stageTimer)))
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(m.stageTimer < 6 ? .orange : .secondary)
            }
            HStack(spacing: 16) {
                Text("price: $\(m.currentPrice)").fontWeight(.bold)
                if m.resource == .lumite {
                    Text("export offer: $\(m.lumiteExportPrice)")
                } else {
                    if let buy = m.resource.depotBuyPrice {
                        Text("Depot sells: $\(buy)")
                    }
                    Text("Depot buys: $\(m.resource.depotSellPrice)")
                }
                Text("trades: \(m.tradesThisAuction)")
                Spacer()
                Text("Round \(state.round)/\(state.totalRounds)")
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(.white)
        }
        .padding(10)
        .background(Color.white.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: Floor

    @ViewBuilder
    private func floor(state: GameState, m: MarketState) -> some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack(alignment: .topLeading) {
                // Lane hints.
                Text("SELLERS")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary.opacity(0.5))
                    .position(x: 40, y: 12)
                Text("BUYERS")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary.opacity(0.5))
                    .position(x: 40, y: h - 12)

                // Depot booth.
                VStack(spacing: 2) {
                    Text("🏪").font(.system(size: 26))
                    Text("DEPOT").font(.system(size: 8, design: .monospaced)).foregroundStyle(.secondary)
                }
                .position(x: w * 0.5, y: h * 0.5)

                // Figures.
                ForEach(state.players) { player in
                    if let role = m.roles[player.id], role != .skip,
                       let fig = m.figures[player.id] {
                        figureBadge(player: player, role: role, ask: m.asks[player.id])
                            .position(x: w * fig.x, y: h * (1 - fig.y))
                    }
                }
            }
        }
        .background(Color.white.opacity(0.03))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.1), lineWidth: 1))
    }

    @ViewBuilder
    private func figureBadge(player: Player, role: MarketState.Role, ask: Int?) -> some View {
        VStack(spacing: 1) {
            if role == .sell, let ask {
                Text("$\(ask)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))
            }
            Text("P\(player.id + 1)")
                .font(.system(size: 10, weight: .black, design: .monospaced))
                .foregroundStyle(.black)
                .frame(width: 30, height: 30)
                .background(Circle().fill(ColorView.color(for: player.id)))
                .overlay(Circle().stroke(role == .sell ? Color.green : Color.cyan, lineWidth: 2))
            Text(player.isAI ? "🤖" : (role == .sell ? "🏷 selling" : "🛒 buying"))
                .font(.system(size: 8, design: .monospaced))
                .foregroundStyle(.secondary)
        }
    }

    // MARK: Footer

    @ViewBuilder
    private func footer(state: GameState, m: MarketState) -> some View {
        VStack(spacing: 6) {
            if m.stage == .roleChoice {
                HStack(spacing: 10) {
                    ForEach(state.players.filter({ !$0.isAI })) { player in
                        rolePicker(player: player, m: m)
                    }
                    Spacer()
                    Text("↑↓ cycle · Fire confirm — or click")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            } else {
                HStack(spacing: 14) {
                    ForEach(state.players) { player in
                        if let role = m.roles[player.id] {
                            HStack(spacing: 3) {
                                Circle().fill(ColorView.color(for: player.id)).frame(width: 8, height: 8)
                                Text("P\(player.id + 1)")
                                    .font(.system(size: 10, design: .monospaced))
                                Text(role == .sell ? "🏷" : (role == .buy ? "🛒" : "💤"))
                                    .font(.system(size: 10))
                                Text("\(icon(m.resource))\(player.amount(m.resource))")
                                    .font(.system(size: 10, design: .monospaced))
                            }
                        }
                    }
                    Spacer()
                    Text("move into each other to trade · sellers: Q/E (P1) or ,/. (P2) adjust price · two humans firing together = private deal 🤝")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
            HStack {
                Spacer()
                Button("Menu") { viewModel.backToMenu() }
                    .font(.system(size: 10, design: .monospaced))
            }
        }
    }

    @ViewBuilder
    private func rolePicker(player: Player, m: MarketState) -> some View {
        let decided = m.roles[player.id]
        HStack(spacing: 4) {
            Text("P\(player.id + 1)")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(ColorView.color(for: player.id))
            ForEach([MarketState.Role.buy, .sell, .skip], id: \.self) { role in
                Button {
                    viewModel.chooseRoleFor(player.id, role)
                } label: {
                    Text(roleLabel(role, resource: m.resource))
                        .font(.system(size: 10, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(background(decided: decided, cursor: viewModel.roleCursor[player.id], role: role, resource: m.resource))
                        .foregroundStyle(foreground(decided: decided, role: role))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                }
                .buttonStyle(.plain)
                .disabled(role == .buy && m.resource == .lumite)
            }
        }
    }

    private func roleLabel(_ role: MarketState.Role, resource: Resource) -> String {
        switch role {
        case .buy: "Buy"
        case .sell: "Sell"
        case .skip: "Skip"
        }
    }

    private func background(decided: MarketState.Role?, cursor: MarketState.Role?, role: MarketState.Role, resource: Resource) -> Color {
        if role == .buy && resource == .lumite { return Color.white.opacity(0.02) }
        if decided == role { return Color.green.opacity(0.3) }
        if decided == nil && cursor == role { return Color.white.opacity(0.25) }
        return Color.white.opacity(0.07)
    }

    private func foreground(decided: MarketState.Role?, role: MarketState.Role) -> Color {
        if decided == role { return .green }
        return .white
    }

    // MARK: Collusion

    @ViewBuilder
    private func collusionSheet(_ offer: GameViewModel.CollusionOffer, state: GameState) -> some View {
        Color.black.opacity(0.65).ignoresSafeArea()
        VStack(spacing: 12) {
            Text("🤝 PRIVATE DEAL")
                .font(.system(size: 16, weight: .black, design: .monospaced))
                .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))
            Text("Player \(offer.seller + 1) → Player \(offer.buyer + 1) · \(state.market?.resource.displayName ?? "")")
                .font(.system(size: 12, design: .monospaced))
            Stepper("Units: \(offer.units)", value: Binding(
                get: { offer.units },
                set: { viewModel.adjustCollusion(units: $0, price: offer.price) }
            ), in: 1...20)
            Stepper("Price/unit: $\(offer.price)", value: Binding(
                get: { offer.price },
                set: { viewModel.adjustCollusion(units: offer.units, price: $0) }
            ), in: 1...999, step: 5)
            HStack(spacing: 10) {
                Button("Sign it") { viewModel.confirmCollusion() }
                    .buttonStyle(.borderedProminent)
                Button("Cancel") { viewModel.cancelCollusion() }
            }
            .font(.system(size: 12, design: .monospaced))
        }
        .padding(20)
        .background(Color(red: 0.12, green: 0.09, blue: 0.18))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.25), lineWidth: 1))
    }
}