import Foundation

/// Signal that a `result:` statement was executed inside a function.
public struct ResultSignal: Error {
    public let value: Value
}

public class Interpreter {
    public var env: Environment

    public init(environment: Environment = Environment()) {
        self.env = environment
        registerBuiltins()
    }

    // MARK: - Public API

    public func run(_ program: [Statement]) throws {
        for stmt in program {
            try execute(stmt)
        }
    }

    // MARK: - Statement execution

    func execute(_ stmt: Statement) throws {
        switch stmt {
        case .output(let expr, let label):
            let val = try evaluate(expr)
            let dist = val.asDistribution
            let resolvedLabel = label.map { resolveStringInterpolation($0) } ?? "output"
            env.outputs.append((dist, resolvedLabel))

        case .assignment(let name, let expr):
            let val = try evaluate(expr)
            env.variables[name] = val

        case .ifElse(let condition, let thenBody, let elseBody):
            let condVal = try evaluate(condition)
            let truth: Bool
            switch condVal {
            case .number(let n): truth = n != 0
            case .sequence(let s): truth = s.reduce(0, +) != 0
            case .die, .dice:
                throw RuntimeError.typeError(
                    "Conditions can only be numbers, but you provided \"\(describeType(condVal))\". " +
                    "Depending on what you want, you might need to create a function.")
            }
            if truth {
                for s in thenBody { try execute(s) }
            } else if let elseBody = elseBody {
                for s in elseBody { try execute(s) }
            }

        case .loop(let varName, let seqExpr, let body):
            let seqVal = try evaluate(seqExpr)
            let elements = seqVal.asSequence
            for elem in elements {
                env.variables[varName] = .number(elem)
                for s in body { try execute(s) }
            }

        case .functionDef(let def):
            env.functions[def.signaturePattern] = def

        case .setDirective(let setting, let valueExpr):
            // For string values, handle directly
            if case .stringLiteral(let s) = valueExpr {
                applySettingString(setting, value: s)
            } else {
                let val = try evaluate(valueExpr)
                applySettingNumber(setting, value: val.asNumber)
            }

        case .result(let expr):
            let val = try evaluate(expr)
            throw ResultSignal(value: val)
        }
    }

    private func applySettingString(_ name: String, value: String) {
        switch name.lowercased() {
        case "position order":
            env.positionOrderHighestFirst = value.lowercased().contains("highest")
        default:
            env.warnings.append("Unknown setting: \(name)")
        }
    }

    private func applySettingNumber(_ name: String, value: Int) {
        switch name.lowercased() {
        case "explode depth":
            env.explodeDepth = value
        case "maximum function depth":
            env.maximumFunctionDepth = value
        default:
            env.warnings.append("Unknown setting: \(name)")
        }
    }

    // MARK: - Expression evaluation

    func evaluate(_ expr: Expression) throws -> Value {
        switch expr {
        case .numberLiteral(let n):
            return .number(n)

        case .stringLiteral(let s):
            return .number(0) // Strings as values aren't meaningful except in output labels

        case .variableRef(let name):
            guard let val = env.getVariable(name) else {
                throw RuntimeError.undefinedVariable(name)
            }
            return val

        case .sequenceLiteral(let elements):
            var result: [Int] = []
            for elem in elements {
                try evaluateSequenceElement(elem, into: &result)
            }
            return .sequence(result)

        case .unaryOp(let op, let operand):
            let val = try evaluate(operand)
            return try applyUnary(op, val)

        case .binaryOp(let op, let lhs, let rhs):
            let left = try evaluate(lhs)
            let right = try evaluate(rhs)
            return try applyBinary(op, left, right)

        case .diceOp(let countExpr, let sidesExpr):
            let sides = try evaluate(sidesExpr)
            let sidesDist = makeDie(from: sides)
            if let countExpr = countExpr {
                let count = try evaluate(countExpr)
                // If count is a known constant, create a DiceCollection to preserve structure
                if case .number(let n) = count, n > 0 {
                    return .dice(DiceCollection(die: sidesDist, count: n))
                }
                let countDist = count.asDistribution
                return .die(Distribution.dOp(count: countDist, sides: sidesDist))
            } else {
                return .die(sidesDist)
            }

        case .accessOp(let posExpr, let valExpr):
            let position = try evaluate(posExpr)
            let value = try evaluate(valExpr)
            return applyAccess(position: position, value: value)

        case .lengthOp(let operand):
            let val = try evaluate(operand)
            return applyLength(val)

        case .functionCall(let call):
            return try callFunction(call)
        }
    }

