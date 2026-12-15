import Foundation

// MARK: - Phases

public enum Phase: String, Codable, Sendable {
    case landClaim, landAuction, build, harvest, market, ledger, gameOver
}

// MARK: - Phase states

public struct LandClaimState: Codable, Sendable {
    /// The cursor walks plot ids 0...43 (snake order == MapGen order).
    public var cursorIndex: Int
    public var cursorTimer: Double
    public var cursorInterval: Double   // seconds per plot
    public var distributionsLeft: Int
    public var claimedBy: Set<Int>
    public var loopsDone: Int
    public var finishTimer: Double

    public init(cursorInterval: Double) {
        cursorIndex = 0
        cursorTimer = 0
        self.cursorInterval = cursorInterval
        distributionsLeft = 4
        claimedBy = []
        loopsDone = 0
        finishTimer = 0
    }

    public var currentPlotID: Int { cursorIndex }
}

public struct AuctionState: Codable, Sendable {
    public var queue: [Int]
    public var current: Int?
    public var currentBid: Int
    public var highestBidder: Int?
    public var passed: Set<Int>
    public var timer: Double

    public init(queue: [Int]) {
        self.queue = queue
        current = nil
        currentBid = 0
        highestBidder = nil
        passed = []
        timer = Double(Rules.auctionSeconds)
    }
}

public struct BuildTurn: Codable, Sendable {
    public var playerID: Int
    public var timeRemaining: Double
    public var timeTotal: Double
    public var grainFactor: Double
    public var pendingHauler: Hauler?

    public init(playerID: Int, timeRemaining: Double, timeTotal: Double, grainFactor: Double) {
        self.playerID = playerID
        self.timeRemaining = timeRemaining
        self.timeTotal = timeTotal
        self.grainFactor = grainFactor
        pendingHauler = nil
    }
}

public struct BuildState: Codable, Sendable {
    public var turnOrder: [Int]
    public var turnIndex: Int
    public var turn: BuildTurn?
    public var grummlePlot: Int?
    public var grummleTimer: Double

    public init(turnOrder: [Int]) {
        self.turnOrder = turnOrder
        turnIndex = 0
        turn = nil
        grummlePlot = nil
        grummleTimer = 6
    }
}

public struct MarketState: Codable, Sendable {
    public enum Role: String, Codable, Sendable { case buy, sell, skip }
    public enum Stage: String, Codable, Sendable { case roleChoice, running, done }

    public struct Figure: Codable, Sendable {
        public var x: Double
        public var y: Double
        public init(x: Double, y: Double) { self.x = x; self.y = y }
    }

    public var resource: Resource
    public var stage: Stage
    public var stageTimer: Double
    public var roles: [Int: Role]
    public var asks: [Int: Int]
    public var figures: [Int: Figure]
    public var currentPrice: Int
    public var lumiteExportPrice: Int
    public var dealTimer: Double
    public var askDecayTimer: Double
    public var tradesThisAuction: Int

    public init(resource: Resource, currentPrice: Int, lumiteExportPrice: Int) {
        self.resource = resource
        stage = .roleChoice
        stageTimer = 12
        roles = [:]
        asks = [:]
        figures = [:]
        self.currentPrice = currentPrice
        self.lumiteExportPrice = lumiteExportPrice
        dealTimer = 0.5
        askDecayTimer = 2.0
        tradesThisAuction = 0
    }

    public static let contactDistance = 0.10
    public static let depotPosition = Figure(x: 0.5, y: 0.5)
}

public struct ScoreEntry: Codable, Sendable {
    public var playerID: Int
    public var name: String
    public var race: Race
    public var money: Int
    public var plotCount: Int
    public var haulerInvestment: Int
    public var goodsValue: Int
    public var score: Int

    public init(playerID: Int, name: String, race: Race, money: Int, plotCount: Int,
                haulerInvestment: Int, goodsValue: Int, score: Int) {
        self.playerID = playerID
        self.name = name
        self.race = race
        self.money = money
        self.plotCount = plotCount
        self.haulerInvestment = haulerInvestment
        self.goodsValue = goodsValue
        self.score = score
    }
}

