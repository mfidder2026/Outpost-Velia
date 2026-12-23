import Foundation

/// Global (colony-wide) random events.
public enum GlobalEvent: String, Codable, CaseIterable, Sendable {
    case tremors          // all mining haulers produce half
    case locustSwarm      // the leading player loses food output
    case solarFlare       // all voltite haulers produce extra
    case causticShowers   // grain up, voltite down
    case depotFire        // depot stock destroyed, depot cannot sell
    case meteorImpact     // leaves a crater full of ore, whoever's land it is
    case gammaBurst       // a middle-ranked hauler runs away crazy
    case raiderShip       // empties every shop (and takes all lumite in tournament)
    case tradeConvoy      // full shelves, low prices
    case strays           // the settler in last place finds a free hauler

    /// Most events spoil (or bless) the harvest; these wait until it is in.
    public var followsHarvest: Bool { [.raiderShip, .depotFire, .tradeConvoy].contains(self) }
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
        .init(event: .tremors, chance: 11, maxOccurrences: 2, title: "Velia Turns Over",
              text: "The whole planet shifts in its sleep. Every drill on the surface jumps out of its hole.",
              effect: "Mining yields are halved"),
        .init(event: .locustSwarm, chance: 11, maxOccurrences: 2, title: "Glasswings",
              text: "Locusts with wings like windows. They always know who has the best farms.",
              effect: "The leader's Grain is at risk"),
        .init(event: .solarFlare, chance: 11, maxOccurrences: 2, title: "Double Sunrise",
              text: "The second sun swings close. Every collector on the planet runs hot.",
              effect: "+1 Voltite per collector"),
        .init(event: .causticShowers, chance: 11, maxOccurrences: 2, title: "Amber Rain",
              text: "Warm, yellow and mildly acidic. Crops thrive on it. Electronics do not.",
              effect: "+1 Grain per farm, half Voltite"),
        .init(event: .depotFire, chance: 7, maxOccurrences: 1, title: "Fire at the Depot",
              text: "Somebody stored the fuel cells next to the stove. The shelves are empty.",
              effect: "The Depot has nothing to sell"),
        .init(event: .meteorImpact, chance: 13, maxOccurrences: 2, title: "Incoming",
              text: "A mountain of ore falls out of the sky. Whoever owns the hole owns a fortune.",
              effect: "The richest ground on Velia"),
        .init(event: .gammaBurst, chance: 9, maxOccurrences: 2, title: "Hauler on the Loose",
              text: "A burst of static, and one hauler decides that it no longer works here.",
              effect: "One hauler lost"),
        .init(event: .raiderShip, chance: 12, maxOccurrences: 2, title: "The Magpie Fleet",
              text: "Raiders with excellent manners and no morals. They have come to do some shopping.",
              effect: "Every shop is emptied"),
        .init(event: .tradeConvoy, chance: 8, maxOccurrences: 1, title: "The Slow Convoy",
              text: "Three freighters, eleven years late, with everything the colony ordered before it existed.",
              effect: "Full shelves, low prices"),
        .init(event: .strays, chance: 9, maxOccurrences: 2, title: "Strays",
              text: "Haulers that ran away years ago have been living in the hills. One of them misses having a job.",
              effect: "Somebody gets a free hauler"),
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
            // On dry land: often nobody's, and then there is something to fight over.
            let dry = state.plots.filter { $0.terrain != .river && $0.crater != true }
            let free = dry.filter { $0.owner == nil }, busy = dry.filter { $0.hauler != nil }
            let pool = !free.isEmpty && (busy.isEmpty || rng.chance(50)) ? free : busy.isEmpty ? dry : busy
            guard !pool.isEmpty else { return nil }
            let spot = pool[rng.next(int: pool.count)].id
            state.plots[spot].hauler = nil
            state.plots[spot].lumiteQuality = 3
            state.plots[spot].surveyed = true
            state.plots[spot].crater = true
            return spot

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
            if state.mode.pirateTargetsLumite { for i in state.players.indices { state.players[i].stock[.lumite] = 0 } }
            for resource in Resource.allCases { state.depotStock[resource] = 0 }
            // Empty shelves make everything that is left worth more.
            for resource in trade { state.depotBase[resource] = state.depotPrice(resource) * 8 / 5 }
            return nil

        case .tradeConvoy:
            for resource in trade {
                state.depotStock[resource, default: 0] += resource == .ferrite ? 8 : 12
                state.depotBase[resource] = max(resource.depotSellPrice * 7 / 10, state.depotPrice(resource) * 2 / 3)
            }
            return nil

