import Foundation

/// A probability distribution mapping integer outcomes to probabilities.
/// Probabilities are stored as values in [0, 1] summing to 1.0.
public struct Distribution: Equatable, CustomStringConvertible {
    /// Outcome → probability. Only non-zero probabilities are stored.
    public var outcomes: [Int: Double]

    public init(_ outcomes: [Int: Double]) {
        self.outcomes = outcomes.filter { $0.value != 0 }
    }

    /// A distribution with a single certain outcome.
    public static func constant(_ value: Int) -> Distribution {
        Distribution([value: 1.0])
    }

    /// Uniform distribution over a range (e.g., d6 = 1...6).
    public static func uniform(_ range: ClosedRange<Int>) -> Distribution {
        let count = Double(range.count)
        var outcomes: [Int: Double] = [:]
        for v in range {
            outcomes[v] = 1.0 / count
        }
        return Distribution(outcomes)
    }

    /// Uniform distribution from a sequence of values (may have repeats → weighted).
    public static func fromSequence(_ values: [Int]) -> Distribution {
        guard !values.isEmpty else { return .empty }
        let weight = 1.0 / Double(values.count)
        var outcomes: [Int: Double] = [:]
        for v in values {
            outcomes[v, default: 0] += weight
        }
        return Distribution(outcomes)
    }

    /// The empty die (no outcomes).
    public static let empty = Distribution([:])

    public var isEmpty: Bool { outcomes.isEmpty }

    public var minValue: Int { outcomes.keys.min() ?? 0 }
    public var maxValue: Int { outcomes.keys.max() ?? 0 }

    public var mean: Double {
        outcomes.reduce(0.0) { $0 + Double($1.key) * $1.value }
    }

    public var standardDeviation: Double {
        let m = mean
        let variance = outcomes.reduce(0.0) {
            $0 + ($1.value * (Double($1.key) - m) * (Double($1.key) - m))
        }
        return variance.squareRoot()
    }

    /// Sorted (value, probability) pairs.
    public var sortedOutcomes: [(Int, Double)] {
        outcomes.sorted { $0.key < $1.key }
    }

    public var description: String {
        if isEmpty { return "d{}" }
        let parts = sortedOutcomes.map { v, p in "\(v): \(String(format: "%.4f", p))" }
        return "{\(parts.joined(separator: ", "))}"
    }

    // MARK: - Combine two distributions

    /// Apply a binary operation to all pairs of outcomes, combining probabilities.
    public func combine(_ other: Distribution, op: (Int, Int) -> Int) -> Distribution {
        if self.isEmpty || other.isEmpty { return .empty }
        var result: [Int: Double] = [:]
        for (v1, p1) in self.outcomes {
            for (v2, p2) in other.outcomes {
                let v = op(v1, v2)
                result[v, default: 0] += p1 * p2
            }
        }
        return Distribution(result)
    }

    // MARK: - Arithmetic

    public static func + (lhs: Distribution, rhs: Distribution) -> Distribution {
        lhs.combine(rhs, op: +)
    }

    public static func - (lhs: Distribution, rhs: Distribution) -> Distribution {
        lhs.combine(rhs, op: -)
    }

    public static func * (lhs: Distribution, rhs: Distribution) -> Distribution {
        lhs.combine(rhs, op: *)
    }

    public static func / (lhs: Distribution, rhs: Distribution) -> Distribution {
        lhs.combine(rhs) { a, b in b == 0 ? 0 : divTruncatingTowardZero(a, b) }
    }

    public func power(_ exponent: Distribution) -> Distribution {
        self.combine(exponent) { base, exp in
            if exp < 0 { return 0 }
            return intPow(base, exp)
        }
    }

    /// Negate all outcomes.
    public var negated: Distribution {
        var result: [Int: Double] = [:]
        for (v, p) in outcomes {
            result[-v, default: 0] += p
        }
        return Distribution(result)
    }

    // MARK: - Comparison (yields distribution over {0, 1})