public struct LedgerReport: Codable, Sendable {
    public var round: Int
    public var entries: [ScoreEntry]   // sorted by score, descending
    public var colonyScore: Int
    public var shortage: Resource?
}

// MARK: - Game state

/// The complete, deterministic game state. Index invariant: `players[i].id == i`.
public struct GameState: Codable, Sendable {
    public var mode: GameMode
    public var aiDifficulty: AIDifficulty
    public var rng: RNG
    public var round: Int
    public var totalRounds: Int
    public var plots: [Plot]              // id == index, 0...43
    public var players: [Player]          // id == index
    public var phase: Phase
    public var depotStock: [Resource: Int]
    public var marketPrices: [Resource: Int]
    public var landClaim: LandClaimState?
    public var auction: AuctionState?
    public var build: BuildState?
    public var market: MarketState?
    public var marketQueue: [Resource]
    public var lastHarvest: RulesEngine.HarvestReport?
    public var eventCounts: [String: Int]
    public var depotFireRound: Int?
    public var ledger: LedgerReport?
    public var ending: RulesEngine.Ending?
    public var log: [String]

    public init(mode: GameMode, humanRaces: [Race], aiDifficulty: AIDifficulty, seed: UInt64) {
        self.mode = mode
        self.aiDifficulty = aiDifficulty
        var rng = RNG(seed: seed)
        self.rng = rng
        self.round = 1
        self.totalRounds = mode.totalRounds
        self.plots = MapGen.generate(mode: mode, rng: &rng)
        self.rng = rng

        // Humans first (ids 0...), AI Tincans fill the rest up to four.
        var players: [Player] = []
        for (i, race) in humanRaces.enumerated() {
            var money = Rules.startingMoney + race.moneyBonus
            if mode == .tournament { money += race == .tincan ? 200 : 0 }
            var player = Player(id: i, name: "Player \(i + 1)", race: race, isAI: false, money: money)
            if mode.generousStart {
                player.stock[.grain] = 5
                player.stock[.voltite] = 5
            }
            players.append(player)
        }
        while players.count < 4 {
            let i = players.count
            let money = Rules.startingMoney + Race.tincan.moneyBonus + (mode == .tournament ? 200 : 0)
            var player = Player(id: i, name: "AI \(i + 1)", race: .tincan, isAI: true, money: money)
            if mode.generousStart {
                player.stock[.grain] = 5
                player.stock[.voltite] = 5
            }
            players.append(player)
        }
        self.players = players

        self.phase = .landClaim
        self.depotStock = [.grain: 15, .voltite: 15, .ferrite: 12, .lumite: 0]
        self.marketPrices = [.grain: 50, .voltite: 45, .ferrite: 85, .lumite: 100]
        self.marketQueue = []
        self.eventCounts = [:]
        self.log = ["The colony ship leaves orbit. Round 1 of \(mode.totalRounds) on Velia."]

        startRound()
    }

    // MARK: - Helpers

    public func player(_ id: Int) -> Player? {
        id >= 0 && id < players.count ? players[id] : nil
    }

    public func plotsOf(_ playerID: Int) -> [Plot] {
        plots.filter { $0.owner == playerID }
    }

    public func installedHaulers(of playerID: Int) -> [Plot] {
        plots.filter { $0.owner == playerID && $0.hauler != nil }
    }

    public func nonVoltiteHaulerCount(_ playerID: Int) -> Int {
        installedHaulers(of: playerID).filter { $0.hauler?.type != .voltite }.count
    }

    public var winnerID: Int? {
        guard let ledger else { return nil }
        return ledger.entries.max { $0.score < $1.score }?.playerID
    }

    public mutating func appendLog(_ line: String) {
        log.append(line)
        if log.count > 1500 { log.removeFirst(log.count - 1500) }
    }

    // MARK: - Round flow

    public mutating func startRound() {
        for i in players.indices { players[i].grummleCaught = false }
        depotFireRound = nil
        // The colony keeps a small mine running: the Depot refills ferrite
        // every round so H.A.U.L.E.R. prices can recover from spikes.
        depotStock[.ferrite, default: 0] = min(30, (depotStock[.ferrite] ?? 0) + 3)
        landClaim = LandClaimState(cursorInterval: 1.0 / mode.cursorSpeed)
        phase = .landClaim
        appendLog("Round \(round): land distribution begins.")
    }

