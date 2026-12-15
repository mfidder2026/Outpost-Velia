import Foundation

/// Pure rules: production, consumption, spoilage, scoring and endings.
/// Everything here is deterministic given the state and its RNG.
public enum RulesEngine {

    // MARK: - Production quality

    /// Base yield (0...3) of a hauler type on a plot, before bonuses.
    public static func baseQuality(_ type: Resource, terrain: Terrain, lumiteQuality: Int) -> Int {
        switch type {
        case .grain:
            switch terrain {
            case .river: 3
            case .plains: 2
            case .mountain: 0
            }
        case .voltite:
            switch terrain {
            case .plains: 3
            case .river: 2
            case .mountain: 1
            }
        case .ferrite:
            switch terrain {
            case .mountain: 3
            case .plains: 1
            case .river: 0 // mining impossible on river plots
            }
        case .lumite:
            terrain == .river ? 0 : min(3, max(0, lumiteQuality))
        }
    }

    /// +1 when the same resource runs on an orthogonally adjacent owned plot.
    public static func scaleBonus(plot: Plot, plots: [Plot]) -> Int {
        let hauler = plot.hauler
        guard let type = hauler?.type, hauler?.broken != true else { return 0 }
        for other in plots where other.owner == plot.owner && other.id != plot.id {
            if other.hauler?.type == type, other.hauler?.broken != true {
                if abs(other.row - plot.row) + abs(other.col - plot.col) == 1 {
                    return 1
                }
            }
        }
        return 0
    }

    /// Learning curve: +1 per completed set of three plots of the same
    /// resource (capped at +2), across the whole player, neighbors or not.
    public static func learningBonus(playerID: Int, type: Resource, plots: [Plot]) -> Int {
        let count = plots.filter {
            $0.owner == playerID && $0.hauler?.type == type && $0.hauler?.broken != true
        }.count
        return min(2, count / 3)
    }

    // MARK: - Harvest

    public struct PlayerHarvest: Codable, Sendable {
        public var playerID: Int
        public var produced: [Resource: Int]
        public var energyDeficit: Int
        public var stalledHaulers: [Int]
        public var spoiled: [Resource: Int]
        public var grainEaten: Int
    }

    public struct HarvestReport: Codable, Sendable {
        public var round: Int
        public var globalEvent: GlobalEvent?
        public var playerEvents: [Int: [String]]
        public var perPlayer: [PlayerHarvest]
        public var colonyCollapsed: Bool
    }

    /// Resolve one harvest: global event, energy, production, eating,
    /// spoilage, player events, colony-collapse check. Mutates state.
    public static func resolveHarvest(state: inout GameState) -> HarvestReport {
        var rng = state.rng
        let round = state.round

        // 1) Global event (never in the final round: colony ship returns).
        var event: GlobalEvent?
        if round < state.totalRounds {
            event = EventTable.rollGlobalEvent(state: &state, rng: &rng)
            if let event { EventTable.applyGlobal(event, to: &state, rng: &rng) }
        }

        // 2) Production per player.
        var reports: [PlayerHarvest] = []
        let roster = state.players.map(\.id)
        for pid in roster {
            var produced: [Resource: Int] = [:]
            var stalled: [Int] = []

            // Voltite first: it powers everything else.
            for plot in state.plots where plot.owner == pid {
                guard let hauler = plot.hauler, hauler.broken != true,
                      hauler.type == .voltite else { continue }
                let quality = baseQuality(.voltite, terrain: plot.terrain, lumiteQuality: plot.lumiteQuality)
                var yield = quality + rng.next(int: 2) + scaleBonus(plot: plot, plots: state.plots)
                    + learningBonus(playerID: pid, type: .voltite, plots: state.plots)
                if event == .solarFlare { yield += 1 }
                if event == .causticShowers { yield = yield / 2 }
                produced[.voltite, default: 0] += min(8, max(0, yield))
            }

            // Everything else needs one voltite per hauler.
            let nonVoltite = state.plots.filter {
                $0.owner == pid && $0.hauler?.broken != true && $0.hauler?.type != .voltite
            }
            let available = (state.players[pid].stock[.voltite] ?? 0) + produced[.voltite, default: 0]
            let deficit = max(0, nonVoltite.count - available)
            if deficit > 0 {
                stalled = rng.shuffled(nonVoltite).prefix(deficit).map(\.id)
            }

            let stalledSet = Set(stalled)
            for plot in state.plots where plot.owner == pid {
                guard let hauler = plot.hauler, hauler.broken != true,
                      hauler.type != .voltite, !stalledSet.contains(plot.id) else { continue }
                let quality = baseQuality(hauler.type, terrain: plot.terrain, lumiteQuality: plot.lumiteQuality)
                if hauler.type == .lumite && quality == 0 { continue } // no deposit, nothing to mine
                var yield = quality + rng.next(int: 2) + scaleBonus(plot: plot, plots: state.plots)
                    + learningBonus(playerID: pid, type: hauler.type, plots: state.plots)
                if event == .tremors && (hauler.type == .ferrite || hauler.type == .lumite) {
                    yield = yield / 2
                }
                if event == .locustSwarm && hauler.type == .grain {
                    // Pest attack: the leading player loses one food plot's output.
                    if EventTable.isLeader(state, playerID: pid) && rng.chance(40) { yield = 0 }
                }
                if event == .causticShowers && hauler.type == .grain { yield += 1 }
                produced[hauler.type, default: 0] += min(8, max(0, yield))
            }

            // Voltite is consumed by production; grain was eaten at build time.
            var stock = state.players[pid].stock
            for (resource, amount) in produced { stock[resource, default: 0] += amount }
            let voltiteNeeded = nonVoltite.count - stalled.count
            let voltiteUsed = min(stock[.voltite, default: 0], max(0, voltiteNeeded))
            stock[.voltite, default: 0] -= voltiteUsed

            // 3) Spoilage: half of unused grain/voltite above next round's
            //    need spoils; ferrite above the cap is lost; lumite keeps.
            var spoiled: [Resource: Int] = [:]
            let nextGrainNeed = Rules.grainNeed(round: min(round + 1, state.totalRounds))
            let nextVoltNeed = max(1, state.nonVoltiteHaulerCount(pid))
            let needs: [Resource: Int] = [.grain: nextGrainNeed, .voltite: nextVoltNeed]
            for resource in [Resource.grain, .voltite] {
                let surplus = max(0, stock[resource, default: 0] - (needs[resource] ?? 0))
                if surplus > 0 {
                    let loss = surplus / 2
                    stock[resource, default: 0] -= loss
                    spoiled[resource] = loss
                }
            }
            if stock[.ferrite, default: 0] > Rules.ferriteCap {
                let loss = stock[.ferrite, default: 0] - Rules.ferriteCap
                stock[.ferrite] = Rules.ferriteCap
                spoiled[.ferrite] = loss
            }

            state.players[pid].stock = stock
            reports.append(PlayerHarvest(playerID: pid, produced: produced,
                                         energyDeficit: deficit, stalledHaulers: stalled,
                                         spoiled: spoiled, grainEaten: 0))
        }

        // 4) Player-specific events (~25%, mostly once per game, rank weighted).
        var playerEvents: [Int: [String]] = [:]
        for pid in roster {
            if rng.chance(25) {
                if let text = EventTable.rollPlayerEvent(state: state, playerID: pid, rng: &rng) {
                    EventTable.applyPlayerEvent(text, to: &state, playerID: pid, rng: &rng)
                    playerEvents[pid, default: []].append(text)
                }
            }
        }

        // 5) Colony collapse: nobody anywhere has grain AND voltite.
        let totalGrain = state.players.reduce(0) { $0 + $1.amount(.grain) } + (state.depotStock[.grain] ?? 0)
        let totalVoltite = state.players.reduce(0) { $0 + $1.amount(.voltite) } + (state.depotStock[.voltite] ?? 0)
        let collapsed = totalGrain == 0 && totalVoltite == 0

        var report = HarvestReport(round: round, globalEvent: event, playerEvents: playerEvents,
                                   perPlayer: reports, colonyCollapsed: collapsed)
        state.rng = rng
        state.lastHarvest = report
        return report
    }