    // MARK: - Die creation from the `d` operator

    /// Convert a value to a die using the `d` operator rules.
    /// d N where N is a positive number → uniform 1..N
    /// d {seq} → die with those faces
    /// d (die) → the die itself (or re-roll)
    func makeDie(from value: Value) -> Distribution {
        switch value {
        case .number(let n):
            if n > 0 {
                return .uniform(1...n)
            } else if n < 0 {
                return .uniform(n...(-1))
            } else {
                return .constant(0)
            }
        case .die(let d):
            return d
        case .dice(let dc):
            return dc.sum
        case .sequence(let s):
            return .fromSequence(s)
        }
    }

    // MARK: - Sequence element evaluation

    private func evaluateSequenceElement(_ elem: SequenceElement, into result: inout [Int]) throws {
        switch elem {
        case .single(let expr):
            let val = try evaluate(expr)
            switch val {
            case .number(let n):
                result.append(n)
            case .sequence(let s):
                result.append(contentsOf: s)
            case .die(let d):
                result.append(contentsOf: d.sortedOutcomes.map { $0.0 })
            case .dice(let dc):
                result.append(contentsOf: dc.sum.sortedOutcomes.map { $0.0 })
            }

        case .range(let startExpr, let endExpr):
            let startVal = try evaluate(startExpr)
            let endVal = try evaluate(endExpr)
            let start = startVal.asNumber
            let end = endVal.asNumber
            if start <= end {
                for i in start...end { result.append(i) }
            } else {
                for i in stride(from: start, through: end, by: -1) { result.append(i) }
            }

        case .repeated(let element, let countExpr):
            let countVal = try evaluate(countExpr)
            let count = countVal.asNumber
            // Evaluate the element once to get its values, then repeat
            var subResult: [Int] = []
            try evaluateSequenceElement(element, into: &subResult)
            for _ in 0..<max(0, count) {
                result.append(contentsOf: subResult)
            }
        }
    }

    // MARK: - Operators

    /// Describe a value's type for error messages (matching AnyDice's format).
    private func describeType(_ val: Value) -> String {
        switch val {
        case .number(let n): return "\(n)"
        case .die(let d):
            return "d{\(d.minValue)..\(d.maxValue)}"
        case .dice(let dc):
            return "d{\(dc.sum.minValue)..\(dc.sum.maxValue)}"
        case .sequence(let s):
            return "{\(s.map(String.init).joined(separator: ", "))}"
        }
    }

    private func applyUnary(_ op: UnaryOperator, _ val: Value) throws -> Value {
        switch op {
        case .negate:
            switch val {
            case .number(let n): return .number(-n)
            case .die(let d): return .die(d.negated)
            case .dice(let dc): return .die(dc.sum.negated)
            case .sequence(let s): return .number(-(s.reduce(0, +)))
            }
        case .booleanNot:
            if val.isDie {
                throw RuntimeError.typeError(
                    "Boolean values can only be numbers, but you provided \"\(describeType(val))\". " +
                    "Depending on what you want, you might need to create a function.")
            }
            switch val {
            case .number(let n): return .number(n == 0 ? 1 : 0)
            case .sequence(let s): return .number(s.reduce(0, +) == 0 ? 1 : 0)
            case .die, .dice: fatalError("unreachable")
            }
        }
    }