    // MARK: - Land claim

    public mutating func tickLandClaim(_ dt: Double) {
        guard phase == .landClaim, var lc = landClaim else { return }
        if lc.distributionsLeft <= 0 {
            lc.finishTimer += dt
            if lc.finishTimer >= 1.5 {
                landClaim = lc
                finishLandClaim()
            }
            landClaim = lc
            return
        }
        lc.cursorTimer += dt
        while lc.cursorTimer >= lc.cursorInterval {
            lc.cursorTimer -= lc.cursorInterval
            lc.cursorIndex += 1
            if lc.cursorIndex >= plots.count {
                lc.cursorIndex = 0
                lc.loopsDone += 1
            }
        }
        landClaim = lc
        // Nobody claimed everything? Two full sweeps and the grant is over.
        if lc.loopsDone >= 2 {
            finishLandClaim()
        }
    }

    @discardableResult
    public mutating func claimPlot(playerID: Int) -> Bool {
        guard phase == .landClaim, var lc = landClaim, lc.distributionsLeft > 0,
              !lc.claimedBy.contains(playerID) else { return false }
        let plotID = lc.cursorIndex
        guard plots[plotID].owner == nil else { return false }
        plots[plotID].owner = playerID
        lc.distributionsLeft -= 1
        lc.claimedBy.insert(playerID)
        lc.cursorIndex = (lc.cursorIndex + 1) % plots.count
        landClaim = lc
        appendLog("Player \(playerID + 1) claims plot \(plotID) (\(plots[plotID].terrain.displayName)).")
        if lc.distributionsLeft <= 0 {
            lc.finishTimer = 0.001 // brief pause, then finish
        }
        return true
    }

    mutating func finishLandClaim() {
        landClaim = nil
        if mode.hasLandAuctions {
            startLandAuction()
        } else {
            startBuildPhase()
        }
    }

    // MARK: - Land auctions

    mutating func startLandAuction() {
        var queue: [Int] = []
        let marked = plots.filter { $0.forSale && $0.owner != nil }.map(\.id)
        queue.append(contentsOf: marked)
        for id in queue { plots[id].forSale = false }
        if queue.count < 5 {
            let free = rng.shuffled(plots.filter { $0.owner == nil }.map(\.id))
            queue.append(contentsOf: free.prefix(5 - queue.count))
        }
        guard !queue.isEmpty else {
            startBuildPhase()
            return
        }
        auction = AuctionState(queue: queue)
        phase = .landAuction
        appendLog("Land auction: \(queue.count) plot(s) offered.")
        beginNextAuctionPlot()
    }

    mutating func beginNextAuctionPlot() {
        guard var au = auction else { return }
        guard !au.queue.isEmpty else {
            finishLandAuction()
            return
        }
        let plotID = au.queue.removeFirst()
        au.current = plotID
        au.currentBid = 0
        au.highestBidder = nil
        au.passed = []
        au.timer = Double(Rules.auctionSeconds)
        auction = au
        appendLog("Auctioning plot \(plotID) (\(plots[plotID].terrain.displayName)).")
    }

    public mutating func bid(playerID: Int) {
        guard phase == .landAuction, var au = auction, au.current != nil,
              !au.passed.contains(playerID), au.highestBidder != playerID,
              players[playerID].money >= au.currentBid + Rules.auctionStep else { return }
        au.currentBid += Rules.auctionStep
        au.highestBidder = playerID
        auction = au
        resolveAuctionIfDone()
    }

    public mutating func passAuction(playerID: Int) {
        guard phase == .landAuction, var au = auction, au.current != nil else { return }
        au.passed.insert(playerID)
        auction = au
        resolveAuctionIfDone()
    }

    public mutating func tickAuction(_ dt: Double) {
        guard phase == .landAuction, var au = auction, au.current != nil else { return }
        au.timer -= dt
        auction = au
        if au.timer <= 0 {
            resolveAuctionIfDone()
        }
    }

