import Testing
@testable import Core

// MARK: - Distribution basics

@Suite("Distribution")
struct DistributionTests {
    @Test func constant() {
        let d = Distribution.constant(5)
        #expect(d.outcomes == [5: 1.0])
        #expect(d.mean == 5.0)
        #expect(d.standardDeviation == 0.0)
        #expect(d.minValue == 5)
        #expect(d.maxValue == 5)
    }

    @Test func empty() {
        let d = Distribution.empty
        #expect(d.isEmpty)
        #expect(d.minValue == 0)
        #expect(d.maxValue == 0)
    }

    @Test func uniform() {
        let d6 = Distribution.uniform(1...6)
        #expect(d6.outcomes.count == 6)
        #expect(isClose(d6.mean, 3.5))
        for face in 1...6 {
            #expect(isClose(d6.outcomes[face]!, 1.0 / 6.0))
        }
    }

    @Test func fromSequenceWithDuplicates() {
        // d{1,1,2} → 1 has 2/3 probability, 2 has 1/3
        let d = Distribution.fromSequence([1, 1, 2])
        #expect(isClose(d.outcomes[1]!, 2.0 / 3.0))
        #expect(isClose(d.outcomes[2]!, 1.0 / 3.0))
    }

    @Test func probabilitiesSumToOne() {
        let d6 = Distribution.uniform(1...6)
        let twoD6 = d6 + d6
        let sum = twoD6.outcomes.values.reduce(0, +)
        #expect(isClose(sum, 1.0))
    }
}

// MARK: - Arithmetic

@Suite("Distribution arithmetic")
struct DistributionArithmeticTests {
    @Test func addition() {
        let d6 = Distribution.uniform(1...6)
        let twoD6 = d6 + d6
        #expect(isClose(twoD6.mean, 7.0))
        #expect(twoD6.minValue == 2)
        #expect(twoD6.maxValue == 12)
        // P(7) = 6/36
        #expect(isClose(twoD6.outcomes[7]!, 6.0 / 36.0))
        // P(2) = P(12) = 1/36
        #expect(isClose(twoD6.outcomes[2]!, 1.0 / 36.0))
        #expect(isClose(twoD6.outcomes[12]!, 1.0 / 36.0))
    }

    @Test func subtraction() {
        let a = Distribution.constant(10)
        let b = Distribution.constant(3)
        let result = a - b
        #expect(result.outcomes == [7: 1.0])
    }

    @Test func multiplication() {
        let d2 = Distribution.uniform(1...2)
        let d3 = Distribution.uniform(1...3)
        let product = d2 * d3
        // 1*1=1, 1*2=2, 1*3=3, 2*1=2, 2*2=4, 2*3=6
        #expect(isClose(product.outcomes[1]!, 1.0 / 6.0))
        #expect(isClose(product.outcomes[2]!, 2.0 / 6.0))
        #expect(isClose(product.outcomes[3]!, 1.0 / 6.0))
        #expect(isClose(product.outcomes[4]!, 1.0 / 6.0))
        #expect(isClose(product.outcomes[6]!, 1.0 / 6.0))
    }

    @Test func division() {
        let a = Distribution.constant(7)
        let b = Distribution.constant(2)
        let result = a / b
        // 7 / 2 = 3 (integer division toward zero)
        #expect(result.outcomes == [3: 1.0])
    }

    @Test func divisionByZeroYieldsZero() {
        let a = Distribution.constant(5)
        let b = Distribution.constant(0)
        let result = a / b
        #expect(result.outcomes == [0: 1.0])
    }

    @Test func power() {
        let base = Distribution.constant(2)
        let exp = Distribution.constant(3)
        let result = base.power(exp)
        #expect(result.outcomes == [8: 1.0])
    }

    @Test func negation() {
        let d = Distribution([1: 0.5, 2: 0.5])
        let neg = d.negated
        #expect(isClose(neg.outcomes[-1]!, 0.5))
        #expect(isClose(neg.outcomes[-2]!, 0.5))
    }