    private func applyBinary(_ op: BinaryOperator, _ left: Value, _ right: Value) throws -> Value {
        // Special handling for comparison with sequences
        if case .sequence(let seq) = left, isComparisonOp(op) {
            return applySequenceComparison(op, seq: seq, other: right, seqOnLeft: true)
        }
        if case .sequence(let seq) = right, isComparisonOp(op) {
            return applySequenceComparison(op, seq: seq, other: left, seqOnLeft: false)
        }

        // Boolean operators require number operands, not dice
        if op == .booleanAnd || op == .booleanOr {
            if left.isDie {
                throw RuntimeError.typeError(
                    "Boolean values can only be numbers, but you provided \"\(describeType(left))\". " +
                    "Depending on what you want, you might need to create a function.")
            }
            if right.isDie {
                throw RuntimeError.typeError(
                    "Boolean values can only be numbers, but you provided \"\(describeType(right))\". " +
                    "Depending on what you want, you might need to create a function.")
            }
        }

        // Number × Number → Number (preserve number type for conditions/booleans)
        if case .number(let a) = left, case .number(let b) = right {
            switch op {
            case .add: return .number(a + b)
            case .subtract: return .number(a - b)
            case .multiply: return .number(a * b)
            case .divide: return .number(b == 0 ? 0 : a / b)
            case .power: return .number(intPow(a, max(0, b)))
            case .equal: return .number(a == b ? 1 : 0)
            case .notEqual: return .number(a != b ? 1 : 0)
            case .less: return .number(a < b ? 1 : 0)
            case .greater: return .number(a > b ? 1 : 0)
            case .lessEqual: return .number(a <= b ? 1 : 0)
            case .greaterEqual: return .number(a >= b ? 1 : 0)
            case .booleanAnd: return .number((a != 0 && b != 0) ? 1 : 0)
            case .booleanOr: return .number((a != 0 || b != 0) ? 1 : 0)
            }
        }

        // Collapse dice collections to distributions for arithmetic
        let ld = left.asDistribution
        let rd = right.asDistribution

        switch op {
        case .add: return .die(ld + rd)
        case .subtract: return .die(ld - rd)
        case .multiply: return .die(ld * rd)
        case .divide: return .die(ld / rd)
        case .power: return .die(ld.power(rd))
        case .equal: return .die(Distribution.eq(ld, rd))
        case .notEqual: return .die(Distribution.neq(ld, rd))
        case .less: return .die(Distribution.lt(ld, rd))
        case .greater: return .die(Distribution.gt(ld, rd))
        case .lessEqual: return .die(Distribution.lte(ld, rd))
        case .greaterEqual: return .die(Distribution.gte(ld, rd))
        case .booleanAnd: return .die(Distribution.and(ld, rd))
        case .booleanOr: return .die(Distribution.or(ld, rd))
        }
    }

    private func isComparisonOp(_ op: BinaryOperator) -> Bool {
        switch op {
        case .equal, .notEqual, .less, .greater, .lessEqual, .greaterEqual:
            return true
        default:
            return false
        }
    }

    /// Sequence vs number/die comparison: compare each element, sum the results.
    /// Sequence vs sequence: element-by-element comparison.
    private func applySequenceComparison(_ op: BinaryOperator, seq: [Int], other: Value, seqOnLeft: Bool) -> Value {
        switch other {
        case .number(let n):
            // Compare each element of seq to n, sum results
            var count = 0
            for elem in seq {
                let cmp = seqOnLeft ? compareInts(elem, n, op: op) : compareInts(n, elem, op: op)
                count += cmp
            }
            return .number(count)

        case .die(let d):
            // Compare the sum of the sequence to the die
            let seqSum = seq.reduce(0, +)
            let seqDist = Distribution.constant(seqSum)
            if seqOnLeft {
                return .die(applyComparisonDist(op, seqDist, d))
            } else {
                return .die(applyComparisonDist(op, d, seqDist))
            }

        case .dice(let dc):
            let seqSum = seq.reduce(0, +)
            let seqDist = Distribution.constant(seqSum)
            if seqOnLeft {
                return .die(applyComparisonDist(op, seqDist, dc.sum))
            } else {
                return .die(applyComparisonDist(op, dc.sum, seqDist))
            }

        case .sequence(let otherSeq):
            let minLen = min(seq.count, otherSeq.count)
            if seqOnLeft {
                for i in 0..<minLen {
                    if op == .equal && seq[i] != otherSeq[i] { return .number(0) }
                    if op == .notEqual && seq[i] != otherSeq[i] { return .number(1) }
                }
                if op == .equal { return .number(seq.count == otherSeq.count ? 1 : 0) }
                return .number(0)
            } else {
                return applySequenceComparison(op, seq: otherSeq, other: .sequence(seq), seqOnLeft: true)
            }
        }
    }