    mutating func resolveAuctionIfDone() {
        guard let au = auction, let current = au.current else { return }
        let everyoneButOnePassed = au.passed.count >= players.count - 1
        if !everyoneButOnePassed && au.timer > 0 { return }

        if let winner = au.highestBidder {
            players[winner].money = max(0, players[winner].money - au.currentBid)
            plots[current].owner = winner
            appendLog("Plot \(current) sold to Player \(winner + 1) for $\(au.currentBid).")
            // NOTE: keep `auction` alive; beginNextAuctionPlot moves on or finishes.
            beginNextAuctionPlot()
        } else {
            // Unsold: per the old rules the whole auction round ends here.
            appendLog("Plot \(current) goes unsold. Auctions end for this round.")
            finishLandAuction()
        }
    }

    mutating func finishLandAuction() {
        auction = nil
        startBuildPhase()
    }

    // MARK: - Build phase

    mutating func startBuildPhase() {
        build = BuildState(turnOrder: players.map(\.id))
        phase = .build
        appendLog("Build phase: round \(round).")
        beginBuildTurn()
    }

    mutating func beginBuildTurn() {
        guard var b = build, b.turnIndex < b.turnOrder.count else {
            finishBuildPhase()
            return
        }
        let pid = b.turnOrder[b.turnIndex]
        let need = Rules.grainNeed(round: round)
        let eaten = min(players[pid].amount(.grain), need)
        players[pid].stock[.grain, default: 0] -= eaten
        let factor = Rules.timeFactor(grainEaten: eaten, need: need)
        var total = Rules.baseBuildTime * players[pid].race.timeFactor
        if mode.generousStart { total *= 1.5 }
        total *= factor
        total = max(5, total)
        b.turn = BuildTurn(playerID: pid, timeRemaining: total, timeTotal: total, grainFactor: factor)
        b.grummlePlot = nil
        b.grummleTimer = Double(rng.next(int: 80)) / 10.0 + 4
        build = b
        appendLog("Player \(pid + 1) (\(players[pid].race.displayName)) builds — ate \(eaten)/\(need) grain.")
    }

    public mutating func tickBuild(_ dt: Double) {
        guard phase == .build, var b = build, var turn = b.turn else { return }
        turn.timeRemaining -= dt

        // Grummle appearance / disappearance.
        if b.grummlePlot == nil {
            b.grummleTimer -= dt
            if b.grummleTimer <= 0 {
                let mountains = plots.filter { $0.terrain == .mountain }
                if !mountains.isEmpty {
                    b.grummlePlot = mountains[rng.next(int: mountains.count)].id
                    b.grummleTimer = 3
                } else {
                    b.grummleTimer = 6
                }
            }
        } else {
            b.grummleTimer -= dt
            if b.grummleTimer <= 0 {
                b.grummlePlot = nil
                b.grummleTimer = Double(rng.next(int: 80)) / 10.0 + 4
            }
        }

        b.turn = turn
        build = b
        if turn.timeRemaining <= 0 {
            endBuildTurn()
        }
    }

    @discardableResult
    public mutating func buyHauler(playerID: Int, type: Resource) -> Bool {
        guard phase == .build, var b = build, var turn = b.turn,
              turn.playerID == playerID, turn.pendingHauler == nil else { return false }
        let base = RulesEngine.haulerPrice(state: self)
        let total = base + type.equipmentCost
        guard players[playerID].money >= total else { return false }
        if !mode.fixedHaulerPrice && base == Rules.haulerBasePrice {
            depotStock[.ferrite, default: 0] -= 2
        }
        players[playerID].money -= total
        players[playerID].spentOnHaulers += total
        turn.pendingHauler = Hauler(type: type)
        b.turn = turn
        build = b
        appendLog("Player \(playerID + 1) buys a \(type.displayName) hauler for $\(total).")
        return true
    }

    @discardableResult
    public mutating func installHauler(playerID: Int, plotID: Int) -> Bool {
        guard phase == .build, var b = build, var turn = b.turn,
              turn.playerID == playerID, let pending = turn.pendingHauler else { return false }
        guard plots[plotID].owner == playerID, plots[plotID].hauler == nil else { return false }
        plots[plotID].hauler = pending
        turn.pendingHauler = nil
        b.turn = turn
        build = b
        appendLog("Player \(playerID + 1) installs a \(pending.type.displayName) hauler on plot \(plotID).")
        return true
    }

