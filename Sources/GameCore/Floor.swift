import Foundation

/// The walking auction, used for goods and for land.
///
/// The floor is a price ladder: the bottom edge is `low`, the top edge is
/// `high`, and *where you stand is what you bid or ask*. Buyers start at the
/// bottom and walk up, sellers start at the top and walk down. When the best
/// buyer and the best seller stand face to face, goods change hands one unit
/// at a time for as long as both stay put. The Depot has a counter at each
/// end: walk down to sell to it, walk up to buy from it.
public struct TradingFloor: Codable, Sendable {

    public enum Kind: Codable, Sendable, Equatable {
        case goods(Resource)
        case land(plotID: Int)
    }

    public enum Stage: String, Codable, Sendable { case declare, trading, closed }
    public enum Role: String, Codable, Sendable { case buy, sell, out }

    /// One unit changing hands. `nil` stands for the Depot.
    public struct Trade: Codable, Sendable, Equatable {
        public var serial: Int
        public var buyer: Int?
        public var seller: Int?
        public var price: Int
        public var streak: Int
    }

    /// How a computer settler intends to play this auction.
    public struct Plan: Codable, Sendable {
        /// Most a buyer will pay, or least a seller will take.
        public var limit: Double
        /// Stock at which the settler is done trading.
        public var target: Int
        /// Share of the clock after which it has conceded all the way.
        public var patience: Double
        public var pause: Double
    }

    public var kind: Kind
    public var stage: Stage
    public var timer: Double
    public var timerTotal: Double
    public var low: Double
    public var high: Double
    /// What the Depot pays for a unit; nil when it does not trade here.
    public var depotBuys: Int?
    /// What the Depot charges for a unit; nil when it has nothing to sell.
    public var depotSells: Int?

    // Everything below is indexed by player id.
    public var roles: [Role]
    public var ready: [Bool]
    public var price: [Double]
    public var arrival: [Int]
    public var need: [Int]
    /// The seller reached the stock they need themselves and stopped.
    public var guarding: [Bool]
    public var released: [Bool]
    public var tradeClock: [Double]
    public var streak: [Int]
    public var plans: [Plan?]

    public var arrivals: Int
    public var idle: Double
    public var sinceTrade: Double
    public var tradeCount: Int
    public var lastTrade: Trade?
    public var partners: [Int]          // private deal: the two settlers holding Fire
    public var winner: Int?             // land only
    /// Sellers with nothing (more) to sell and buyers who have all they want.
    /// They may stay on the floor, but nobody has to wait for them.
    public var done: [Bool]?
    /// Land: the highest bid so far, and how often it came in the last seconds.
    public var topBid: Double?
    public var overtime: Int?

    /// How far off the ladder the benches are, as a share of the span.
    public static let bench = 0.12
    public static let goodsSpan = 35.0
    public static let landSpan = 120.0
    /// A higher bid in the last seconds of a land auction gives everybody
    /// this long to answer it.
    public static let lastCall = 4.0

    public var span: Double { high - low }
    public var buyerBench: Double { low - span * Self.bench }
    public var sellerBench: Double { high + span * Self.bench }

    public func isActive(_ pid: Int) -> Bool {
        switch roles[pid] {
        case .buy: price[pid] >= low - 0.001
        case .sell: price[pid] <= high + 0.001
        case .out: false
        }
    }
    private func deals(_ pid: Int) -> Bool { isActive(pid) && done?[pid] != true }

    public var resource: Resource? {
        if case .goods(let resource) = kind { return resource }
        return nil
    }

    /// Highest bid on the floor, earliest arrival first on ties.
    public func bestBuyer(among ids: [Int]? = nil) -> Int? {
        let candidates = (ids ?? Array(roles.indices)).filter { roles[$0] == .buy && deals($0) }
        return candidates.min {
            price[$0] != price[$1] ? price[$0] > price[$1] : arrival[$0] < arrival[$1]
        }
    }

    /// Lowest ask on the floor, earliest arrival first on ties.
    public func bestSeller(among ids: [Int]? = nil) -> Int? {
        let candidates = (ids ?? Array(roles.indices)).filter { roles[$0] == .sell && deals($0) }
        return candidates.min {
            price[$0] != price[$1] ? price[$0] < price[$1] : arrival[$0] < arrival[$1]
        }
    }
}