    private func compareInts(_ a: Int, _ b: Int, op: BinaryOperator) -> Int {
        switch op {
        case .equal: return a == b ? 1 : 0
        case .notEqual: return a != b ? 1 : 0
        case .less: return a < b ? 1 : 0
        case .greater: return a > b ? 1 : 0
        case .lessEqual: return a <= b ? 1 : 0
        case .greaterEqual: return a >= b ? 1 : 0
        default: return 0
        }
    }

    private func applyComparisonDist(_ op: BinaryOperator, _ l: Distribution, _ r: Distribution) -> Distribution {
        switch op {
        case .equal: return Distribution.eq(l, r)
        case .notEqual: return Distribution.neq(l, r)
        case .less: return Distribution.lt(l, r)
        case .greater: return Distribution.gt(l, r)
        case .lessEqual: return Distribution.lte(l, r)
        case .greaterEqual: return Distribution.gte(l, r)
        default: fatalError("Not a comparison op")
        }
    }

    // MARK: - Access (@) operator

    private func applyAccess(position: Value, value: Value) -> Value {
        let positions = position.asSequence

        switch value {
        case .number(let n):
            let digits = digitArray(n)
            var sum = 0
            for p in positions {
                let idx = resolvePosition(p, count: digits.count)
                if idx >= 0 && idx < digits.count {
                    sum += digits[idx]
                }
            }
            return .number(sum)

        case .sequence(let seq):
            var sum = 0
            for p in positions {
                let idx = resolvePosition(p, count: seq.count)
                if idx >= 0 && idx < seq.count {
                    sum += seq[idx]
                }
            }
            return .number(sum)

        case .dice(let dc):
            return .die(dc.pickPositions(positions, highestFirst: env.positionOrderHighestFirst))

        case .die(let d):
            // Single die — position 1 = the die itself
            if positions == [1] { return .die(d) }
            // Treat as a 1-die collection
            let dc = DiceCollection(die: d, count: 1)
            return .die(dc.pickPositions(positions, highestFirst: env.positionOrderHighestFirst))
        }
    }

    private func resolvePosition(_ pos: Int, count: Int) -> Int {
        // AnyDice: position 1 = first, position -1 or count = last
        // With "highest first" (default for dice), 1 = highest
        if env.positionOrderHighestFirst {
            return pos - 1  // 1-indexed to 0-indexed
        } else {
            return count - pos  // reverse
        }
    }

    private func digitArray(_ n: Int) -> [Int] {
        let absN = abs(n)
        if absN == 0 { return [0] }
        var digits: [Int] = []
        var v = absN
        while v > 0 {
            digits.insert(v % 10, at: 0)
            v /= 10
        }
        return digits
    }

    // MARK: - Length (#) operator

    private func applyLength(_ val: Value) -> Value {
        switch val {
        case .number(let n):
            return .number(digitArray(n).count)
        case .sequence(let s):
            return .number(s.count)
        case .dice(let dc):
            return .number(dc.count)
        case .die:
            return .number(1)
        }
    }

    // MARK: - Function calls

    func callFunction(_ call: FunctionCallExpr) throws -> Value {
        let sig = call.signaturePattern

        // Check built-in functions first
        if let builtin = builtins[sig] {
            return try builtin(call.arguments.map { try evaluate($0) })
        }

        // Look up user-defined function
        guard let funcDef = env.getFunction(sig) else {
            throw RuntimeError.undefinedFunction(sig)
        }

        return try invokeUserFunction(funcDef, arguments: call.arguments)
    }