    @discardableResult
    public mutating func transferHauler(playerID: Int, fromPlot: Int, toPlot: Int) -> Bool {
        guard phase == .build, let turn = build?.turn, turn.playerID == playerID,
              let hauler = plots[fromPlot].hauler, plots[fromPlot].owner == playerID,
              plots[toPlot].owner == playerID, plots[toPlot].hauler == nil else { return false }
        plots[fromPlot].hauler = nil
        plots[toPlot].hauler = hauler
        appendLog("Player \(playerID + 1) moves a hauler from plot \(fromPlot) to \(toPlot).")
        return true
    }

    @discardableResult
    public mutating func sellHauler(playerID: Int, plotID: Int) -> Bool {
        guard phase == .build, build?.turn?.playerID == playerID,
              plots[plotID].owner == playerID, plots[plotID].hauler != nil else { return false }
        plots[plotID].hauler = nil
        players[playerID].money += 50
        appendLog("Player \(playerID + 1) sells a hauler back to town for $50.")
        return true
    }

    /// Pick an installed hauler back up (to move or re-equip it later).
    @discardableResult
    public mutating func pickupHauler(playerID: Int, plotID: Int) -> Bool {
        guard phase == .build, var b = build, var turn = b.turn,
              turn.playerID == playerID, turn.pendingHauler == nil,
              plots[plotID].owner == playerID, let hauler = plots[plotID].hauler else { return false }
        plots[plotID].hauler = nil
        turn.pendingHauler = hauler
        b.turn = turn
        build = b
        appendLog("Player \(playerID + 1) picks up a hauler from plot \(plotID).")
        return true
    }

    @discardableResult
    public mutating func survey(playerID: Int, plotID: Int) -> Bool {
        guard mode.hasLumite, phase == .build, build?.turn?.playerID == playerID,
              plots[plotID].owner == playerID,
              !players[playerID].surveyedPlots.contains(plotID) else { return false }
        players[playerID].surveyedPlots.insert(plotID)
        plots[plotID].surveyed = true
        appendLog("Survey report for plot \(plotID): lumite quality \(plots[plotID].lumiteQuality)/3.")
        return true
    }

    @discardableResult
    public mutating func markForSale(playerID: Int, plotID: Int) -> Bool {
        guard phase == .build, build?.turn?.playerID == playerID,
              plots[plotID].owner == playerID else { return false }
        plots[plotID].forSale = true
        appendLog("Player \(playerID + 1) lists plot \(plotID) at the Deed Office.")
        return true
    }

    @discardableResult
    public mutating func enterSaloon(playerID: Int) -> Bool {
        guard phase == .build, var b = build, let turn = b.turn, turn.playerID == playerID else { return false }
        let fraction = max(0, min(1, turn.timeRemaining / max(1, turn.timeTotal)))
        let payout = min(250, Int(Double(20 + round * 20) * fraction))
        players[playerID].money += payout
        appendLog("Player \(playerID + 1) drinks at the Saloon: +$\(payout).")
        b.turn = turn
        build = b
        endBuildTurn()
        return true
    }

    @discardableResult
    public mutating func catchGrummle(playerID: Int) -> Bool {
        guard phase == .build, var b = build, let turn = b.turn, turn.playerID == playerID,
              b.grummlePlot != nil, !players[playerID].grummleCaught else { return false }
        let bounty = Rules.grummleBounty(round: round)
        players[playerID].money += bounty
        players[playerID].grummleCaught = true
        b.grummlePlot = nil
        b.grummleTimer = Double(rng.next(int: 80)) / 10.0 + 4
        build = b
        appendLog("Player \(playerID + 1) bagged a Grummle! Bounty: $\(bounty).")
        return true
    }

    /// Finish the current build turn and move to the next one (or harvest).
    public mutating func endBuildTurn() {
        guard var b = build, b.turn != nil else { return }
        if b.turn?.pendingHauler != nil {
            appendLog("Player \(b.turn!.playerID + 1)'s uninstalled hauler wandered off!")
        }
        b.turn = nil
        b.turnIndex += 1
        b.grummlePlot = nil
        build = b
    }

