import XCTest
@testable import GameCore

final class GameCoreTests: XCTestCase {

    // MARK: - Map

    func testMapHas44Plots() {
        var rng = RNG(seed: 42)
        let plots = MapGen.generate(mode: .standard, rng: &rng)
        XCTAssertEqual(plots.count, 44)
        XCTAssertTrue(plots.contains { $0.terrain == .river })
        XCTAssertTrue(plots.contains { $0.terrain == .mountain })
        XCTAssertTrue(plots.contains { $0.terrain == .plains })
        // No plot sits on the town block.
        XCTAssertFalse(plots.contains { MapGen.isTown(row: $0.row, col: $0.col) })
    }

    func testTerrainSitsOnItsIntendedGridCells() {
        var rng = RNG(seed: 1)
        let plots = MapGen.generate(mode: .standard, rng: &rng)
        func cells(_ terrain: Terrain) -> Set<[Int]> {
            Set(plots.filter { $0.terrain == terrain }.map { [$0.row, $0.col] })
        }
        // One connected river, and mountains clustered in three corners.
        XCTAssertEqual(cells(.river), [[1, 6], [2, 6], [3, 6], [4, 6]])
        XCTAssertEqual(cells(.mountain), [[0, 0], [0, 1], [1, 0],
                                          [5, 0], [5, 1],
                                          [4, 7], [5, 6], [5, 7]])
    }

    func testMapIsDeterministic() {
        var a = RNG(seed: 7)
        var b = RNG(seed: 7)
        XCTAssertEqual(MapGen.generate(mode: .tournament, rng: &a),
                       MapGen.generate(mode: .tournament, rng: &b))
    }

    func testLumiteClustersExistInTournamentOnly() {
        var rng = RNG(seed: 3)
        let standard = MapGen.generate(mode: .standard, rng: &rng)
        XCTAssertTrue(standard.allSatisfy { $0.lumiteQuality == 0 })
        var rng2 = RNG(seed: 3)
        let tournament = MapGen.generate(mode: .tournament, rng: &rng2)
        XCTAssertEqual(tournament.filter { $0.lumiteQuality == 3 }.count, 3)
        // River plots are never minable deposits.
        XCTAssertTrue(tournament.filter { $0.terrain == .river }.allSatisfy { $0.lumiteQuality == 0 })
    }

    // MARK: - Rules

    func testBaseQuality() {
        XCTAssertEqual(RulesEngine.baseQuality(.grain, terrain: .river, lumiteQuality: 0), 3)
        XCTAssertEqual(RulesEngine.baseQuality(.grain, terrain: .plains, lumiteQuality: 0), 2)
        XCTAssertEqual(RulesEngine.baseQuality(.grain, terrain: .mountain, lumiteQuality: 0), 0)
        XCTAssertEqual(RulesEngine.baseQuality(.voltite, terrain: .plains, lumiteQuality: 0), 3)
        XCTAssertEqual(RulesEngine.baseQuality(.ferrite, terrain: .mountain, lumiteQuality: 0), 3)
        XCTAssertEqual(RulesEngine.baseQuality(.ferrite, terrain: .river, lumiteQuality: 3), 0)
        XCTAssertEqual(RulesEngine.baseQuality(.lumite, terrain: .plains, lumiteQuality: 2), 2)
        XCTAssertEqual(RulesEngine.baseQuality(.lumite, terrain: .river, lumiteQuality: 3), 0)
    }

    func testTimeFactor() {
        XCTAssertEqual(Rules.timeFactor(grainEaten: 3, need: 3), 1.0, accuracy: 0.001)
        XCTAssertEqual(Rules.timeFactor(grainEaten: 2, need: 3), 0.75, accuracy: 0.001)
        XCTAssertEqual(Rules.timeFactor(grainEaten: 1, need: 3), 0.34, accuracy: 0.001)
        XCTAssertEqual(Rules.timeFactor(grainEaten: 0, need: 3), 0.10, accuracy: 0.001)
    }

