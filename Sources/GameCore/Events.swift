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

    /// Most events spoil (or bless) the harvest; these wait until it is in.
    public var followsHarvest: Bool { self == .raiderShip || self == .depotFire }
}

public struct GlobalEventSpec: Sendable {
    public var event: GlobalEvent
    public var chance: Int          // percent
    public var maxOccurrences: Int  // per game
    public var title: String
    public var text: String
    public var effect: String
}

/// Something that happens to one settler as their turn begins.
public struct Mail: Sendable {
    public var id: String
    public var positive: Bool
    public var text: String
    public var effect: String
}

public enum EventTable {

    public static let globalSpecs: [GlobalEventSpec] = [
        .init(event: .tremors, chance: 11, maxOccurrences: 2, title: "Velia Rolls Over",
              text: "The whole planet shifts in its sleep. Drills everywhere jump out of their holes.",
              effect: "Mining yields are halved"),
        .init(event: .locustSwarm, chance: 11, maxOccurrences: 2, title: "Snackwings!",
              text: "A cloud of tiny winged gourmets descends on the best-looking farms.",
              effect: "The leader's Grain is at risk"),
        .init(event: .solarFlare, chance: 11, maxOccurrences: 2, title: "Double Sunrise",
              text: "The sun does an encore. Every solar sail on the planet is glowing.",
              effect: "+1 Voltite per collector"),
        .init(event: .causticShowers, chance: 11, maxOccurrences: 2, title: "Lemonade Rain",
              text: "Warm, yellow and slightly fizzy. Crops adore it. Electronics do not.",
              effect: "+1 Grain per farm, half Voltite"),
        .init(event: .depotFire, chance: 7, maxOccurrences: 1, title: "Fire at the Depot",
              text: "Somebody stacked the fireworks next to the toaster. The shelves are empty.",
              effect: "The Depot has nothing to sell"),
        .init(event: .meteorImpact, chance: 9, maxOccurrences: 2, title: "Incoming!",
              text: "A falling star lands exactly where a hauler was standing.",
              effect: "One hauler lost"),
        .init(event: .gammaBurst, chance: 9, maxOccurrences: 2, title: "Hauler on the Loose",
              text: "One hauler has read a pamphlet about freedom and walked into the sunset.",
              effect: "One hauler lost"),
        .init(event: .raiderShip, chance: 7, maxOccurrences: 1, title: "The Magpie Fleet",
              text: "Raiders with excellent manners and no morals vacuum up anything shiny.",
              effect: "They take every last piece"),
    ]

    public static func spec(_ event: GlobalEvent) -> GlobalEventSpec {
        globalSpecs.first { $0.event == event }!
    }

    public static func rollGlobalEvent(state: inout GameState, rng: inout RNG) -> GlobalEvent? {
        for spec in rng.shuffled(globalSpecs) {
            let used = state.eventCounts[spec.event.rawValue, default: 0]
            if used < spec.maxOccurrences && rng.chance(spec.chance) {
                state.eventCounts[spec.event.rawValue, default: 0] += 1
                return spec.event
            }
        }
        return nil
    }

    /// Applies the lasting part of an event; returns the plot it struck.
    public static func applyGlobal(_ event: GlobalEvent, to state: inout GameState, rng: inout RNG) -> Int? {
        switch event {
        case .tremors, .solarFlare, .causticShowers, .locustSwarm:
            return nil // handled inside harvest resolution

        case .depotFire:
            state.depotStock = [.grain: 0, .voltite: 0, .ferrite: 0, .lumite: 0]
            state.depotFireRound = state.round
            return nil

        case .meteorImpact:
            let installed = state.plots.filter { $0.hauler != nil }
            guard !installed.isEmpty else { return nil }
            let victim = installed[rng.next(int: installed.count)]
            state.plots[victim.id].hauler = nil
            if victim.terrain != .river {
                state.plots[victim.id].lumiteQuality = 3
                state.plots[victim.id].surveyed = true
            }
            return victim.id

        case .gammaBurst:
            let middle = Array(state.ranking().dropFirst().prefix(2)) // ranks 2 and 3
            guard !middle.isEmpty else { return nil }
            let target = middle[rng.next(int: middle.count)]
            let haulers = state.plots.filter { $0.owner == target && $0.hauler != nil }
            guard !haulers.isEmpty else { return nil }
            let runaway = haulers[rng.next(int: haulers.count)]
            state.plots[runaway.id].hauler = nil
            return runaway.id

        case .raiderShip:
            let stolen: Resource = state.mode.pirateTargetsLumite ? .lumite : .ferrite
            for i in state.players.indices { state.players[i].stock[stolen] = 0 }
            state.depotStock[stolen] = 0
            return nil
        }
    }

