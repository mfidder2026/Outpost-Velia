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

    /// The same for a real plot; a crater is as good as any mountain.
    public static func baseQuality(_ type: Resource, plot: Plot) -> Int {
        if plot.crater == true && type == .ferrite { return 3 }
        return baseQuality(type, terrain: plot.terrain, lumiteQuality: plot.lumiteQuality)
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

    /// What one plot brought in, for the harvest show.
    public struct PlotYield: Codable, Sendable {
        public var plotID: Int
        public var resource: Resource
        public var amount: Int
        public var stalled: Bool
        /// What it would have been without the event of this round.
        public var normal: Int?
    }

    public struct PlayerHarvest: Codable, Sendable {
        public var playerID: Int
        public var produced: [Resource: Int]
        public var energyDeficit: Int
        public var stalledHaulers: [Int]
        public var spoiled: [Resource: Int]
        public var voltiteUsed: Int
        /// Taken by raiders, after the harvest was in.
        public var stolen: [Resource: Int]?
    }

    public struct HarvestReport: Codable, Sendable {
        public var round: Int
        public var globalEvent: GlobalEvent?
        /// The plot a meteor hit or a hauler ran away from.
        public var struckPlot: Int?
        /// The trade of the hauler that was lost there.
        public var lostHauler: Resource?
        /// Whose farms the Glasswings picked.
        public var victim: Int?
        public var perPlayer: [PlayerHarvest]
        public var yields: [PlotYield]
        public var colonyCollapsed: Bool
        /// What raiders took from the shops, or a convoy brought them.
        public var shelves: [Resource: Int]?
    }

    /// Resolve one harvest: global event, energy, production, spoilage,
    /// colony-collapse check. Mutates state.
    public static func resolveHarvest(state: inout GameState) -> HarvestReport {
        var rng = state.rng
        let round = state.round

        // 1) Global event (never in the final round: colony ship returns).
        var event: GlobalEvent?
        var struck: Int?
        let before = state
        if round > 1 && round < state.totalRounds {
            event = EventTable.rollGlobalEvent(state: &state, rng: &rng)
            if let event, !event.followsHarvest { struck = EventTable.applyGlobal(event, to: &state, rng: &rng) }
        }
        let leader = state.ranking().first

        // 2) Production per player.
        var reports: [PlayerHarvest] = []
        var yields: [PlotYield] = []
        for pid in state.players.map(\.id) {
            let race = state.players[pid].race
            var produced: [Resource: Int] = [:]
            var talentLeft = 2

            func yield(of plot: Plot, _ type: Resource) -> (amount: Int, normal: Int) {
                var amount = baseQuality(type, plot: plot)
                if type == .lumite && amount == 0 { return (0, 0) } // no deposit, nothing to mine
                amount += rng.next(int: 2) + scaleBonus(plot: plot, plots: state.plots)
                    + learningBonus(playerID: pid, type: type, plots: state.plots)
                if plot.crater == true && (type == .ferrite || type == .lumite) { amount += Rules.craterBonus }
                if race.harvestTalent == type && talentLeft > 0 {
                    amount += 1
                    talentLeft -= 1
                }
                let normal = min(Rules.maxYield, max(0, amount))
                switch (event, type) {
                case (.solarFlare, .voltite), (.causticShowers, .grain): amount += 1
                case (.causticShowers, .voltite), (.tremors, .ferrite), (.tremors, .lumite): amount /= 2
                case (.locustSwarm, .grain) where pid == leader && rng.chance(40): amount = 0
                default: break
                }
                return (min(Rules.maxYield, max(0, amount)), normal)
            }

            // Voltite first: it powers everything else.
            for plot in state.plots where plot.owner == pid {
                guard let hauler = plot.hauler, !hauler.broken, hauler.type == .voltite else { continue }
                let (amount, normal) = yield(of: plot, .voltite)
                produced[.voltite, default: 0] += amount
                yields.append(.init(plotID: plot.id, resource: .voltite, amount: amount, stalled: false, normal: normal))
            }

            // Everything else needs one voltite per hauler.
            // Empty plots have no hauler and need no power.
            let nonVoltite = state.plots.filter { plot in
                guard plot.owner == pid, let hauler = plot.hauler else { return false }
                return !hauler.broken && hauler.type != .voltite
            }
            let available = state.players[pid].amount(.voltite) + produced[.voltite, default: 0]
            let deficit = max(0, nonVoltite.count - available)
            let stalled = deficit > 0 ? rng.shuffled(nonVoltite).prefix(deficit).map(\.id) : []

            for plot in nonVoltite {
                let type = plot.hauler!.type
                let isStalled = stalled.contains(plot.id)
                let (amount, normal) = isStalled ? (0, 0) : yield(of: plot, type)
                if amount > 0 { produced[type, default: 0] += amount }
                yields.append(.init(plotID: plot.id, resource: type, amount: amount, stalled: isStalled, normal: normal))
            }

            var stock = state.players[pid].stock
            for (resource, amount) in produced { stock[resource, default: 0] += amount }
            let voltiteUsed = min(stock[.voltite, default: 0], nonVoltite.count - stalled.count)
            stock[.voltite, default: 0] -= voltiteUsed

            // 3) Spoilage: half of the grain/voltite above next round's need
            //    spoils; ferrite above the cap is lost; lumite keeps.
            var spoiled: [Resource: Int] = [:]
            for resource in [Resource.grain, .voltite] {
                let surplus = max(0, stock[resource, default: 0] - state.need(of: resource, playerID: pid)
                                     - produced[resource, default: 0])
                let loss = surplus / 2
                if loss > 0 {
                    stock[resource, default: 0] -= loss
                    spoiled[resource] = loss
                }
            }
            if stock[.ferrite, default: 0] > Rules.ferriteCap {
                spoiled[.ferrite] = stock[.ferrite, default: 0] - Rules.ferriteCap
                stock[.ferrite] = Rules.ferriteCap
            }

            state.players[pid].stock = stock
            state.players[pid].tally.harvested = produced
            reports.append(PlayerHarvest(playerID: pid, produced: produced,
                                         energyDeficit: deficit, stalledHaulers: Array(stalled),
                                         spoiled: spoiled, voltiteUsed: voltiteUsed))
        }

        // Raiders wait politely until the harvest is in, then take the lot.
        if let event, event.followsHarvest {
            let had = state.players.map(\.stock)
            struck = EventTable.applyGlobal(event, to: &state, rng: &rng)
            for i in reports.indices {
                let pid = reports[i].playerID
                let gone = had[pid].compactMapValues { $0 > 0 ? $0 : nil }.filter { state.players[pid].amount($0.key) < $0.value }
                if !gone.isEmpty { reports[i].stolen = gone.reduce(into: [:]) { $0[$1.key] = $1.value - state.players[pid].amount($1.key) } }
            }
        }

        let shelves = event == .raiderShip || event == .tradeConvoy
            ? state.depotStock.reduce(into: [Resource: Int]()) { $0[$1.key] = $1.value - (before.depotStock[$1.key] ?? 0) } : nil

        // 4) Colony collapse: nobody anywhere has grain AND voltite.
        let totalGrain = state.players.reduce(0) { $0 + $1.amount(.grain) } + (state.depotStock[.grain] ?? 0)
        let totalVoltite = state.players.reduce(0) { $0 + $1.amount(.voltite) } + (state.depotStock[.voltite] ?? 0)
        let collapsed = totalGrain == 0 && totalVoltite == 0

        let report = HarvestReport(round: round, globalEvent: event, struckPlot: struck,
                                   lostHauler: struck.flatMap { before.plots[$0].hauler?.type },
                                   victim: event == .locustSwarm ? leader : nil,
                                   perPlayer: reports, yields: yields.sorted { $0.plotID < $1.plotID },
                                   colonyCollapsed: collapsed, shelves: shelves)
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
        public var stars: Int
        public var colonyScore: Int
        public var collapsed: Bool
    }

    public static func colonyEnding(colonyScore: Int, mode: GameMode, collapsed: Bool) -> Ending {
        let finale = Story.finale(colonyScore: colonyScore, mode: mode, collapsed: collapsed)
        return Ending(title: finale.title, text: finale.text, stars: finale.stars,
                      colonyScore: colonyScore, collapsed: collapsed)
    }
}
