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
            "You came. You actually came. I'm PIP. I've been alone here for forty years. I have named most of the rocks.",
            "The terms are simple: claim land, put a hauler on it, sell what it makes. In twelve months the ship comes back to see what you have built.",
            "At night the ground hums. The manual says that is normal. I wrote the manual.",
        ]),
        Chapter(title: "Neighbours", mood: .day, lines: [
            "Everybody survived the first month. That is already better than the brochure.",
            "Keep an eye on your rivals. If they run out of Grain, you can name your price. The Charter calls that community.",
        ]),
        Chapter(title: "Something in the Hills", mood: .golden, lines: [
            "There is something in the hills. Broad, horned, and it takes spare parts. I call it the Umber.",
            "Catch it and I'll pay you out of the Charter's petty cash. I only want to ask it a few questions.",
        ]),
        Chapter(title: "The Hum", mood: .dusk, lines: [
            "The humming is louder. I recorded it and played it back at double speed.",
            "It's a melody. Rocks don't do melodies. I would know, I have asked them.",
        ]),
        Chapter(title: "A Letter from Head Office", mood: .day, lines: [
            "Mail from the Charter: \"Colony Velia is to show a profit or be switched off. Warm regards.\"",
            "They can't switch off a planet. Can they? Let us make a great deal of money, to be safe.",
        ]),
        Chapter(title: "The Garden Nobody Planted", mood: .golden, lines: [
            "Flowers came up around your haulers last night. In straight rows. Nobody planted them.",
            "The Umber was watching from the ridge. It stayed until sunrise.",
        ]),
        Chapter(title: "The Long Night", mood: .aurora, lines: [
            "Velia has moved into the shadow of her sister planet. It will be dark for a while. Do look up.",
            "The hum has changed. It's slower now. Like someone who is nearly awake.",
        ]),
        Chapter(title: "What the Drill Found", mood: .day, lines: [
            "The mining haulers hit something smooth, thirty metres down. It's warm. It has a pulse.",
            "I haven't told the Charter. Let's keep this between you, me and the rocks.",
        ]),
        Chapter(title: "The Keeper", mood: .dusk, lines: [
            "I finally understand the Umber. It isn't a thief. It's a guardian.",
            "It takes our machines to keep somebody warm. Somebody very, very large.",
        ]),
        Chapter(title: "An Offer", mood: .golden, lines: [
            "The Charter has heard about the pulse. They want to sell Velia to a mining fleet.",
            "Unless the colony is worth more alive. So build, trade, and make us priceless.",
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

    // MARK: - Films between the rounds

    public enum Scene: String, CaseIterable, Sendable { case parade, theft, song, garden, pulse, keeper, answer }

    private static let scenes: [Int: Scene] = [1: .parade, 2: .theft, 3: .song, 5: .garden, 7: .pulse, 8: .keeper, 10: .answer]

    /// The film before the chapter of this round, if there is one.
    public static func scene(round: Int, mode: GameMode) -> Scene? {
        scenes[mode == .beginner ? shortArc[min(max(0, round - 1), shortArc.count - 1)] : round - 1]
    }

    public static func captions(_ scene: Scene) -> [String] {
        switch scene {
        case .parade: ["The haulers have organised a parade. Nobody asked them to.", "The one at the back is new."]
        case .theft: ["Every night, a few spare parts go missing.", "Whoever it is wipes its feet first.", "It took one drill. It could have taken twelve."]
        case .song: ["After dark, the ground hums.", "Somebody starts to hum along. Then everybody does."]
        case .garden: ["At sunrise there are flowers. In straight rows.", "Nobody planted them. Somebody came to see if you like them."]
        case .pulse: ["Thirty metres down, a drill stops.", "Whatever it found is warm. And it has a heartbeat."]
        case .keeper: ["PIP goes into the hills, with a lamp and a list of questions.", "The Umber has only one answer. It points down."]
        case .answer: ["The last night before the harvest. The whole town is humming.", "And for the first time, Velia hums back."]
        }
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
              text: "As you climb, the hills stretch and two moon-sized eyes open. Velia watches you go, and the mining fleet leaves very quickly. The lights of Haven stay on. You can always come home.",
              stars: 5),
        .init(minimum: 48_000, title: "Priceless",
              text: "The accountants count the colony three times and give up. Velia is struck from the sales list for good. You can hear her humming all the way to orbit.",
              stars: 4),
        .init(minimum: 37_000, title: "Good Neighbours",
              text: "The mining fleet turns around: too much paperwork. You fly home with a good name and a fair share, and PIP gets a medal and a window seat.",
              stars: 3),
        .init(minimum: 25_000, title: "One More Year",
              text: "The Charter isn't impressed, but it isn't angry either. There is a seat for you on next year's ship. Below the mountains, someone large turns over and sleeps on.",
              stars: 2),
        .init(minimum: 0, title: "Please Hold",
              text: "The Charter puts your claim on hold, and plays the music to prove it, all the way home. PIP has already started naming the seat cushions.",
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
