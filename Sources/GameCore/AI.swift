import Foundation

/// Computer settlers: claim, auction, build and market decisions.
/// Deterministic given the game RNG and the difficulty setting.
public enum AIBrain {

    // MARK: - Strategy

    /// The resource this AI settles around, based on its land and the mode.
    public static func strategy(_ state: GameState, playerID: Int) -> Resource {
        if state.mode.hasLumite {
            let rich = state.plotsOf(playerID).filter { $0.surveyed && $0.lumiteQuality >= 2 }.count
            if rich >= 2 { return .lumite }
        }
        var scores: [Resource: Int] = [.grain: 0, .voltite: 0, .ferrite: 0, .lumite: 0]
        for plot in state.plotsOf(playerID) {
            switch plot.terrain {
            case .river:
                scores[.grain, default: 0] += 3
                scores[.voltite, default: 0] += 2
            case .plains:
                scores[.voltite, default: 0] += 3
                scores[.grain, default: 0] += 2
                scores[.ferrite, default: 0] += 1
            case .mountain:
                scores[.ferrite, default: 0] += 3
                scores[.voltite, default: 0] += 1
            }
            if plot.surveyed { scores[.lumite, default: 0] += plot.lumiteQuality }
        }
        // Energy self-sufficiency matters more than anything else.
        let nonVolt = state.nonVoltiteHaulerCount(playerID)
        let voltHaulers = state.installedHaulers(of: playerID).filter { $0.hauler?.type == .voltite }.count
        if voltHaulers < nonVolt { scores[.voltite, default: 0] += 4 }
        return scores.max { $0.value < $1.value }?.key ?? .ferrite
    }

    // MARK: - Land claim

    public static func plotValue(_ state: GameState, plotID: Int, playerID: Int) -> Int {
        let plot = state.plots[plotID]
        var value: Int
        switch plot.terrain {
        case .river: value = 3
        case .mountain: value = 3
        case .plains: value = 2
        }
        if state.mode.hasLumite {
            if plot.surveyed {
                value += plot.lumiteQuality >= 2 ? 3 : (plot.lumiteQuality == 1 ? 1 : 0)
            } else if plot.terrain != .river {
                value += 1 // lottery ticket
            }
        }
        // Synergy with already-owned, working neighbours.
        let neighbours = state.plots.filter {
            $0.owner == playerID && $0.id != plotID
                && abs($0.row - plot.row) + abs($0.col - plot.col) == 1
                && $0.hauler != nil
        }
        value += min(2, neighbours.count)
        return value
    }

    public static func claimShouldPress(_ state: GameState, playerID: Int) -> Bool {
        guard let lc = state.landClaim, lc.distributionsLeft > 0,
              !lc.claimedBy.contains(playerID) else { return false }
        let value = plotValue(state, plotID: lc.currentPlotID, playerID: playerID)
        var threshold: Int
        switch state.aiDifficulty {
        case .easy: threshold = 3
        case .normal: threshold = 2
        case .hard: threshold = 2
        }
        // Early land rush: grab whatever is available in the first rounds.
        if state.round <= 2 { threshold -= 1 }
        return value >= max(0, threshold)
    }

    // MARK: - Land auctions

    public enum AuctionDecision { case bid, pass, wait }

    public static func auctionDecision(_ state: GameState, playerID: Int) -> AuctionDecision {
        guard let au = state.auction, let current = au.current,
              !au.passed.contains(playerID), au.highestBidder != playerID,
              let player = state.player(playerID) else { return .wait }
        // Reaction pacing: each AI acts once its delay slot has passed.
        let elapsed = Double(Rules.auctionSeconds) - au.timer
        let slot = Double(state.players.filter { $0.isAI && $0.id < playerID }.count)
        if elapsed < slot * state.aiDifficulty.reactionDelay { return .wait }

        let value = plotValue(state, plotID: current, playerID: playerID)
        var willingness = value * 20 + 20 + Int(20 * state.aiDifficulty.priceSkill)
        // Rich late-game settlers grab prime land more aggressively.
        willingness += player.money / 8
        if state.aiDifficulty == .easy { willingness = willingness * 2 / 3 }
        // Never spend the last dollars: keep a reserve for haulers and food.
        let spendCap = min(willingness, player.money - 300)
        let next = au.currentBid + Rules.auctionStep
        guard next <= spendCap else { return .pass }
        return .bid
    }

