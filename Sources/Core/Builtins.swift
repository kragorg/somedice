import Foundation

public enum Builtins {
    public static func register(on interpreter: Interpreter) {

        // [absolute NUMBER]
        interpreter.builtins["absolute _"] = { args in
            let val = args[0]
            switch val {
            case .number(let n):
                return .number(abs(n))
            case .die(let d):
                var outcomes: [Int: Double] = [:]
                for (v, p) in d.outcomes {
                    outcomes[abs(v), default: 0] += p
                }
                return .die(Distribution(outcomes))
            case .dice(let dc):
                var outcomes: [Int: Double] = [:]
                for (v, p) in dc.sum.outcomes {
                    outcomes[abs(v), default: 0] += p
                }
                return .die(Distribution(outcomes))
            case .sequence(let s):
                return .number(abs(s.reduce(0, +)))
            }
        }

        // [SEQUENCE contains NUMBER]
        interpreter.builtins["_ contains _"] = { args in
            let seq = args[0].asSequence
            let numDist = args[1].asDistribution
            var outcomes: [Int: Double] = [:]
            for (n, p) in numDist.outcomes {
                let found = seq.contains(n) ? 1 : 0
                outcomes[found, default: 0] += p
            }
            return .die(Distribution(outcomes))
        }

        // [count VALUES in SEQUENCE]
        interpreter.builtins["count _ in _"] = { args in
            let values = args[0].asSequence
            let seq = args[1].asSequence
            var count = 0
            for v in values {
                for s in seq {
                    if v == s { count += 1 }
                }
            }
            return .number(count)
        }

        // [explode DIE]
        interpreter.builtins["explode _"] = { [weak interpreter] args in
            guard let interpreter = interpreter else { return .die(.empty) }
            let die = args[0].asDistribution
            return .die(Builtins.explode(die: die, depth: interpreter.env.explodeDepth))
        }

        // [highest NUMBER of DICE]
        interpreter.builtins["highest _ of _"] = { [weak interpreter] args in
            guard let interpreter = interpreter else { return .die(.empty) }
            let count = args[0].asNumber
            let diceVal = args[1]
            switch diceVal {
            case .dice(let dc):
                return .die(dc.pickPositions(Array(1...max(1, count)), highestFirst: true))
            default:
                // Treat as a single die
                let dc = DiceCollection(die: diceVal.asDistribution, count: 1)
                return .die(dc.pickPositions(Array(1...max(1, count)), highestFirst: true))
            }
        }

        // [lowest NUMBER of DICE]
        interpreter.builtins["lowest _ of _"] = { [weak interpreter] args in
            guard let interpreter = interpreter else { return .die(.empty) }
            let count = args[0].asNumber
            let diceVal = args[1]
            switch diceVal {
            case .dice(let dc):
                // Lowest N = positions (dc.count - count + 1)..dc.count when highest-first
                let start = dc.count - count + 1
                let positions = Array(start...dc.count)
                return .die(dc.pickPositions(positions, highestFirst: true))
            default:
                return .die(diceVal.asDistribution)
            }
        }

        // [middle NUMBER of DICE]
        interpreter.builtins["middle _ of _"] = { [weak interpreter] args in
            guard let interpreter = interpreter else { return .die(.empty) }
            let count = args[0].asNumber
            let diceVal = args[1]
            switch diceVal {
            case .dice(let dc):
                // Middle: skip (dc.count - count) / 2 from each end, rounding down
                let skip = (dc.count - count) / 2
                let start = skip + 1
                let positions = Array(start..<(start + count))
                return .die(dc.pickPositions(positions, highestFirst: true))
            default:
                return .die(diceVal.asDistribution)
            }
        }

        // [highest of NUMBER and NUMBER]
        interpreter.builtins["highest of _ and _"] = { args in
            let a = args[0].asDistribution
            let b = args[1].asDistribution
            return .die(a.combine(b) { max($0, $1) })
        }

        // [lowest of NUMBER and NUMBER]
        interpreter.builtins["lowest of _ and _"] = { args in
            let a = args[0].asDistribution
            let b = args[1].asDistribution
            return .die(a.combine(b) { min($0, $1) })
        }

        // [maximum of DIE]
        interpreter.builtins["maximum of _"] = { args in
            let die = args[0].asDistribution
            return .number(die.isEmpty ? 0 : die.maxValue)
        }

        // [reverse SEQUENCE]
        interpreter.builtins["reverse _"] = { args in
            return .sequence(args[0].asSequence.reversed())
        }

        // [sort SEQUENCE]
        interpreter.builtins["sort _"] = { [weak interpreter] args in
            guard let interpreter = interpreter else { return .sequence([]) }
            let seq = args[0].asSequence
            if interpreter.env.positionOrderHighestFirst {
                return .sequence(seq.sorted(by: >))
            } else {
                return .sequence(seq.sorted())
            }
        }
    }

    // MARK: - Explode implementation

    static func explode(die: Distribution, depth: Int) -> Distribution {
        guard !die.isEmpty else { return die }
        let maxFace = die.maxValue
        return explodeRecursive(die: die, maxFace: maxFace, depth: depth)
    }

    private static func explodeRecursive(die: Distribution, maxFace: Int, depth: Int) -> Distribution {
        if depth <= 0 {
            return die
        }

        var outcomes: [Int: Double] = [:]

        for (v, p) in die.outcomes {
            if v == maxFace {
                // When max is rolled, add another roll
                let subDie = explodeRecursive(die: die, maxFace: maxFace, depth: depth - 1)
                for (sv, sp) in subDie.outcomes {
                    outcomes[maxFace + sv, default: 0] += p * sp
                }
            } else {
                outcomes[v, default: 0] += p
            }
        }

        return Distribution(outcomes)
    }
}