    /// What an event really did, with names and numbers. Nobody is "you" in
    /// GameCore; the interface names the settlers.
    public static func outcome(_ report: RulesEngine.HarvestReport, state: GameState) -> String? {
        guard let event = report.globalEvent else { return nil }
        func change(_ r: Resource) -> Int { report.yields.filter { $0.resource == r }.reduce(0) { $0 + $1.amount - ($1.normal ?? $1.amount) } }
        func signed(_ n: Int, _ r: Resource) -> String { "\(n < 0 ? "−" : "+")\(abs(n)) \(r.displayName)" }
        func owner(_ plot: Int) -> String { state.plots[plot].owner.map { state.players[$0].name } ?? "The colony" }
        switch event {
        case .tremors:
            let lost = [Resource.ferrite, .lumite].map { ($0, change($0)) }.filter { $0.1 != 0 }
            return lost.isEmpty ? "No mines, no damage" : lost.map { signed($0.1, $0.0) }.joined(separator: ", ") + " for the miners"
        case .locustSwarm:
            guard let victim = report.victim else { return nil }
            let name = state.players[victim].name, eaten = -change(.grain)
            return eaten > 0 ? "\(name) loses \(eaten) Grain" : "\(name) is lucky: nothing eaten"
        case .solarFlare:
            let n = change(.voltite)
            return n > 0 ? "\(signed(n, .voltite)) for the collectors" : "Nobody had a collector out"
        case .causticShowers:
            let parts = [Resource.grain, .voltite].map { ($0, change($0)) }.filter { $0.1 != 0 }
            return parts.isEmpty ? "Nobody got wet" : parts.map { signed($0.1, $0.0) }.joined(separator: ", ")
        case .depotFire:
            return "The Depot has nothing left to sell"
        case .meteorImpact:
            guard let plot = report.struckPlot, let type = report.lostHauler else { return "It missed everybody" }
            let gift = state.mode.hasLumite && state.plots[plot].lumiteQuality > 0 && state.plots[plot].terrain != .river
            return "\(owner(plot)) loses a \(type.displayName) hauler" + (gift ? ", but the crater is full of Lumite" : "")
        case .gammaBurst:
            guard let plot = report.struckPlot, let type = report.lostHauler else { return "It changed its mind and came back" }
            return "\(owner(plot)) loses a \(type.displayName) hauler"
        case .raiderShip:
            let type: Resource = state.mode.pirateTargetsLumite ? .lumite : .ferrite
            let total = report.perPlayer.reduce(0) { $0 + ($1.stolen?[type] ?? 0) }
            return total > 0 ? "\(total) \(type.displayName) stolen. Nobody has any left" : "Nobody had any \(type.displayName). They left a polite note"
        }
    }

    // MARK: - Mail

    public static let mail: [Mail] = [
        .init(id: "soup", positive: true, text: "Your aunt sent soup. A LOT of soup.", effect: "+3 Grain, +2 Voltite"),
        .init(id: "hitchhiker", positive: true, text: "A hitchhiker paid for the ride with the spare engine he was sitting on.", effect: "+2 Ferrite"),
        .init(id: "pageant", positive: true, text: "Your hauler won \"Shiniest Knees\" at the town pageant.", effect: "prize money"),
        .init(id: "ballet", positive: true, text: "Your hauler did ballet in the square. People threw coins. At it, then for it.", effect: "tips"),
        .init(id: "farmgrant", positive: true, text: "The Charter loves photos of vegetables. It pays per farm.", effect: "$20 per Grain plot"),
        .init(id: "plumbing", positive: true, text: "You fixed the fountain by kicking it. The town is grateful.", effect: "a reward"),
        .init(id: "postcard", positive: true, text: "That ugly postcard you kept is now art.", effect: "a sale"),
        .init(id: "staring", positive: true, text: "You beat a rock in a staring contest. PIP had bet on the rock.", effect: "winnings"),
        .init(id: "crowd", positive: true, text: "Your fan club back home (both of them) raised some money.", effect: "a donation"),
        .init(id: "invention", positive: true, text: "Your patent for edible socks finally paid out.", effect: "royalties"),
        .init(id: "refund", positive: true, text: "The Charter overcharged you for oxygen. With interest!", effect: "a big refund"),
        .init(id: "buttons", positive: true, text: "You found a jar of antique buttons under the porch.", effect: "a small sale"),
        .init(id: "homestead", positive: true, text: "A clerk stamped the wrong form. You own another plot. Say nothing.", effect: "+1 plot of land"),
        .init(id: "picnic", positive: false, text: "Something in a very small hat held a picnic in your pantry.", effect: "half your Grain is gone"),
        .init(id: "hiccups", positive: false, text: "Your hauler has the hiccups. The mechanic charges per hic.", effect: "a repair bill"),
        .init(id: "drillbits", positive: false, text: "The drills are worn down to toothpicks.", effect: "$75 per mine"),
        .init(id: "windows", positive: false, text: "Birds have discovered your solar sails. All of them. All at once.", effect: "$40 per collector"),
        .init(id: "karaoke", positive: false, text: "Your karaoke night ended in structural damage.", effect: "a repair bill"),
        .init(id: "balloon", positive: false, text: "Your hot-air balloon was more of a hot-air roof remover.", effect: "a repair bill"),
        .init(id: "snailrace", positive: false, text: "You bet on the fast snail. There was no fast snail.", effect: "a lost bet"),
        .init(id: "cactus", positive: false, text: "You hugged the wrong plant. The clinic had questions.", effect: "a medical bill"),
        .init(id: "paperwork", positive: false, text: "Page 94 of your land deed was a drawing of a horse. The claim is void.", effect: "you lose a plot"),
    ]

