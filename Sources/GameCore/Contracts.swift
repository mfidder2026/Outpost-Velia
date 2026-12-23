import Foundation

/// Per-round counters behind contracts and the ledger highlights.
public struct RoundTally: Codable, Sendable, Equatable {
    public var unitsSold = 0
    public var unitsSoldToSettlers = 0
    public var bestSale = 0
    public var haulersInstalled = 0
    public var auctionsWon = 0
    public var grummles = 0
    public var harvested: [Resource: Int] = [:]
    public init() {}
}

/// A small personal goal, handed out every round. Finishing contracts in a
/// row makes each next one pay better.
public struct Contract: Codable, Sendable, Equatable {
    public enum Goal: Codable, Sendable, Equatable {
        case sellUnits(Int)
        case sellToSettlers(Int)
        case saleAbove(Int)
        case harvest(Resource, Int)
        case installHaulers(Int)
        case catchGrummle
        case winLand
        case reserve(Resource, Int)
    }

    public var goal: Goal
    public var reward: Int
    public var done: Bool

    public var text: String {
        switch goal {
        case .sellUnits(let n): "Sell \(n) units at the market"
        case .sellToSettlers(let n): "Sell \(n) unit\(n == 1 ? "" : "s") to another settler"
        case .saleAbove(let price): "Sell something for $\(price) or more"
        case .harvest(let resource, let n): "Harvest \(n) \(resource.displayName)"
        case .installHaulers(let n): "Put \(n) new hauler\(n == 1 ? "" : "s") to work"
        case .catchGrummle: "Catch the Umber"
        case .winLand: "Win a land auction"
        case .reserve(let resource, let n): "End the round with \(n) \(resource.displayName)"
        }
    }

    public var target: Int {
        switch goal {
        case .sellUnits(let n), .sellToSettlers(let n), .harvest(_, let n), .installHaulers(let n), .reserve(_, let n): n
        case .saleAbove, .catchGrummle, .winLand: 1
        }
    }

    public func progress(of player: Player) -> Int {
        let t = player.tally
        let value: Int
        switch goal {
        case .sellUnits: value = t.unitsSold
        case .sellToSettlers: value = t.unitsSoldToSettlers
        case .saleAbove(let price): value = t.bestSale >= price ? 1 : 0
        case .harvest(let resource, _): value = t.harvested[resource] ?? 0
        case .installHaulers: value = t.haulersInstalled
        case .catchGrummle: value = t.grummles
        case .winLand: value = t.auctionsWon
        case .reserve(let resource, _): value = player.amount(resource)
        }
        return min(target, value)
    }

    /// Reserves only count once the market has closed.
    var settlesAtLedger: Bool {
        if case .reserve = goal { return true }
        return false
    }
}

extension GameState {

    /// Draw a contract that this settler can actually finish this round.
    mutating func drawContract(for pid: Int) -> Contract {
        let player = players[pid]
        let haulers = installedHaulers(of: pid)
        let empty = plotsOf(pid).count - haulers.count
        var goals: [Contract.Goal] = [.installHaulers(min(3, max(1, empty + 1)))]
        if round >= 2 {
            goals.append(.sellUnits(min(10, 2 + round / 2 + haulers.count / 2)))
            goals.append(.reserve(.grain, need(of: .grain, playerID: pid) + 2))
            goals.append(.catchGrummle)
            for resource in [Resource.grain, .voltite, .ferrite] {
                let count = haulers.filter { $0.hauler?.type == resource }.count
                if count > 0 { goals.append(.harvest(resource, count * 4)) }
            }
        }
        if round >= 3 {
            goals.append(.sellToSettlers(1 + round / 4))
            goals.append(.saleAbove(60 + round * 5))
            if mode.auctionsEveryRound && plots.contains(where: { $0.owner == nil }) { goals.append(.winLand) }
        }
        // Never the same kind twice in a row.
        if let last = player.contract { goals.removeAll { $0 == last.goal } }
        let goal = goals.isEmpty ? .installHaulers(1) : rng.pick(goals)
        let base = 60 + round * 15
        let bonus = base * min(4, player.contractStreak) / 4
        return Contract(goal: goal, reward: (base + bonus) / 5 * 5, done: false)
    }

    /// Pays out every contract that has just been fulfilled.
    mutating func settleContracts(atLedger: Bool = false) {
        for pid in players.indices {
            guard let contract = players[pid].contract, !contract.done else { continue }
            if contract.settlesAtLedger && !atLedger { continue }
            if contract.progress(of: players[pid]) >= contract.target {
                players[pid].contract!.done = true
                players[pid].contractStreak += 1
                players[pid].money += contract.reward
                appendLog("\(players[pid].name) completes a contract: +$\(contract.reward).")
            } else if atLedger {
                players[pid].contractStreak = 0
            }
        }
    }
}