    @Test func collection() {
        let d6 = Distribution.uniform(1...6)
        let threeD6 = d6.collection(3)
        #expect(isClose(threeD6.mean, 10.5))
        #expect(threeD6.minValue == 3)
        #expect(threeD6.maxValue == 18)
        let sum = threeD6.outcomes.values.reduce(0, +)
        #expect(isClose(sum, 1.0))
    }

    @Test func collectionZero() {
        let d6 = Distribution.uniform(1...6)
        let zero = d6.collection(0)
        #expect(zero.outcomes == [0: 1.0])
    }
}

// MARK: - Comparison & boolean

@Suite("Distribution comparisons")
struct DistributionComparisonTests {
    @Test func equal() {
        let d6 = Distribution.uniform(1...6)
        let eq3 = Distribution.eq(d6, .constant(3))
        #expect(isClose(eq3.outcomes[1]!, 1.0 / 6.0))
        #expect(isClose(eq3.outcomes[0]!, 5.0 / 6.0))
    }

    @Test func greaterThan() {
        let d6 = Distribution.uniform(1...6)
        let gt3 = Distribution.gt(d6, .constant(3))
        // 4,5,6 → 50%
        #expect(isClose(gt3.outcomes[1]!, 0.5))
        #expect(isClose(gt3.outcomes[0]!, 0.5))
    }

    @Test func lessThan() {
        let d6 = Distribution.uniform(1...6)
        let lt3 = Distribution.lt(d6, .constant(3))
        // 1,2 → 2/6
        #expect(isClose(lt3.outcomes[1]!, 2.0 / 6.0))
    }

    @Test func booleanAnd() {
        let t = Distribution.constant(1)
        let f = Distribution.constant(0)
        #expect(Distribution.and(t, t).outcomes[1] == 1.0)
        #expect(Distribution.and(t, f).outcomes[0] == 1.0)
        #expect(Distribution.and(f, f).outcomes[0] == 1.0)
    }

    @Test func booleanOr() {
        let t = Distribution.constant(1)
        let f = Distribution.constant(0)
        #expect(Distribution.or(t, f).outcomes[1] == 1.0)
        #expect(Distribution.or(f, f).outcomes[0] == 1.0)
    }

    @Test func booleanNot() {
        let d = Distribution([0: 0.3, 1: 0.5, 2: 0.2])
        let notD = d.booleanNot
        // 0 → 1, nonzero → 0
        #expect(isClose(notD.outcomes[1]!, 0.3))
        #expect(isClose(notD.outcomes[0]!, 0.7))
    }
}

// MARK: - Dice collection (positional access)

@Suite("DiceCollection")
struct DiceCollectionTests {
    @Test func highestOf2d6() {
        let d6 = Distribution.uniform(1...6)
        let dc = DiceCollection(die: d6, count: 2)
        let highest = dc.pickPositions([1], highestFirst: true)
        // E[max(d6,d6)] = 161/36 ≈ 4.472
        #expect(isClose(highest.mean, 161.0 / 36.0))
    }

    @Test func lowestOf2d6() {
        let d6 = Distribution.uniform(1...6)
        let dc = DiceCollection(die: d6, count: 2)
        let lowest = dc.pickPositions([2], highestFirst: true)
        // E[min(d6,d6)] = 91/36 ≈ 2.528
        #expect(isClose(lowest.mean, 91.0 / 36.0))
    }

    @Test func sumMatchesRegularCollection() {
        let d6 = Distribution.uniform(1...6)
        let dc = DiceCollection(die: d6, count: 3)
        // Picking all 3 positions should equal the sum distribution
        let allPicked = dc.pickPositions([1, 2, 3], highestFirst: true)
        let regularSum = d6.collection(3)
        #expect(isClose(allPicked.mean, regularSum.mean))
        for (v, p) in regularSum.outcomes {
            #expect(isClose(allPicked.outcomes[v] ?? 0, p))
        }
    }

