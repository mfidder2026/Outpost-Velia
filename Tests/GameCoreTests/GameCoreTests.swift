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

    func testHaulerPriceSpike() {
        var state = GameState(mode: .standard, humanRaces: [.bumpkin], aiDifficulty: .normal, seed: 1)
        state.depotStock[.ferrite] = 4
        XCTAssertEqual(RulesEngine.haulerPrice(state: state), Rules.haulerBasePrice)
        state.depotStock[.ferrite] = 1
        XCTAssertEqual(RulesEngine.haulerPrice(state: state), Rules.haulerSpikePrice)
        // Beginner mode: fixed price, no spike.
        var beginner = GameState(mode: .beginner, humanRaces: [.bumpkin], aiDifficulty: .normal, seed: 1)
        beginner.depotStock[.ferrite] = 0
        XCTAssertEqual(RulesEngine.haulerPrice(state: beginner), Rules.haulerBasePrice)
    }

    func testLearningBonus() {
        var state = GameState(mode: .standard, humanRaces: [.bumpkin], aiDifficulty: .normal, seed: 1)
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
        var state = GameState(mode: .standard, humanRaces: [.bumpkin], aiDifficulty: .normal, seed: 1)
        let river = state.plots.first { $0.terrain == .river }!
        state.plots[river.id].owner = 0
        state.plots[river.id].hauler = Hauler(type: .grain)
        // No neighbours yet.
        XCTAssertEqual(RulesEngine.scaleBonus(plot: state.plots[river.id], plots: state.plots), 0)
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
    }
}