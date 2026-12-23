import Foundation

/// Computer settlers: claim, auction, build and market decisions.
/// Deterministic given the game RNG and the difficulty setting.
public enum AIBrain {

    // MARK: - Strategy

    /// The resource this AI settles around, based on its land and the mode.
    public static func strategy(_ state: GameState, playerID: Int) -> Resource {
        var scores: [Resource: Int] = [.grain: 0, .voltite: 0, .ferrite: 0, .lumite: 0]
        for plot in state.plotsOf(playerID) where plot.hauler == nil {
            for resource in Resource.allCases where resource != .lumite || plot.surveyed {
                scores[resource]! += RulesEngine.baseQuality(resource, plot: plot)
            }
        }
        if let talent = state.players[playerID].race.harvestTalent { scores[talent]! += 2 }
        // Chase whatever the Depot pays best for.
        for resource in Resource.allCases where scores[resource]! > 0 {
            scores[resource]! += state.depotPrice(resource) / 20
        }
        return best(scores)
    }

    /// Highest score, in a fixed order on ties (dictionaries have none).
    private static func best(_ scores: [Resource: Int]) -> Resource {
        var winner = Resource.ferrite
        for resource in Resource.allCases where scores[resource, default: 0] > scores[winner, default: 0] {
            winner = resource
        }
        return winner
    }

    // MARK: - Land

    public static func plotValue(_ state: GameState, plotID: Int, playerID: Int) -> Int {
        let plot = state.plots[plotID]
        var value = plot.terrain == .plains ? 2 : 3
        if plot.surveyed { value += plot.lumiteQuality * 3 / 2 }
        else if plot.terrain != .river { value += 1 } // lottery ticket
        if plot.crater == true { value += 3 }
        // Synergy with land already owned next door.
        let neighbours = state.plots.filter {
            $0.owner == playerID && $0.id != plotID
                && abs($0.row - plot.row) + abs($0.col - plot.col) == 1
        }
        return value + min(2, neighbours.count)
    }

    /// The plot this settler will wait for during the land grant.
    static func claimWish(_ state: inout GameState, playerID: Int) -> Int? {
        let noise = switch state.aiDifficulty { case .easy: 40; case .normal: 22; case .hard: 8 }
        var wish: (id: Int, value: Int)?
        for plot in state.plots where plot.owner == nil {
            let value = plotValue(state, plotID: plot.id, playerID: playerID) * 10 + state.rng.next(int: noise)
            if wish == nil || value > wish!.value { wish = (plot.id, value) }
        }
        return wish?.id
    }

    static func claimShouldPress(_ state: inout GameState, playerID: Int) -> Bool {
        guard let lc = state.landClaim, lc.claimed[playerID] == nil else { return false }
        // Humans see the frame arrive first; so do we.
        let reaction = switch state.aiDifficulty { case .easy: 0.85; case .normal: 0.65; case .hard: 0.4 }
        guard lc.cursorTimer >= lc.cursorInterval * reaction else { return false }
        guard let wish = lc.wishes[playerID] else { return lc.loopsDone >= 1 }
        if state.plots[wish].owner != nil {
            state.landClaim!.wishes[playerID] = claimWish(&state, playerID: playerID)
            return false
        }
        return lc.currentPlotID == wish
    }

    // MARK: - Trading floor

    /// Decides once, as the floor opens, what a deal is worth.
    static func floorPlan(_ state: inout GameState, playerID pid: Int) -> TradingFloor.Plan? {
        guard let f = state.floor else { return nil }
        let player = state.players[pid]
        let skill = state.aiDifficulty.priceSkill
        let mood = Double(state.rng.next(int: 101)) / 100
        let pause = state.aiDifficulty.reactionDelay * (0.2 + mood)

        switch f.kind {
        case .land(let plotID):
            guard state.plots[plotID].owner != pid else { return nil }
            let value = Double(plotValue(state, plotID: plotID, playerID: pid))
            // Late land has fewer harvests left to earn itself back, but it
            // always counts in full for the score: never stop at a bargain.
            let horizon = 0.8 + 0.2 * Double(state.totalRounds - state.round) / Double(state.totalRounds)
            let rich = 1 + min(0.7, Double(player.money) / 5000)
            var worth = Double(state.landPrice) * (0.9 + 0.2 * value) * (0.75 + 0.6 * mood) * (0.6 + 0.4 * skill) * horizon * rich
            worth = min(worth, Double(Rules.landScorePerPlot) * (state.plots[plotID].crater == true ? 1.4 : 0.95))
            // Keep enough for a hauler on each of the first empty plots.
            let empty = state.plotsOf(pid).filter { $0.hauler == nil }.count
            let reserve = 120 + 130 * Double(min(2, empty))
            return .init(limit: min(worth, Double(player.money) - reserve), target: 0, patience: 0.7, pause: pause * 0.7)

        case .goods(let resource):
            let need = f.need[pid], amount = player.amount(resource)
            switch f.roles[pid] {
            case .out:
                return nil
            case .sell:
                return .init(limit: f.low, target: need, patience: 0.6 + 0.35 * mood * skill, pause: pause)
            case .buy:
                let normal = f.high
                var limit = normal * (0.9 + 0.35 * mood)
                // Desperation pays: an empty pantry beats any principle.
                if amount == 0 || need - amount >= 2 { limit = max(limit, normal * (1.6 + mood)) }
                return .init(limit: min(limit, Double(player.money) * 0.6), target: need,
                             patience: 0.45 + 0.35 * mood * skill, pause: pause)
            }
        }
    }

