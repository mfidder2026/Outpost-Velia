import AppKit
import GameCore

/// Procedural pixel-art textures — no external art assets anywhere in this
/// project. Every texture is generated at runtime as a 32x32 grid of hard
/// pixels (each drawn as a 2x2 block for a chunky retro feel).
enum PixelTextures {
    private static var cache: [String: NSImage] = [:]

    // MARK: Public textures

    static func tile(for terrain: GameCore.Terrain) -> NSImage {
        cached("terrain-\(terrain.rawValue)") {
            switch terrain {
            case .plains: plainsTexture()
            case .river: riverTexture()
            case .mountain: mountainTexture()
            }
        }
    }

    static func plaza() -> NSImage {
        cached("plaza") {
            texture(base: (188, 158, 106), salt: 9) { _, y, _ in
                y % 8 == 0 ? 18 : 0 // cobble seams
            }
        }
    }

    // MARK: Terrain recipes

    private static func plainsTexture() -> NSImage {
        texture(base: (96, 138, 66), salt: 1) { _, _, n in
            n < 18 ? -28 : (n > 92 ? 22 : 0) // grass clumps & sun-bleached patches
        }
    }

    private static func riverTexture() -> NSImage {
        texture(base: (46, 98, 178), salt: 2) { _, y, n in
            // Wave bands.
            (y % 8 < 2 && n < 40) ? 34 : (n > 94 ? -18 : 0)
        }
    }

    private static func mountainTexture() -> NSImage {
        texture(base: (124, 108, 90), salt: 3) { _, _, n in
            n < 22 ? -34 : (n > 90 ? 30 : 0) // rock speckles
        }
    }

    // MARK: Machinery

    private static func cached(_ key: String, _ builder: () -> NSImage) -> NSImage {
        if let hit = cache[key] { return hit }
        let image = builder()
        cache[key] = image
        return image
    }

    /// Deterministic hash-based "noise" in 0...99 for a given texel.
    private static func noise(_ x: Int, _ y: Int, _ salt: UInt64) -> Int {
        var h = UInt64(x &* 374761393) &+ UInt64(y &* 668265263) &+ salt &* 2654435761
        h = (h ^ (h >> 13)) &* 1274126177
        h = h ^ (h >> 16)
        return Int(h % 100)
    }

    /// Builds a 32x32 pixel texture (drawn as 2x2 blocks => 64x64 image).
    /// `adjust` returns a brightness delta (-100...100) for each texel.
    private static func texture(base: (Int, Int, Int), salt: UInt64,
                                adjust: @escaping (_ x: Int, _ y: Int, _ n: Int) -> Int) -> NSImage {
        let blocks = 32
        let scale = 2
        let size = blocks * scale
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            for y in 0..<blocks {
                for x in 0..<blocks {
                    let n = noise(x, y, salt)
                    let delta = adjust(x, y, n)
                    let r = clamp(base.0 + delta)
                    let g = clamp(base.1 + delta)
                    let b = clamp(base.2 + delta)
                    NSColor(calibratedRed: CGFloat(r) / 255, green: CGFloat(g) / 255,
                            blue: CGFloat(b) / 255, alpha: 1).setFill()
                    NSRect(x: x * scale, y: y * scale, width: scale, height: scale).fill()
                }
            }
            return true
        }
        return image
    }

    private static func clamp(_ value: Int) -> Int {
        max(0, min(255, value))
    }
}