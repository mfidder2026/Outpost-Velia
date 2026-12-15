import Foundation

/// Deterministic pseudo-random generator (SplitMix64).
/// Same seed => same game, which makes the whole rules engine testable.
public struct RNG: Codable, Sendable {
    public var state: UInt64

    public init(seed: UInt64) {
        state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    public mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform Int in 0..<upperBound.
    public mutating func next(int upperBound: Int) -> Int {
        upperBound <= 0 ? 0 : Int(next() % UInt64(upperBound))
    }

    public mutating func chance(_ percent: Int) -> Bool {
        next(int: 100) < percent
    }

    public mutating func pick<T>(_ array: [T]) -> T {
        precondition(!array.isEmpty)
        return array[next(int: array.count)]
    }

    public mutating func shuffled<T>(_ array: [T]) -> [T] {
        var copy = array
        for i in stride(from: copy.count - 1, through: 1, by: -1) {
            let j = next(int: i + 1)
            copy.swapAt(i, j)
        }
        return copy
    }
}