        case .strays:
            // It feels sorry for whoever is furthest behind.
            for pid in state.ranking().reversed() {
                guard let plot = state.plots.first(where: { $0.owner == pid && $0.hauler == nil }) else { continue }
                let type: Resource = switch plot.terrain { case .river: .grain; case .plains: .voltite; case .mountain: .ferrite }
                state.plots[plot.id].hauler = Hauler(type: plot.crater == true ? .ferrite : type, pricePaid: 0)
                return plot.id
            }
            return nil
        }
    }

    private static let trade: [Resource] = [.grain, .voltite, .ferrite]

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
            guard let plot = report.struckPlot else { return "It missed everybody" }
            guard let type = report.lostHauler else {
                return state.plots[plot].owner == nil ? "A crater full of ore, and nobody owns it yet" : "\(owner(plot)) now owns a crater full of ore"
            }
            return "\(owner(plot)) loses a \(type.displayName) hauler, but owns a crater full of ore"
        case .gammaBurst:
            guard let plot = report.struckPlot, let type = report.lostHauler else { return "It changed its mind and came back" }
            return "\(owner(plot)) loses a \(type.displayName) hauler"
        case .raiderShip:
            let gone = -(report.shelves ?? [:]).values.reduce(0, +)
            let lumite = report.perPlayer.reduce(0) { $0 + ($1.stolen?[.lumite] ?? 0) }
            return (gone > 0 ? "\(gone) goods gone from the shops" : "The shops were already empty")
                + (lumite > 0 ? ", and \(lumite) Lumite from the settlers" : "") + ". Prices shoot up"
        case .tradeConvoy:
            return "\((report.shelves ?? [:]).values.reduce(0, +)) goods for the shops. Prices drop"
        case .strays:
            guard let plot = report.struckPlot, let type = state.plots[plot].hauler?.type else { return "It looked around and went back to the hills" }
            return "\(owner(plot)) gets a \(type.displayName) hauler for free"
        }
    }

    // MARK: - Mail

    public static let mail: [Mail] = [
        .init(id: "soup", positive: true, text: "Your aunt sent soup. Forty litres of it.", effect: "+3 Grain, +2 Voltite"),
        .init(id: "hitchhiker", positive: true, text: "A hitchhiker paid for the ride with the spare engine he was sitting on.", effect: "+2 Ferrite"),
        .init(id: "pageant", positive: true, text: "Your hauler won \"Best Maintained\" at the district fair.", effect: "prize money"),
        .init(id: "ballet", positive: true, text: "Your hauler malfunctioned in the square. People took it for art, and paid.", effect: "tips"),
        .init(id: "farmgrant", positive: true, text: "The Charter has discovered agriculture. It pays a subsidy per farm.", effect: "$20 per Grain plot"),
        .init(id: "plumbing", positive: true, text: "You repaired the water pump by kicking it. The council is grateful.", effect: "a reward"),
        .init(id: "postcard", positive: true, text: "That ugly postcard you kept is a collector's item now.", effect: "a sale"),
        .init(id: "staring", positive: true, text: "You beat a rock in a staring contest. PIP had money on the rock.", effect: "winnings"),
        .init(id: "crowd", positive: true, text: "Your investors back home (both of them) sent more money.", effect: "a donation"),
        .init(id: "invention", positive: true, text: "Your patent on self-heating socks has finally paid out.", effect: "royalties"),
        .init(id: "refund", positive: true, text: "The Charter overcharged you for oxygen. It even pays interest.", effect: "a big refund"),
        .init(id: "buttons", positive: true, text: "You found a jar of pre-war coins behind the airlock.", effect: "a small sale"),
        .init(id: "homestead", positive: true, text: "A clerk stamped the wrong form. You own another plot. Say nothing.", effect: "+1 plot of land"),
        .init(id: "picnic", positive: false, text: "Something small and well organised got into your grain store.", effect: "half your Grain is gone"),
        .init(id: "hiccups", positive: false, text: "Your hauler has developed a stammer. The mechanic charges by the syllable.", effect: "a repair bill"),
        .init(id: "drillbits", positive: false, text: "Your drills have worn down to stubs.", effect: "$75 per mine"),
        .init(id: "windows", positive: false, text: "The local birds have discovered your collectors. All of them, all at once.", effect: "$40 per collector"),
        .init(id: "karaoke", positive: false, text: "Your housewarming ended in structural damage.", effect: "a repair bill"),
        .init(id: "balloon", positive: false, text: "Your weather balloon came down through a neighbour's roof.", effect: "a repair bill"),
        .init(id: "snailrace", positive: false, text: "You bet on the fast hauler. There was no fast hauler.", effect: "a lost bet"),
        .init(id: "cactus", positive: false, text: "You shook hands with the wrong plant. The clinic had questions.", effect: "a medical bill"),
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