    /// Advance to the next build turn once the current one is over (turn == nil).
    public mutating func continueBuild() {
        guard phase == .build, let b = build else { return }
        if b.turn == nil {
            if b.turnIndex >= b.turnOrder.count {
                finishBuildPhase()
            } else {
                beginBuildTurn()
            }
        }
    }

    mutating func finishBuildPhase() {
        build = nil
        let report = RulesEngine.resolveHarvest(state: &self)
        phase = .harvest
        if report.colonyCollapsed {
            let colony = players.reduce(0) { $0 + $1.score }
            ending = RulesEngine.colonyEnding(colonyScore: colony, collapsed: true)
            phase = .gameOver
            appendLog("The colony perished: no grain and no voltite anywhere on Velia.")
        } else {
            appendLog("Harvest resolved.")
        }
    }

    // MARK: - Market phase

    public mutating func startMarketPhase() {
        marketQueue = mode.hasLumite
            ? [.ferrite, .lumite, .grain, .voltite]
            : [.ferrite, .grain, .voltite]
        phase = .market
        beginNextMarket()
    }

    mutating func beginNextMarket() {
        guard !marketQueue.isEmpty else {
            finishMarketPhase()
            return
        }
        let resource = marketQueue.removeFirst()
        let startPrice = resource.depotBuyPrice ?? 100
        let exportPrice = resource == .lumite ? 50 + rng.next(int: 11) * 10 : 0
        var m = MarketState(resource: resource, currentPrice: startPrice, lumiteExportPrice: exportPrice)
        for (i, p) in players.enumerated() {
            let lane = players.count > 1 ? Double(i) / Double(players.count - 1) : 0.5
            m.figures[p.id] = MarketState.Figure(x: lane, y: 0.85)
        }
        market = m
        // AI settlers decide their role (and ask price) right away.
        for p in players where p.isAI {
            let role = AIBrain.marketRole(self, playerID: p.id, resource: resource)
            market!.roles[p.id] = role
            if role == .sell {
                market!.asks[p.id] = AIBrain.aiAsk(self, playerID: p.id, resource: resource)
            }
        }
        appendLog("Market opens: \(resource.displayName).")
    }

    public mutating func tickMarket(_ dt: Double) {
        guard phase == .market, market != nil else { return }
        market!.stageTimer -= dt

        switch market!.stage {
        case .roleChoice:
            let allDecided = players.allSatisfy { market!.roles[$0.id] != nil }
            if allDecided || market!.stageTimer <= 0 {
                for pid in players.map(\.id) where market!.roles[pid] == nil {
                    market!.roles[pid] = .skip
                }
                let resource = market!.resource
                let hasSeller = players.contains { market!.roles[$0.id] == .sell && $0.amount(resource) > 0 }
                    || depotCanSell(resource)
                if !hasSeller {
                    appendLog("No sellers for \(resource.displayName) — auction skipped.")
                    market = nil
                    beginNextMarket()
                    return
                }
                market!.stage = .running
                market!.stageTimer = 30
                for pid in players.map(\.id) {
                    let targetY = market!.roles[pid] == .sell ? 0.9 : 0.1
                    market!.figures[pid]?.y = targetY
                }
            }

        case .running:
            let aiIDs = players.filter { $0.isAI && market!.roles[$0.id] != .skip }.map(\.id)
            for pid in aiIDs {
                AIBrain.marketStep(&self, playerID: pid)
            }
            // AI sellers slowly lower their asks when business is slow.
            market!.askDecayTimer -= dt
            if market!.askDecayTimer <= 0 {
                market!.askDecayTimer = 2.0
                let resource = market!.resource
                let floor = resource.depotSellPrice
                for pid in players.map(\.id) where players[pid].isAI && market!.roles[pid] == .sell {
                    let current = market!.asks[pid] ?? market!.currentPrice
                    if current > floor {
                        market!.asks[pid] = max(floor, current - 10)
                    }
                }
            }
            market!.dealTimer -= dt
            if market!.dealTimer <= 0 {
                market!.dealTimer = 0.5
                tryMarketDeals()
            }
            if market!.stageTimer <= 0 {
                endMarketAuction()
            }

        case .done:
            endMarketAuction()
        }
    }

