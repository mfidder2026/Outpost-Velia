import CoreGraphics

/// The town of Haven as a walkable 6x4 grid (y grows upward).
enum TownLayout {
    static let columns = 6
    static let rows = 4

    struct Building: Identifiable {
        let id: String
        let name: String
        let icon: String
        let cell: CGPoint
        let sheet: GameViewModel.BuildSheet
        let hint: String
    }

    static let buildings: [Building] = [
        .init(id: "corral", name: "Hauler Corral", icon: "🦾",
              cell: CGPoint(x: 1, y: 3), sheet: .corral,
              hint: "Buy & equip H.A.U.L.E.R.s"),
        .init(id: "survey", name: "Survey Office", icon: "🔭",
              cell: CGPoint(x: 4, y: 3), sheet: .survey,
              hint: "Probe plots for lumite"),
        .init(id: "deed", name: "Deed Office", icon: "📜",
              cell: CGPoint(x: 1, y: 0), sheet: .deed,
              hint: "List a plot for auction"),
        .init(id: "saloon", name: "Saloon", icon: "🍺",
              cell: CGPoint(x: 4, y: 0), sheet: .saloon,
              hint: "End your turn early, win money"),
    ]

    static func building(at cell: CGPoint) -> Building? {
        buildings.first { $0.cell == cell }
    }

    static func startCell(for player: Int) -> CGPoint {
        CGPoint(x: 2 + (player % 2), y: 2)
    }
}