/// What a settler's controls are doing this tick.
public struct FloorInput: Sendable {
    public var move: Double     // -1 down ... +1 up
    public var fire: Bool
    public init(move: Double = 0, fire: Bool = false) { self.move = move; self.fire = fire }
}

extension GameState {

    // MARK: - Opening a floor

    mutating func openGoodsFloor(_ resource: Resource) {
        let buys = depotPrice(resource)
        let sells = depotCanSell(resource) ? buys + Int(TradingFloor.goodsSpan) : nil
        let low = Double(buys)
        let needs = players.map { need(of: resource, playerID: $0.id) }
        var roles: [TradingFloor.Role] = []
        for p in players {
            let surplus = p.amount(resource) - needs[p.id]
            if surplus > 0 { roles.append(.sell) }
            else if surplus < 0 && resource != .lumite && p.money > buys { roles.append(.buy) }
            else { roles.append(.out) }
        }
        floor = makeFloor(kind: .goods(resource), stage: .declare, seconds: 14,
                          low: low, high: low + TradingFloor.goodsSpan,
                          depotBuys: buys, depotSells: sells, roles: roles, needs: needs)
        for p in players where p.isAI { floor!.ready[p.id] = true }
        appendLog("Market opens: \(resource.displayName).")
    }

    mutating func openLandFloor(_ plotID: Int) {
        let opening = Double(max(40, landPrice * 6 / 10 / 5 * 5))
        let roles = players.map { p in
            Double(p.money) >= opening ? TradingFloor.Role.buy : .out
        }
        floor = makeFloor(kind: .land(plotID: plotID), stage: .trading,
                          seconds: mode == .beginner ? 14 : 11,
                          low: opening, high: opening + TradingFloor.landSpan,
                          depotBuys: nil, depotSells: nil, roles: roles,
                          needs: players.map { _ in 0 })
        planFloor()
        appendLog("Auctioning plot \(plotID) (\(plots[plotID].terrain.displayName)).")
    }

    private func makeFloor(kind: TradingFloor.Kind, stage: TradingFloor.Stage, seconds: Double,
                           low: Double, high: Double, depotBuys: Int?, depotSells: Int?,
                           roles: [TradingFloor.Role], needs: [Int]) -> TradingFloor {
        let n = players.count
        var f = TradingFloor(
            kind: kind, stage: stage, timer: seconds, timerTotal: seconds,
            low: low, high: high, depotBuys: depotBuys, depotSells: depotSells,
            roles: roles, ready: Array(repeating: false, count: n),
            price: Array(repeating: (low + high) / 2, count: n),
            arrival: Array(0..<n), need: needs,
            guarding: Array(repeating: false, count: n), released: Array(repeating: false, count: n),
            tradeClock: Array(repeating: 0, count: n), streak: Array(repeating: 0, count: n),
            plans: Array(repeating: nil, count: n),
            arrivals: n, idle: 0, sinceTrade: 9, tradeCount: 0, lastTrade: nil,
            partners: [], winner: nil)
        // Last place wins ties, so the settler behind gets the first word.
        for (position, pid) in ranking().reversed().enumerated() { f.arrival[pid] = position }
        if stage == .trading { f.sendToBenches() }
        return f
    }

    // MARK: - Declaring

    /// Pick a side before the market opens. Refused when it makes no sense.
    @discardableResult
    public mutating func declare(playerID: Int, role: TradingFloor.Role) -> Bool {
        guard var f = floor, f.stage == .declare, let resource = f.resource else { return false }
        if role == .sell && players[playerID].amount(resource) == 0 { return false }
        if role == .buy && resource == .lumite { return false }
        f.roles[playerID] = role
        floor = f
        return true
    }

    public mutating func setReady(playerID: Int) {
        guard floor?.stage == .declare else { return }
        floor!.ready[playerID] = true
    }

    // MARK: - Clock