    func testGrainNeedGrows() {
        XCTAssertEqual(Rules.grainNeed(round: 1), 3)
        XCTAssertEqual(Rules.grainNeed(round: 12), 5) // 3 + 11/4 = 5
        XCTAssertEqual(Rules.grainNeed(round: 20), 6) // capped
    }

    func testGrummleBountyGrows() {
        XCTAssertEqual([1, 3, 4, 7, 8, 11, 12].map { Rules.grummleBounty(round: $0) },
                       [100, 100, 200, 200, 300, 300, 400])
    }

    func testHaulerPriceSpike() {
        var state = GameState(mode: .standard, humanRaces: [.hummock], aiDifficulty: .normal, seed: 1)
        state.depotStock[.ferrite] = 4
        XCTAssertEqual(RulesEngine.haulerPrice(state: state), Rules.haulerBasePrice)
        state.depotStock[.ferrite] = 1
        XCTAssertEqual(RulesEngine.haulerPrice(state: state), Rules.haulerSpikePrice)
        // Beginner mode: fixed price, no spike.
        var beginner = GameState(mode: .beginner, humanRaces: [.hummock], aiDifficulty: .normal, seed: 1)
        beginner.depotStock[.ferrite] = 0
        XCTAssertEqual(RulesEngine.haulerPrice(state: beginner), Rules.haulerBasePrice)
    }

    func testLearningBonus() {
        var state = GameState(mode: .standard, humanRaces: [.hummock], aiDifficulty: .normal, seed: 1)
        // Give player 0 three grain haulers on plains plots.
        let plains = state.plots.filter { $0.terrain == .plains && $0.owner == nil }
        for (i, plot) in plains.prefix(3).enumerated() {
            state.plots[plot.id].owner = 0
            state.plots[plot.id].hauler = Hauler(type: .grain)
            _ = i
        }
        XCTAssertEqual(RulesEngine.learningBonus(playerID: 0, type: .grain, plots: state.plots), 1)
        // Six plots -> +2 (capped).
        for plot in plains.dropFirst(3).prefix(3) {
            state.plots[plot.id].owner = 0
            state.plots[plot.id].hauler = Hauler(type: .grain)
        }
        XCTAssertEqual(RulesEngine.learningBonus(playerID: 0, type: .grain, plots: state.plots), 2)
    }

    func testScaleBonus() {
        var state = GameState(mode: .standard, humanRaces: [.hummock], aiDifficulty: .normal, seed: 1)
        let river = state.plots.first { $0.terrain == .river }!
        state.plots[river.id].owner = 0
        state.plots[river.id].hauler = Hauler(type: .grain)
        // No neighbours yet.
        XCTAssertEqual(RulesEngine.scaleBonus(plot: state.plots[river.id], plots: state.plots), 0)
    }

    // MARK: - Harvest

    /// Final round (no global event), player 0 owning the given plots.
    private func harvestState(emptyPlots: Int, grainHaulers: Int = 0, voltite: Int) -> GameState {
        var state = GameState(mode: .standard, humanRaces: [.octari], aiDifficulty: .normal, seed: 9)
        state.round = state.totalRounds
        let plains = state.plots.filter { $0.terrain == .plains }.map(\.id)
        for id in plains.prefix(emptyPlots + grainHaulers) { state.plots[id].owner = 0 }
        for id in plains.prefix(grainHaulers) { state.plots[id].hauler = Hauler(type: .grain) }
        state.players[0].stock[.voltite] = voltite
        return state
    }

    func testEmptyPlotsUseNoVoltite() {
        var without = harvestState(emptyPlots: 0, voltite: 3)
        var with = harvestState(emptyPlots: 5, voltite: 3)
        _ = RulesEngine.resolveHarvest(state: &without)
        let report = RulesEngine.resolveHarvest(state: &with)
        XCTAssertEqual(report.perPlayer[0].energyDeficit, 0)
        XCTAssertEqual(with.players[0].amount(.voltite), without.players[0].amount(.voltite))
    }

