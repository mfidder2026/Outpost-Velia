import SwiftUI
import AppKit
import GameCore

/// Bridges the deterministic GameCore to the SwiftUI/SceneKit front-end:
/// runs the clock, routes hotseat keys, schedules AI turns and holds the
/// purely visual game state (town positions, sheets, toasts).
@MainActor
final class GameViewModel: ObservableObject {

    enum Screen: Equatable { case intro, menu, setup, game }

    // MARK: Published state

    @Published var screen: Screen = .intro
    @Published var state: GameState?
    @Published var toast: String?

    // Setup choices
    @Published var setupMode: GameMode = .standard
    @Published var humanCount: Int = 1
    @Published var humanRaces: [Race] = [.bumpkin, .sage, .tincan, .ooze]
    @Published var aiDifficulty: AIDifficulty = .normal

    // Build phase UI
    @Published var townFigure: [Int: CGPoint] = [:]
    @Published var selectedPlot: Int?
    @Published var buildSheet: BuildSheet?
    @Published var lastBuildTurn: Int?
    @Published var worldProximity: WorldProximity = .none
    @Published var pressedActions: Set<KeyAction> = []
    @Published var showHelp = false
    @Published var isMuted = false

    // Market phase UI
    @Published var roleCursor: [Int: MarketState.Role] = [:]
    @Published var collusion: CollusionOffer?
    private var lastFireAt: [Int: Double] = [:]

    // MARK: Types

    enum BuildSheet: Identifiable, Equatable {
        case corral, survey, deed, saloon
        var id: String {
            switch self {
            case .corral: "corral"
            case .survey: "survey"
            case .deed: "deed"
            case .saloon: "saloon"
            }
        }
        init?(buildingID: String) {
            switch buildingID {
            case "corral": self = .corral
            case "survey": self = .survey
            case "deed": self = .deed
            case "saloon": self = .saloon
            default: return nil
            }
        }
    }

    struct CollusionOffer: Identifiable, Equatable {
        let id = UUID()
        let seller: Int
        let buyer: Int
        var units: Int = 1
        var price: Int = 50
    }

    // MARK: Lifecycle

    private var timer: Timer?
    private var toastExpiry: Date?
    private var eventMonitor: Any?
    private var keyUpMonitor: Any?
    private var lastPhase: Phase?
    private var lastTradeCount = -1
    private var lastTradeResource: Resource?