    @Test func highest3of4d6() {
        let d6 = Distribution.uniform(1...6)
        let dc = DiceCollection(die: d6, count: 4)
        let best3 = dc.pickPositions([1, 2, 3], highestFirst: true)
        // Classic D&D ability score roll
        #expect(best3.minValue == 3)
        #expect(best3.maxValue == 18)
        // Known mean ≈ 12.2446
        #expect(isClose(best3.mean, 12.2446, tolerance: 0.001))
    }
}

// MARK: - d operator

@Suite("d operator")
struct DOpTests {
    @Test func numberDNumber() {
        let result = Distribution.dOp(count: .constant(2), sides: .uniform(1...6))
        #expect(isClose(result.mean, 7.0))
    }

    @Test func dWithDistributionCount() {
        // (d2)d6 → 50% chance of 1d6, 50% chance of 2d6
        let count = Distribution.uniform(1...2)
        let sides = Distribution.uniform(1...6)
        let result = Distribution.dOp(count: count, sides: sides)
        let expected1d6mean = 3.5
        let expected2d6mean = 7.0
        let expectedMean = 0.5 * expected1d6mean + 0.5 * expected2d6mean
        #expect(isClose(result.mean, expectedMean))
    }
}

// MARK: - Explode

@Suite("Explode")
struct ExplodeTests {
    @Test func explodeDepth1() {
        let d6 = Distribution.uniform(1...6)
        let exploded = Builtins.explode(die: d6, depth: 1)
        // Faces 1-5 keep their probability
        #expect(isClose(exploded.outcomes[1]!, 1.0 / 6.0))
        #expect(isClose(exploded.outcomes[5]!, 1.0 / 6.0))
        // Face 6 always re-rolls → no outcome at exactly 6
        #expect(exploded.outcomes[6] == nil)
        // 6+1=7 through 6+6=12, each with P = 1/36
        // Except 6+6=12 stays at 12 (depth exhausted)
        for v in 7...12 {
            #expect(isClose(exploded.outcomes[v]!, 1.0 / 36.0))
        }
    }

    @Test func explodeDepth2() {
        let d6 = Distribution.uniform(1...6)
        let exploded = Builtins.explode(die: d6, depth: 2)
        // Now 12 (6+6) also re-rolls
        #expect(exploded.outcomes[12] == nil)
        // 6+6+1=13 through 6+6+6=18
        for v in 13...18 {
            #expect(isClose(exploded.outcomes[v]!, 1.0 / 216.0))
        }
    }

    @Test func explodeProbabilitiesSumToOne() {
        let d6 = Distribution.uniform(1...6)
        let exploded = Builtins.explode(die: d6, depth: 3)
        let sum = exploded.outcomes.values.reduce(0, +)
        #expect(isClose(sum, 1.0))
    }
}

// MARK: - Lexer

@Suite("Lexer")
struct LexerTests {
    @Test func simpleExpression() throws {
        var lexer = Lexer("3d6 + 2")
        let tokens = try lexer.tokenize()
        #expect(tokens[0].kind == .number(3))
        #expect(tokens[1].kind == .d)
        #expect(tokens[2].kind == .number(6))
        #expect(tokens[3].kind == .plus)
        #expect(tokens[4].kind == .number(2))
        #expect(tokens[5].kind == .eof)
    }

    @Test func diceVariants() throws {
        var lexer = Lexer("d6 d{1,2} d(2d4)")
        let tokens = try lexer.tokenize()
        #expect(tokens[0].kind == .d)
        #expect(tokens[1].kind == .number(6))
        #expect(tokens[2].kind == .d)
        #expect(tokens[3].kind == .leftBrace)
    }

    @Test func comments() throws {
        var lexer = Lexer("output \\ this is a comment \\ 3d6")
        let tokens = try lexer.tokenize()
        #expect(tokens[0].kind == .word("output"))
        #expect(tokens[1].kind == .number(3))
        #expect(tokens[2].kind == .d)
        #expect(tokens[3].kind == .number(6))
    }