    /// Advance the open floor. `inputs` holds the human settlers' controls.
    public mutating func tickFloor(_ dt: Double, inputs: [Int: FloorInput] = [:]) {
        guard let stage = floor?.stage else { return }
        switch stage {
        case .declare:
            floor!.timer -= dt
            if floor!.timer <= 0 || floor!.ready.allSatisfy({ $0 }) { startTrading() }
        case .trading:
            tickTrading(dt, inputs: inputs)
        case .closed:
            floor!.timer -= dt
            if floor!.timer <= 0 { leaveFloor() }
        }
    }

    private mutating func startTrading() {
        guard var f = floor, let resource = f.resource else { return }
        let buyers = f.roles.contains(.buy)
        let sellers = f.roles.contains(.sell)
        // Nobody to trade with? Move along instead of staring at a clock.
        guard sellers || (buyers && f.depotSells != nil) else {
            appendLog("No \(resource.displayName) for sale.")
            closeFloor()
            return
        }
        f.stage = .trading
        f.timerTotal = mode == .beginner ? 22 : 17
        f.timer = f.timerTotal
        f.sendToBenches()
        floor = f
        planFloor()
    }

    private mutating func closeFloor() {
        guard var f = floor else { return }
        if case .land(let plotID) = f.kind { f.winner = settleLand(f, plotID: plotID) }
        f.stage = .closed
        f.timer = 1.6
        f.timerTotal = 1.6
        floor = f
        if let resource = f.resource {
            appendLog("Market \(resource.displayName): \(f.tradeCount) trades, last price $\(marketPrices[resource] ?? 0).")
        }
    }

    private mutating func leaveFloor() {
        guard let kind = floor?.kind else { return }
        floor = nil
        switch kind {
        case .land: beginNextLandLot()
        case .goods: beginNextMarket()
        }
    }

    // MARK: - Trading

    private mutating func tickTrading(_ dt: Double, inputs: [Int: FloorInput]) {
        guard var f = floor else { return }
        if let resource = f.resource { f.done = players.map { isDone($0.id, f, resource) } }
        updatePrivateDeal(&f, inputs: inputs)

        var moved = false
        // Worst-placed settler moves first, so the leader never gets the edge.
        for pid in ranking().reversed() where f.roles[pid] != .out {
            if !f.partners.isEmpty && !f.partners.contains(pid) { continue }
            let move = players[pid].isAI ? AIBrain.floorMove(self, floor: &f, playerID: pid, dt: dt)
                                         : max(-1, min(1, inputs[pid]?.move ?? 0))
            if walk(&f, playerID: pid, move: move, dt: dt) { moved = true }
        }
        floor = f
        let traded = f.resource.map { runTrades(dt, resource: $0) } ?? false
        f = floor!

        // Nobody can stand on a bid they can no longer pay.
        for pid in players.map(\.id) where f.roles[pid] == .buy && f.price[pid] > Double(players[pid].money) {
            f.price[pid] = max(f.buyerBench, Double(players[pid].money))
        }

        f.sinceTrade = traded ? 0 : f.sinceTrade + dt
        f.idle = (moved || traded) ? 0 : f.idle + dt
        // The clock crawls while goods are moving and hurries when nobody does.
        let rate: Double
        if case .land = f.kind {
            rate = f.idle > 2.5 && f.timer > TradingFloor.lastCall ? 2.5 : 1
            // No sniping: a new highest bid at the last moment can be answered.
            if let leader = f.bestBuyer(), f.price[leader] >= (f.topBid ?? f.low - 1) + 1 {
                f.topBid = f.price[leader]
                if f.timer < TradingFloor.lastCall {
                    f.timer = TradingFloor.lastCall
                    f.overtime = (f.overtime ?? 0) + 1
                }
            }
        }
        else if f.sinceTrade < 0.8 { rate = 0.3 }
        else { rate = f.idle > 1.5 ? 4 : 1 }
        f.timer -= dt * rate
        floor = f
        if f.timer <= 0 { closeFloor() }
    }

    /// Out of goods, down to what they need themselves, or fully stocked.
    private func isDone(_ pid: Int, _ f: TradingFloor, _ resource: Resource) -> Bool {
        let amount = players[pid].amount(resource)
        switch f.roles[pid] {
        case .sell: return amount <= 0 || f.guarding[pid] || f.plans[pid].map { amount <= $0.target } == true
        case .buy: return f.plans[pid].map { amount >= $0.target } == true
        case .out: return true
        }
    }