    // MARK: - Build phase

    static func aiSpendTime(_ state: inout GameState, _ seconds: Double) {
        if state.build?.turn != nil {
            state.build!.turn!.timeRemaining -= seconds
        }
    }

    /// Runs a full AI build turn synchronously: surveys, buys, installs,
    /// then retires to the Saloon when there is nothing left to do.
    public static func runBuildTurn(_ state: inout GameState) {
        guard let pid = state.build?.turn?.playerID else { return }
        var iterations = 0
        while iterations < 16 {
            iterations += 1
            guard state.build?.turn?.playerID == pid,
                  let player = state.player(pid) else { break }
            let timeLeft = state.build!.turn!.timeRemaining

            // Grummle spotted? Run and catch it (once per round).
            if state.build?.grummlePlot != nil && !player.grummleCaught {
                _ = state.catchGrummle(playerID: pid)
                aiSpendTime(&state, 4)
                continue
            }

            // Survey early in tournament mode: free information.
            if state.mode.hasLumite && iterations <= 2 && timeLeft > 25 {
                if let target = state.plotsOf(pid).first(where: { !$0.surveyed && $0.terrain != .river }) {
                    _ = state.survey(playerID: pid, plotID: target.id)
                    aiSpendTime(&state, 5)
                    continue
                }
            }

            let empties = state.plotsOf(pid).filter { $0.hauler == nil }
            guard !empties.isEmpty else {
                if state.log.last?.contains("no empty plots") != true {
                    state.appendLog("P\(pid + 1): no empty plots (owns \(state.plotsOf(pid).count), $\(player.money))")
                }
                if timeLeft > 1 { _ = state.enterSaloon(playerID: pid) }
                break
            }

            let type = desiredHaulerType(state: state, playerID: pid, empties: empties)
            // Fall back to other types when the wanted one has no suitable plot.
            let candidates: [Resource] = type == .lumite ? [.lumite] : [type, strategy(state, playerID: pid), .voltite, .grain, .ferrite]
            var chosenType: Resource?
            var chosenPlot: Plot?
            for candidate in candidates {
                if let plot = bestPlot(for: candidate, in: empties) {
                    chosenType = candidate
                    chosenPlot = plot
                    break
                }
            }
            guard let chosenType, let plot = chosenPlot else {
                if timeLeft > 1 { _ = state.enterSaloon(playerID: pid) }
                break
            }

            let cost = RulesEngine.haulerPrice(state: state) + chosenType.equipmentCost
            guard player.money >= cost else {
                state.appendLog("P\(pid + 1): can't afford \(chosenType.displayName) hauler ($\(cost), has $\(player.money))")
                if timeLeft > 1 { _ = state.enterSaloon(playerID: pid) }
                break
            }

            if state.buyHauler(playerID: pid, type: chosenType),
               state.installHauler(playerID: pid, plotID: plot.id) {
                aiSpendTime(&state, 6)
                continue
            }
            break
        }
    }

    static func desiredHaulerType(state: GameState, playerID: Int, empties: [Plot]) -> Resource {
        let mine = state.installedHaulers(of: playerID)
        let volt = mine.filter { $0.hauler?.type == .voltite }.count
        let nonVolt = mine.count - volt
        let grain = mine.filter { $0.hauler?.type == .grain }.count

        // Food security first: roughly one grain hauler per 3 grain of need.
        let grainNeed = Rules.grainNeed(round: state.round)
        if grain * 3 < grainNeed && grain < 3 { return .grain }
        // Then energy: every non-volt hauler eats a voltite per round.
        if volt < nonVolt { return .voltite }
        if state.mode.hasLumite && empties.contains(where: { $0.surveyed && $0.lumiteQuality >= 2 }) {
            return .lumite
        }
        return strategy(state, playerID: playerID)
    }