    public static func eq(_ lhs: Distribution, _ rhs: Distribution) -> Distribution {
        lhs.combine(rhs) { $0 == $1 ? 1 : 0 }
    }

    public static func neq(_ lhs: Distribution, _ rhs: Distribution) -> Distribution {
        lhs.combine(rhs) { $0 != $1 ? 1 : 0 }
    }

    public static func lt(_ lhs: Distribution, _ rhs: Distribution) -> Distribution {
        lhs.combine(rhs) { $0 < $1 ? 1 : 0 }
    }

    public static func gt(_ lhs: Distribution, _ rhs: Distribution) -> Distribution {
        lhs.combine(rhs) { $0 > $1 ? 1 : 0 }
    }

    public static func lte(_ lhs: Distribution, _ rhs: Distribution) -> Distribution {
        lhs.combine(rhs) { $0 <= $1 ? 1 : 0 }
    }

    public static func gte(_ lhs: Distribution, _ rhs: Distribution) -> Distribution {
        lhs.combine(rhs) { $0 >= $1 ? 1 : 0 }
    }

    // MARK: - Boolean

    public static func and(_ lhs: Distribution, _ rhs: Distribution) -> Distribution {
        lhs.combine(rhs) { ($0 != 0 && $1 != 0) ? 1 : 0 }
    }

    public static func or(_ lhs: Distribution, _ rhs: Distribution) -> Distribution {
        lhs.combine(rhs) { ($0 != 0 || $1 != 0) ? 1 : 0 }
    }

    public var booleanNot: Distribution {
        var result: [Int: Double] = [:]
        for (v, p) in outcomes {
            let mapped = v == 0 ? 1 : 0
            result[mapped, default: 0] += p
        }
        return Distribution(result)
    }

    // MARK: - Dice collection (NdX)

    /// Sum of `count` independent copies of this distribution.
    public func collection(_ count: Int) -> Distribution {
        if count <= 0 { return .constant(0) }
        if count == 1 { return self }
        var result = self
        for _ in 2...count {
            result = result + self
        }
        return result
    }

    /// The `d` operator: treat self as number of sides, create die.
    /// `d N` where N > 0 = uniform 1..N, N < 0 = uniform N..-1, N = 0 = constant 0.
    public static func dOp(count: Distribution, sides: Distribution) -> Distribution {
        // count d sides: for each count value, roll that many of `sides` and sum
        if count.isEmpty || sides.isEmpty { return .empty }
        var result: [Int: Double] = [:]
        for (n, pn) in count.outcomes {
            let rolled = sides.collection(abs(n))
            let signed = n < 0 ? rolled.negated : rolled
            for (v, pv) in signed.outcomes {
                result[v, default: 0] += pn * pv
            }
        }
        return Distribution(result)
    }
}

/// Represents a collection of N identical dice (e.g., 3d6).
/// Stores both the individual die and count so we can enumerate sorted rolls
/// for operations like [highest 3 of 4d6] and position access (@).
public struct DiceCollection {
    public let die: Distribution   // The individual die (e.g., d6)
    public let count: Int          // How many dice (e.g., 4)
    public let sum: Distribution   // The sum distribution (e.g., 4d6 summed)

    public init(die: Distribution, count: Int) {
        self.die = die
        self.count = count
        self.sum = die.collection(count)
    }

    /// Enumerate all sorted roll outcomes with their probabilities.
    /// Each outcome is a sorted array of `count` values (highest first).
    /// This can be expensive for large collections!
    public func enumerateSorted(highestFirst: Bool = true) -> [([Int], Double)] {
        let faces = die.sortedOutcomes
        guard !faces.isEmpty && count > 0 else { return [] }

        var results: [([Int], Double)] = []
        enumerateHelper(faces: faces, remaining: count, current: [], prob: 1.0,
                       minFaceIdx: 0, results: &results, highestFirst: highestFirst)
        return results
    }

