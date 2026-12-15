import Foundation

// MARK: - Resources

public enum Resource: String, Codable, CaseIterable, Sendable, Identifiable {
    case grain, voltite, ferrite, lumite
    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .grain: "Grain"
        case .voltite: "Voltite"
        case .ferrite: "Ferrite"
        case .lumite: "Lumite"
        }
    }

    /// Price the Depot charges players (nil: not sold by the Depot).
    public var depotBuyPrice: Int? {
        switch self {
        case .grain: 50
        case .voltite: 45
        case .ferrite: 85
        case .lumite: nil
        }
    }

    /// Price the Depot pays players.
    public var depotSellPrice: Int {
        switch self {
        case .grain: 15
        case .voltite: 10
        case .ferrite: 50
        case .lumite: 100
        }
    }

    /// Equipment cost to outfit a H.A.U.L.E.R. for this resource.
    public var equipmentCost: Int {
        switch self {
        case .grain: 25
        case .voltite: 50
        case .ferrite: 75
        case .lumite: 100
        }
    }
}

// MARK: - Terrain

public enum Terrain: String, Codable, CaseIterable, Sendable {
    case plains, river, mountain

    public var displayName: String {
        switch self {
        case .plains: "Plains"
        case .river: "River"
        case .mountain: "Mountain"
        }
    }
}

// MARK: - Game modes

public enum GameMode: String, Codable, CaseIterable, Sendable {
    case beginner, standard, tournament

    public var displayName: String {
        switch self {
        case .beginner: "Beginner"
        case .standard: "Standard"
        case .tournament: "Tournament"
        }
    }

    public var totalRounds: Int { self == .beginner ? 6 : 12 }

    /// Claim-cursor / auction-cursor speed in plots per second.
    public var cursorSpeed: Double {
        switch self {
        case .beginner: 1.0
        case .standard: 1.5
        case .tournament: 3.0
        }
    }

    public var hasLumite: Bool { self == .tournament }
    public var hasLandAuctions: Bool { self != .beginner }

    /// Raiders steal Ferrite in standard, all Lumite in tournament.
    public var pirateTargetsLumite: Bool { self == .tournament }

    /// Beginner: unlimited H.A.U.L.E.R.s at a fixed price, no Ferrite drain.
    public var fixedHaulerPrice: Bool { self == .beginner }

    /// Beginners get extra starting resources and more build time.
    public var generousStart: Bool { self == .beginner }
}

// MARK: - Races

public enum Race: String, Codable, CaseIterable, Sendable, Identifiable {
    case bumpkin, sage, tincan, ooze, stiltling, pouchie, raptor, finn
    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .bumpkin: "Bumpkin"
        case .sage: "Sage"
        case .tincan: "Tincan"
        case .ooze: "Ooze"
        case .stiltling: "Stiltling"
        case .pouchie: "Pouchie"
        case .raptor: "Raptor"
        case .finn: "Finn"
        }
    }

    /// Handicap: the Bumpkin is for beginners, the Sage for experts.
    public var moneyBonus: Int {
        switch self {
        case .bumpkin: 600
        case .sage: -400
        default: 0
        }
    }

    public var timeFactor: Double {
        switch self {
        case .bumpkin: 1.2
        case .sage: 0.8
        default: 1.0
        }
    }

    public var blurb: String {
        switch self {
        case .bumpkin: "Friendly farm hand. Extra cash, extra time."
        case .sage: "Austere philosopher. Less cash, less time."
        case .tincan: "Rustic automaton. The AI favourite."
        case .ooze: "Harmless gel that builds nonetheless."
        case .stiltling: "Long legs, long workdays."
        case .pouchie: "Carries everything, complains often."
        case .raptor: "Fast, sharp, slightly unfriendly."
        case .finn: "Amphibian pragmatist with gills for gold."
        }
    }
}

// MARK: - AI difficulty

public enum AIDifficulty: String, Codable, CaseIterable, Sendable {
    case easy, normal, hard

    public var reactionDelay: Double {
        switch self {
        case .easy: 1.6
        case .normal: 0.9
        case .hard: 0.4
        }
    }

    /// How aggressively the AI chases the best price.
    public var priceSkill: Double {
        switch self {
        case .easy: 0.6
        case .normal: 0.85
        case .hard: 1.0
        }
    }
}

// MARK: - Haulers & plots

public struct Hauler: Codable, Sendable, Hashable {
    public var type: Resource
    public var broken: Bool

    public init(type: Resource, broken: Bool = false) {
        self.type = type
        self.broken = broken
    }
}

public struct Plot: Codable, Sendable, Hashable, Identifiable {
    public var id: Int
    public var row: Int
    public var col: Int
    public var terrain: Terrain
    public var owner: Int?
    public var hauler: Hauler?
    public var lumiteQuality: Int      // 0...3, tournament only
    public var forSale: Bool
    public var surveyed: Bool          // lumiteQuality revealed via Survey Office

    public init(id: Int, row: Int, col: Int, terrain: Terrain,
                lumiteQuality: Int = 0, forSale: Bool = false, surveyed: Bool = false) {
        self.id = id
        self.row = row
        self.col = col
        self.terrain = terrain
        self.owner = nil
        self.hauler = nil
        self.lumiteQuality = lumiteQuality
        self.forSale = forSale
        self.surveyed = surveyed
    }
}

// MARK: - Players

public struct Player: Codable, Sendable, Identifiable {
    public var id: Int
    public var name: String
    public var race: Race
    public var isAI: Bool
    public var money: Int
    public var stock: [Resource: Int]
    public var spentOnHaulers: Int
    public var grummleCaught: Bool     // once per round
    public var surveyedPlots: Set<Int>
    public var seenEvents: Set<String>
    public var score: Int

    public init(id: Int, name: String, race: Race, isAI: Bool, money: Int) {
        self.id = id
        self.name = name
        self.race = race
        self.isAI = isAI
        self.money = money
        self.stock = [.grain: 3, .voltite: 3, .ferrite: 0, .lumite: 0]
        self.spentOnHaulers = 0
        self.grummleCaught = false
        self.surveyedPlots = []
        self.seenEvents = []
        self.score = 0
    }

    public func amount(_ resource: Resource) -> Int { stock[resource] ?? 0 }

    public static func == (lhs: Player, rhs: Player) -> Bool { lhs.id == rhs.id }
}

// MARK: - Rules constants

public enum Rules {
    public static let startingMoney = 500
    public static let landScorePerPlot = 500
    public static let ferriteCap = 50
    public static let haulerBasePrice = 100
    public static let haulerSpikePrice = 1000
    public static let auctionStep = 25
    public static let auctionSeconds = 20
    public static let baseBuildTime: Double = 45
    public static let grummleBounty: [(minRound: Int, bounty: Int)] = [
        (1, 100), (4, 200), (8, 300), (12, 400),
    ]

    public static func grainNeed(round: Int) -> Int {
        min(6, 3 + (round - 1) / 4)
    }

    /// Build-time multiplier based on grain eaten versus needed.
    public static func timeFactor(grainEaten: Int, need: Int) -> Double {
        let shortfall = max(0, need - grainEaten)
        switch shortfall {
        case 0: return 1.0
        case 1: return 0.75
        case 2: return 0.34
        default: return 0.10
        }
    }

    public static func grummleBounty(round: Int) -> Int {
        grummleBounty.first { round >= $0.minRound }?.bounty ?? 100
    }

    /// Value the colony ledger assigns to one unit of a resource.
    public static func valuation(_ resource: Resource, marketPrices: [Resource: Int]) -> Int {
        marketPrices[resource] ?? resource.depotSellPrice
    }
}