    static func bestPlot(for type: Resource, in plots: [Plot]) -> Plot? {
        let candidates: [Plot]
        if type == .lumite {
            candidates = plots.filter { $0.surveyed && $0.lumiteQuality > 0 }
        } else {
            candidates = plots
        }
        return candidates
            .map { ($0, RulesEngine.baseQuality(type, terrain: $0.terrain, lumiteQuality: $0.lumiteQuality)) }
            .filter { $0.1 > 0 }
            .max { $0.1 < $1.1 }?
            .0
    }

    // MARK: - Market phase

    public static func marketRole(_ state: GameState, playerID: Int, resource: Resource) -> MarketState.Role {
        guard let player = state.player(playerID) else { return .skip }
        let amount = player.amount(resource)

        switch resource {
        case .lumite:
            return amount > 0 ? .sell : .skip
        case .grain:
            let need = Rules.grainNeed(round: min(state.round + 1, state.totalRounds))
            if amount < need { return player.money >= 50 ? .buy : .skip }
            if amount > need + 1 { return .sell }
            return .skip
        case .voltite:
            let need = max(1, state.nonVoltiteHaulerCount(playerID))
            if amount < need { return player.money >= 45 ? .buy : .skip }
            if amount > need + 1 { return .sell }
            return .skip
        case .ferrite:
            // Keep the Depot stocked so H.A.U.L.E.R. prices stay at $100.
            let depotLow = (state.depotStock[.ferrite] ?? 0) < 4
            if amount > 4 || (depotLow && amount >= 2) { return .sell }
            return .skip
        }
    }

    public static func aiAsk(_ state: GameState, playerID: Int, resource: Resource) -> Int {
        guard let market = state.market else { return resource.depotSellPrice }
        if resource == .lumite { return market.lumiteExportPrice }
        let floor = resource.depotSellPrice
        let skill = state.aiDifficulty.priceSkill
        let ask = Int(Double(market.currentPrice) * (1.0 + 0.2 * skill)) + 10
        return max(floor, ask)
    }

    /// AI buyers only accept prices within their budget; humans decide for themselves.
    public static func buyerAccepts(_ state: GameState, buyerID: Int, price: Int) -> Bool {
        guard let buyer = state.player(buyerID), buyer.isAI,
              let market = state.market else { return true }
        let resource = market.resource
        var maxPay: Int
        switch resource {
        case .grain: maxPay = 50 + Int(30 * state.aiDifficulty.priceSkill)
        case .voltite: maxPay = 45 + Int(30 * state.aiDifficulty.priceSkill)
        case .ferrite: maxPay = 85 + Int(30 * state.aiDifficulty.priceSkill)
        case .lumite: return false // AI never buys lumite (nobody sells it but them)
        }
        // Desperation pays: a starving settler holds out for almost any price,
        // which is what lets skillful sellers squeeze a monopoly.
        if resource == .voltite && buyer.amount(.voltite) == 0 { maxPay += 100 }
        if resource == .grain && buyer.amount(.grain) == 0 { maxPay += 100 }
        if (resource == .grain || resource == .voltite) && buyer.amount(resource) == 0 {
            maxPay = max(maxPay, 180)
        }
        return price <= maxPay && buyer.money >= price
    }

    /// AI buyers stop once they hold enough for next round's needs —
    /// no more dumping the entire wallet on grain.
    public static func aiDoneBuying(_ state: GameState, playerID: Int, resource: Resource) -> Bool {
        guard let player = state.player(playerID) else { return true }
        switch resource {
        case .grain:
            let need = Rules.grainNeed(round: min(state.round + 1, state.totalRounds))
            return player.amount(.grain) >= need
        case .voltite:
            let need = max(1, state.nonVoltiteHaulerCount(playerID))
            return player.amount(.voltite) >= need + 1
        case .ferrite:
            return player.amount(.ferrite) >= 4
        case .lumite:
            return true // AI never buys lumite
        }
    }