    public static func mail(_ id: String) -> Mail? { mail.first { $0.id == id } }

    /// Rank weighted: the leader rarely gets good mail, the last placer
    /// rarely gets bad mail. Each letter arrives at most once per settler.
    static func rollMail(state: GameState, playerID: Int, rng: inout RNG) -> String? {
        let player = state.players[playerID]
        let available = mail.filter { !player.seenEvents.contains($0.id) }
        guard !available.isEmpty else { return nil }
        let letter = available[rng.next(int: available.count)]
        let ranking = state.ranking()
        if letter.positive && ranking.first == playerID && rng.chance(50) { return nil }
        if !letter.positive && ranking.last == playerID && rng.chance(60) { return nil }
        // Nobody loses their only land, or anything in the first rounds.
        if !letter.positive && state.round < 3 { return nil }
        if letter.id == "paperwork" && state.plotsOf(playerID).count < 4 { return nil }
        return letter.id
    }

    /// Applies a letter and returns how much money changed hands.
    @discardableResult
    static func applyMail(_ id: String, to state: inout GameState, playerID pid: Int, rng: inout RNG) -> Int {
        state.players[pid].seenEvents.insert(id)
        let before = state.players[pid].money

        func money(_ amount: Int) {
            state.players[pid].money = max(0, state.players[pid].money + amount)
        }
        func haulers(_ types: [Resource]) -> Int {
            state.plots.filter { $0.owner == pid && $0.hauler.map { types.contains($0.type) } == true }.count
        }
        func between(_ low: Int, _ high: Int) -> Int { (low + rng.next(int: high - low + 1)) / 5 * 5 }

        switch id {
        case "soup":
            state.players[pid].stock[.grain, default: 0] += 3
            state.players[pid].stock[.voltite, default: 0] += 2
        case "hitchhiker": state.players[pid].stock[.ferrite, default: 0] += 2
        case "pageant", "ballet": money(between(50, 150))
        case "farmgrant": money(max(20, haulers([.grain]) * 20))
        case "plumbing", "staring": money(between(50, 100))
        case "postcard", "invention": money(between(100, 200))
        case "crowd": money(between(100, 250))
        case "refund": money(between(200, 400))
        case "buttons": money(between(30, 80))
        case "homestead":
            let free = state.plots.filter { $0.owner == nil }
            if free.isEmpty { money(100) } else { state.plots[free[rng.next(int: free.count)].id].owner = pid }
        case "picnic": state.players[pid].stock[.grain, default: 0] /= 2
        case "hiccups", "snailrace": money(-between(50, 120))
        case "drillbits": money(-max(50, min(4, haulers([.ferrite, .lumite])) * 75))
        case "windows": money(-max(40, haulers([.voltite]) * 40))
        case "karaoke", "balloon": money(-between(80, 180))
        case "cactus": money(-between(100, 200))
        case "paperwork":
            let owned = state.plots.filter { $0.owner == pid }
            if !owned.isEmpty {
                let lost = owned[rng.next(int: owned.count)].id
                state.plots[lost].owner = nil
                state.plots[lost].hauler = nil
                state.plots[lost].forSale = false
            }
        default: break
        }
        return state.players[pid].money - before
    }
}