    /// Two humans, one buying and one selling, both holding Fire: everyone
    /// else is locked out until one of them lets go.
    private func updatePrivateDeal(_ f: inout TradingFloor, inputs: [Int: FloorInput]) {
        guard f.resource != nil else { return }
        let holding = players.map(\.id).filter { !players[$0].isAI && inputs[$0]?.fire == true }
        let buyer = holding.first { f.roles[$0] == .buy }
        let seller = holding.first { f.roles[$0] == .sell }
        if let buyer, let seller { f.partners = [buyer, seller] } else { f.partners = [] }
    }

    /// Moves one settler along the ladder; returns true if they actually moved.
    private func walk(_ f: inout TradingFloor, playerID pid: Int, move: Double, dt: Double) -> Bool {
        // Letting go and pressing on again unlocks the stock you need yourself.
        if f.guarding[pid] && move >= 0 { f.released[pid] = true }
        if f.guarding[pid] && move < 0 && f.released[pid] { f.guarding[pid] = false }
        guard move != 0 else { return false }

        let before = f.price[pid]
        let step = f.span / 3.0 * move * dt
        let others = f.partners.isEmpty ? nil : f.partners
        var target = before + step

        switch f.roles[pid] {
        case .buy:
            var ceiling = Double(players[pid].money)
            if let seller = f.bestSeller(among: others) { ceiling = min(ceiling, f.price[seller]) }
            if let shop = f.depotSells, f.partners.isEmpty { ceiling = min(ceiling, Double(shop)) }
            target = min(target, max(ceiling, f.buyerBench))
            target = max(target, f.buyerBench)
            if target > f.high {
                // Out of ladder and nobody sells: the whole ladder moves up.
                let shift = target - f.high
                f.low += shift
                f.high += shift
                for other in f.roles.indices where other != pid {
                    if f.roles[other] == .buy { f.price[other] = max(f.price[other], f.buyerBench) }
                    if f.roles[other] == .sell && f.price[other] > f.high - shift { f.price[other] += shift }
                }
            }
        case .sell:
            var bottom = f.depotBuys.map(Double.init) ?? f.low
            if let buyer = f.bestBuyer(among: others) { bottom = max(bottom, f.price[buyer]) }
            target = max(target, min(bottom, f.sellerBench))
            target = min(target, f.sellerBench)
            if target < f.low {
                // The ladder had moved up; walking down brings it back.
                let shift = f.low - target
                let oldHigh = f.high, oldLow = f.low
                f.low -= shift
                f.high -= shift
                for other in f.roles.indices where other != pid {
                    if f.roles[other] == .sell && f.price[other] > oldHigh { f.price[other] = f.sellerBench }
                    if f.roles[other] == .buy && f.price[other] < oldLow { f.price[other] = f.buyerBench }
                }
            }
        case .out:
            return false
        }

        f.price[pid] = target
        if abs(target - before) > 0.0001 {
            f.arrivals += 1
            f.arrival[pid] = f.arrivals
            return true
        }
        return false
    }

    /// Everyone standing face to face trades on their own quickening beat.
    private mutating func runTrades(_ dt: Double, resource: Resource) -> Bool {
        guard let f = floor else { return false }
        let others = f.partners.isEmpty ? nil : f.partners
        var pairs: [(clock: Int, buyer: Int?, seller: Int?, price: Int)] = []

        let buyer = f.bestBuyer(among: others)
        let seller = f.bestSeller(among: others)
        if let buyer, let seller, f.price[buyer] >= f.price[seller] - 0.01 {
            pairs.append((buyer, buyer, seller, Int(f.price[seller].rounded())))
        }
        if f.partners.isEmpty {
            if let shop = f.depotSells {
                for pid in players.map(\.id) where f.roles[pid] == .buy && f.price[pid] >= Double(shop) - 0.01
                    && !pairs.contains(where: { $0.buyer == pid }) {
                    pairs.append((pid, pid, nil, shop))
                }
            }
            if let shop = f.depotBuys {
                for pid in players.map(\.id) where f.roles[pid] == .sell && f.price[pid] <= Double(shop) + 0.01
                    && !pairs.contains(where: { $0.seller == pid }) {
                    pairs.append((pid, nil, pid, shop))
                }
            }
        }

        var traded = false
        let trading = Set(pairs.map(\.clock))
        for pid in players.map(\.id) where !trading.contains(pid) {
            floor!.tradeClock[pid] = 0
            floor!.streak[pid] = 0
        }
        for pair in pairs {
            guard canTrade(buyer: pair.buyer, seller: pair.seller, resource: resource, price: pair.price) else { continue }
            floor!.tradeClock[pair.clock] += dt
            let beat = max(0.14, 0.5 * pow(0.88, Double(floor!.streak[pair.clock])))
            guard floor!.tradeClock[pair.clock] >= beat else { traded = true; continue }
            floor!.tradeClock[pair.clock] = 0
            transfer(resource, buyer: pair.buyer, seller: pair.seller, price: pair.price, clock: pair.clock)
            traded = true
        }
        return traded
    }

