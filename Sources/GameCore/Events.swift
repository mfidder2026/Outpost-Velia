import Foundation

/// Global (colony-wide) random events.
public enum GlobalEvent: String, Codable, CaseIterable, Sendable {
    case tremors          // all mining haulers produce half
    case locustSwarm      // the leading player loses food output
    case solarFlare       // all voltite haulers produce extra
    case causticShowers   // grain up, voltite down
    case depotFire        // depot stock destroyed, depot cannot sell
    case meteorImpact     // destroys a hauler, creates a rich lumite plot
    case gammaBurst       // a middle-ranked hauler runs away crazy
    case raiderShip       // steals all ferrite (or lumite in tournament)
}

public struct GlobalEventSpec: Sendable {
    public var event: GlobalEvent
    public var chance: Int          // percent
    public var maxOccurrences: Int  // per game
    public var title: String
    public var text: String
}

public enum EventTable {

    public static let globalSpecs: [GlobalEventSpec] = [
        .init(event: .tremors, chance: 15, maxOccurrences: 3,
              title: "Tremors",
              text: "The ground heaves! All mining haulers produce only half this round."),
        .init(event: .locustSwarm, chance: 15, maxOccurrences: 3,
              title: "Locust Swarm",
              text: "A starving swarm hits the leading farms — food output suffers."),
        .init(event: .solarFlare, chance: 15, maxOccurrences: 3,
              title: "Solar Flare",
              text: "Charged particles supercharge every voltite collector on Velia."),
        .init(event: .causticShowers, chance: 15, maxOccurrences: 3,
              title: "Caustic Showers",
              text: "Rain feeds the crops but corrodes the collectors: grain up, voltite down."),
        .init(event: .depotFire, chance: 10, maxOccurrences: 2,
              title: "Depot Fire",
              text: "Fire gutters the Depot! Its stock is ash and it cannot sell anything this round."),
        .init(event: .meteorImpact, chance: 10, maxOccurrences: 2,
              title: "Meteor Impact",
              text: "A meteor flattens a hauler — and leaves a glittering lumite seam behind."),
        .init(event: .gammaBurst, chance: 10, maxOccurrences: 2,
              title: "Gamma Burst",
              text: "A radiation spike drives one middle-ranked hauler insane. It walks into the wilds."),
        .init(event: .raiderShip, chance: 10, maxOccurrences: 2,
              title: "Raider Ship",
              text: "Raiders strip every last crate of valuable cargo from the colony!"),
    ]

    public static func rollGlobalEvent(state: inout GameState, rng: inout RNG) -> GlobalEvent? {
        var rolled: GlobalEvent?
        for spec in rng.shuffled(globalSpecs) {
            let used = state.eventCounts[spec.event.rawValue, default: 0]
            if used < spec.maxOccurrences && rng.chance(spec.chance) {
                rolled = spec.event
                break
            }
        }
        if let rolled {
            state.eventCounts[rolled.rawValue, default: 0] += 1
        }
        return rolled
    }

    public static func applyGlobal(_ event: GlobalEvent, to state: inout GameState, rng: inout RNG) {
        switch event {
        case .tremors, .solarFlare, .causticShowers, .locustSwarm:
            break // handled inside harvest resolution

        case .depotFire:
            state.depotStock = [.grain: 0, .voltite: 0, .ferrite: 0, .lumite: 0]
            state.depotFireRound = state.round

        case .meteorImpact:
            let installed = state.plots.filter { $0.hauler != nil }
            if !installed.isEmpty {
                let victim = installed[rng.next(int: installed.count)]
                state.plots[victim.id].hauler = nil
                state.plots[victim.id].lumiteQuality = 3
                state.plots[victim.id].surveyed = true
            }

        case .gammaBurst:
            let ranked = state.players.sorted {
                ($0.money + $0.stock.values.reduce(0, +)) > ($1.money + $1.stock.values.reduce(0, +))
            }
            let middle = Array(ranked.dropFirst().prefix(2)) // ranks 2 and 3
            if !middle.isEmpty {
                let target = middle[rng.next(int: middle.count)]
                let haulers = state.plots.filter { $0.owner == target.id && $0.hauler != nil }
                if !haulers.isEmpty {
                    let runaway = haulers[rng.next(int: haulers.count)]
                    state.plots[runaway.id].hauler = nil
                }
            }

        case .raiderShip:
            let stolen: Resource = state.mode.pirateTargetsLumite ? .lumite : .ferrite
            for i in state.players.indices {
                state.players[i].stock[stolen] = 0
            }
            state.depotStock[stolen] = 0
        }
    }