    /// Which way to walk right now: -1, 0 or 1.
    static func floorMove(_ state: GameState, floor f: inout TradingFloor, playerID pid: Int, dt: Double) -> Double {
        guard var plan = f.plans[pid] else { return 0 }
        if plan.pause > 0 {
            plan.pause -= dt
            f.plans[pid] = plan
            return 0
        }
        let here = f.price[pid]
        let progress = 1 - f.timer / f.timerTotal
        // Ends exactly on the mark, whatever the length of a tick: goods only
        // change hands when two prices really meet.
        func toward(_ target: Double) -> Double {
            max(-1, min(1, (target - here) / (f.span / 3 * dt)))
        }

        guard let resource = f.resource else {
            // Land: stay just ahead of the best rival. The bids climb all
            // through the auction; the real limit only shows at the end.
            let nerve = 0.4 + 0.6 * min(1, progress / plan.patience)
            let willing = f.timer <= TradingFloor.lastCall + 0.01 ? plan.limit : f.low + (plan.limit - f.low) * nerve
            let rival = f.roles.indices.filter { $0 != pid && f.roles[$0] == .buy && f.isActive($0) }
                .map { f.price[$0] }.max()
            let goal = min(rival.map { $0 + f.span * 0.05 } ?? f.low + 1, willing)
            guard goal >= (rival.map { $0 + 1 } ?? f.low), here < goal else { return 0 }
            if here + f.span / 3 * dt >= goal {
                // Took the lead: catch a breath before answering the next bid.
                let wobble = Double((f.arrivals &* 37 &+ pid &* 11) % 10) / 10
                f.plans[pid]!.pause = state.aiDifficulty.reactionDelay * (0.3 + wobble)
            }
            return 1
        }

        let amount = state.players[pid].amount(resource)
        let ease = min(1, progress / plan.patience)
        switch f.roles[pid] {
        case .out:
            return 0

        case .buy:
            if amount >= plan.target { return toward(f.buyerBench) }
            let ask = f.bestSeller().map { f.price[$0] }
            let offer = [ask, f.depotSells.map(Double.init)].compactMap { $0 }.min()
            if let offer, offer <= plan.limit, progress > 0.25 || offer <= f.low + f.span * 0.5 {
                return toward(offer)
            }
            return toward(f.low + (plan.limit - f.low) * ease)

        case .sell:
            if amount <= plan.target { return toward(f.sellerBench) }
            let shop = Double(f.depotBuys ?? Int(f.low))
            let hungry = f.roles.indices.contains { other in
                f.roles[other] == .buy && (f.plans[other].map { state.players[other].amount(resource) < $0.target } ?? true)
            }
            guard hungry else { return progress > 0.08 ? toward(shop) : toward(f.high) }
            // Hold out for settlers first, settle for the Depot at the end.
            let floorPrice = progress > 0.82 ? shop : f.low + f.span * 0.3
            let desire = f.high - (f.high - floorPrice) * ease
            if let bidder = f.bestBuyer(), f.price[bidder] >= desire - f.span * 0.2 { return toward(f.price[bidder]) }
            return toward(desire)
        }
    }

    // MARK: - Build phase

    public enum BuildAction: Sendable, Equatable {
        case survey(Int)
        case buy(Resource)
        case install(Int)
        case saloon
    }