    private mutating func canTrade(buyer: Int?, seller: Int?, resource: Resource, price: Int) -> Bool {
        if let buyer {
            guard players[buyer].money >= price else { return false }
            if let plan = floor!.plans[buyer], players[buyer].amount(resource) >= plan.target { return false }
        }
        if let seller {
            let amount = players[seller].amount(resource)
            guard amount > 0, !floor!.guarding[seller] else { return false }
            if let plan = floor!.plans[seller], amount <= plan.target { return false }
            // Humans get one warning before selling what they need themselves.
            if !players[seller].isAI && amount <= floor!.need[seller] && !floor!.released[seller] {
                floor!.guarding[seller] = true
                return false
            }
        } else if (depotStock[resource] ?? 0) <= 0 {
            return false
        }
        return true
    }

    private mutating func transfer(_ resource: Resource, buyer: Int?, seller: Int?, price: Int, clock: Int) {
        if let buyer {
            players[buyer].stock[resource, default: 0] += 1
            players[buyer].money -= price
        } else {
            // Lumite leaves with the export ship; everything else is restocked.
            if resource != .lumite { depotStock[resource, default: 0] += 1 }
        }
        if let seller {
            players[seller].stock[resource, default: 0] -= 1
            players[seller].money += price
            players[seller].tally.unitsSold += 1
            if buyer != nil { players[seller].tally.unitsSoldToSettlers += 1 }
            players[seller].tally.bestSale = max(players[seller].tally.bestSale, price)
        } else {
            depotStock[resource, default: 0] -= 1
            if (depotStock[resource] ?? 0) == 0 { floor!.depotSells = nil }
        }
        marketPrices[resource] = price
        floor!.tradeCount += 1
        floor!.streak[clock] += 1
        floor!.lastTrade = .init(serial: floor!.tradeCount, buyer: buyer, seller: seller,
                                 price: price, streak: floor!.streak[clock])
    }

    // MARK: - Land

    private mutating func settleLand(_ f: TradingFloor, plotID: Int) -> Int? {
        guard let winner = f.bestBuyer() else {
            appendLog("Plot \(plotID) goes unsold.")
            landPrice = max(70, landPrice * 9 / 10)
            return nil
        }
        let price = min(players[winner].money, Int(f.price[winner].rounded()))
        players[winner].money -= price
        // A plot listed at the Deed Office earns its seller the winning bid.
        if let seller = plots[plotID].owner {
            players[seller].money += price
            appendLog("\(players[seller].name) receives $\(price) for plot \(plotID).")
        }
        plots[plotID].owner = winner
        players[winner].tally.auctionsWon += 1
        // Follows the last sale, but never forgets what land is worth.
        landPrice = (landPrice + price + Rules.landAnchorPrice) / 3
        appendLog("Plot \(plotID) sold to \(players[winner].name) for $\(price).")
        return winner
    }

    // MARK: - Plans

    private mutating func planFloor() {
        for p in players where p.isAI {
            floor!.plans[p.id] = AIBrain.floorPlan(&self, playerID: p.id)
        }
    }
}

extension TradingFloor {
    mutating func sendToBenches() {
        for pid in roles.indices {
            switch roles[pid] {
            case .buy: price[pid] = buyerBench
            case .sell: price[pid] = sellerBench
            case .out: price[pid] = (low + high) / 2
            }
        }
    }
}