    /// Walks an AI figure toward its target during the running stage.
    public static func marketStep(_ state: inout GameState, playerID: Int) {
        guard var m = state.market, m.stage == .running,
              let role = m.roles[playerID], role != .skip,
              var fig = m.figures[playerID] else { return }
        let resource = m.resource

        func moveToward(_ tx: Double, _ ty: Double) {
            let dx = tx - fig.x, dy = ty - fig.y
            let dist = (dx * dx + dy * dy).squareRoot()
            if dist > 0.001 {
                let step = min(0.02, dist)
                fig.x += dx / dist * step
                fig.y += dy / dist * step
            }
        }

        switch role {
        case .buy:
            if resource != .lumite && state.depotCanSell(resource) {
                moveToward(MarketState.depotPosition.x, MarketState.depotPosition.y)
            } else {
                // Chase the cheapest player seller.
                var bestID: Int?
                var bestAsk = Int.max
                for (pid, r) in m.roles where r == .sell && pid != playerID {
                    let ask = m.asks[pid] ?? m.currentPrice
                    if ask < bestAsk { bestAsk = ask; bestID = pid }
                }
                if let bestID, let f = m.figures[bestID] {
                    moveToward(f.x, f.y)
                } else {
                    moveToward(MarketState.depotPosition.x, MarketState.depotPosition.y)
                }
            }
        case .sell:
            if resource == .lumite {
                moveToward(MarketState.depotPosition.x, MarketState.depotPosition.y)
            } else {
                // Nearest buyer, else the Depot (which always buys).
                var bestDist = Double.greatestFiniteMagnitude
                var target: (Double, Double)?
                for (pid, r) in m.roles where r == .buy && pid != playerID {
                    guard let f = m.figures[pid] else { continue }
                    let d = (f.x - fig.x) * (f.x - fig.x) + (f.y - fig.y) * (f.y - fig.y)
                    if d < bestDist { bestDist = d; target = (f.x, f.y) }
                }
                if let target {
                    moveToward(target.0, target.1)
                } else {
                    moveToward(MarketState.depotPosition.x, MarketState.depotPosition.y)
                }
            }
        case .skip:
            return
        }

        m.figures[playerID] = fig
        state.market = m
    }
}

// MARK: - Headless simulator

/// Drives a full game without any UI — used for tests, balance runs and
/// the `--simulate` command.
public enum GameSimulator {

    public static func run(seed: UInt64? = nil, mode: GameMode = .standard,
                           difficulty: AIDifficulty = .normal,
                           tick: Double = 0.1, maxTicks: Int = 2_000_000) -> GameState {
        var state = GameState(
            mode: mode,
            humanRaces: [],
            aiDifficulty: difficulty,
            seed: seed ?? UInt64.random(in: 1...UInt64.max)
        )
        var ticks = 0
        while state.phase != .gameOver && ticks < maxTicks {
            ticks += 1
            switch state.phase {
            case .landClaim:
                state.tickLandClaim(tick)
                for pid in state.players.filter({ $0.isAI }).map(\.id) {
                    if AIBrain.claimShouldPress(state, playerID: pid) {
                        _ = state.claimPlot(playerID: pid)
                    }
                }

            case .landAuction:
                state.tickAuction(tick)
                for pid in state.players.filter({ $0.isAI }).map(\.id) {
                    if AIBrain.auctionDecision(state, playerID: pid) == .bid {
                        state.bid(playerID: pid)
                    }
                }

            case .build:
                if state.build?.turn == nil {
                    state.continueBuild()
                } else if let pid = state.build?.turn?.playerID, state.players[pid].isAI {
                    AIBrain.runBuildTurn(&state)
                    if state.build?.turn != nil {
                        state.endBuildTurn()
                    }
                    state.continueBuild()
                } else {
                    // Human turns in a headless run: let the clock run out.
                    while state.build?.turn != nil {
                        state.tickBuild(tick * 4)
                    }
                    state.continueBuild()
                }

            case .harvest:
                state.startMarketPhase()

            case .market:
                state.tickMarket(tick)

            case .ledger:
                state.nextRound()

            case .gameOver:
                break
            }
        }
        return state
    }
}