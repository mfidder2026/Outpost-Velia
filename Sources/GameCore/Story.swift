import Foundation

/// The tale of Velia, told by PIP between rounds. All original text.
public enum Story {

    public enum Mood: String, Codable, Sendable { case dawn, day, golden, dusk, aurora }

    public struct Chapter: Sendable {
        public var title: String
        public var mood: Mood
        public var lines: [String]
    }

    /// Shown over the opening cinematic, one caption per shot.
    public static let prologue: [String] = [
        "The Charter Company owns four thousand planets. It has lost track of most of them.",
        "So when a survey drone on Velia kept sending the same message for forty years — \"PLEASE SEND SOMEBODY. ANYBODY.\" — nobody noticed.",
        "Until an intern opened the wrong drawer.",
        "Four settlers. One secondhand ship. Twelve months to turn an empty world into a living colony.",
        "Nobody told them that Velia was listening.",
    ]

    static let chapters: [Chapter] = [
        Chapter(title: "Forty Years of Small Talk", mood: .dawn, lines: [
            "You came! You actually came! I'm PIP. I've been alone here for forty years. I named all the rocks.",
            "The rules are simple: claim land, put a hauler on it, sell what it makes. In twelve months the ship comes back to see how we did.",
            "Oh, and at night the ground hums. I'm sure it's nothing.",
        ]),
        Chapter(title: "Neighbours", mood: .day, lines: [
            "Everybody survived the first month! That already beats the brochure.",
            "Keep an eye on your rivals. If they run out of Grain, you can name your price. That's called friendship.",
        ]),
        Chapter(title: "Something in the Hills", mood: .golden, lines: [
            "There's a creature in the mountains. Round, purple, very rude. I call it the Grummle.",
            "Catch it and I'll pay you out of the Charter's petty cash. I only want to give it a name tag.",
        ]),
        Chapter(title: "The Hum", mood: .dusk, lines: [
            "The humming is louder. I recorded it and played it back at double speed.",
            "It's a melody. Rocks don't normally do melodies. I would know, I asked all of them.",
        ]),
        Chapter(title: "A Letter from Head Office", mood: .day, lines: [
            "Mail from the Charter: \"Colony Velia is to show a profit or be switched off. Warm regards.\"",
            "They can't switch off a planet. Can they? Let's make a lot of money, just in case.",
        ]),
        Chapter(title: "The Garden Nobody Planted", mood: .golden, lines: [
            "Flowers came up around your haulers last night. In neat rows. Nobody planted them.",
            "The Grummle was watching from the ridge. I think it waved.",
        ]),
        Chapter(title: "The Long Night", mood: .aurora, lines: [
            "Velia has stepped into the shadow of her big sister planet. It will stay dark for a while, but look at that sky!",
            "The hum has changed. It's slower now. Like someone who is nearly awake.",
        ]),
        Chapter(title: "What the Drill Found", mood: .day, lines: [
            "The mining haulers hit something smooth, thirty metres down. It's warm. It has a pulse.",
            "I haven't told the Charter. Let's keep this between you, me and the rocks.",
        ]),
        Chapter(title: "The Keeper", mood: .dusk, lines: [
            "I finally understand the Grummle! It isn't a pest. It's a babysitter.",
            "It steals things to keep somebody warm. Somebody very, very large.",
        ]),
        Chapter(title: "An Offer", mood: .golden, lines: [
            "The Charter has heard about the pulse. They want to sell Velia to a mining fleet.",
            "Unless the colony is worth more alive. So: build, trade, thrive. Make us priceless.",
        ]),
        Chapter(title: "She Sings Back", mood: .aurora, lines: [
            "Last night the whole town hummed along. And Velia answered.",
            "One more month. Whatever you've been saving up for, now is the time.",
        ]),
        Chapter(title: "The Last Harvest", mood: .dawn, lines: [
            "The colony ship is in orbit and the mining fleet is right behind it.",
            "I was alone for forty years. These twelve months were better. Now go and make it count.",
        ]),
    ]

    /// The short game tells the same story in half the chapters.
    private static let shortArc = [0, 2, 3, 7, 8, 11]

    public static func chapter(round: Int, mode: GameMode) -> Chapter {
        let index = mode == .beginner ? shortArc[min(round - 1, shortArc.count - 1)]
                                      : min(round - 1, chapters.count - 1)
        var chapter = chapters[max(0, index)]
        if mode == .beginner {
            chapter.lines = chapter.lines.map {
                $0.replacingOccurrences(of: "twelve months", with: "six months")
            }
        }
        return chapter
    }

    // MARK: - Endings

    public struct Finale: Sendable {
        public var minimum: Int
        public var title: String
        public var text: String
        public var stars: Int
    }

    /// Best first. `minimum` is the colony score for a twelve-round game.
    public static let finales: [Finale] = [
        .init(minimum: 60_000, title: "The World That Woke Up",
              text: "As the fleet arrives, the hills stretch and two moon-sized eyes open. Velia yawns, sees a town full of lights on her shoulder, and smiles. The fleet leaves very quickly. You never have to pay rent again.",
              stars: 5),
        .init(minimum: 48_000, title: "Priceless",
              text: "The accountants count the colony three times and give up. Velia is struck from the sales list for good. That night the whole planet hums your town to sleep.",
              stars: 4),
        .init(minimum: 37_000, title: "Good Neighbours",
              text: "The fleet turns around: too much paperwork to move this many happy settlers. PIP gets a medal, and four hundred new neighbours to talk to.",
              stars: 3),
        .init(minimum: 25_000, title: "One More Year",
              text: "The Charter isn't impressed, but it isn't angry either. You get another year. Below the mountains, someone large turns over and sleeps on.",
              stars: 2),
        .init(minimum: 0, title: "Please Hold",
              text: "The Charter puts the colony on hold, and plays the music to prove it. PIP has already started naming the paperclips.",
              stars: 1),
    ]

    public static let collapse = Finale(
        minimum: 0, title: "The Lights Go Out",
        text: "No food, no power, no more colony. The settlers board the ship in silence. Behind them a small drone starts its message again: \"Please send somebody. Anybody.\"",
        stars: 0)

    public static func finale(colonyScore: Int, mode: GameMode, collapsed: Bool) -> Finale {
        if collapsed { return collapse }
        let scaled = mode == .beginner ? colonyScore * 18 / 10 : colonyScore
        return finales.first { scaled >= $0.minimum } ?? finales[finales.count - 1]
    }
}