    private func enumerateHelper(faces: [(Int, Double)], remaining: Int,
                                  current: [Int], prob: Double, minFaceIdx: Int,
                                  results: inout [([Int], Double)], highestFirst: Bool) {
        if remaining == 0 {
            let sorted = highestFirst ? current.sorted(by: >) : current.sorted()
            // Compute the multinomial coefficient for this combination
            let permutations = multinomialCoeff(current)
            results.append((sorted, prob * Double(permutations)))
            return
        }

        for i in minFaceIdx..<faces.count {
            let (face, faceProb) = faces[i]
            enumerateHelper(faces: faces, remaining: remaining - 1,
                          current: current + [face], prob: prob * faceProb,
                          minFaceIdx: i, results: &results, highestFirst: highestFirst)
        }
    }

    /// Number of distinct permutations of the given multiset.
    private func multinomialCoeff(_ values: [Int]) -> Int {
        var counts: [Int: Int] = [:]
        for v in values { counts[v, default: 0] += 1 }
        var result = factorial(values.count)
        for c in counts.values {
            result /= factorial(c)
        }
        return result
    }

    private func factorial(_ n: Int) -> Int {
        if n <= 1 { return 1 }
        return (2...n).reduce(1, *)
    }

    /// Pick specific positions from the sorted roll and sum them.
    /// Positions are 1-indexed.
    public func pickPositions(_ positions: [Int], highestFirst: Bool) -> Distribution {
        let allRolls = enumerateSorted(highestFirst: highestFirst)
        var outcomes: [Int: Double] = [:]
        for (roll, prob) in allRolls {
            var sum = 0
            for p in positions {
                let idx = p - 1  // 1-indexed to 0-indexed
                if idx >= 0 && idx < roll.count {
                    sum += roll[idx]
                }
            }
            outcomes[sum, default: 0] += prob
        }
        return Distribution(outcomes)
    }
}

// MARK: - Value type used throughout the interpreter

public enum Value: CustomStringConvertible {
    case number(Int)
    case die(Distribution)
    case dice(DiceCollection)    // A collection of dice (preserves structure for @, highest, etc.)
    case sequence([Int])

    public var description: String {
        switch self {
        case .number(let n): return "\(n)"
        case .die(let d): return d.description
        case .dice(let dc): return "\(dc.count)d\(dc.die)"
        case .sequence(let s): return "{\(s.map(String.init).joined(separator: ", "))}"
        }
    }

    /// Convert to a distribution (sums dice collections).
    public var asDistribution: Distribution {
        switch self {
        case .number(let n): return .constant(n)
        case .die(let d): return d
        case .dice(let dc): return dc.sum
        case .sequence(let s): return .constant(s.reduce(0, +))
        }
    }

    /// Convert to an integer (sequences are summed, dice return 0).
    public var asNumber: Int {
        switch self {
        case .number(let n): return n
        case .die: return 0
        case .dice: return 0
        case .sequence(let s): return s.reduce(0, +)
        }
    }

    /// Convert to a sequence.
    public var asSequence: [Int] {
        switch self {
        case .number(let n): return [n]
        case .die(let d): return d.sortedOutcomes.map { $0.0 }
        case .dice(let dc): return dc.sum.sortedOutcomes.map { $0.0 }
        case .sequence(let s): return s
        }
    }

    /// The number of dice in a collection, or 1 for a single die/number.
    /// Whether this value is a die or dice collection (not a concrete number/sequence).
    public var isDie: Bool {
        switch self {
        case .die, .dice: return true
        case .number, .sequence: return false
        }
    }

    public var diceCount: Int {
        switch self {
        case .dice(let dc): return dc.count
        case .die: return 1
        case .number: return 1
        case .sequence(let s): return s.count
        }
    }
}

// MARK: - Helpers

/// Integer division truncating toward zero (Swift default, but explicit).
func divTruncatingTowardZero(_ a: Int, _ b: Int) -> Int {
    a / b
}

/// Integer exponentiation.
func intPow(_ base: Int, _ exp: Int) -> Int {
    if exp == 0 { return 1 }
    var result = 1
    for _ in 0..<exp {
        result *= base
    }
    return result
}