    // MARK: - Hauler pricing

    /// H.A.U.L.E.R. price: the Depot needs 2 ferrite in stock to build them;
    /// without ferrite the price explodes (beginner mode: fixed price).
    public static func haulerPrice(state: GameState) -> Int {
        if state.mode.fixedHaulerPrice { return Rules.haulerBasePrice }
        return (state.depotStock[.ferrite] ?? 0) >= 2 ? Rules.haulerBasePrice : Rules.haulerSpikePrice
    }

    // MARK: - Scoring & endings

    public static func score(player: Player, plots: [Plot], marketPrices: [Resource: Int]) -> Int {
        let land = plots.filter { $0.owner == player.id }.count * Rules.landScorePerPlot
        var goodsValue = 0
        for (resource, amount) in player.stock {
            goodsValue += amount * Rules.valuation(resource, marketPrices: marketPrices)
        }
        return max(0, player.money) + land + player.spentOnHaulers + goodsValue
    }

    public struct Ending: Codable, Sendable {
        public var title: String
        public var text: String
        public var colonyScore: Int
        public var collapsed: Bool
    }

    public static func colonyEnding(colonyScore: Int, collapsed: Bool) -> Ending {
        if collapsed {
            return Ending(title: "The Colony Perished",
                          text: "Without food or power, the settlement on Velia is abandoned. The Charter sends no rescue — only an invoice.",
                          colonyScore: colonyScore, collapsed: true)
        }
        let tiers: [(Int, String, String)] = [
            (120_000, "Luxurious Retreats", "The colony delighted the Charter with your exceptional achievement. Your retirement will be luxurious!"),
            (100_000, "Elegant Estates", "The colony succeeded... extremely well. You can now retire in elegant estates!"),
            (80_000, "Comfortable Lives", "The colony succeeded. The Charter is pleased by your efforts. You will live comfortably!"),
            (60_000, "Modest Comfort", "The colony was a success. You have met the minimum standards set by the Charter, but life will not be easy!"),
            (40_000, "Tent City", "The colony survived... barely. You will be living in tents. Few trade ships will come your way!"),
            (20_000, "Cast Adrift", "The colony failed... The Charter will no longer send trade ships. You are on your own!"),
            (0, "Debtors' Cell", "Overall, the colony failed...dismally. The Charter debtors' prison is your new home!"),
        ]
        for (threshold, title, text) in tiers where colonyScore >= threshold {
            return Ending(title: title, text: text, colonyScore: colonyScore, collapsed: false)
        }
        return Ending(title: "Debtors' Cell", text: tiers.last!.2, colonyScore: colonyScore, collapsed: false)
    }
}