    @Test func variables() throws {
        var lexer = Lexer("X: 5")
        let tokens = try lexer.tokenize()
        #expect(tokens[0].kind == .variable("X"))
        #expect(tokens[1].kind == .colon)
        #expect(tokens[2].kind == .number(5))
    }

    @Test func comparisonOperators() throws {
        var lexer = Lexer("!= >= <=")
        let tokens = try lexer.tokenize()
        #expect(tokens[0].kind == .notEqual)
        #expect(tokens[1].kind == .greaterEqual)
        #expect(tokens[2].kind == .lessEqual)
    }

    @Test func sequenceRange() throws {
        var lexer = Lexer("{1..6}")
        let tokens = try lexer.tokenize()
        #expect(tokens[0].kind == .leftBrace)
        #expect(tokens[1].kind == .number(1))
        #expect(tokens[2].kind == .dotDot)
        #expect(tokens[3].kind == .number(6))
        #expect(tokens[4].kind == .rightBrace)
    }

    @Test func string() throws {
        var lexer = Lexer("\"hello world\"")
        let tokens = try lexer.tokenize()
        #expect(tokens[0].kind == .string("hello world"))
    }
}

// MARK: - Parser

@Suite("Parser")
struct ParserTests {
    func parse(_ source: String) throws -> [Statement] {
        var lexer = Lexer(source)
        let tokens = try lexer.tokenize()
        var parser = Parser(tokens)
        return try parser.parseProgram()
    }

    @Test func outputStatement() throws {
        let stmts = try parse("output 3d6")
        #expect(stmts.count == 1)
        if case .output(_, let label) = stmts[0] {
            #expect(label == nil)
        } else {
            Issue.record("Expected output statement")
        }
    }

    @Test func outputNamed() throws {
        let stmts = try parse("output 3d6 named \"test\"")
        if case .output(_, let label) = stmts[0] {
            #expect(label == "test")
        } else {
            Issue.record("Expected output statement")
        }
    }

    @Test func assignment() throws {
        let stmts = try parse("X: 5")
        if case .assignment(let name, _) = stmts[0] {
            #expect(name == "X")
        } else {
            Issue.record("Expected assignment")
        }
    }

    @Test func functionDef() throws {
        let stmts = try parse("function: add A to B { result: A + B }")
        if case .functionDef(let def) = stmts[0] {
            #expect(def.signaturePattern == "add _ to _")
            #expect(def.parameters.count == 2)
        } else {
            Issue.record("Expected function def")
        }
    }

    @Test func functionDefWithTypes() throws {
        let stmts = try parse("function: ROLL:s count stuff { result: 0 }")
        if case .functionDef(let def) = stmts[0] {
            #expect(def.signaturePattern == "_ count stuff")
            #expect(def.parameters[0].type == .sequence)
        } else {
            Issue.record("Expected function def")
        }
    }

    @Test func loop() throws {
        let stmts = try parse("loop N over {1..3} { output N }")
        if case .loop(let varName, _, let body) = stmts[0] {
            #expect(varName == "N")
            #expect(body.count == 1)
        } else {
            Issue.record("Expected loop")
        }
    }

    @Test func ifElse() throws {
        let stmts = try parse("if 1 { output 1 } else { output 2 }")
        if case .ifElse(_, let thenBody, let elseBody) = stmts[0] {
            #expect(thenBody.count == 1)
            #expect(elseBody?.count == 1)
        } else {
            Issue.record("Expected if/else")
        }
    }
}

// MARK: - Interpreter (end-to-end)

@Suite("Interpreter")
struct InterpreterTests {
    func runProgram(_ source: String) throws -> [(Distribution, String)] {
        var lexer = Lexer(source)
        let tokens = try lexer.tokenize()
        var parser = Parser(tokens)
        let program = try parser.parseProgram()
        let interpreter = Interpreter()
        try interpreter.run(program)
        return interpreter.env.outputs
    }

    @Test func simple3d6() throws {
        let outputs = try runProgram("output 3d6")
        #expect(outputs.count == 1)
        let (dist, _) = outputs[0]
        #expect(isClose(dist.mean, 10.5))
        #expect(dist.minValue == 3)
        #expect(dist.maxValue == 18)
    }