    /// The next thing this settler wants to do. The app walks them there; the
    /// headless simulator performs it on the spot.
    public static func nextBuildAction(_ state: GameState) -> BuildAction {
        guard let turn = state.build?.turn else { return .saloon }
        let pid = turn.playerID
        let player = state.players[pid]
        let empties = state.plotsOf(pid).filter { $0.hauler == nil }

        if let hauler = turn.pendingHauler {
            if let plot = bestPlot(for: hauler.type, in: empties, state: state, playerID: pid) { return .install(plot.id) }
            return .saloon
        }
        guard turn.timeRemaining > 7, !empties.isEmpty else { return .saloon }

        if let target = empties.first(where: { state.isUnexplored($0.id) }) {
            return .survey(target.id)
        }
        for type in wishList(state: state, playerID: pid, empties: empties)
        where bestPlot(for: type, in: empties, state: state, playerID: pid) != nil {
            return player.money >= state.haulerCost(type, playerID: pid) + 25 ? .buy(type) : .saloon
        }
        return .saloon
    }

    /// Performs one action on the state, including the time it costs.
    @discardableResult
    public static func perform(_ action: BuildAction, on state: inout GameState) -> Bool {
        guard let pid = state.build?.turn?.playerID else { return false }
        switch action {
        case .survey(let plot):
            return state.survey(playerID: pid, plotID: plot)
        case .buy(let type):
            state.build!.turn!.timeRemaining -= 3
            return state.buyHauler(playerID: pid, type: type)
        case .install(let plot):
            state.build!.turn!.timeRemaining -= 4
            return state.installHauler(playerID: pid, plotID: plot)
        case .saloon:
            return state.enterSaloon(playerID: pid)
        }
    }

    /// Plays a whole turn at once.
    public static func runBuildTurn(_ state: inout GameState) {
        for _ in 0..<40 where state.build?.turn != nil {
            if !perform(nextBuildAction(state), on: &state) { state.endBuildTurn() }
        }
    }

    static func wishList(state: GameState, playerID: Int, empties: [Plot]) -> [Resource] {
        let mine = state.installedHaulers(of: playerID)
        let count = { (type: Resource) in mine.filter { $0.hauler?.type == type }.count }
        let nonVolt = mine.count - count(.voltite)

        var wishes: [Resource] = []
        // Food security first: roughly one grain hauler per 3 grain of need.
        if count(.grain) * 3 < Rules.grainNeed(round: state.round) { wishes.append(.grain) }
        // Then energy: every non-volt hauler eats a voltite per round.
        let power = state.players[playerID].amount(.voltite) / 2 + count(.voltite) * 3
        if power < nonVolt + 1 { wishes.append(.voltite) }
        if empties.contains(where: { $0.surveyed && $0.lumiteQuality >= 2 }) { wishes.append(.lumite) }
        wishes.append(strategy(state, playerID: playerID))
        return wishes + [.ferrite, .voltite, .grain]
    }

    static func bestPlot(for type: Resource, in plots: [Plot], state: GameState, playerID: Int) -> Plot? {
        var winner: (plot: Plot, score: Int)?
        for plot in plots where type != .lumite || plot.surveyed {
            let quality = RulesEngine.baseQuality(type, plot: plot)
            guard quality > 0 else { continue }
            let friendly = state.plots.contains {
                $0.owner == playerID && $0.hauler?.type == type
                    && abs($0.row - plot.row) + abs($0.col - plot.col) == 1
            }
            let score = quality * 2 + (friendly ? 1 : 0)
            if winner == nil || score > winner!.score { winner = (plot, score) }
        }
        return winner?.plot
    }
}

// MARK: - Headless simulator

/// Drives a full game without any UI — used for tests, balance runs and
/// the `--simulate` command.
public enum GameSimulator {

    public static func run(seed: UInt64? = nil, mode: GameMode = .standard,
                           difficulty: AIDifficulty = .normal,
                           tick: Double = 0.1, maxTicks: Int = 2_000_000) -> GameState {
        var state = GameState(mode: mode, humanRaces: [], aiDifficulty: difficulty,
                              seed: seed ?? UInt64.random(in: 1...UInt64.max))
        var ticks = 0
        while state.phase != .gameOver && ticks < maxTicks {
            ticks += 1
            step(&state, tick)
        }
        return state
    }

    /// One tick of whatever phase the game is in, with nobody at the controls.
    public static func step(_ state: inout GameState, _ tick: Double) {
        switch state.phase {
        case .briefing: state.beginRound()
        case .landClaim: state.tickLandClaim(tick)
        case .landAuction, .market: state.tickFloor(tick)
        case .build:
            if state.build?.turn == nil { state.continueBuild(); return }
            if state.players[state.build!.turn!.playerID].isAI {
                AIBrain.runBuildTurn(&state)
            } else {
                state.tickBuild(tick * 4) // let the clock run out
            }
        case .harvest: state.startMarketPhase()
        case .ledger: state.nextRound()
        case .gameOver: break
        }
    }
}