    func testEmptyPlotsDoNotStallHaulers() {
        var state = harvestState(emptyPlots: 8, grainHaulers: 2, voltite: 2)
        let report = RulesEngine.resolveHarvest(state: &state)
        XCTAssertEqual(report.perPlayer[0].energyDeficit, 0)
        XCTAssertEqual(report.perPlayer[0].stalledHaulers, [])
        XCTAssertGreaterThanOrEqual(report.perPlayer[0].produced[.grain] ?? 0, 4)
    }

    func testUnpoweredHaulersStillStall() {
        var state = harvestState(emptyPlots: 0, grainHaulers: 3, voltite: 1)
        let report = RulesEngine.resolveHarvest(state: &state)
        XCTAssertEqual(report.perPlayer[0].energyDeficit, 2)
        XCTAssertEqual(report.perPlayer[0].stalledHaulers.count, 2)
        XCTAssertEqual(report.yields.filter(\.stalled).count, 2)
    }

    func testHarvestTalentOnlyHelpsItsOwnCrop() {
        func grain(_ race: Race) -> Int {
            var state = harvestState(emptyPlots: 0, grainHaulers: 2, voltite: 9)
            state.players[0].race = race
            return RulesEngine.resolveHarvest(state: &state).perPlayer[0].produced[.grain] ?? 0
        }
        XCTAssertEqual(grain(.petalin), grain(.octari) + 2)
        XCTAssertEqual(grain(.crustok), grain(.octari))
    }

    // MARK: - Events

    /// The moment before a harvest in round 5, and that harvest with the wanted event.
    private func harvest(with event: GlobalEvent, mode: GameMode = .standard) throws -> (before: GameState, after: GameState) {
        for seed in UInt64(1)...30 {
            var s = GameState(mode: mode, humanRaces: [], aiDifficulty: .normal, seed: seed)
            while !(s.round == 5 && s.phase == .build) && s.phase != .gameOver { GameSimulator.step(&s, 0.1) }
            while s.phase == .build && !(s.build?.turn == nil && s.build!.turnIndex >= s.build!.turnOrder.count) { GameSimulator.step(&s, 0.1) }
            for luck in UInt64(1)...80 {
                var t = s; t.rng = RNG(seed: luck); t.continueBuild()
                if t.phase == .harvest, t.lastHarvest?.globalEvent == event { return (s, t) }
            }
        }
        throw XCTSkip("no game with \(event)")
    }

    func testRaidersTakeTheHarvestToo() throws {
        let (before, after) = try harvest(with: .raiderShip)
        let report = try XCTUnwrap(after.lastHarvest)
        XCTAssertGreaterThan(report.perPlayer.reduce(0) { $0 + ($1.produced[.ferrite] ?? 0) }, 0)
        for h in report.perPlayer {
            XCTAssertEqual(after.players[h.playerID].amount(.ferrite), 0)
            let had = before.players[h.playerID].amount(.ferrite) + (h.produced[.ferrite] ?? 0) - (h.spoiled[.ferrite] ?? 0)
            XCTAssertEqual(h.stolen?[.ferrite] ?? 0, had)
            XCTAssertNil(h.stolen?[.grain])
        }
        XCTAssertEqual(after.depotStock[.ferrite], 0)
    }

    func testReportKnowsWhatAnEventCost() throws {
        for event in [GlobalEvent.tremors, .solarFlare, .causticShowers] {
            let report = try XCTUnwrap(harvest(with: event).after.lastHarvest)
            for y in report.yields where !y.stalled {
                let normal = try XCTUnwrap(y.normal)
                switch (event, y.resource) {
                case (.tremors, .ferrite), (.causticShowers, .voltite): XCTAssertEqual(y.amount, normal / 2)
                case (.solarFlare, .voltite), (.causticShowers, .grain): XCTAssertEqual(y.amount, min(Rules.maxYield, normal + 1))
                default: XCTAssertEqual(y.amount, normal)
                }
            }
        }
    }