    @Test func variableAssignment() throws {
        let outputs = try runProgram("X: 5\noutput X")
        #expect(outputs.count == 1)
        let (dist, _) = outputs[0]
        #expect(dist.outcomes == [5: 1.0])
    }

    @Test func arithmeticExpression() throws {
        let outputs = try runProgram("output d6 + 10")
        let (dist, _) = outputs[0]
        #expect(dist.minValue == 11)
        #expect(dist.maxValue == 16)
    }

    @Test func comparison() throws {
        let outputs = try runProgram("output d6 > 3")
        let (dist, _) = outputs[0]
        #expect(isClose(dist.outcomes[1]!, 0.5))
        #expect(isClose(dist.outcomes[0]!, 0.5))
    }

    @Test func userFunction() throws {
        let source = """
        function: add A to B {
          result: A + B
        }
        output [add 3 to 4]
        """
        let outputs = try runProgram(source)
        let (dist, _) = outputs[0]
        #expect(dist.outcomes == [7: 1.0])
    }

    @Test func userFunctionWithDice() throws {
        let source = """
        function: add A to B {
          result: A + B
        }
        output [add d4 to d6]
        """
        let outputs = try runProgram(source)
        let (dist, _) = outputs[0]
        #expect(isClose(dist.mean, 6.0))
    }

    @Test func functionWithNumberType() throws {
        let source = """
        function: double A:n if above B:n {
          if A > B { result: A + A }
          result: A
        }
        output [double d6 if above 3]
        """
        let outputs = try runProgram(source)
        let (dist, _) = outputs[0]
        // Faces 1,2,3 stay; faces 4→8, 5→10, 6→12
        #expect(dist.outcomes[1] != nil)
        #expect(dist.outcomes[8] != nil)
        #expect(dist.outcomes[12] != nil)
    }

    @Test func loopStatement() throws {
        let source = """
        loop N over {1..3} {
          output Nd6 named "[N]d6"
        }
        """
        let outputs = try runProgram(source)
        #expect(outputs.count == 3)
        #expect(outputs[0].1 == "1d6")
        #expect(outputs[1].1 == "2d6")
        #expect(outputs[2].1 == "3d6")
    }

    @Test func conditionalStatement() throws {
        let source = """
        X: 1
        if X = 1 { output 42 }
        """
        let outputs = try runProgram(source)
        #expect(outputs.count == 1)
        #expect(outputs[0].0.outcomes == [42: 1.0])
    }

    @Test func conditionalElse() throws {
        let source = """
        X: 0
        if X = 1 { output 42 } else { output 99 }
        """
        let outputs = try runProgram(source)
        #expect(outputs.count == 1)
        #expect(outputs[0].0.outcomes == [99: 1.0])
    }

    @Test func globalVariablesInFunctions() throws {
        let source = """
        BONUS: 5
        function: attack ROLL:n {
          result: ROLL + BONUS
        }
        output [attack d20]
        """
        let outputs = try runProgram(source)
        let (dist, _) = outputs[0]
        #expect(dist.minValue == 6)
        #expect(dist.maxValue == 25)
    }

    @Test func sequenceLiteral() throws {
        let outputs = try runProgram("output d{1,2,2,3}")
        let (dist, _) = outputs[0]
        #expect(isClose(dist.outcomes[2]!, 0.5))
        #expect(isClose(dist.outcomes[1]!, 0.25))
        #expect(isClose(dist.outcomes[3]!, 0.25))
    }

    @Test func sequenceRange() throws {
        let outputs = try runProgram("output d{1..4}")
        let (dist, _) = outputs[0]
        #expect(dist.outcomes.count == 4)
        for v in 1...4 {
            #expect(isClose(dist.outcomes[v]!, 0.25))
        }
    }

    @Test func setExplodeDepth() throws {
        let source = """
        set "explode depth" to 1
        output [explode d6]
        """
        let outputs = try runProgram(source)
        let (dist, _) = outputs[0]
        // With depth 1, max is 12 (6+6)
        #expect(dist.maxValue == 12)
    }