    func depotCanSell(_ resource: Resource) -> Bool {
        guard resource != .lumite else { return false }
        if depotFireRound == round { return false }
        return (depotStock[resource] ?? 0) > 0
    }

    public mutating func moveFigure(playerID: Int, dx: Double, dy: Double) {
        guard phase == .market, var m = market, m.stage == .running,
              var fig = m.figures[playerID] else { return }
        fig.x = min(1, max(0, fig.x + dx))
        fig.y = min(1, max(0, fig.y + dy))
        m.figures[playerID] = fig
        market = m
    }

    public mutating func setAsk(playerID: Int, price: Int) {
        guard var m = market, m.roles[playerID] == .sell else { return }
        m.asks[playerID] = min(999, max(1, price))
        market = m
    }

    public mutating func chooseRole(playerID: Int, role: MarketState.Role) {
        guard phase == .market, var m = market, m.stage == .roleChoice else { return }
        m.roles[playerID] = role
        market = m
    }

    /// Two human settlers shake on a private deal (collusion).
    @discardableResult
    public mutating func privateDeal(sellerID: Int, buyerID: Int, resource: Resource,
                                     units: Int, pricePerUnit: Int) -> Bool {
        guard phase == .market, market?.resource == resource, units > 0, pricePerUnit > 0,
              players[sellerID].amount(resource) >= units,
              players[buyerID].money >= units * pricePerUnit else { return false }
        players[sellerID].stock[resource, default: 0] -= units
        players[buyerID].stock[resource, default: 0] += units
        players[sellerID].money += units * pricePerUnit
        players[buyerID].money -= units * pricePerUnit
        marketPrices[resource] = pricePerUnit
        appendLog("Private deal: player \(buyerID + 1) buys \(units) \(resource.displayName) from player \(sellerID + 1) at $\(pricePerUnit).")
        return true
    }

    mutating func tryMarketDeals() {
        guard var m = market, m.stage == .running else { return }
        let resource = m.resource
        let buyerIDs = players.map(\.id)
        let sellerIDs = players.map(\.id)
        var traded = false

        func contact(_ a: MarketState.Figure, _ b: MarketState.Figure) -> Bool {
            let dx = a.x - b.x, dy = a.y - b.y
            return (dx * dx + dy * dy) < Double(MarketState.contactDistance * MarketState.contactDistance)
        }

        for buyerID in buyerIDs {
            guard m.roles[buyerID] == .buy,
                  !(players[buyerID].isAI && AIBrain.aiDoneBuying(self, playerID: buyerID, resource: resource)),
                  let buyerFig = m.figures[buyerID] else { continue }

            // Trade with the Depot booth (Depot sells non-lumite stock).
            if contact(buyerFig, MarketState.depotPosition),
               resource != .lumite, depotCanSell(resource),
               let price = resource.depotBuyPrice, players[buyerID].money >= price {
                depotStock[resource, default: 0] -= 1
                players[buyerID].stock[resource, default: 0] += 1
                players[buyerID].money -= price
                m.currentPrice = price
                m.tradesThisAuction += 1
                traded = true
            }

            // Trade with player sellers in contact.
            for sellerID in sellerIDs where sellerID != buyerID {
                guard m.roles[sellerID] == .sell, players[sellerID].amount(resource) > 0,
                      let sellerFig = m.figures[sellerID], contact(buyerFig, sellerFig) else { continue }
                let price = m.asks[sellerID] ?? m.currentPrice
                guard players[buyerID].money >= price else { continue }
                guard AIBrain.buyerAccepts(self, buyerID: buyerID, price: price) else { continue }
                players[sellerID].stock[resource, default: 0] -= 1
                players[buyerID].stock[resource, default: 0] += 1
                players[sellerID].money += price
                players[buyerID].money -= price
                m.currentPrice = price
                m.tradesThisAuction += 1
                traded = true
            }
        }

        // Players selling to the Depot (always a buyer; lumite export price).
        for sellerID in sellerIDs {
            guard m.roles[sellerID] == .sell, players[sellerID].amount(resource) > 0,
                  let sellerFig = m.figures[sellerID],
                  contact(sellerFig, MarketState.depotPosition) else { continue }
            let price = resource == .lumite ? m.lumiteExportPrice : resource.depotSellPrice
            depotStock[resource, default: 0] += 1
            players[sellerID].stock[resource, default: 0] -= 1
            players[sellerID].money += price
            m.currentPrice = price
            m.tradesThisAuction += 1
            traded = true
        }

        if traded {
            marketPrices[resource] = m.currentPrice
        }
        market = m
    }

