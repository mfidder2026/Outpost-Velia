import Foundation

/// Deterministic generation of the Velia map: 44 plots in an 8x6 grid whose
/// central 2x2 cells form the town of Haven. Plot ids run 0...43 in a
/// boustrophedon (snake) sweep, which is also the land-claim cursor path.
public enum MapGen {
    public static let columns = 8
    public static let rows = 6
    public static let townRows = 2...3
    public static let townCols = 3...4

    // Terrain is laid out by grid cell (`row * columns + col`), not by plot
    // id: ids follow the snake sweep and skip the town.

    /// River cells: prime Grain land, no mining allowed.
    public static let riverCells: Set<Int> = [
        1 * columns + 6, 2 * columns + 6, 3 * columns + 6, 4 * columns + 6,
    ]

    /// Mountain cells: prime Ferrite land.
    public static let mountainCells: Set<Int> = [
        0, 1, columns + 0,                 // top-left cluster
        5 * columns + 0, 5 * columns + 1,  // bottom-left cluster
        4 * columns + 7, 5 * columns + 6, 5 * columns + 7, // bottom-right
    ]

    public static func isTown(row: Int, col: Int) -> Bool {
        townRows.contains(row) && townCols.contains(col)
    }

    /// All plot positions in snake order (id == index in this array).
    public static func plotPositions() -> [(row: Int, col: Int)] {
        var positions: [(Int, Int)] = []
        for row in 0..<rows {
            let cols = row.isMultiple(of: 2) ? Array(0..<columns) : Array((0..<columns).reversed())
            for col in cols where !isTown(row: row, col: col) {
                positions.append((row, col))
            }
        }
        return positions.map { ($0.0, $0.1) }
    }

    public static func generate(mode: GameMode, rng: inout RNG) -> [Plot] {
        let positions = plotPositions()
        var plots = positions.enumerated().map { index, position in
            let cell = position.row * columns + position.col
            let terrain: Terrain
            if riverCells.contains(cell) { terrain = .river }
            else if mountainCells.contains(cell) { terrain = .mountain }
            else { terrain = .plains }
            return Plot(id: index, row: position.0, col: position.1, terrain: terrain)
        }

        if mode.hasLumite {
            assignLumiteClusters(to: &plots, rng: &rng)
        }
        return plots
    }

    /// Tournament lumite: three "high" plots, ringed by "medium", then "low".
    /// River plots cannot be mined, so they never count as deposits.
    static func assignLumiteClusters(to plots: inout [Plot], rng: inout RNG) {
        let candidates = plots.filter { $0.terrain != .river }.map(\.id)
        let highs = Set(rng.shuffled(candidates).prefix(3))

        func neighbors(of id: Int) -> [Int] {
            let plot = plots[id]
            return plots.compactMap { other in
                let dr = abs(other.row - plot.row)
                let dc = abs(other.col - plot.col)
                return (dr + dc == 1 && other.terrain != .river) ? other.id : nil
            }
        }

        var medium: Set<Int> = []
        var low: Set<Int> = []
        for high in highs {
            for n in neighbors(of: high) where !highs.contains(n) {
                medium.insert(n)
                for nn in neighbors(of: n) where !highs.contains(nn) && !medium.contains(nn) {
                    low.insert(nn)
                }
            }
        }

        for id in plots.indices {
            if highs.contains(id) { plots[id].lumiteQuality = 3 }
            else if medium.contains(id) { plots[id].lumiteQuality = 2 }
            else if low.contains(id) { plots[id].lumiteQuality = 1 }
            else { plots[id].lumiteQuality = 0 }
        }
    }
}