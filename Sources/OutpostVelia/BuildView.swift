import SwiftUI
import GameCore

/// Build phase: a walkable 3D Haven + plots. Your avatar strolls with
/// WASD/arrows, enters buildings (Space) and hauls critters to plots.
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
                BuildWorldView(viewModel: viewModel)
                    .ignoresSafeArea()

                VStack {
                    topBar(state: state, player: player, turn: turn)
                    Spacer()
                    if isHuman {
                        bottomUI(state: state, player: player, turn: turn)
                    }
                }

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
        VStack(spacing: 5) {
            HStack {
                Circle().fill(ColorView.color(for: player.id)).frame(width: 14, height: 14)
                Text(player.isAI ? "\(player.name) (AI) is building…" : "\(player.name) — \(player.race.displayName)")
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                Spacer()
                Text("Round \(state.round)/\(state.totalRounds) · \(state.mode.displayName)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                Button("❓") { viewModel.showHelp = true }
                    .font(.system(size: 12))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.12))
                    Capsule()
                        .fill(fraction > 0.5 ? Color.green : (fraction > 0.2 ? Color.orange : Color.red))
                        .frame(width: geo.size.width * fraction)
                }
            }
            .frame(height: 9)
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
                if turn.pendingHauler != nil {
                    Text("🦾 dragging: \(turn.pendingHauler!.type.displayName) critter — bring it to an empty plot!")
                        .foregroundStyle(Color(red: 0.95, green: 0.85, blue: 0.55))
                }
            }
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(.white)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.55))
    }

    // MARK: Bottom interaction UI

    @ViewBuilder
    private func bottomUI(state: GameState, player: Player, turn: BuildTurn) -> some View {
        VStack(spacing: 8) {
            switch viewModel.worldProximity {
            case .none:
                infoCard("Walk to a building 🏠 or one of your plots — then press Space")
            case .building(let id):
                actionCard(prompt: buildingPrompt(id), accent: .cyan) {
                    Button("Enter (Space)") { viewModel.interact() }
                        .buttonStyle(.borderedProminent)
                }
            case .plot(let plotID, let hasHauler):
                let plot = state.plots[plotID]
                if !hasHauler && turn.pendingHauler != nil {
                    actionCard(prompt: "Install your \(turn.pendingHauler!.type.displayName) critter here?", accent: .green) {
                        Button("Install (Space)") {
                            viewModel.selectPlot(plotID)
                            viewModel.interact()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else if hasHauler {
                    actionCard(prompt: "Plot \(plotID) — \(plot.hauler?.type.displayName ?? "") critter working", accent: .yellow) {
                        Button("Pick up") {
                            viewModel.selectPlot(plotID)
                            viewModel.pickupSelectedHauler()
                        }
                        Button("Sell ($50)") {
                            viewModel.selectPlot(plotID)
                            viewModel.sellSelectedHauler()
                        }
                    }
                } else {
                    infoCard("Empty plot \(plotID) (\(plot.terrain.displayName)) — buy a critter at the Corral 🦾 first")
                }
            case .grummle(let plotID):
                actionCard(prompt: "👾 A GRUMMLE! Catch it for $\(Rules.grummleBounty(round: state.round))!", accent: .purple) {
                    Button("Catch! (Space)") {
                        viewModel.selectPlot(plotID)
                        viewModel.interact()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.purple)
                }
            }
            Text("WASD / arrows: walk · Space: interact · E: cycle selected plot · mouse-drag: orbit camera")
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .padding(.bottom, 10)
    }

    private func buildingPrompt(_ id: String) -> String {
        switch id {
        case "corral": "Hauler Corral 🦾 — buy & equip critters (the Depot needs ferrite to keep prices low!)"
        case "survey": "Survey Office 🔭 — probe your plots for hidden lumite seams"
        case "deed": "Deed Office 📜 — list one of your plots for the next auction"
        case "saloon": "The Saloon 🍺 — end your turn early and win drink money"
        default: id
        }
    }

    @ViewBuilder
    private func infoCard(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(.white.opacity(0.85))
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.black.opacity(0.6))
            .clipShape(Capsule())
    }

    @ViewBuilder
    private func actionCard<Content: View>(prompt: String, accent: Color,
                                           @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 12) {
            Text(prompt)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
            content()
                .font(.system(size: 12, design: .monospaced))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(accent.opacity(0.25))
        .overlay(Capsule().stroke(accent.opacity(0.7), lineWidth: 1))
        .clipShape(Capsule())
    }

    // MARK: Sheets (unchanged behaviour, now floating over the 3D world)

    @ViewBuilder
    private func sheetOverlay(_ sheet: GameViewModel.BuildSheet, state: GameState, player: Player) -> some View {
        Color.black.opacity(0.55).ignoresSafeArea()
            .onTapGesture { viewModel.closeSheet() }
        VStack(spacing: 10) {
            switch sheet {
            case .corral:
                Text("Hauler Corral 🦾")
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                let base = RulesEngine.haulerPrice(state: state)
                Text(base >= Rules.haulerSpikePrice
                     ? "⚠ The Depot is out of ferrite — prices exploded!"
                     : "Depot has ferrite: critters at $\(base)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(base >= Rules.haulerSpikePrice ? .orange : .secondary)
                ForEach(Array(Resource.allCases.filter { $0 != .lumite || state.mode.hasLumite }), id: \.self) { resource in
                    Button {
                        viewModel.buyHauler(resource)
                    } label: {
                        HStack {
                            Text(icon(resource))
                            Text("\(resource.displayName) critter")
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
                Text("Survey Office 🔭")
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
                Text("Deed Office 📜")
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
            Button("Close (Esc)") { viewModel.closeSheet() }
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(width: 360)
        .background(Color(red: 0.1, green: 0.08, blue: 0.16))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.25), lineWidth: 1))
    }
}