    mutating func endMarketAuction() {
        if let m = market {
            appendLog("Market \(m.resource.displayName): \(m.tradesThisAuction) trades, last price $\(m.currentPrice).")
        }
        market = nil
        beginNextMarket()
    }

    mutating func finishMarketPhase() {
        market = nil
        computeLedger()
    }

    // MARK: - Ledger & endings

    mutating func computeLedger() {
        var entries: [ScoreEntry] = []
        var colony = 0
        for pid in players.map(\.id) {
            let p = players[pid]
            let land = plotsOf(pid).count * Rules.landScorePerPlot
            var goodsValue = 0
            for (resource, amount) in p.stock {
                goodsValue += amount * Rules.valuation(resource, marketPrices: marketPrices)
            }
            let score = max(0, p.money) + land + p.spentOnHaulers + goodsValue
            players[pid].score = score
            colony += score
            entries.append(ScoreEntry(playerID: pid, name: p.name, race: p.race,
                                      money: max(0, p.money), plotCount: plotsOf(pid).count,
                                      haulerInvestment: p.spentOnHaulers,
                                      goodsValue: goodsValue, score: score))
        }
        entries.sort { $0.score > $1.score }

        let totalGrain = players.reduce(0) { $0 + $1.amount(.grain) } + (depotStock[.grain] ?? 0)
        let totalVoltite = players.reduce(0) { $0 + $1.amount(.voltite) } + (depotStock[.voltite] ?? 0)
        let shortage: Resource? = totalGrain < players.count * 2 ? .grain
            : (totalVoltite < players.count ? .voltite : nil)

        ledger = LedgerReport(round: round, entries: entries, colonyScore: colony, shortage: shortage)
        phase = .ledger
        let totalG = players.reduce(0) { $0 + $1.amount(.grain) }
        let totalV = players.reduce(0) { $0 + $1.amount(.voltite) }
        let fleets = players.map { p -> String in
            let haulers = installedHaulers(of: p.id)
            func count(_ type: Resource) -> Int {
                haulers.filter { $0.hauler?.type == type }.count
            }
            let plotCount = plotsOf(p.id).count
            return "P\(p.id + 1):\(count(.grain))G/\(count(.voltite))V/\(count(.ferrite))F/\(count(.lumite))L (\(plotCount)p, $\(p.money))"
        }.joined(separator: " ")
        appendLog("Ledger r\(round): colony \(colony) | grain=\(totalG) voltite=\(totalV) | "
            + "depot G\(depotStock[.grain] ?? 0)/V\(depotStock[.voltite] ?? 0)/F\(depotStock[.ferrite] ?? 0) | \(fleets)")
    }

    public mutating func nextRound() {
        guard phase == .ledger else { return }
        ledger = nil
        if round >= totalRounds {
            finishGame()
        } else {
            round += 1
            startRound()
        }
    }

    mutating func finishGame() {
        let colony = players.reduce(0) { $0 + $1.score }
        ending = RulesEngine.colonyEnding(colonyScore: colony, collapsed: false)
        phase = .gameOver
        if let winner = winnerID, colony >= 60_000 {
            appendLog("Player \(winner + 1) is declared Prime Founder of Velia!")
        }
        appendLog("The colony ship returns. Final colony score: \(colony).")
    }

    // MARK: - Save / load

    public func save(to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url)
    }

    public static func load(from url: URL) throws -> GameState {
        try JSONDecoder().decode(GameState.self, from: Data(contentsOf: url))
    }
}