    @Test func builtinAbsolute() throws {
        let outputs = try runProgram("output [absolute -3]")
        #expect(outputs[0].0.outcomes == [3: 1.0])
    }

    @Test func builtinHighestOf() throws {
        let outputs = try runProgram("output [highest of d6 and 4]")
        let (dist, _) = outputs[0]
        // min is 4 (since we take the higher of d6 and 4)
        #expect(dist.minValue == 4)
        #expect(dist.maxValue == 6)
    }

    @Test func builtinLowestOf() throws {
        let outputs = try runProgram("output [lowest of d6 and 4]")
        let (dist, _) = outputs[0]
        #expect(dist.minValue == 1)
        #expect(dist.maxValue == 4)
    }

    @Test func builtinMaximumOf() throws {
        let outputs = try runProgram("output [maximum of 3d6]")
        #expect(outputs[0].0.outcomes == [18: 1.0])
    }

    @Test func builtinExplode() throws {
        let outputs = try runProgram("output [explode d6]")
        let (dist, _) = outputs[0]
        // Default depth 2, so max is 18
        #expect(dist.maxValue == 18)
        let sum = dist.outcomes.values.reduce(0, +)
        #expect(isClose(sum, 1.0))
    }

    @Test func stringInterpolation() throws {
        let source = """
        X: 4
        output X named "value is [X]"
        """
        let outputs = try runProgram(source)
        #expect(outputs[0].1 == "value is 4")
    }

    @Test func namedOutput() throws {
        let outputs = try runProgram("output 2d6 named \"two dice\"")
        #expect(outputs[0].1 == "two dice")
    }

    @Test func recursiveFunction() throws {
        let source = """
        function: fib N:n {
          if N <= 1 { result: N }
          result: [fib N - 1] + [fib N - 2]
        }
        output [fib 6]
        """
        let outputs = try runProgram(source)
        #expect(outputs[0].0.outcomes == [8: 1.0])
    }

    @Test func sequenceComparison() throws {
        // {1,2,3} = 2 → count how many elements equal 2 → 1
        let outputs = try runProgram("output {1, 2, 3} = 2")
        #expect(outputs[0].0.outcomes == [1: 1.0])
    }

    @Test func sequenceComparisonMultiple() throws {
        // {2,2,3} = 2 → 2
        let outputs = try runProgram("output {2, 2, 3} = 2")
        #expect(outputs[0].0.outcomes == [2: 1.0])
    }

    @Test func lengthOperator() throws {
        let outputs = try runProgram("output #{1, 2, 3}")
        #expect(outputs[0].0.outcomes == [3: 1.0])
    }

    @Test func accessOperator() throws {
        let outputs = try runProgram("output 1@{10, 20, 30}")
        #expect(outputs[0].0.outcomes == [10: 1.0])
    }

    @Test func diceCollectionAccess() throws {
        // 1@2d6 = highest of 2d6
        let outputs = try runProgram("output 1@2d6")
        let (dist, _) = outputs[0]
        #expect(isClose(dist.mean, 161.0 / 36.0))
    }
}

// MARK: - Error handling

@Suite("Error handling")
struct ErrorHandlingTests {
    func runProgram(_ source: String) throws -> [(Distribution, String)] {
        var lexer = Lexer(source)
        let tokens = try lexer.tokenize()
        var parser = Parser(tokens)
        let program = try parser.parseProgram()
        let interpreter = Interpreter()
        try interpreter.run(program)
        return interpreter.env.outputs
    }

