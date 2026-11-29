import Foundation

/// A 2D point or direction in meters. +x is east, +y is north.
public struct Vector2: Hashable, Sendable, CustomStringConvertible {
    public var x: Double
    public var y: Double

    public init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    public static let zero = Vector2(0, 0)

    public var length: Double { (x * x + y * y).squareRoot() }

    public var normalized: Vector2 {
        let len = length
        return len > 0 ? Vector2(x / len, y / len) : .zero
    }

    public func distance(to other: Vector2) -> Double { (other - self).length }

    public static func + (a: Vector2, b: Vector2) -> Vector2 { Vector2(a.x + b.x, a.y + b.y) }
    public static func - (a: Vector2, b: Vector2) -> Vector2 { Vector2(a.x - b.x, a.y - b.y) }
    public static func * (a: Vector2, s: Double) -> Vector2 { Vector2(a.x * s, a.y * s) }
    public static func += (a: inout Vector2, b: Vector2) { a = a + b }

    public var description: String {
        String(format: "(%.1f, %.1f)", x, y)
    }
}

/// Small deterministic random generator so simulations and tests are repeatable.
public struct SeededRandom: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        // SplitMix64
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
