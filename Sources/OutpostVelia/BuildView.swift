import SwiftUI
import GameCore

/// Build phase: walk around Haven, buy/equip haulers, install them on your
/// plots, survey, list land, catch the Grummle — or retire to the Saloon.
struct BuildView: View {
    @ObservedObject var viewModel: GameViewModel

    private var state: GameState? { viewModel.state }
    private var turn: BuildTurn? { viewModel.state?.build?.turn }

    var body: some View {
        guard let state, let turn else { return AnyView(Color.black) }
        let player = state.players[turn.playerID]
        let isHuman = !player.isAI

        return AnyView(
            ZStack {
                Color(red: 0.05, green: 0.04, blue: 0.10).ignoresSafeArea()
                VStack(spacing: 8) {
                    topBar(state: state, player: player, turn: turn)
                    HStack(spacing: 10) {
                        townPane(state: state, player: player, turn: turn)
                        plotPane(state: state, player: player, turn: turn, isHuman: isHuman)
                    }
                    .frame(maxHeight: .infinity)
                    footer(isHuman: isHuman)
                }
                .padding(12)

                if isHuman, let sheet = viewModel.buildSheet {
                    sheetOverlay(sheet, state: state, player: player)
                }
            }
        )
    }

    // MARK: Top bar

    @ViewBuilder
    private func topBar(state: GameState, player: Player, turn: BuildTurn) -> some View {
        let fraction = max(0, min(1, turn.timeRemaining / max(1, turn.timeTotal)))
        VStack(spacing: 6) {
            HStack {
                Circle().fill(ColorView.color(for: player.id)).frame(width: 14, height: 14)
                Text(player.isAI ? "\(player.name) (AI) is building…" : "\(player.name) — \(player.race.displayName)")
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                Spacer()
                Text("Round \(state.round)/\(state.totalRounds) · \(state.mode.displayName)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            // Time bar.
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule()
                        .fill(fraction > 0.5 ? Color.green : (fraction > 0.2 ? Color.orange : Color.red))
                        .frame(width: geo.size.width * fraction)
                }
            }
            .frame(height: 10)
            HStack(spacing: 14) {
                Text("💰 $\(player.money)")
                ForEach(Resource.allCases, id: \.self) { resource in
                    Text("\(icon(resource)) \(player.amount(resource))")
                }
                Spacer()
                if turn.grainFactor < 1 {
                    Text("⏱ hungry: time ×\(String(format: "%.2f", turn.grainFactor))")
                        .foregroundStyle(Color.orange)
                }
            }
            .font(.system(size: 12, design: .monospaced))
        }
    }

    // MARK: Town

