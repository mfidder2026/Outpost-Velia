import Foundation

// MARK: - Phases

public enum Phase: String, Codable, Sendable {
    case briefing, landClaim, landAuction, build, harvest, market, ledger, gameOver
}

// MARK: - Phase states

public struct LandClaimState: Codable, Sendable {
    /// The cursor walks plot ids 0...43 (snake order == MapGen order).
    public var cursorIndex: Int
    public var cursorTimer: Double
    public var cursorInterval: Double   // seconds per plot
    public var claimed: [Int: Int]      // player id -> plot id
    public var loopsDone: Int
    public var finishTimer: Double
    /// The plot each computer settler has its eye on.
    public var wishes: [Int: Int]

    public init(cursorInterval: Double) {
        cursorIndex = 0
        cursorTimer = 0
        self.cursorInterval = cursorInterval
        claimed = [:]
        loopsDone = 0
        finishTimer = 0
        wishes = [:]
    }

    public var currentPlotID: Int { cursorIndex }
}

public struct BuildTurn: Codable, Sendable {
    public var playerID: Int
    public var timeRemaining: Double
    public var timeTotal: Double
    public var grainFactor: Double
    public var pendingHauler: Hauler?
    /// A letter that arrived this morning, and the money it moved.
    public var mailID: String?
    public var mailMoney: Int
    public var grainEaten: Int
    public var grainNeeded: Int