    func testLostHaulersAreNamedInTheOutcome() throws {
        for event in [GlobalEvent.meteorImpact, .gammaBurst] {
            let (before, after) = try harvest(with: event)
            let report = try XCTUnwrap(after.lastHarvest), plot = try XCTUnwrap(report.struckPlot)
            XCTAssertEqual(report.lostHauler, before.plots[plot].hauler?.type)
            XCTAssertNil(after.plots[plot].hauler)
            XCTAssertFalse(report.yields.contains { $0.plotID == plot })
            let line = try XCTUnwrap(EventTable.outcome(report, state: after))
            XCTAssertTrue(line.contains(before.players[before.plots[plot].owner!].name), line)
        }
    }

    func testEveryEventHasAnOutcome() throws {
        for event in GlobalEvent.allCases {
            let after = try harvest(with: event).after
            XCTAssertFalse(try XCTUnwrap(EventTable.outcome(XCTUnwrap(after.lastHarvest), state: after)).isEmpty)
        }
    }

    /// Games saved by version 2.0 have none of the new details.
    func testOlderSavesStillOpen() throws {
        let after = try harvest(with: .raiderShip).after
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("velia-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try after.save(to: url)
        var root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        var report = try XCTUnwrap(root["lastHarvest"] as? [String: Any])
        for key in ["lostHauler", "victim"] { report[key] = nil }
        report["yields"] = (report["yields"] as? [[String: Any]])?.map { $0.filter { $0.key != "normal" } }
        report["perPlayer"] = (report["perPlayer"] as? [[String: Any]])?.map { $0.filter { $0.key != "stolen" } }
        root["lastHarvest"] = report
        try JSONSerialization.data(withJSONObject: root).write(to: url)
        XCTAssertEqual(try GameState.load(from: url).round, after.round)
    }

    // MARK: - Trading floor

    /// Two humans and two computer settlers at an open goods floor, with the
    /// computer settlers parked on the side.
    private func marketState(_ resource: Resource, stock: [Int], roles: [TradingFloor.Role],
                             depot: Int = 0) -> GameState {
        var state = GameState(mode: .standard, humanRaces: [.octari, .lumoth], aiDifficulty: .normal, seed: 9)
        state.phase = .market
        state.depotStock[resource] = depot
        for pid in 0..<4 {
            state.players[pid].stock[resource] = pid < stock.count ? stock[pid] : 0
            state.players[pid].money = 1000
        }
        state.openGoodsFloor(resource)
        for pid in 0..<4 {
            state.floor!.roles[pid] = pid < roles.count ? roles[pid] : .out
            state.floor!.ready[pid] = true
        }
        state.tickFloor(0.01)
        return state
    }

    private func walk(_ state: inout GameState, _ moves: [Int: Double], seconds: Double, fire: Set<Int> = []) {
        var left = seconds
        let inputs = Dictionary(uniqueKeysWithValues: (0..<4).map {
            ($0, FloorInput(move: moves[$0] ?? 0, fire: fire.contains($0)))
        })
        while left > 0 && state.floor?.stage == .trading {
            state.tickFloor(0.05, inputs: inputs)
            left -= 0.05
        }
    }

    func testWhereYouStandIsWhatYouBid() {
        var state = marketState(.ferrite, stock: [0, 8], roles: [.buy, .sell])
        let floor = state.floor!
        XCTAssertEqual(floor.stage, .trading)
        XCTAssertEqual(floor.price[0], floor.buyerBench)
        XCTAssertEqual(floor.price[1], floor.sellerBench)
        walk(&state, [0: 1], seconds: 1.5)
        XCTAssertGreaterThan(state.floor!.price[0], floor.low)
        XCTAssertLessThan(state.floor!.price[0], floor.high)
        XCTAssertEqual(state.floor!.tradeCount, 0, "nobody to trade with yet")
    }

    func testBuyerAndSellerTradeWhereTheyMeet() {
        var state = marketState(.ferrite, stock: [0, 8], roles: [.buy, .sell])
        walk(&state, [0: 1, 1: -1], seconds: 3)
        let trade = state.floor!.lastTrade
        XCTAssertEqual(trade?.buyer, 0)
        XCTAssertEqual(trade?.seller, 1)
        let sold = 8 - state.players[1].amount(.ferrite)
        XCTAssertGreaterThan(sold, 0)
        XCTAssertEqual(state.players[0].amount(.ferrite), sold)
        XCTAssertEqual(state.players[0].money, 1000 - sold * trade!.price)
        XCTAssertEqual(state.players[1].money, 1000 + sold * trade!.price)
        // They met in the middle: better for both than the Depot's prices.
        XCTAssertGreaterThan(trade!.price, state.floor!.depotBuys!)
        XCTAssertLessThan(trade!.price, state.floor!.depotBuys! + 35)
    }

    func testBuyerWalksUpToTheDepot() {
        var state = marketState(.grain, stock: [0], roles: [.buy], depot: 3)
        let price = state.floor!.depotSells!
        walk(&state, [0: 1], seconds: 12)
        XCTAssertEqual(state.players[0].amount(.grain), 3, "the Depot sells what it has and no more")
        XCTAssertEqual(state.players[0].money, 1000 - 3 * price)
        XCTAssertEqual(state.depotStock[.grain], 0)
    }

    func testSellerWalksDownToTheDepot() {
        var state = marketState(.ferrite, stock: [4], roles: [.sell])
        let price = state.floor!.depotBuys!
        walk(&state, [0: -1], seconds: 12)
        XCTAssertEqual(state.players[0].amount(.ferrite), 0)
        XCTAssertEqual(state.players[0].money, 1000 + 4 * price)
        XCTAssertEqual(state.depotStock[.ferrite], 4)
    }

    func testPricesClimbWhenTheDepotIsEmpty() {
        var state = marketState(.grain, stock: [0, 9], roles: [.buy, .sell])
        let ceiling = state.floor!.high
        walk(&state, [0: 1], seconds: 5)
        XCTAssertGreaterThan(state.floor!.high, ceiling, "the ladder moves up with the buyer")
        XCTAssertEqual(state.floor!.tradeCount, 0)
        XCTAssertLessThanOrEqual(state.floor!.price[0], state.floor!.price[1])
    }

    func testSellerIsWarnedBeforeSellingTheirOwnSupper() {
        var state = marketState(.grain, stock: [6], roles: [.sell])
        let need = state.floor!.need[0]
        XCTAssertEqual(need, 3)
        walk(&state, [0: -1], seconds: 9)
        XCTAssertEqual(state.players[0].amount(.grain), need)
        XCTAssertTrue(state.floor!.guarding[0])
        // Let go, press on again: now it is a decision.
        walk(&state, [:], seconds: 0.1)
        walk(&state, [0: -1], seconds: 4)
        XCTAssertLessThan(state.players[0].amount(.grain), need)
    }

    func testPrivateDealLocksEverybodyElseOut() {
        var state = marketState(.ferrite, stock: [0, 8, 8], roles: [.buy, .sell, .sell])
        state.floor!.price[2] = state.floor!.low + 2 // a cheaper rival
        walk(&state, [0: 1, 1: -1], seconds: 4, fire: [0, 1])
        XCTAssertGreaterThan(state.floor!.tradeCount, 0)
        XCTAssertEqual(state.floor!.lastTrade?.seller, 1)
        XCTAssertEqual(state.players[2].amount(.ferrite), 8)
    }

    func testDeclaringMustMakeSense() {
        var state = GameState(mode: .tournament, humanRaces: [.octari], aiDifficulty: .normal, seed: 9)
        state.phase = .market
        state.players[0].stock = [:]
        state.openGoodsFloor(.lumite)
        XCTAssertFalse(state.declare(playerID: 0, role: .sell), "nothing to sell")
        XCTAssertFalse(state.declare(playerID: 0, role: .buy), "Lumite is export only")
    }

    // MARK: - Land auctions

    /// Two humans at a land auction with the computer settlers out of money.
    private func landState(owner: Int? = nil) -> GameState {
        var state = GameState(mode: .standard, humanRaces: [.octari, .lumoth], aiDifficulty: .normal, seed: 9)
        state.phase = .landAuction
        for pid in 0..<4 { state.players[pid].money = pid < 2 ? 500 : 0 }
        state.plots[10].owner = owner
        state.openLandFloor(10)
        return state
    }

    func testHighestStandingBidWinsTheLand() {
        var state = landState()
        walk(&state, [0: 1, 1: 1], seconds: 1)
        walk(&state, [1: 1], seconds: 0.5)
        let bid = Int(state.floor!.price[1].rounded())
        walk(&state, [:], seconds: 60)
        XCTAssertEqual(state.floor?.winner, 1)
        XCTAssertEqual(state.plots[10].owner, 1)
        XCTAssertEqual(state.players[1].money, 500 - bid)
        XCTAssertEqual(state.players[0].money, 500)
    }

    func testSellerIsPaidForListedPlot() {
        var state = landState(owner: 0)
        walk(&state, [1: 1], seconds: 1)
        let bid = Int(state.floor!.price[1].rounded())
        walk(&state, [:], seconds: 60)
        XCTAssertEqual(state.plots[10].owner, 1)
        XCTAssertEqual(state.players[0].money, 500 + bid)
        XCTAssertEqual(state.players[1].money, 500 - bid)
    }

    func testNobodyBidsMoreThanTheyHave() {
        var state = landState()
        state.players[0].money = 130
        walk(&state, [0: 1], seconds: 8)
        XCTAssertLessThanOrEqual(state.floor!.price[0], 130)
    }

    func testUnsoldPlotMovesOnToTheNextOne() {
        var state = landState()
        state.landQueue = [11]
        walk(&state, [:], seconds: 60)
        XCTAssertNil(state.plots[10].owner)
        for _ in 0..<40 where state.floor?.kind != .land(plotID: 11) { state.tickFloor(0.05) }
        XCTAssertEqual(state.floor?.kind, .land(plotID: 11))
    }

    // MARK: - Haulers

    private func buildState(_ race: Race = .lumoth) -> GameState {
        var state = GameState(mode: .beginner, humanRaces: [race], aiDifficulty: .normal, seed: 9)
        state.plots[10].owner = 0
        state.phase = .build
        state.build = BuildState(turnOrder: [0])
        state.build!.turn = BuildTurn(playerID: 0, timeRemaining: 60, timeTotal: 60, grainFactor: 1)
        return state
    }

    func testResellingAHaulerNeverRaisesTheScore() {
        var state = buildState()
        let before = state.scoreNow(0)
        XCTAssertTrue(state.buyHauler(playerID: 0, type: .grain))
        XCTAssertEqual(state.scoreNow(0), before, "a hauler is worth what it cost")
        XCTAssertTrue(state.sellHauler(playerID: 0))
        // Paid $125, got $50 back, and the investment is gone.
        XCTAssertEqual(state.scoreNow(0), before - 75)
        XCTAssertEqual(state.players[0].spentOnHaulers, 0)
    }

    func testRefittingOnlyCostsTheEquipment() {
        var state = buildState()
        XCTAssertTrue(state.buyHauler(playerID: 0, type: .grain))
        let money = state.players[0].money
        XCTAssertFalse(state.buyHauler(playerID: 0, type: .grain), "already equipped for that")
        XCTAssertTrue(state.buyHauler(playerID: 0, type: .ferrite))
        XCTAssertEqual(state.players[0].money, money - 75)
        XCTAssertEqual(state.build?.turn?.pendingHauler?.type, .ferrite)
    }

    func testOctariPaysHalfForEquipment() {
        XCTAssertEqual(buildState(.octari).haulerCost(.voltite, playerID: 0), 125)
        XCTAssertEqual(buildState(.lumoth).haulerCost(.voltite, playerID: 0), 150)
    }

    // MARK: - Contracts & story

    func testContractPaysOnceAndBuildsAStreak() {
        var state = buildState()
        state.players[0].contract = Contract(goal: .installHaulers(1), reward: 100, done: false)
        _ = state.buyHauler(playerID: 0, type: .grain)
        let money = state.players[0].money
        XCTAssertTrue(state.installHauler(playerID: 0, plotID: 10))
        XCTAssertEqual(state.players[0].money, money + 100)
        XCTAssertEqual(state.players[0].contractStreak, 1)
        state.settleContracts(atLedger: true)
        XCTAssertEqual(state.players[0].money, money + 100)
    }

    func testOnlyHumansGetContracts() {
        let state = GameState(mode: .standard, humanRaces: [.axolu], aiDifficulty: .normal, seed: 3)
        XCTAssertNotNil(state.players[0].contract)
        XCTAssertTrue(state.players.dropFirst().allSatisfy { $0.contract == nil })
        XCTAssertEqual(Set(state.players.map(\.race)).count, 4, "every settler is a different species")
    }

    func testEveryRoundHasAChapter() {
        for mode in GameMode.allCases {
            let titles = (1...mode.totalRounds).map { Story.chapter(round: $0, mode: mode).title }
            XCTAssertEqual(Set(titles).count, mode.totalRounds)
        }
    }

    func testFinalesGetBetterWithTheColony() {
        let stars = [0, 25_000, 37_000, 48_000, 60_000].map {
            Story.finale(colonyScore: $0, mode: .standard, collapsed: false).stars
        }
        XCTAssertEqual(stars, [1, 2, 3, 4, 5])
        XCTAssertEqual(Story.finale(colonyScore: 99_999, mode: .standard, collapsed: true).stars, 0)
    }

    // MARK: - Full games

    func testStandardGameReachesGameOver() {
        let state = GameSimulator.run(seed: 123, mode: .standard)
        XCTAssertEqual(state.phase, .gameOver)
        guard let ending = state.ending else {
            return XCTFail("expected an ending, got phase \(state.phase.rawValue)")
        }
        XCTAssertFalse(ending.collapsed, "random AI games should rarely collapse")
    }

    func testTournamentGameReachesGameOver() {
        let state = GameSimulator.run(seed: 99, mode: .tournament)
        XCTAssertEqual(state.phase, .gameOver)
        XCTAssertNotNil(state.ending)
    }

    func testBeginnerGameIsShorter() {
        let state = GameSimulator.run(seed: 7, mode: .beginner)
        XCTAssertEqual(state.phase, .gameOver)
        XCTAssertEqual(state.totalRounds, 6)
        XCTAssertNotNil(state.ending)
    }

    func testScoresArePositiveAndColonySane() {
        let state = GameSimulator.run(seed: 2024, mode: .standard)
        for player in state.players {
            XCTAssertGreaterThan(player.score, 0)
            XCTAssertGreaterThanOrEqual(player.money, 0)
        }
        let colony = state.players.reduce(0) { $0 + $1.score }
        XCTAssertGreaterThan(colony, 0)
    }

    // MARK: - Save / load

    func testSaveLoadRoundtrip() throws {
        let state = GameSimulator.run(seed: 5)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("velia-test-\(UUID().uuidString).json")
        try state.save(to: url)
        let loaded = try GameState.load(from: url)
        XCTAssertEqual(loaded.phase, state.phase)
        XCTAssertEqual(loaded.round, state.round)
        XCTAssertEqual(loaded.players.map(\.money), state.players.map(\.money))
        XCTAssertEqual(loaded.plots.map(\.owner), state.plots.map(\.owner))
        try? FileManager.default.removeItem(at: url)
    }

    // MARK: - Determinism

    func testSameSeedSameGame() {
        let a = GameSimulator.run(seed: 555, mode: .standard)
        let b = GameSimulator.run(seed: 555, mode: .standard)
        XCTAssertEqual(a.players.map(\.money), b.players.map(\.money))
        XCTAssertEqual(a.plots.map(\.owner), b.plots.map(\.owner))
        XCTAssertEqual(a.ending?.title, b.ending?.title)
        XCTAssertEqual(a.log, b.log)
    }
}