import AppKit

enum Action: Hashable { case up, down, left, right, fire, second }

/// Up to four people on one keyboard.
///
/// | Player | Move                    | Fire          | Second  |
/// |--------|-------------------------|---------------|---------|
/// | 1      | W A S D (solo: arrows)  | Space (Return)| E       |
/// | 2      | arrows                  | Return        | . or -  |
/// | 3      | T F G H                 | Y             | U       |
/// | 4      | I J K L                 | O             | P       |
struct Controls {
    private static let one: [UInt16: Action] = [13: .up, 1: .down, 0: .left, 2: .right, 49: .fire, 14: .second]
    private static let arrows: [UInt16: Action] = [126: .up, 125: .down, 123: .left, 124: .right, 36: .fire, 76: .fire, 47: .second, 27: .second]
    private static let three: [UInt16: Action] = [17: .up, 5: .down, 3: .left, 4: .right, 16: .fire, 32: .second]
    private static let four: [UInt16: Action] = [34: .up, 40: .down, 38: .left, 37: .right, 31: .fire, 35: .second]

    /// Which settler a key belongs to, for this number of people.
    static func lookup(_ code: UInt16, humans: Int) -> (player: Int, action: Action)? {
        if let a = one[code] { return (0, a) }
        if let a = arrows[code] { return (humans > 1 ? 1 : 0, a) }
        if humans > 2, let a = three[code] { return (2, a) }
        if humans > 3, let a = four[code] { return (3, a) }
        return nil
    }

    static func fireKey(_ player: Int) -> String { ["SPACE", "RETURN", "Y", "O"][player % 4] }
    static func secondKey(_ player: Int) -> String { ["E", ".", "U", "P"][player % 4] }
    static func moveKeys(_ player: Int, humans: Int) -> String {
        player == 0 ? (humans == 1 ? "ARROWS or WASD" : "W A S D") : ["", "ARROWS", "T F G H", "I J K L"][player % 4]
    }
    static func sideKeys(_ player: Int, humans: Int) -> (String, String) {
        player == 0 ? (humans == 1 ? ("←", "→") : ("A", "D")) : [("", ""), ("←", "→"), ("F", "H"), ("J", "L")][player % 4]
    }

    private var held: [Int: Set<UInt16>] = [:]
    private var actions: [UInt16: (Int, Action)] = [:]

    /// Returns the action on a fresh press; nil for repeats and other keys.
    mutating func down(_ code: UInt16, humans: Int) -> (player: Int, action: Action)? {
        guard actions[code] == nil, let hit = Self.lookup(code, humans: humans) else { return nil }
        actions[code] = (hit.player, hit.action)
        return hit
    }
    mutating func up(_ code: UInt16) { actions[code] = nil }
    mutating func release() { actions = [:] }

    func isHeld(_ player: Int, _ action: Action) -> Bool { actions.values.contains { $0 == (player, action) } }
    func direction(_ player: Int) -> SIMD2<Float> {
        SIMD2((isHeld(player, .right) ? 1 : 0) - (isHeld(player, .left) ? 1 : 0), (isHeld(player, .down) ? 1 : 0) - (isHeld(player, .up) ? 1 : 0))
    }
    /// Along the price ladder: right or up is dearer.
    func ladder(_ player: Int) -> Double {
        let d = direction(player)
        return Double(max(-1, min(1, d.x - d.y)))
    }
}