    @Test func booleanAndWithDieErrors() throws {
        #expect(throws: RuntimeError.self) {
            _ = try runProgram("output d6 = 3 & 1")
        }
    }

    @Test func booleanOrWithDieErrors() throws {
        #expect(throws: RuntimeError.self) {
            _ = try runProgram("output d6 = 3 | 0")
        }
    }

    @Test func booleanNotWithDieErrors() throws {
        #expect(throws: RuntimeError.self) {
            _ = try runProgram("output !(d6 > 3)")
        }
    }

    @Test func ifConditionWithDieErrors() throws {
        #expect(throws: RuntimeError.self) {
            _ = try runProgram("if d6 > 3 { output 1 }")
        }
    }

    @Test func booleanWithNumbersWorks() throws {
        let outputs = try runProgram("output 1 & 1")
        #expect(outputs[0].0.outcomes == [1: 1.0])
    }

    @Test func booleanNotWithNumberWorks() throws {
        let outputs = try runProgram("output !0")
        #expect(outputs[0].0.outcomes == [1: 1.0])
    }

    @Test func ifConditionWithNumberWorks() throws {
        let outputs = try runProgram("if 1 { output 42 }")
        #expect(outputs[0].0.outcomes == [42: 1.0])
    }

    @Test func functionWithNTypeCoercesCorrectly() throws {
        // :n parameter receives a die → function invoked per face → numbers inside
        let source = """
        function: test N:n {
          if N > 3 { result: N * 2 }
          result: N
        }
        output [test d6]
        """
        let outputs = try runProgram(source)
        let (dist, _) = outputs[0]
        // Faces 1,2,3 stay, faces 4→8, 5→10, 6→12
        #expect(dist.outcomes[1] != nil)
        #expect(dist.outcomes[2] != nil)
        #expect(dist.outcomes[3] != nil)
        #expect(dist.outcomes[8] != nil)
        #expect(dist.outcomes[10] != nil)
        #expect(dist.outcomes[12] != nil)
    }

    @Test func undefinedVariableErrors() throws {
        #expect(throws: RuntimeError.self) {
            _ = try runProgram("output NOPE")
        }
    }

    @Test func undefinedFunctionErrors() throws {
        #expect(throws: RuntimeError.self) {
            _ = try runProgram("output [nonexistent 1 2 3]")
        }
    }

    @Test func lexerUnterminatedString() throws {
        #expect(throws: LexerError.self) {
            var lexer = Lexer("\"unterminated")
            _ = try lexer.tokenize()
        }
    }

    @Test func lexerUnexpectedCharacter() throws {
        #expect(throws: LexerError.self) {
            var lexer = Lexer("output ~")
            _ = try lexer.tokenize()
        }
    }

    @Test func parserUnexpectedToken() throws {
        #expect(throws: ParseError.self) {
            var lexer = Lexer("+ +")
            let tokens = try lexer.tokenize()
            var parser = Parser(tokens)
            _ = try parser.parseProgram()
        }
    }

    @Test func numberArithmeticStaysNumber() throws {
        let outputs = try runProgram("X: 3 + 4\nif X > 5 { output X }")
        #expect(outputs.count == 1)
        #expect(outputs[0].0.outcomes == [7: 1.0])
    }
}

// MARK: - Formatter

@Suite("Formatter")
struct FormatterTests {
    @Test func csvNormal() {
        let d = Distribution([1: 0.5, 2: 0.5])
        let fmt = Formatter(mode: .normal, format: .csv)
        let output = fmt.format(outputs: [(d, "test")])
        #expect(output.contains("\"test\""))
        #expect(output.contains("#,%"))
        #expect(output.contains("1,50"))
        #expect(output.contains("2,50"))
    }

    @Test func tableNormal() {
        let d = Distribution([1: 0.5, 2: 0.5])
        let fmt = Formatter(mode: .normal, format: .table)
        let output = fmt.format(outputs: [(d, "test")])
        #expect(output.contains("test"))
        #expect(output.contains("50.00%"))
    }

    @Test func atLeastMode() {
        let d = Distribution([1: 0.25, 2: 0.5, 3: 0.25])
        let fmt = Formatter(mode: .atLeast, format: .table)
        let output = fmt.format(outputs: [(d, "test")])
        #expect(output.contains("100.00%"))
    }
}

// MARK: - Helpers

func isClose(_ a: Double, _ b: Double, tolerance: Double = 1e-8) -> Bool {
    abs(a - b) < tolerance
}
