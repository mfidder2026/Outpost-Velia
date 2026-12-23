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

    /// Claim-cursor speed in plots per second.
    public var cursorSpeed: Double {
        switch self {
        case .beginner: 2.2
        case .standard: 3.0
        case .tournament: 4.5
        }
    }

    /// Rich Lumite lodes hidden in the ground. Every game has some; the rush
    /// has more of it, and raiders who come for it.
    public var lodes: Int { self == .tournament ? 3 : 2 }

    /// What the export ship may offer for Lumite, in steps of ten. Outside the
    /// rush it is a welcome extra, not the whole game.
    public var lumitePrices: ClosedRange<Int> { self == .tournament ? 50...150 : 40...90 }
    /// The short charter only has a lot for sale now and then.
    public var auctionsEveryRound: Bool { self != .beginner }

    /// Raiders empty the shops; in the rush they also take everybody's Lumite.
    public var pirateTargetsLumite: Bool { self == .tournament }

    /// Beginner: unlimited H.A.U.L.E.R.s at a fixed price, no Ferrite drain.
    public var fixedHaulerPrice: Bool { self == .beginner }

    /// Beginners get extra starting resources and more build time.
    public var generousStart: Bool { self == .beginner }
}

// MARK: - Races

/// The eight species that signed the Velia charter. Each has one talent.
public enum Race: String, Codable, CaseIterable, Sendable, Identifiable {
    case hummock, lumoth, crustok, octari, tincan, petalin, axolu, stiltling
    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .hummock: "Hummock"
        case .lumoth: "Lumoth"
        case .crustok: "Crustok"
        case .octari: "Octari"
        case .tincan: "Tincan"
        case .petalin: "Petalin"
        case .axolu: "Axolu"
        case .stiltling: "Stiltling"
        }
    }

    /// The settler of this species aboard the colony ship.
    public var settlerName: String {
        switch self {
        case .hummock: "Bramble"
        case .lumoth: "Nocti"
        case .crustok: "Krag"
        case .octari: "Madame Oolu"
        case .tincan: "Rivet"
        case .petalin: "Vesper"
        case .axolu: "Gill"
        case .stiltling: "Professor Lank"
        }
    }

    public var blurb: String {
        switch self {
        case .hummock: "Eleven hundred years old and mostly moss. Has never been in a hurry and sees no reason to start."
        case .lumoth: "Night pilot. Followed one light too many and ended up here. Navigates by stars, lamps and poor decisions."
        case .crustok: "Thirty years a pit boss. One claw for digging, one for making a point."
        case .octari: "Ran three restaurants and one small kingdom. Left all four shortly before the audit."
        case .tincan: "Won its own freedom in a card game. Still counting cards, just in case."
        case .petalin: "Botanist, and a botanical specimen. Talks to the crops. The crops have opinions."
        case .axolu: "Deep-water engineer. Carries a mild current when content. Shake hands at your own risk."
        case .stiltling: "Three eyes, two doctorates, no common sense. Here to prove that the Umber exists."
        }
    }

    public var talentName: String {
        switch self {
        case .hummock: "Deep Roots"
        case .lumoth: "Featherlight"
        case .crustok: "Big Claw"
        case .octari: "Eight Hands"
        case .tincan: "Low Appetite"
        case .petalin: "Green Thumb"
        case .axolu: "Live Wire"
        case .stiltling: "Umber Expert"
        }
    }

    public var talent: String {
        switch self {
        case .hummock: "Starts with $300 extra and has 20% more time. A good choice for a first game."
        case .lumoth: "Walks 25% faster and is never slowed by water or mountains."
        case .crustok: "Your first two Ferrite haulers dig up 1 extra each round."
        case .octari: "Pays half price for hauler equipment."
        case .tincan: "Needs 1 less Grain every round."
        case .petalin: "Your first two Grain haulers grow 1 extra each round."
        case .axolu: "Your first two Voltite haulers make 1 extra each round."
        case .stiltling: "Earns double whenever the Umber is caught."
        }
    }

    public var moneyBonus: Int { self == .hummock ? 300 : 0 }
    public var timeFactor: Double { self == .hummock ? 1.2 : 1.0 }
    public var walkFactor: Double { self == .lumoth ? 1.25 : 1.0 }
    public var ignoresTerrain: Bool { self == .lumoth }
    public var grummleFactor: Int { self == .stiltling ? 2 : 1 }
    public var grainDiscount: Int { self == .tincan ? 1 : 0 }

    /// The crop whose first two haulers yield one extra.
    public var harvestTalent: Resource? {
        switch self {
        case .crustok: .ferrite
        case .petalin: .grain
        case .axolu: .voltite
        default: nil
        }
    }

    public func equipmentCost(_ resource: Resource) -> Int {
        self == .octari ? (resource.equipmentCost / 2 + 4) / 5 * 5 : resource.equipmentCost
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
    /// What the owner paid for it; nil in saves from before this was tracked.
    public var pricePaid: Int?

    public init(type: Resource, broken: Bool = false, pricePaid: Int? = nil) {
        self.type = type
        self.broken = broken
        self.pricePaid = pricePaid
    }

    /// The part of the owner's hauler investment this hauler accounts for.
    public var investment: Int {
        pricePaid ?? (Rules.haulerBasePrice + type.equipmentCost)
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
    public var surveyed: Bool          // lumiteQuality known to the whole colony
    /// A meteor came down here: the richest ground on the planet.
    public var crater: Bool?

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
    /// What happened this round, for contracts and the ledger.
    public var tally: RoundTally
    public var contract: Contract?
    public var contractStreak: Int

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
        self.tally = RoundTally()
        self.contract = nil
        self.contractStreak = 0
    }

    public func amount(_ resource: Resource) -> Int { stock[resource] ?? 0 }

}

// MARK: - Rules constants

public enum Rules {
    public static let startingMoney = 700
    public static let landScorePerPlot = 500
    public static let ferriteCap = 50
    public static let haulerBasePrice = 100
    public static let haulerSpikePrice = 1000
    public static let haulerResale = 50
    /// What a ground sample takes out of a building turn.
    public static let surveySeconds = 4.0
    public static let landAnchorPrice = 130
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
        grummleBounty.last { round >= $0.minRound }?.bounty ?? 100
    }

    /// Value the colony ledger assigns to one unit of a resource.
    public static func valuation(_ resource: Resource, marketPrices: [Resource: Int]) -> Int {
        marketPrices[resource] ?? resource.depotSellPrice
    }

    /// Most units of a crop the weather allows on one plot.
    public static let maxYield = 8
    /// What every mine in a meteor crater digs up on top of the rest.
    public static let craterBonus = 2
}