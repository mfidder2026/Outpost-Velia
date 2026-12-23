import Foundation

/// One line in the hall of fame.
public struct HighScore: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var race: Race
    public var score: Int
    public var mode: GameMode
    /// Where the player finished among the four settlers, 1...4.
    public var place: Int
    public var date: Date

    public init(name: String, race: Race, score: Int, mode: GameMode, place: Int, date: Date = Date()) {
        id = UUID(); self.name = name; self.race = race; self.score = score; self.mode = mode; self.place = place; self.date = date
    }
}

/// The best results of the people at this Mac. Every kind of game has its own
/// list: twelve rounds bring in a lot more than six.
public struct HighScores: Codable, Sendable, Equatable {
    public static let length = 8, longestName = 14
    public private(set) var entries: [HighScore] = []
    public init() {}

    /// Best first; the older one on ties.
    public func top(_ mode: GameMode) -> [HighScore] {
        entries.filter { $0.mode == mode }.sorted { $0.score != $1.score ? $0.score > $1.score : $0.date < $1.date }
    }
    public func rank(of id: UUID) -> Int? {
        guard let mode = entries.first(where: { $0.id == id })?.mode else { return nil }
        return top(mode).firstIndex { $0.id == id }.map { $0 + 1 }
    }
    /// Puts a result on the list; false when it is not good enough.
    @discardableResult
    public mutating func add(_ entry: HighScore) -> Bool {
        entries.append(entry)
        let keep = Set(top(entry.mode).prefix(Self.length).map(\.id))
        entries.removeAll { $0.mode == entry.mode && !keep.contains($0.id) }
        return keep.contains(entry.id)
    }
    public mutating func rename(_ id: UUID, to name: String) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.longestName))
        if !clean.isEmpty { entries[i].name = clean }
    }

    public func save(to url: URL) throws { try JSONEncoder().encode(self).write(to: url, options: .atomic) }

    /// An unreadable list is set aside, never overwritten.
    public static func load(from url: URL) -> HighScores {
        guard let data = try? Data(contentsOf: url) else { return HighScores() }
        if let list = try? JSONDecoder().decode(HighScores.self, from: data) { return list }
        try? FileManager.default.moveItem(at: url, to: url.deletingLastPathComponent().appendingPathComponent("highscores-\(Int(Date().timeIntervalSince1970)).json"))
        return HighScores()
    }
}