    /// Invoke a user-defined function with type coercion.
    func invokeUserFunction(_ funcDef: FunctionDef, arguments: [Expression]) throws -> Value {
        guard arguments.count == funcDef.parameters.count else {
            throw RuntimeError.argumentCountMismatch(
                expected: funcDef.parameters.count, got: arguments.count)
        }

        // Check recursion depth
        if env.functionDepth >= env.maximumFunctionDepth {
            env.warnings.append("Maximum function depth exceeded")
            return .die(.empty)
        }

        // Evaluate arguments
        let argValues = try arguments.map { try evaluate($0) }

        // Check if any argument needs type coercion that triggers enumeration
        return try invokeWithCoercion(funcDef, argValues: argValues)
    }

    private func invokeWithCoercion(_ funcDef: FunctionDef, argValues: [Value]) throws -> Value {
        // Find the first parameter that needs special coercion
        for (i, param) in funcDef.parameters.enumerated() {
            let argVal = argValues[i]

            switch param.type {
            case .number:
                // If argument is a die/dice, invoke for each face
                switch argVal {
                case .die(let d) where d.outcomes.count > 1 || (d.outcomes.count == 1 && d.outcomes.first?.value != 1.0):
                    return try invokeDieAsNumber(funcDef, argValues: argValues, dieArgIndex: i, die: d)
                case .dice(let dc):
                    return try invokeDieAsNumber(funcDef, argValues: argValues, dieArgIndex: i, die: dc.sum)
                default: break
                }

            case .sequence:
                // If argument is a die/dice, enumerate sorted roll outcomes
                switch argVal {
                case .die(let d):
                    return try invokeDieAsSequence(funcDef, argValues: argValues, dieArgIndex: i, die: d)
                case .dice(let dc):
                    return try invokeDieAsSequenceCollection(funcDef, argValues: argValues, dieArgIndex: i, dc: dc)
                default: break
                }

            case .die, .untyped:
                break // No special coercion needed
            }
        }

        // No coercion needed — direct invocation
        return try invokeDirectly(funcDef, argValues: argValues)
    }

    /// Invoke function once with concrete values.
    private func invokeDirectly(_ funcDef: FunctionDef, argValues: [Value]) throws -> Value {
        let childEnv = env.childScope()
        childEnv.functionDepth = env.functionDepth + 1

        // Bind parameters
        for (i, param) in funcDef.parameters.enumerated() {
            let val = coerceValue(argValues[i], to: param.type)
            childEnv.variables[param.name] = val
        }

        let childInterpreter = Interpreter(environment: childEnv)

        do {
            for stmt in funcDef.body {
                try childInterpreter.execute(stmt)
            }
        } catch let signal as ResultSignal {
            env.mergeBack(from: childEnv)
            return signal.value
        }

        env.mergeBack(from: childEnv)
        return .die(.empty) // No result statement reached
    }

    /// Coerce a value to the expected parameter type.
    private func coerceValue(_ val: Value, to type: ParamType) -> Value {
        switch type {
        case .number:
            switch val {
            case .number: return val
            case .die(let d):
                if d.outcomes.count == 1, let (v, _) = d.outcomes.first {
                    return .number(v)
                }
                return .number(Int(d.mean.rounded()))
            case .dice(let dc):
                if dc.sum.outcomes.count == 1, let (v, _) = dc.sum.outcomes.first {
                    return .number(v)
                }
                return .number(Int(dc.sum.mean.rounded()))
            case .sequence(let s):
                return .number(s.reduce(0, +))
            }
        case .die:
            return .die(val.asDistribution)
        case .sequence:
            return .sequence(val.asSequence)
        case .untyped:
            return val
        }
    }

    /// When a :n parameter receives a die, invoke the function for each face.
    private func invokeDieAsNumber(_ funcDef: FunctionDef, argValues: [Value],
                                    dieArgIndex: Int, die: Distribution) throws -> Value {
        var resultOutcomes: [Int: Double] = [:]

        for (face, prob) in die.outcomes {
            var modifiedArgs = argValues
            modifiedArgs[dieArgIndex] = .number(face)

            let result = try invokeWithCoercion(funcDef, argValues: modifiedArgs)
            let resultDist = result.asDistribution

            for (v, p) in resultDist.outcomes {
                resultOutcomes[v, default: 0] += prob * p
            }
        }

        return .die(Distribution(resultOutcomes))
    }