    @ViewBuilder
    private func townPane(state: GameState, player: Player, turn: BuildTurn) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("HAVEN")
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundStyle(.secondary)
            let cellSize: CGFloat = 72
            ZStack(alignment: .topLeading) {
                // Ground grid.
                VStack(spacing: 4) {
                    ForEach(Array((0..<TownLayout.rows).reversed()), id: \.self) { row in
                        HStack(spacing: 4) {
                            ForEach(0..<TownLayout.columns, id: \.self) { col in
                                cellView(col: col, row: row)
                                    .frame(width: cellSize, height: cellSize)
                            }
                        }
                    }
                }
                // Figures.
                ForEach(state.players.filter({ !$0.isAI })) { p in
                    if let cell = viewModel.townFigure[p.id] {
                        figureView(player: p, turn: turn)
                            .position(x: cell.x * (cellSize + 4) + cellSize / 2,
                                      y: (CGFloat(TownLayout.rows - 1) - cell.y) * (cellSize + 4) + cellSize / 2)
                    }
                }
            }
            if let pending = turn.pendingHauler {
                Text("🦾 Dragging: \(pending.type.displayName) hauler — pick an empty plot →")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))
            }
            Spacer()
        }
        .padding(10)
        .background(Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    @ViewBuilder
    private func cellView(col: Int, row: Int) -> some View {
        let point = CGPoint(x: CGFloat(col), y: CGFloat(row))
        if let building = TownLayout.building(at: point) {
            VStack(spacing: 2) {
                Text(building.icon).font(.system(size: 22))
                Text(building.name).font(.system(size: 8, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.white.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.2), lineWidth: 1))
        } else {
            RoundedRectangle(cornerRadius: 6)
                .fill(Color.white.opacity(0.03))
        }
    }

    @ViewBuilder
    private func figureView(player: Player, turn: BuildTurn) -> some View {
        VStack(spacing: 0) {
            Text("P\(player.id + 1)")
                .font(.system(size: 9, weight: .black, design: .monospaced))
                .foregroundStyle(.black)
                .frame(width: 26, height: 26)
                .background(Circle().fill(ColorView.color(for: player.id)))
            if turn.playerID == player.id, let pending = turn.pendingHauler {
                Text(icon(pending.type)).font(.system(size: 12))
            }
        }
    }

    // MARK: Plots

    @ViewBuilder
    private func plotPane(state: GameState, player: Player, turn: BuildTurn, isHuman: Bool) -> some View {
        let mine = state.plotsOf(player.id)
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("YOUR PLOTS (\(mine.count))")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                if state.build?.grummlePlot != nil, mine.contains(where: { $0.id == state.build?.grummlePlot }) {
                    Text("👾 GRUMMLE on one of your plots!")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color.purple)
                }
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 6)], spacing: 6) {
                    ForEach(mine) { plot in
                        plotCard(plot, state: state, selected: viewModel.selectedPlot == plot.id)
                            .onTapGesture { viewModel.selectPlot(plot.id) }
                    }
                }
            }
            if isHuman {
                HStack(spacing: 6) {
                    actionButton("Install", enabled: turn.pendingHauler != nil) {
                        viewModel.interactWithSelectedPlot(playerID: player.id)
                    }
                    actionButton("Pick up", enabled: selectedPlotHasHauler(state)) {
                        viewModel.pickupSelectedHauler()
                    }
                    actionButton("Sell ($50)", enabled: selectedPlotHasHauler(state)) {
                        viewModel.sellSelectedHauler()
                    }
                }
            }
        }
        .padding(10)
        .background(Color.white.opacity(0.04))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private func selectedPlotHasHauler(_ state: GameState) -> Bool {
        guard let id = viewModel.selectedPlot else { return false }
        return state.plots[id].hauler != nil
    }

    @ViewBuilder
    private func plotCard(_ plot: Plot, state: GameState, selected: Bool) -> some View {
        let terrainColor: Color = {
            switch plot.terrain {
            case .plains: Color(red: 0.35, green: 0.5, blue: 0.25)
            case .river: Color(red: 0.2, green: 0.4, blue: 0.7)
            case .mountain: Color(red: 0.45, green: 0.38, blue: 0.3)
            }
        }()
        VStack(spacing: 3) {
            Text(plot.terrain == .river ? "🌊" : (plot.terrain == .mountain ? "⛰️" : "🌿"))
                .font(.system(size: 18))
            if let hauler = plot.hauler {
                Text(icon(hauler.type)).font(.system(size: 16))
                Text(hauler.type.displayName).font(.system(size: 8, design: .monospaced))
            } else {
                Text("empty").font(.system(size: 9, design: .monospaced)).foregroundStyle(.secondary)
            }
            if state.mode.hasLumite && plot.surveyed {
                Text(String(repeating: "💎", count: max(1, plot.lumiteQuality)))
                    .font(.system(size: 9))
            }
            HStack(spacing: 2) {
                if plot.forSale { Text("📜").font(.system(size: 10)) }
                if state.build?.grummlePlot == plot.id { Text("👾").font(.system(size: 12)) }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(terrainColor.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8)
            .stroke(selected ? Color.yellow : Color.white.opacity(0.15),
                    lineWidth: selected ? 2 : 1))
    }

    @ViewBuilder
    private func actionButton(_ title: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, design: .monospaced))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(enabled ? Color.white.opacity(0.15) : Color.white.opacity(0.05))
                .foregroundStyle(enabled ? .white : .secondary)
                .clipShape(RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    // MARK: Footer

    @ViewBuilder
    private func footer(isHuman: Bool) -> some View {
        HStack {
            if isHuman {
                Text("WASD/←↑↓→ walk · Space/Fire interact · E or . cycle plot · click works too")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
            } else {
                Text("The computer settlers are working…")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Menu") { viewModel.backToMenu() }
                .font(.system(size: 10, design: .monospaced))
            Button("Save") { viewModel.saveGame() }
                .font(.system(size: 10, design: .monospaced))
        }
    }

    // MARK: Sheets

    @ViewBuilder
    private func sheetOverlay(_ sheet: GameViewModel.BuildSheet, state: GameState, player: Player) -> some View {
        Color.black.opacity(0.6).ignoresSafeArea()
            .onTapGesture { viewModel.closeSheet() }
        VStack(spacing: 10) {
            switch sheet {
            case .corral:
                Text("Hauler Corral")
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                let base = RulesEngine.haulerPrice(state: state)
                Text(base >= Rules.haulerSpikePrice
                     ? "⚠ Depot is out of ferrite — prices exploded!"
                     : "Depot has ferrite: haulers at $\(base)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(base >= Rules.haulerSpikePrice ? .orange : .secondary)
                ForEach(Array(Resource.allCases.filter { $0 != .lumite || state.mode.hasLumite }), id: \.self) { resource in
                    Button {
                        viewModel.buyHauler(resource)
                    } label: {
                        HStack {
                            Text(icon(resource))
                            Text("\(resource.displayName) hauler")
                            Spacer()
                            Text("$\(base + resource.equipmentCost)").fontWeight(.bold)
                        }
                        .font(.system(size: 12, design: .monospaced))
                        .padding(8)
                        .background(player.money >= base + resource.equipmentCost
                                    ? Color.white.opacity(0.1) : Color.white.opacity(0.03))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    .disabled(player.money < base + resource.equipmentCost)
                }
            case .survey:
                Text("Survey Office")
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                Text("Probe your plots for lumite seams (free, tournament only)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                let unsurveyed = state.plotsOf(player.id).filter { !$0.surveyed }
                if unsurveyed.isEmpty {
                    Text("Nothing left to survey.")
                        .font(.system(size: 11, design: .monospaced))
                }
                ForEach(unsurveyed) { plot in
                    Button {
                        viewModel.surveyPlot(plot.id)
                    } label: {
                        Text("Plot \(plot.id) (\(plot.terrain.displayName))")
                            .font(.system(size: 12, design: .monospaced))
                            .frame(maxWidth: .infinity)
                            .padding(6)
                            .background(Color.white.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            case .deed:
                Text("Deed Office")
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                Text("List a plot — it goes to auction after the next land grant")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.secondary)
                let sellable = state.plotsOf(player.id).filter { !$0.forSale }
                ForEach(sellable) { plot in
                    Button {
                        viewModel.markPlotForSale(plot.id)
                    } label: {
                        Text("Plot \(plot.id) (\(plot.terrain.displayName))")
                            .font(.system(size: 12, design: .monospaced))
                            .frame(maxWidth: .infinity)
                            .padding(6)
                            .background(Color.white.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            case .saloon:
                Text("The Saloon 🍺")
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                Text("End your turn now and pocket the drink money.\nThe earlier you come, the more you win.")
                    .font(.system(size: 11, design: .monospaced))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                Button {
                    viewModel.enterSaloon()
                } label: {
                    Text("Have a drink & end turn")
                        .font(.system(size: 13, design: .monospaced))
                        .padding(10)
                        .background(Color.white.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
            Button("Close") { viewModel.closeSheet() }
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(width: 340)
        .background(Color(red: 0.1, green: 0.08, blue: 0.16))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.2), lineWidth: 1))
    }
}