    /// True when `playerID` currently holds the highest wealth.
    public static func isLeader(_ state: GameState, playerID: Int) -> Bool {
        func wealth(_ p: Player) -> Int { p.money + p.stock.values.reduce(0, +) }
        guard let me = state.players.first(where: { $0.id == playerID }) else { return false }
        return state.players.allSatisfy { wealth($0) <= wealth(me) }
    }

    public static func isLast(_ state: GameState, playerID: Int) -> Bool {
        func wealth(_ p: Player) -> Int { p.money + p.stock.values.reduce(0, +) }
        guard let me = state.players.first(where: { $0.id == playerID }) else { return false }
        return state.players.allSatisfy { wealth($0) >= wealth(me) }
    }

    // MARK: - Player events

    public struct PlayerEventSpec: Sendable {
        public var id: String
        public var positive: Bool
        public var text: String
    }

    public static let playerEvents: [PlayerEventSpec] = [
        .init(id: "package", positive: true, text: "A package from your home-world relatives: 3 Grain and 2 Voltite."),
        .init(id: "traveler", positive: true, text: "A wandering space traveler repays your hospitality with two bars of Ferrite."),
        .init(id: "bestBuilt", positive: true, text: "Your hauler was judged \"Best Built\" at the colony fair."),
        .init(id: "tapDance", positive: true, text: "Your hauler won the colony tap-dancing contest."),
        .init(id: "agriGrant", positive: true, text: "The Colony Council for Agriculture awarded you $20 for every Grain plot you developed."),
        .init(id: "worms", positive: true, text: "The colony awarded you a bonus for helping stop the wart-worm infestation."),
        .init(id: "museum", positive: true, text: "The museum bought your antique home computer."),
        .init(id: "eelEating", positive: true, text: "You won the colony swamp-eel eating contest. (Yuck!)"),
        .init(id: "charity", positive: true, text: "A charity from your home-world took pity on you."),
        .init(id: "dumbness", positive: true, text: "Your off-world investment in Artificial Dumbness paid dividends."),
        .init(id: "inheritance", positive: true, text: "A distant relative died and left you a vast fortune — after taxes."),
        .init(id: "mooseRat", positive: true, text: "You found a dead moose-rat and sold the hide."),
        .init(id: "extraPlot", positive: true, text: "You received an extra plot of land to encourage colony development."),
        .init(id: "glacElves", positive: false, text: "Mischievous glac-elves broke into your storage shed and stole half your Grain."),
        .init(id: "looseBolt", positive: false, text: "One of your haulers lost a bolt. Repairs were not cheap."),
        .init(id: "deteriorated", positive: false, text: "Your mining haulers deteriorated from heavy use and needed costly repairs."),
        .init(id: "dirtyCollectors", positive: false, text: "The solar collectors on your voltite haulers were filthy. Cleaning cost money."),
        .init(id: "gypsyInlaws", positive: false, text: "Your space-gypsy inlaws made a mess of the town. You paid to clean it up."),
        .init(id: "catBugs", positive: false, text: "Flying cat-bugs ate the roof off your house. Repairs cost you."),
        .init(id: "kazinga", positive: false, text: "You lost money betting on the two-legged Kazinga races."),
        .init(id: "batLizard", positive: false, text: "Your child was bitten by a bat-lizard. The hospital bill stung."),
        .init(id: "lostClaim", positive: false, text: "You lost a plot of land because the claim was never recorded."),
    ]

