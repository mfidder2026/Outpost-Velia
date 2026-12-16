import AppKit

/// Hotseat key mapping: up to four players share one keyboard.
///
/// | Player | Move          | Fire/Confirm | Secondary        | Ask price −/+   |
/// |--------|---------------|--------------|------------------|-----------------|
/// | 1      | WASD (or ←↑↓→ when solo) | Space (or Return when solo) | E | Q / E |
/// | 2      | ← ↑ ↓ →       | Return       | .                | , / . |
/// | 3      | T F G H       | Y            | U                | —     |
/// | 4      | I J K L       | O            | P                | —     |
enum KeyAction: Equatable {
    case up, down, left, right
    case fire, secondary
    case askUp, askDown
}

struct KeyStroke: Equatable {
    let player: Int
    let action: KeyAction
}

enum KeyRouter {
    // NSEvent key codes.
    private static let w: UInt16 = 13, a: UInt16 = 0, s: UInt16 = 1, d: UInt16 = 2
    private static let q: UInt16 = 12, e: UInt16 = 14
    private static let space: UInt16 = 49
    private static let leftArrow: UInt16 = 123, rightArrow: UInt16 = 124
    private static let downArrow: UInt16 = 125, upArrow: UInt16 = 126
    private static let returnKey: UInt16 = 36, period: UInt16 = 47, comma: UInt16 = 43
    private static let t: UInt16 = 17, f: UInt16 = 3, g: UInt16 = 5, h: UInt16 = 4
    private static let y: UInt16 = 16, u: UInt16 = 22
    private static let i: UInt16 = 34, j: UInt16 = 38, k: UInt16 = 40, l: UInt16 = 37
    private static let o: UInt16 = 31, p: UInt16 = 35

    /// Map a key down event to a player action, given the number of humans.
    static func stroke(for event: NSEvent, humanCount: Int) -> KeyStroke? {
        let code = event.keyCode
        // Player 1 — WASD + Space + E/Q. Playing solo? Arrows & Return join in.
        if humanCount > 0 {
            switch code {
            case w: return KeyStroke(player: 0, action: .up)
            case s: return KeyStroke(player: 0, action: .down)
            case a: return KeyStroke(player: 0, action: .left)
            case d: return KeyStroke(player: 0, action: .right)
            case space: return KeyStroke(player: 0, action: .fire)
            case e: return KeyStroke(player: 0, action: .secondary)
            case q: return KeyStroke(player: 0, action: .askDown)
            default:
                if humanCount == 1 {
                    switch code {
                    case upArrow: return KeyStroke(player: 0, action: .up)
                    case downArrow: return KeyStroke(player: 0, action: .down)
                    case leftArrow: return KeyStroke(player: 0, action: .left)
                    case rightArrow: return KeyStroke(player: 0, action: .right)
                    case returnKey: return KeyStroke(player: 0, action: .fire)
                    default: break
                    }
                }
            }
        }
        // Player 2 — arrows + Return + . / ,
        if humanCount > 1 {
            switch code {
            case upArrow: return KeyStroke(player: 1, action: .up)
            case downArrow: return KeyStroke(player: 1, action: .down)
            case leftArrow: return KeyStroke(player: 1, action: .left)
            case rightArrow: return KeyStroke(player: 1, action: .right)
            case returnKey: return KeyStroke(player: 1, action: .fire)
            case period: return KeyStroke(player: 1, action: .secondary)
            case comma: return KeyStroke(player: 1, action: .askDown)
            default: break
            }
        }
        // Player 3 — TFGH + Y + U.
        if humanCount > 2 {
            switch code {
            case t: return KeyStroke(player: 2, action: .up)
            case g: return KeyStroke(player: 2, action: .down)
            case f: return KeyStroke(player: 2, action: .left)
            case h: return KeyStroke(player: 2, action: .right)
            case y: return KeyStroke(player: 2, action: .fire)
            case u: return KeyStroke(player: 2, action: .secondary)
            default: break
            }
        }
        // Player 4 — IJKL + O + P.
        if humanCount > 3 {
            switch code {
            case i: return KeyStroke(player: 3, action: .up)
            case k: return KeyStroke(player: 3, action: .down)
            case j: return KeyStroke(player: 3, action: .left)
            case l: return KeyStroke(player: 3, action: .right)
            case o: return KeyStroke(player: 3, action: .fire)
            case p: return KeyStroke(player: 3, action: .secondary)
            default: break
            }
        }
        return nil
    }
}