    /// When a :s parameter receives a die, enumerate all sorted roll outcomes.
    private func invokeDieAsSequence(_ funcDef: FunctionDef, argValues: [Value],
                                      dieArgIndex: Int, die: Distribution) throws -> Value {
        // For a single die, each face becomes a 1-element sequence
        // For a dice collection, we'd need the component count
        // The die here IS the full collection distribution
        // We need to enumerate sorted outcomes

        // For a single die (not a collection), just iterate over faces
        var resultOutcomes: [Int: Double] = [:]

        for (face, prob) in die.outcomes {
            var modifiedArgs = argValues
            modifiedArgs[dieArgIndex] = .sequence([face])

            let result = try invokeWithCoercion(funcDef, argValues: modifiedArgs)
            let resultDist = result.asDistribution

            for (v, p) in resultDist.outcomes {
                resultOutcomes[v, default: 0] += prob * p
            }
        }

        return .die(Distribution(resultOutcomes))
    }

    /// When a :s parameter receives a dice collection, enumerate all sorted roll outcomes.
    private func invokeDieAsSequenceCollection(_ funcDef: FunctionDef, argValues: [Value],
                                                dieArgIndex: Int, dc: DiceCollection) throws -> Value {
        let allRolls = dc.enumerateSorted(highestFirst: env.positionOrderHighestFirst)
        var resultOutcomes: [Int: Double] = [:]

        for (roll, prob) in allRolls {
            var modifiedArgs = argValues
            modifiedArgs[dieArgIndex] = .sequence(roll)

            let result = try invokeWithCoercion(funcDef, argValues: modifiedArgs)
            let resultDist = result.asDistribution

            for (v, p) in resultDist.outcomes {
                resultOutcomes[v, default: 0] += prob * p
            }
        }

        return .die(Distribution(resultOutcomes))
    }

    // MARK: - String interpolation

    func resolveStringInterpolation(_ template: String) -> String {
        var result = ""
        var i = template.startIndex
        while i < template.endIndex {
            if template[i] == "[" {
                let start = template.index(after: i)
                if let end = template[start...].firstIndex(of: "]") {
                    let varName = String(template[start..<end])
                    if let val = env.getVariable(varName) {
                        result += stringifyValue(val)
                    } else {
                        result += "[\(varName)]"
                    }
                    i = template.index(after: end)
                } else {
                    result.append(template[i])
                    i = template.index(after: i)
                }
            } else {
                result.append(template[i])
                i = template.index(after: i)
            }
        }
        return result
    }

    private func stringifyValue(_ val: Value) -> String {
        switch val {
        case .number(let n):
            return "\(n)"
        case .die(let d):
            // For display in labels, show the range or just the mean
            if d.outcomes.count == 1, let v = d.outcomes.keys.first {
                return "\(v)"
            }
            return "d{\(d.minValue)..\(d.maxValue)}"
        case .dice(let dc):
            // Try to reconstruct NdX notation
            if dc.die.outcomes.count > 0 {
                let min = dc.die.minValue
                let max = dc.die.maxValue
                if min == 1 {
                    return "\(dc.count)d\(max)"
                }
            }
            return "\(dc.count)d{\(dc.die.minValue)..\(dc.die.maxValue)}"
        case .sequence(let s):
            return "{\(s.map(String.init).joined(separator: ", "))}"
        }
    }

    // MARK: - Built-in functions

    var builtins: [String: ([Value]) throws -> Value] = [:]

    func registerBuiltins() {
        Builtins.register(on: self)
    }
}

// MARK: - Errors

public enum RuntimeError: Error, CustomStringConvertible {
    case undefinedVariable(String)
    case undefinedFunction(String)
    case argumentCountMismatch(expected: Int, got: Int)
    case typeError(String)

    public var description: String {
        switch self {
        case .undefinedVariable(let name):
            return "Undefined variable: \(name)"
        case .undefinedFunction(let name):
            return "Undefined function: \(name)"
        case .argumentCountMismatch(let expected, let got):
            return "Expected \(expected) arguments, got \(got)"
        case .typeError(let msg):
            return "Type error: \(msg)"
        }
    }
}