    init() {
        let timer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, self.screen == .game, self.routeKey(event) else {
                    return event
                }
                return nil // consumed
            }
        }
        keyUpMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyUp) { [weak self] event in
            MainActor.assumeIsolated {
                guard let self, let s = self.state else { return event }
                let humans = s.players.filter { !$0.isAI }
                guard !humans.isEmpty,
                      let stroke = KeyRouter.stroke(for: event, humanCount: humans.count) else {
                    return event
                }
                switch stroke.action {
                case .up, .down, .left, .right:
                    self.pressedActions.remove(stroke.action)
                default:
                    break
                }
                return event
            }
        }
    }

    deinit {
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        if let keyUpMonitor { NSEvent.removeMonitor(keyUpMonitor) }
        timer?.invalidate()
    }

    // MARK: Game setup

    var humanIDs: [Int] {
        state.map { s in s.players.filter { !$0.isAI }.map(\.id) } ?? []
    }

    func startNewGame() {
        let races = Array(humanRaces.prefix(max(0, humanCount)))
        let seed = UInt64.random(in: 1...UInt64.max)
        state = GameState(mode: setupMode, humanRaces: races,
                          aiDifficulty: aiDifficulty, seed: seed)
        resetPhaseUI()
        screen = .game
        MusicEngine.play(.theme)
        showToast("Round 1 — claim your land!")
    }

    func resetPhaseUI() {
        townFigure = [:]
        selectedPlot = nil
        buildSheet = nil
        lastBuildTurn = nil
        roleCursor = [:]
        collusion = nil
        lastFireAt = [:]
        lastPhase = nil
        lastTradeCount = -1
        lastTradeResource = nil
        worldProximity = .none
        pressedActions = []
        showHelp = false
    }

    // MARK: Clock

    private func tick() {
        guard var s = state, screen == .game else { return }
        let dt = 0.05
        var changed = false

        switch s.phase {
        case .landClaim:
            s.tickLandClaim(dt)
            for pid in s.players.filter({ $0.isAI }).map(\.id) {
                if AIBrain.claimShouldPress(s, playerID: pid) {
                    _ = s.claimPlot(playerID: pid)
                }
            }
            changed = true

        case .landAuction:
            s.tickAuction(dt)
            for pid in s.players.filter({ $0.isAI }).map(\.id) {
                switch AIBrain.auctionDecision(s, playerID: pid) {
                case .bid: s.bid(playerID: pid)
                case .pass: s.passAuction(playerID: pid)
                case .wait: break
                }
            }
            changed = true

        case .build:
            changed = advanceBuild(&s, dt: dt)

        case .market:
            s.tickMarket(dt)
            changed = true

        case .harvest, .ledger, .gameOver:
            break // wait for the player
        }

        if changed { state = s }
        detectAudioCues(s)
        refreshPhaseUIIfNeeded()

        if let expiry = toastExpiry, Date() > expiry {
            toast = nil
            toastExpiry = nil
        }
    }

    /// Plays synthesized jingles on phase transitions and trades, and
    /// switches the background music per phase.
    private func detectAudioCues(_ s: GameState) {
        if s.phase != lastPhase {
            lastPhase = s.phase
            switch s.phase {
            case .landClaim, .landAuction, .build:
                MusicEngine.play(.theme)
            case .harvest:
                MusicEngine.play(.theme)
                if s.lastHarvest?.globalEvent != nil { SoundFX.play("alarm") }
                else { SoundFX.play("blip") }
            case .market:
                SoundFX.play("blip")
                MusicEngine.play(.market)
            case .ledger:
                SoundFX.play("chime")
                MusicEngine.play(.theme)
            case .gameOver:
                MusicEngine.stop()
                if s.ending?.collapsed == true { SoundFX.play("dirge") }
                else { SoundFX.play("fanfare") }
            default:
                break
            }
        }
        if s.phase == .market, let m = s.market {
            if lastTradeResource != m.resource {
                lastTradeResource = m.resource
                lastTradeCount = m.tradesThisAuction
            } else if m.tradesThisAuction > lastTradeCount {
                lastTradeCount = m.tradesThisAuction
                SoundFX.play("chime")
            }
        } else {
            lastTradeResource = nil
            lastTradeCount = -1
        }
    }

    /// Runs AI build turns instantly and advances the human clock.
    private func advanceBuild(_ s: inout GameState, dt: Double) -> Bool {
        var iterations = 0
        while s.phase == .build && iterations < 10 {
            iterations += 1
            if s.build?.turn == nil {
                s.continueBuild()
                continue
            }
            if let pid = s.build?.turn?.playerID, s.players[pid].isAI {
                AIBrain.runBuildTurn(&s)
                if s.build?.turn != nil { s.endBuildTurn() }
                s.continueBuild()
                continue
            }
            break // human turn
        }
        // Human turn: let the clock run.
        if s.phase == .build, let turn = s.build?.turn, !s.players[turn.playerID].isAI {
            s.tickBuild(dt)
        }
        return true
    }

    private func refreshPhaseUIIfNeeded() {
        guard let s = state else { return }
        switch s.phase {
        case .build:
            if let pid = s.build?.turn?.playerID, pid != lastBuildTurn {
                lastBuildTurn = pid
                selectedPlot = nil
                buildSheet = nil
                pressedActions = []
                worldProximity = .none
                townFigure[pid] = TownLayout.startCell(for: pid)
            }
        case .market:
            if let m = s.market {
                if m.stage == .roleChoice {
                    for pid in humanIDs where roleCursor[pid] == nil {
                        roleCursor[pid] = .skip
                    }
                }
            }
        default:
            break
        }
    }

    // MARK: Input routing

    private func routeKey(_ event: NSEvent) -> Bool {
        // Global keys: Esc closes overlays, M toggles music.
        if event.keyCode == 53 { // Esc
            if buildSheet != nil { buildSheet = nil; return true }
            if collusion != nil { collusion = nil; return true }
            if showHelp { showHelp = false; return true }
        }
        if event.keyCode == 46 { // M
            isMuted.toggle()
            MusicEngine.setMuted(isMuted)
            showToast(isMuted ? "Music off" : "Music on")
            return true
        }

        guard let s = state else { return false }
        let humans = s.players.filter { !$0.isAI }
        guard !humans.isEmpty else { return false }
        guard let stroke = KeyRouter.stroke(for: event, humanCount: humans.count) else {
            return false
        }
        let pid = stroke.player
        guard pid < humans.count else { return false }
        let playerID = humans[pid].id

        switch s.phase {
        case .landClaim:
            if stroke.action == .fire {
                var mutable = s
                if mutable.claimPlot(playerID: playerID) {
                    state = mutable
                    SoundFX.play("thud")
                    showToast("Player \(playerID + 1) claims a plot!")
                } else {
                    showToast("Nothing to claim right now…")
                }
            }
        case .landAuction:
            var mutable = s
            if stroke.action == .fire {
                mutable.bid(playerID: playerID)
                SoundFX.play("blip")
            }
            if stroke.action == .secondary { mutable.passAuction(playerID: playerID) }
            state = mutable
        case .build:
            handleBuildKey(strokePlayer: pid, playerID: playerID, action: stroke.action)
        case .market:
            handleMarketKey(playerID: playerID, action: stroke.action)
        default:
            break
        }
        return true
    }

    private func handleBuildKey(strokePlayer: Int, playerID: Int, action: KeyAction) {
        guard let s = state, s.build?.turn?.playerID == playerID else { return }
        switch action {
        case .fire:
            if buildSheet != nil { return } // sheets close with Esc or their button
            interact()
        case .secondary:
            cycleSelectedPlot(playerID: playerID)
        case .up, .down, .left, .right:
            // Continuous 3D walking — only the player whose turn it is moves.
            let humans = s.players.filter { !$0.isAI }
            guard let index = humans.firstIndex(where: { $0.id == playerID }),
                  strokePlayer == index else { return }
            pressedActions.insert(action)
        case .askUp, .askDown:
            break
        }
    }

    /// Space/Fire in the 3D build world: enter buildings, install critters,
    /// catch the Grummle — whatever the avatar is standing next to.
    func interact() {
        guard let s = state, let turn = s.build?.turn,
              !s.players[turn.playerID].isAI else { return }
        let pid = turn.playerID
        switch worldProximity {
        case .none:
            interactWithSelectedPlot(playerID: pid)
        case .building(let id):
            if let sheet = BuildSheet(buildingID: id) {
                buildSheet = sheet
                SoundFX.play("blip")
            }
        case .plot(let plotID, _):
            selectedPlot = plotID
            interactWithSelectedPlot(playerID: pid)
        case .grummle(let plotID):
            selectedPlot = plotID
            interactWithSelectedPlot(playerID: pid)
        }
    }

    func closeSheet() { buildSheet = nil }

    func moveTownFigure(playerID: Int, action: KeyAction) {
        var cell = townFigure[playerID] ?? TownLayout.startCell(for: playerID)
        let maxY = CGFloat(TownLayout.rows - 1)
        let maxX = CGFloat(TownLayout.columns - 1)
        switch action {
        case .up: cell.y = min(maxY, cell.y + 1)
        case .down: cell.y = max(0, cell.y - 1)
        case .left: cell.x = max(0, cell.x - 1)
        case .right: cell.x = min(maxX, cell.x + 1)
        default: break
        }
        townFigure[playerID] = cell
    }

    func cycleSelectedPlot(playerID: Int) {
        guard let s = state else { return }
        let mine = s.plotsOf(playerID).map(\.id)
        guard !mine.isEmpty else { selectedPlot = nil; return }
        if let current = selectedPlot, let index = mine.firstIndex(of: current) {
            selectedPlot = mine[(index + 1) % mine.count]
        } else {
            selectedPlot = mine[0]
        }
    }

    func selectPlot(_ plotID: Int) { selectedPlot = plotID }

    func interactWithSelectedPlot(playerID: Int) {
        guard var s = state, let plotID = selectedPlot else { return }
        var did = false
        if s.build?.turn?.pendingHauler != nil, s.plots[plotID].hauler == nil {
            did = s.installHauler(playerID: playerID, plotID: plotID)
            if did { showToast("Hauler installed!") }
        } else if s.build?.grummlePlot == plotID {
            did = s.catchGrummle(playerID: playerID)
            if did {
                SoundFX.play("coin")
                showToast("Grummle caught! +$\(Rules.grummleBounty(round: s.round))")
            }
        }
        if did { state = s } else { showToast("Nothing to do on that plot.") }
    }

    // Build sheet actions (also callable from mouse).

    func buyHauler(_ type: Resource) {
        guard var s = state, let pid = s.build?.turn?.playerID else { return }
        if s.buyHauler(playerID: pid, type: type) {
            state = s
            SoundFX.play("blip")
            buildSheet = nil
            showToast("Hauler bought — drag it to one of your plots!")
        } else {
            showToast("Can't afford that right now.")
        }
    }

    func surveyPlot(_ plotID: Int) {
        guard var s = state, let pid = s.build?.turn?.playerID else { return }
        if s.survey(playerID: pid, plotID: plotID) {
            state = s
            let quality = s.plots[plotID].lumiteQuality
            showToast("Survey result: lumite \(["none", "low", "medium", "HIGH"][min(3, quality)]).")
        }
        buildSheet = nil
    }

    func markPlotForSale(_ plotID: Int) {
        guard var s = state, let pid = s.build?.turn?.playerID else { return }
        if s.markForSale(playerID: pid, plotID: plotID) {
            state = s
            showToast("Plot listed at the Deed Office — auctioned after next land grant.")
        }
        buildSheet = nil
    }

    func enterSaloon() {
        guard var s = state, let pid = s.build?.turn?.playerID else { return }
        if s.enterSaloon(playerID: pid) {
            state = s
            SoundFX.play("coin")
        }
        buildSheet = nil
    }

    func pickupSelectedHauler() {
        guard var s = state, let pid = s.build?.turn?.playerID, let plotID = selectedPlot else { return }
        if s.pickupHauler(playerID: pid, plotID: plotID) {
            state = s
            showToast("Hauler picked up — install it elsewhere or sell it.")
        } else {
            showToast("Can't pick that up.")
        }
    }

    func sellSelectedHauler() {
        guard var s = state, let pid = s.build?.turn?.playerID, let plotID = selectedPlot else { return }
        if s.sellHauler(playerID: pid, plotID: plotID) {
            state = s
            showToast("Hauler sold back to town for $50.")
        }
    }

    private func handleMarketKey(playerID: Int, action: KeyAction) {
        guard var s = state, let m = s.market else { return }
        switch m.stage {
        case .roleChoice:
            switch action {
            case .up:
                roleCursor[playerID] = nextRole(roleCursor[playerID] ?? .skip, forward: true)
            case .down:
                roleCursor[playerID] = nextRole(roleCursor[playerID] ?? .skip, forward: false)
            case .fire:
                let role = roleCursor[playerID] ?? .skip
                s.chooseRole(playerID: playerID, role: role)
                if role == .sell { s.setAsk(playerID: playerID, price: m.currentPrice) }
            default:
                break
            }
        case .running:
            let step = 0.055
            switch action {
            case .up: s.moveFigure(playerID: playerID, dx: 0, dy: step)
            case .down: s.moveFigure(playerID: playerID, dx: 0, dy: -step)
            case .left: s.moveFigure(playerID: playerID, dx: -step, dy: 0)
            case .right: s.moveFigure(playerID: playerID, dx: step, dy: 0)
            case .secondary, .askUp:
                if m.roles[playerID] == .sell {
                    let ask = (m.asks[playerID] ?? m.currentPrice) + 5
                    s.setAsk(playerID: playerID, price: ask)
                }
            case .askDown:
                if m.roles[playerID] == .sell {
                    let ask = (m.asks[playerID] ?? m.currentPrice) - 5
                    s.setAsk(playerID: playerID, price: max(1, ask))
                }
            case .fire:
                detectCollusion(playerID: playerID)
            }
        case .done:
            break
        }
        state = s
    }

    private func nextRole(_ role: MarketState.Role, forward: Bool) -> MarketState.Role {
        let all: [MarketState.Role] = [.buy, .sell, .skip]
        guard let index = all.firstIndex(of: role) else { return .buy }
        let next = forward ? (index + 1) % all.count : (index + all.count - 1) % all.count
        return all[next]
    }

    func chooseRoleFor(_ playerID: Int, _ role: MarketState.Role) {
        guard var s = state, s.market?.stage == .roleChoice else { return }
        s.chooseRole(playerID: playerID, role: role)
        if role == .sell { s.setAsk(playerID: playerID, price: s.market?.currentPrice ?? 50) }
        roleCursor[playerID] = role
        state = s
    }

    /// Two human settlers touching + both firing within 0.6s = private deal.
    private func detectCollusion(playerID: Int) {
        guard let s = state, let m = s.market, m.stage == .running else { return }
        let now = Date().timeIntervalSinceReferenceDate
        lastFireAt[playerID] = now
        for other in humanIDs where other != playerID {
            guard let last = lastFireAt[other], abs(last - now) < 0.6,
                  let a = m.figures[playerID], let b = m.figures[other] else { continue }
            let dx = a.x - b.x, dy = a.y - b.y
            if (dx * dx + dy * dy) < 0.12 * 0.12 {
                // Decide seller/buyer by roles.
                let seller = m.roles[playerID] == .sell ? playerID : other
                let buyer = seller == playerID ? other : playerID
                if m.roles[seller] == .sell || m.roles[buyer] == .buy {
                    collusion = CollusionOffer(seller: seller, buyer: buyer,
                                                price: m.currentPrice)
                    lastFireAt = [:]
                    return
                }
            }
        }
    }

    func confirmCollusion() {
        guard var s = state, let offer = collusion else { return }
        if s.privateDeal(sellerID: offer.seller, buyerID: offer.buyer,
                         resource: s.market?.resource ?? .grain,
                         units: offer.units, pricePerUnit: offer.price) {
            showToast("Private deal signed! 🤝")
        } else {
            showToast("Deal fell through.")
        }
        collusion = nil
    }

    func cancelCollusion() { collusion = nil }

    func adjustCollusion(units: Int, price: Int) {
        guard var offer = collusion else { return }
        offer.units = max(1, units)
        offer.price = max(1, price)
        collusion = offer
    }

    // MARK: Phase advances (buttons)

    func continueFromHarvest() {
        guard var s = state else { return }
        s.startMarketPhase()
        state = s
        resetPhaseUI()
    }

    func nextRound() {
        guard var s = state else { return }
        s.nextRound()
        state = s
        resetPhaseUI()
    }

    func backToMenu() {
        state = nil
        screen = .menu
        resetPhaseUI()
        MusicEngine.play(.theme)
    }

    // MARK: Save / load

    func saveGame() {
        guard let s = state else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "velia-round-\(s.round).json"
        panel.directoryURL = Self.savesDirectory()
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            try? s.save(to: url)
            MainActor.assumeIsolated { self.showToast("Game saved.") }
        }
    }

    func loadGame() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.directoryURL = Self.savesDirectory()
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            if let loaded = try? GameState.load(from: url) {
                MainActor.assumeIsolated {
                    self.state = loaded
                    self.resetPhaseUI()
                    self.screen = .game
                    self.showToast("Game loaded.")
                }
            }
        }
    }

    static func savesDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = base.appendingPathComponent("OutpostVelia/saves", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: Toast

    func showToast(_ message: String) {
        toast = message
        toastExpiry = Date().addingTimeInterval(2.5)
    }
}