    public init(playerID: Int, timeRemaining: Double, timeTotal: Double, grainFactor: Double) {
        self.playerID = playerID
        self.timeRemaining = timeRemaining
        self.timeTotal = timeTotal
        self.grainFactor = grainFactor
        pendingHauler = nil
        mailID = nil
        mailMoney = 0
        grainEaten = 0
        grainNeeded = 0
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
    /// What the Depot pays per unit; it charges `goodsSpan` more.
    public var depotBase: [Resource: Int]
    public var marketPrices: [Resource: Int]
    public var landPrice: Int
    public var landClaim: LandClaimState?
    public var landQueue: [Int]
    public var build: BuildState?
    public var floor: TradingFloor?
    public var marketQueue: [Resource]
    public var lastHarvest: RulesEngine.HarvestReport?
    public var eventCounts: [String: Int]
    public var depotFireRound: Int?
    public var ledger: LedgerReport?
    public var previousColonyScore: Int
    public var ending: RulesEngine.Ending?
    public var log: [String]

    public init(mode: GameMode, humanRaces: [Race], aiDifficulty: AIDifficulty, seed: UInt64) {
        self.mode = mode
        self.aiDifficulty = aiDifficulty
        var rng = RNG(seed: seed)
        self.round = 1
        self.totalRounds = mode.totalRounds
        self.plots = MapGen.generate(mode: mode, rng: &rng)

        // Humans first (ids 0...); the remaining seats go to other species.
        let spare = rng.shuffled(Race.allCases.filter { !humanRaces.contains($0) })
        let cast = humanRaces.prefix(4).map { ($0, false) }
            + spare.prefix(max(0, 4 - humanRaces.count)).map { ($0, true) }
        self.players = cast.enumerated().map { id, seat in
            let (race, isAI) = seat
            var player = Player(id: id, name: race.settlerName, race: race, isAI: isAI,
                                money: Rules.startingMoney + race.moneyBonus)
            if mode.generousStart {
                player.stock[.grain] = 5
                player.stock[.voltite] = 5
            }
            return player
        }
        self.rng = rng

        self.phase = .briefing
        self.depotStock = [.grain: 12, .voltite: 12, .ferrite: 14, .lumite: 0]
        self.depotBase = [.grain: 15, .voltite: 10, .ferrite: 50, .lumite: 100]
        self.marketPrices = [.grain: 30, .voltite: 25, .ferrite: 50, .lumite: 100]
        self.landPrice = 120
        self.landQueue = []
        self.marketQueue = []
        self.eventCounts = [:]
        self.previousColonyScore = 0
        self.log = ["The colony ship leaves orbit. Round 1 of \(mode.totalRounds) on Velia."]
        for pid in players.indices { players[pid].score = scoreNow(pid) }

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

    public var isFinalRound: Bool { round >= totalRounds }

    /// Player ids from first to last place.
    public func ranking() -> [Int] {
        players.indices.sorted {
            players[$0].score != players[$1].score ? players[$0].score > players[$1].score : $0 < $1
        }
    }

    /// What a settler must hold on to for the coming round.
    public func need(of resource: Resource, playerID: Int) -> Int {
        guard !isFinalRound else { return 0 }
        switch resource {
        case .grain:
            return max(1, Rules.grainNeed(round: round + 1) - players[playerID].race.grainDiscount)
        case .voltite:
            return nonVoltiteHaulerCount(playerID)
        case .ferrite, .lumite:
            return 0
        }
    }

    public var winnerID: Int? { ranking().first }

    /// 0...4: how far Haven has grown from camp to city.
    public var townLevel: Int {
        let scaled = mode == .beginner ? previousColonyScore * 18 / 10 : previousColonyScore
        return [9_000, 15_000, 23_000, 33_000].filter { scaled >= $0 }.count
    }

    /// Current score of one settler: cash, land, haulers and goods.
    public func scoreNow(_ pid: Int) -> Int {
        RulesEngine.score(player: players[pid], plots: plots, marketPrices: marketPrices)
    }

    public mutating func appendLog(_ line: String) {
        log.append(line)
        if log.count > 1500 { log.removeFirst(log.count - 1500) }
    }

    // MARK: - Round flow

    public mutating func startRound() {
        for i in players.indices {
            players[i].grummleCaught = false
            players[i].tally = RoundTally()
        }
        depotFireRound = nil
        // The colony keeps a small mine running: the Depot refills ferrite
        // every round so H.A.U.L.E.R. prices can recover from spikes.
        depotStock[.ferrite, default: 0] = min(30, (depotStock[.ferrite] ?? 0) + 3)
        for i in players.indices where !players[i].isAI {
            players[i].contract = drawContract(for: i)
        }
        phase = .briefing
        appendLog("Round \(round) begins.")
    }

    /// Leaves the briefing and starts the land grant.
    public mutating func beginRound() {
        guard phase == .briefing else { return }
        guard plots.contains(where: { $0.owner == nil }) else {
            startLandAuctions()
            return
        }
        var lc = LandClaimState(cursorInterval: 1.0 / mode.cursorSpeed)
        lc.cursorIndex = plots.first { $0.owner == nil }?.id ?? 0
        landClaim = lc
        phase = .landClaim
        for p in players where p.isAI {
            landClaim!.wishes[p.id] = AIBrain.claimWish(&self, playerID: p.id)
        }
    }

    // MARK: - Land claim

    public mutating func tickLandClaim(_ dt: Double) {
        guard phase == .landClaim, var lc = landClaim else { return }
        let free = plots.filter { $0.owner == nil }.count
        if lc.claimed.count >= players.count || free == 0 || lc.loopsDone >= 2 {
            lc.finishTimer += dt
            landClaim = lc
            if lc.finishTimer >= 1.2 {
                landClaim = nil
                startLandAuctions()
            }
            return
        }
        lc.cursorTimer += dt
        while lc.cursorTimer >= lc.cursorInterval {
            lc.cursorTimer -= lc.cursorInterval
            // Skip land that is already taken.
            repeat {
                lc.cursorIndex += 1
                if lc.cursorIndex >= plots.count {
                    lc.cursorIndex = 0
                    lc.loopsDone += 1
                }
            } while plots[lc.cursorIndex].owner != nil && lc.loopsDone < 2
            if lc.loopsDone >= 2 { break }
        }
        landClaim = lc
        // Last place presses first when several want the same plot.
        for pid in ranking().reversed() where players[pid].isAI {
            if AIBrain.claimShouldPress(&self, playerID: pid) { _ = claimPlot(playerID: pid) }
        }
    }

    @discardableResult
    public mutating func claimPlot(playerID: Int) -> Bool {
        guard phase == .landClaim, var lc = landClaim, lc.claimed[playerID] == nil, lc.loopsDone < 2 else { return false }
        let plotID = lc.cursorIndex
        guard plots[plotID].owner == nil else { return false }
        plots[plotID].owner = playerID
        lc.claimed[playerID] = plotID
        landClaim = lc
        appendLog("\(players[playerID].name) claims plot \(plotID) (\(plots[plotID].terrain.displayName)).")
        return true
    }

    // MARK: - Land auctions

    mutating func startLandAuctions() {
        landClaim = nil
        let listed = plots.filter { $0.forSale && $0.owner != nil }.map(\.id)
        for id in listed { plots[id].forSale = false }
        landQueue = listed
        var free = rng.shuffled(plots.filter { $0.owner == nil }.map(\.id))
        // Everybody wants the crater, so that is the first to go.
        if let crater = free.firstIndex(where: { plots[$0].crater == true }) { free.insert(free.remove(at: crater), at: 0) }
        if mode.auctionsEveryRound {
            // One public lot every round, sometimes two.
            landQueue += free.prefix(rng.chance(40) ? 2 : 1)
        } else if round > 1, rng.chance(65) {
            landQueue += free.prefix(1)
        }
        guard !landQueue.isEmpty else {
            startBuildPhase()
            return
        }
        phase = .landAuction
        beginNextLandLot()
    }

    mutating func beginNextLandLot() {
        guard !landQueue.isEmpty else {
            settleContracts()
            startBuildPhase()
            return
        }
        openLandFloor(landQueue.removeFirst())
    }

    // MARK: - Build phase

    mutating func startBuildPhase() {
        // The settler in last place goes first: haulers are cheapest then.
        build = BuildState(turnOrder: ranking().reversed())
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
        let race = players[pid].race
        let need = max(1, Rules.grainNeed(round: round) - race.grainDiscount)
        let eaten = min(players[pid].amount(.grain), need)
        players[pid].stock[.grain, default: 0] -= eaten
        let factor = Rules.timeFactor(grainEaten: eaten, need: need)
        var total = Rules.baseBuildTime * race.timeFactor
        if mode.generousStart { total *= 1.5 }
        total = max(8, total * factor)
        var turn = BuildTurn(playerID: pid, timeRemaining: total, timeTotal: total, grainFactor: factor)
        turn.grainEaten = eaten
        turn.grainNeeded = need
        if rng.chance(28), let id = EventTable.rollMail(state: self, playerID: pid, rng: &rng) {
            turn.mailID = id
            var dice = rng
            turn.mailMoney = EventTable.applyMail(id, to: &self, playerID: pid, rng: &dice)
            rng = dice
        }
        b.turn = turn
        b.grummlePlot = nil
        b.grummleTimer = Double(rng.next(int: 80)) / 10.0 + 4
        build = b
        appendLog("\(players[pid].name) builds — ate \(eaten)/\(need) grain.")
    }

    public mutating func tickBuild(_ dt: Double) {
        guard phase == .build, var b = build, var turn = b.turn else { return }
        turn.timeRemaining -= dt

        // The Umber (the "grummle" in the code) comes and goes.
        b.grummleTimer -= dt
        if b.grummleTimer <= 0 {
            if b.grummlePlot == nil, !players[turn.playerID].grummleCaught,
               let hill = rng.shuffled(plots.filter { $0.terrain == .mountain }).first {
                b.grummlePlot = hill.id
                b.grummleTimer = 7
            } else {
                b.grummlePlot = nil
                b.grummleTimer = Double(rng.next(int: 80)) / 10.0 + 4
            }
        }

        b.turn = turn
        build = b
        if turn.timeRemaining <= 0 { endBuildTurn() }
    }

    /// Price of a fresh hauler, equipped for `type`, for this settler.
    public func haulerCost(_ type: Resource, playerID: Int) -> Int {
        RulesEngine.haulerPrice(state: self) + players[playerID].race.equipmentCost(type)
    }

    @discardableResult
    public mutating func buyHauler(playerID: Int, type: Resource) -> Bool {
        guard phase == .build, var b = build, var turn = b.turn, turn.playerID == playerID else { return false }
        // Already leading a hauler? Then only the equipment is swapped.
        if var hauler = turn.pendingHauler {
            let cost = players[playerID].race.equipmentCost(type)
            guard hauler.type != type, players[playerID].money >= cost else { return false }
            players[playerID].money -= cost
            players[playerID].spentOnHaulers += cost
            hauler.pricePaid = hauler.investment + cost
            hauler.type = type
            turn.pendingHauler = hauler
            b.turn = turn
            build = b
            appendLog("\(players[playerID].name) refits a hauler for \(type.displayName).")
            return true
        }
        let base = RulesEngine.haulerPrice(state: self)
        let total = haulerCost(type, playerID: playerID)
        guard players[playerID].money >= total else { return false }
        if !mode.fixedHaulerPrice && base == Rules.haulerBasePrice {
            depotStock[.ferrite, default: 0] -= 2
        }
        players[playerID].money -= total
        players[playerID].spentOnHaulers += total
        turn.pendingHauler = Hauler(type: type, pricePaid: total)
        b.turn = turn
        build = b
        appendLog("\(players[playerID].name) buys a \(type.displayName) hauler for $\(total).")
        return true
    }

    @discardableResult
    public mutating func installHauler(playerID: Int, plotID: Int) -> Bool {
        guard phase == .build, var b = build, var turn = b.turn,
              turn.playerID == playerID, let pending = turn.pendingHauler,
              plots[plotID].owner == playerID else { return false }
        // An occupied plot swaps its hauler for the one you are leading.
        let previous = plots[plotID].hauler
        if let previous, previous.type == pending.type { return false }
        plots[plotID].hauler = pending
        turn.pendingHauler = previous
        b.turn = turn
        build = b
        if previous == nil { players[playerID].tally.haulersInstalled += 1 }
        appendLog("\(players[playerID].name) installs a \(pending.type.displayName) hauler on plot \(plotID).")
        settleContracts()
        return true
    }

    /// Sell the hauler you are leading back to the Corral.
    @discardableResult
    public mutating func sellHauler(playerID: Int) -> Bool {
        guard phase == .build, var b = build, var turn = b.turn,
              turn.playerID == playerID, let hauler = turn.pendingHauler else { return false }
        turn.pendingHauler = nil
        b.turn = turn
        build = b
        players[playerID].money += Rules.haulerResale
        // Sold haulers no longer count as investment in the score.
        players[playerID].spentOnHaulers = max(0, players[playerID].spentOnHaulers - hauler.investment)
        appendLog("\(players[playerID].name) sells a hauler back to town for $\(Rules.haulerResale).")
        return true
    }

    /// Let go of the hauler you are leading on land that is not yours, and it
    /// runs for the hills. The money is gone too.
    @discardableResult
    public mutating func loseHauler(playerID: Int) -> Bool {
        guard phase == .build, var b = build, var turn = b.turn,
              turn.playerID == playerID, turn.pendingHauler != nil else { return false }
        turn.pendingHauler = nil
        b.turn = turn
        build = b
        appendLog("\(players[playerID].name) lets go in the wrong place: the hauler runs off.")
        return true
    }

    /// Pick an installed hauler back up (to move, refit or sell it).
    @discardableResult
    public mutating func pickupHauler(playerID: Int, plotID: Int) -> Bool {
        guard phase == .build, var b = build, var turn = b.turn,
              turn.playerID == playerID, turn.pendingHauler == nil,
              plots[plotID].owner == playerID, let hauler = plots[plotID].hauler else { return false }
        plots[plotID].hauler = nil
        turn.pendingHauler = hauler
        b.turn = turn
        build = b
        players[playerID].tally.haulersInstalled = max(0, players[playerID].tally.haulersInstalled - 1)
        appendLog("\(players[playerID].name) picks up a hauler from plot \(plotID).")
        return true
    }

    /// Is there anything left to find out about this plot? River beds never
    /// hold Lumite.
    public func isUnexplored(_ plotID: Int) -> Bool {
        !plots[plotID].surveyed && plots[plotID].terrain != .river
    }

    /// Any plot may be surveyed, whoever owns it, as long as there is time.
    public func canSurvey(playerID: Int, plotID: Int) -> Bool {
        guard phase == .build, let turn = build?.turn, turn.playerID == playerID else { return false }
        return isUnexplored(plotID) && turn.timeRemaining > Rules.surveySeconds
    }

    /// Takes a ground sample. The whole colony hears the result.
    @discardableResult
    public mutating func survey(playerID: Int, plotID: Int) -> Bool {
        guard canSurvey(playerID: playerID, plotID: plotID) else { return false }
        build!.turn!.timeRemaining -= Rules.surveySeconds
        players[playerID].surveyedPlots.insert(plotID)
        plots[plotID].surveyed = true
        appendLog("Survey report for plot \(plotID): lumite quality \(plots[plotID].lumiteQuality)/3.")
        return true
    }

    /// Lists a plot for the next auction, or takes it off the list again.
    @discardableResult
    public mutating func toggleForSale(playerID: Int, plotID: Int) -> Bool {
        guard phase == .build, build?.turn?.playerID == playerID,
              plots[plotID].owner == playerID else { return false }
        plots[plotID].forSale.toggle()
        return true
    }

    /// What an evening at the Saloon pays right now.
    public var saloonPayout: Int {
        guard let turn = build?.turn else { return 0 }
        let fraction = max(0, min(1, turn.timeRemaining / max(1, turn.timeTotal)))
        return min(250, 10 + Int(Double(30 + round * 15) * fraction))
    }

    @discardableResult
    public mutating func enterSaloon(playerID: Int) -> Bool {
        guard phase == .build, build?.turn?.playerID == playerID else { return false }
        let payout = saloonPayout
        players[playerID].money += payout
        appendLog("\(players[playerID].name) visits the Saloon: +$\(payout).")
        endBuildTurn()
        return true
    }

    public func grummleBounty(for playerID: Int) -> Int {
        Rules.grummleBounty(round: round) * players[playerID].race.grummleFactor
    }

    @discardableResult
    public mutating func catchGrummle(playerID: Int) -> Bool {
        guard phase == .build, var b = build, let turn = b.turn, turn.playerID == playerID,
              b.grummlePlot != nil, !players[playerID].grummleCaught else { return false }
        let bounty = grummleBounty(for: playerID)
        players[playerID].money += bounty
        players[playerID].grummleCaught = true
        players[playerID].tally.grummles += 1
        b.grummlePlot = nil
        b.grummleTimer = 99
        build = b
        appendLog("\(players[playerID].name) catches the Umber. Bounty: $\(bounty).")
        settleContracts()
        return true
    }

    /// Finish the current build turn.
    public mutating func endBuildTurn() {
        guard var b = build, let turn = b.turn else { return }
        if turn.pendingHauler != nil {
            appendLog("\(players[turn.playerID].name)'s hauler wandered off.")
        }
        b.turn = nil
        b.turnIndex += 1
        b.grummlePlot = nil
        build = b
    }

    /// Advance to the next build turn once the current one is over (turn == nil).
    public mutating func continueBuild() {
        guard phase == .build, let b = build, b.turn == nil else { return }
        if b.turnIndex >= b.turnOrder.count { finishBuildPhase() } else { beginBuildTurn() }
    }

    mutating func finishBuildPhase() {
        build = nil
        let report = RulesEngine.resolveHarvest(state: &self)
        phase = .harvest
        settleContracts()
        if report.colonyCollapsed {
            ending = RulesEngine.colonyEnding(colonyScore: players.reduce(0) { $0 + $1.score },
                                              mode: mode, collapsed: true)
            phase = .gameOver
            appendLog("The colony perished: no grain and no voltite anywhere on Velia.")
        }
    }

    // MARK: - Market phase

    /// What the Depot pays for a unit right now.
    public func depotPrice(_ resource: Resource) -> Int {
        depotBase[resource] ?? resource.depotSellPrice
    }

    public func depotCanSell(_ resource: Resource) -> Bool {
        resource != .lumite && depotFireRound != round && (depotStock[resource] ?? 0) > 0
    }

    public mutating func startMarketPhase() {
        guard phase == .harvest else { return }
        // The export ship names a new Lumite price every round.
        let offers = Array(stride(from: mode.lumitePrices.lowerBound, through: mode.lumitePrices.upperBound, by: 10))
        depotBase[.lumite] = offers[rng.next(int: offers.count)]
        marketQueue = [.ferrite, .lumite, .grain, .voltite]
        phase = .market
        beginNextMarket()
    }

    mutating func beginNextMarket() {
        settleContracts()
        guard !marketQueue.isEmpty else {
            finishMarketPhase()
            return
        }
        let resource = marketQueue.removeFirst()
        // Nothing dug up? Then there is nothing to stand around for.
        let mined = resource == .ferrite || resource == .lumite
        if mined && players.allSatisfy({ $0.amount(resource) == 0 }) {
            beginNextMarket()
            return
        }
        openGoodsFloor(resource)
    }

    mutating func finishMarketPhase() {
        floor = nil
        driftDepotPrices()
        computeLedger()
    }

    /// Scarce goods get dearer at the Depot, plentiful goods get cheaper.
    mutating func driftDepotPrices() {
        for resource in [Resource.grain, .voltite, .ferrite] {
            let held = players.reduce(0) { $0 + $1.amount(resource) } + (depotStock[resource] ?? 0)
            let wanted = resource == .ferrite
                ? 12 : players.reduce(0) { $0 + need(of: resource, playerID: $1.id) } + 4
            let scarcity = min(2.6, max(0.7, Double(wanted) / Double(max(1, held))))
            let anchor = Double(resource.depotSellPrice) * scarcity
            let old = Double(depotPrice(resource))
            depotBase[resource] = max(resource.depotSellPrice * 7 / 10, Int(((old + anchor) / 2).rounded()))
        }
    }

    // MARK: - Ledger & endings

    mutating func computeLedger() {
        settleContracts(atLedger: true)
        var entries: [ScoreEntry] = []
        var colony = 0
        for pid in players.indices {
            let p = players[pid]
            let plotCount = plotsOf(pid).count
            let goodsValue = Resource.allCases.reduce(0) {
                $0 + p.amount($1) * Rules.valuation($1, marketPrices: marketPrices)
            }
            let score = scoreNow(pid)
            players[pid].score = score
            colony += score
            entries.append(ScoreEntry(playerID: pid, name: p.name, race: p.race,
                                      money: max(0, p.money), plotCount: plotCount,
                                      haulerInvestment: p.spentOnHaulers,
                                      goodsValue: goodsValue, score: score))
        }
        let order = ranking()
        entries = order.map { entries[$0] }

        let totalGrain = players.reduce(0) { $0 + $1.amount(.grain) } + (depotStock[.grain] ?? 0)
        let totalVoltite = players.reduce(0) { $0 + $1.amount(.voltite) } + (depotStock[.voltite] ?? 0)
        let shortage: Resource? = totalGrain < players.count * 2 ? .grain
            : (totalVoltite < players.count ? .voltite : nil)

        ledger = LedgerReport(round: round, entries: entries, colonyScore: colony, shortage: shortage)
        previousColonyScore = colony
        phase = .ledger
        appendLog("Ledger r\(round): colony \(colony) | " + players.map { p in
            let haulers = installedHaulers(of: p.id)
            let fleet = Resource.allCases.map { r in "\(haulers.filter { $0.hauler?.type == r }.count)\(r.rawValue.prefix(1))" }
            return "\(p.name) \(fleet.joined(separator: "/")) \(plotsOf(p.id).count)p $\(p.money)"
        }.joined(separator: " · "))
    }

    public mutating func nextRound() {
        guard phase == .ledger else { return }
        if isFinalRound {
            finishGame()
        } else {
            ledger = nil
            round += 1
            startRound()
        }
    }

    mutating func finishGame() {
        let colony = players.reduce(0) { $0 + $1.score }
        ending = RulesEngine.colonyEnding(colonyScore: colony, mode: mode, collapsed: false)
        phase = .gameOver
        appendLog("The colony ship returns. Final colony score: \(colony).")
    }

    // MARK: - Save / load

    public func save(to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }

    public static func load(from url: URL) throws -> GameState {
        var state = try JSONDecoder().decode(GameState.self, from: Data(contentsOf: url))
        // Once only the Lumite rush had anything in the ground. Games saved
        // back then get their lodes now; craters keep what the meteor left.
        if !state.plots.contains(where: { (1...2).contains($0.lumiteQuality) }) {
            let known = state.plots
            MapGen.assignLumiteClusters(to: &state.plots, lodes: state.mode.lodes, rng: &state.rng)
            for plot in known where plot.surveyed { state.plots[plot.id].lumiteQuality = plot.lumiteQuality }
        }
        return state
    }
}