    public static func playerEvent(_ id: String) -> PlayerEventSpec? {
        playerEvents.first { $0.id == id }
    }

    /// Roll a player event; returns its id or nil. Rank weighting: the leader
    /// rarely gets positive events, the last placer rarely gets negative ones.
    /// Every event happens at most once per game per player.
    public static func rollPlayerEvent(state: GameState, playerID: Int, rng: inout RNG) -> String? {
        guard let player = state.players.first(where: { $0.id == playerID }) else { return nil }
        let available = playerEvents.filter { !player.seenEvents.contains($0.id) }
        guard !available.isEmpty else { return nil }
        let spec = available[rng.next(int: available.count)]
        if spec.positive && isLeader(state, playerID: playerID) && rng.chance(50) { return nil }
        if !spec.positive && isLast(state, playerID: playerID) && rng.chance(50) { return nil }
        return spec.id
    }

    public static func applyPlayerEvent(_ id: String, to state: inout GameState, playerID: Int, rng: inout RNG) {
        guard let index = state.players.firstIndex(where: { $0.id == playerID }) else { return }
        state.players[index].seenEvents.insert(id)

        func money(_ amount: Int) {
            state.players[index].money = max(0, state.players[index].money + amount)
        }

        switch id {
        case "package":
            state.players[index].stock[.grain, default: 0] += 3
            state.players[index].stock[.voltite, default: 0] += 2
        case "traveler":
            state.players[index].stock[.ferrite, default: 0] += 2
        case "bestBuilt":
            money(rng.next(int: 101) + 50)
        case "tapDance":
            money(rng.next(int: 101) + 50)
        case "agriGrant":
            let grainPlots = state.plots.filter { $0.owner == playerID && $0.hauler?.type == .grain }.count
            money(grainPlots * 20)
        case "worms":
            money(rng.next(int: 51) + 50)
        case "museum":
            money(rng.next(int: 101) + 100)
        case "eelEating":
            money(rng.next(int: 51) + 50)
        case "charity":
            money(rng.next(int: 151) + 100)
        case "dumbness":
            money(rng.next(int: 101) + 100)
        case "inheritance":
            money(rng.next(int: 301) + 200)
        case "mooseRat":
            money(rng.next(int: 51) + 30)
        case "extraPlot":
            let free = state.plots.filter { $0.owner == nil }
            if !free.isEmpty {
                let gift = free[rng.next(int: free.count)]
                state.plots[gift.id].owner = playerID
            } else {
                money(100)
            }
        case "glacElves":
            state.players[index].stock[.grain, default: 0] /= 2
        case "looseBolt":
            money(-(rng.next(int: 51) + 50))
        case "deteriorated":
            let mining = state.plots.filter {
                $0.owner == playerID && ($0.hauler?.type == .ferrite || $0.hauler?.type == .lumite)
            }.count
            money(-(min(4, mining) * 75))
        case "dirtyCollectors":
            let voltiteHaulers = state.plots.filter { $0.owner == playerID && $0.hauler?.type == .voltite }.count
            money(-(voltiteHaulers * 40))
        case "gypsyInlaws":
            money(-(rng.next(int: 101) + 100))
        case "catBugs":
            money(-(rng.next(int: 71) + 80))
        case "kazinga":
            money(-(rng.next(int: 101) + 50))
        case "batLizard":
            money(-(rng.next(int: 151) + 100))
        case "lostClaim":
            let owned = state.plots.filter { $0.owner == playerID }
            if !owned.isEmpty {
                let lost = owned[rng.next(int: owned.count)]
                state.plots[lost.id].owner = nil
                state.plots[lost.id].hauler = nil
            }
        default:
            break
        }
    }
}