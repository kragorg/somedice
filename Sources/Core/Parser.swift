public struct Parser {
    private var tokens: [Token]
    private var pos: Int = 0

    public init(_ tokens: [Token]) {
        self.tokens = tokens
    }

    // MARK: - Helpers

    private var current: Token { tokens[pos] }
    private var currentKind: TokenKind { tokens[pos].kind }

    private mutating func advance() -> Token {
        let t = tokens[pos]
        if pos < tokens.count - 1 { pos += 1 }
        return t
    }

    private mutating func expect(_ kind: TokenKind) throws -> Token {
        guard currentKind == kind else {
            throw ParseError.expected("\(kind)", got: current)
        }
        return advance()
    }

    private func peek(_ offset: Int = 0) -> TokenKind {
        let i = pos + offset
        if i < tokens.count { return tokens[i].kind }
        return .eof
    }

    private func isWord(_ w: String) -> Bool {
        if case .word(let s) = currentKind, s == w { return true }
        return false
    }

    private func isVariable() -> Bool {
        if case .variable = currentKind { return true }
        return false
    }

    // MARK: - Top-level parsing

    public mutating func parseProgram() throws -> [Statement] {
        var statements: [Statement] = []
        while currentKind != .eof {
            statements.append(try parseStatement())
        }
        return statements
    }

    // MARK: - Statements

    private mutating func parseStatement() throws -> Statement {
        // output EXPR [named "label"]
        if isWord("output") {
            return try parseOutput()
        }

        // function: signature { body }
        if isWord("function") {
            return try parseFunctionDef()
        }

        // if COND { ... } [else { ... }]
        if isWord("if") {
            return try parseIf()
        }

        // loop VAR over EXPR { ... }
        if isWord("loop") {
            return try parseLoop()
        }

        // set "setting" to VALUE
        if isWord("set") {
            return try parseSet()
        }

        // result: EXPR
        if isWord("result") {
            return try parseResult()
        }

        // Variable assignment: VAR: EXPR
        if case .variable(let name) = currentKind, peek(1) == .colon {
            _ = advance() // consume variable
            _ = advance() // consume colon
            let expr = try parseExpression()
            return .assignment(name, expr)
        }

        throw ParseError.unexpectedToken(current)
    }

    private mutating func parseOutput() throws -> Statement {
        _ = advance() // consume "output"
        let expr = try parseExpression()
        var label: String? = nil
        if isWord("named") {
            _ = advance()
            if case .string(let s) = currentKind {
                label = s
                _ = advance()
            } else {
                throw ParseError.expected("string after 'named'", got: current)
            }
        }
        return .output(expr, label)
    }

    private mutating func parseFunctionDef() throws -> Statement {
        _ = advance() // consume "function"
        _ = try expect(.colon)

        var words: [String] = []
        var params: [FunctionParam] = []
        var signatureParts: [String] = []

        // Parse signature: interleaved words and PARAM[:type]
        while currentKind != .leftBrace {
            if isVariable() {
                let name = advance()
                guard case .variable(let varName) = name.kind else { fatalError() }
                var paramType: ParamType = .untyped
                if currentKind == .colon {
                    _ = advance()
                    if isWord("n") {
                        paramType = .number
                        _ = advance()
                    } else if isWord("d") || currentKind == .d {
                        paramType = .die
                        _ = advance()
                    } else if isWord("s") {
                        paramType = .sequence
                        _ = advance()
                    } else {
                        throw ParseError.expected("type annotation (n, d, or s)", got: current)
                    }
                }
                params.append(FunctionParam(name: varName, type: paramType))
                signatureParts.append("_")
            } else if case .word(let w) = currentKind {
                words.append(w)
                signatureParts.append(w)
                _ = advance()
            } else if case .number(let n) = currentKind {
                // Numbers in function signatures are treated as words
                words.append("\(n)")
                signatureParts.append("\(n)")
                _ = advance()
            } else {
                throw ParseError.expected("word or parameter in function signature", got: current)
            }
        }

        _ = try expect(.leftBrace)
        let body = try parseBlock()
        _ = try expect(.rightBrace)

        var def = FunctionDef(words: words, parameters: params, body: body)
        def.signaturePattern = signatureParts.joined(separator: " ")
        return .functionDef(def)
    }

    private mutating func parseIf() throws -> Statement {
        _ = advance() // consume "if"
        let condition = try parseExpression()
        _ = try expect(.leftBrace)
        let thenBody = try parseBlock()
        _ = try expect(.rightBrace)
        var elseBody: [Statement]? = nil
        if isWord("else") {
            _ = advance()
            if isWord("if") {
                // else if → nest
                let elseIf = try parseIf()
                elseBody = [elseIf]
            } else {
                _ = try expect(.leftBrace)
                elseBody = try parseBlock()
                _ = try expect(.rightBrace)
            }
        }
        return .ifElse(condition, thenBody, elseBody)
    }

    private mutating func parseLoop() throws -> Statement {
        _ = advance() // consume "loop"
        guard case .variable(let varName) = currentKind else {
            throw ParseError.expected("variable name after 'loop'", got: current)
        }
        _ = advance()
        if !isWord("over") {
            throw ParseError.expected("'over' after loop variable", got: current)
        }
        _ = advance()
        let sequence = try parseExpression()
        _ = try expect(.leftBrace)
        let body = try parseBlock()
        _ = try expect(.rightBrace)
        return .loop(varName, sequence, body)
    }

    private mutating func parseSet() throws -> Statement {
        _ = advance() // consume "set"
        guard case .string(let setting) = currentKind else {
            throw ParseError.expected("string for setting name", got: current)
        }
        _ = advance()
        if !isWord("to") {
            throw ParseError.expected("'to' after setting name", got: current)
        }
        _ = advance()
        // Value can be a string or a number expression
        if case .string(let val) = currentKind {
            _ = advance()
            return .setDirective(setting, .stringLiteral(val))
        }
        let expr = try parseExpression()
        return .setDirective(setting, expr)
    }

    private mutating func parseResult() throws -> Statement {
        _ = advance() // consume "result"
        _ = try expect(.colon)
        let expr = try parseExpression()
        return .result(expr)
    }

    private mutating func parseBlock() throws -> [Statement] {
        var statements: [Statement] = []
        while currentKind != .rightBrace && currentKind != .eof {
            statements.append(try parseStatement())
        }
        return statements
    }

    // MARK: - Expressions (precedence climbing)

    public mutating func parseExpression() throws -> Expression {
        try parseOr()
    }

    // Precedence 1: |
    private mutating func parseOr() throws -> Expression {
        var left = try parseAnd()
        while currentKind == .pipe {
            _ = advance()
            let right = try parseAnd()
            left = .binaryOp(.booleanOr, left, right)
        }
        return left
    }

    // Precedence 2: &
    private mutating func parseAnd() throws -> Expression {
        var left = try parseComparison()
        while currentKind == .ampersand {
            _ = advance()
            let right = try parseComparison()
            left = .binaryOp(.booleanAnd, left, right)
        }
        return left
    }

    // Precedence 3: =, !=, <, >, <=, >=
    private mutating func parseComparison() throws -> Expression {
        var left = try parseAddSub()
        while true {
            let op: BinaryOperator
            switch currentKind {
            case .equal: op = .equal
            case .notEqual: op = .notEqual
            case .less: op = .less
            case .greater: op = .greater
            case .lessEqual: op = .lessEqual
            case .greaterEqual: op = .greaterEqual
            default: return left
            }
            _ = advance()
            let right = try parseAddSub()
            left = .binaryOp(op, left, right)
        }
    }

    // Precedence 4: +, -
    private mutating func parseAddSub() throws -> Expression {
        var left = try parseMulDiv()
        while currentKind == .plus || currentKind == .minus {
            let op: BinaryOperator = currentKind == .plus ? .add : .subtract
            _ = advance()
            let right = try parseMulDiv()
            left = .binaryOp(op, left, right)
        }
        return left
    }

    // Precedence 5: *, /
    private mutating func parseMulDiv() throws -> Expression {
        var left = try parsePower()
        while currentKind == .star || currentKind == .slash {
            let op: BinaryOperator = currentKind == .star ? .multiply : .divide
            _ = advance()
            let right = try parsePower()
            left = .binaryOp(op, left, right)
        }
        return left
    }

    // Precedence 6: ^ (right-associative)
    private mutating func parsePower() throws -> Expression {
        let left = try parseUnary()
        if currentKind == .caret {
            _ = advance()
            let right = try parsePower() // right-associative
            return .binaryOp(.power, left, right)
        }
        return left
    }

    // Precedence 7: unary -, !, #
    private mutating func parseUnary() throws -> Expression {
        if currentKind == .minus {
            _ = advance()
            let operand = try parseUnary()
            return .unaryOp(.negate, operand)
        }
        if currentKind == .bang {
            _ = advance()
            let operand = try parseUnary()
            return .unaryOp(.booleanNot, operand)
        }
        if currentKind == .hash {
            _ = advance()
            let operand = try parseAccess()
            return .lengthOp(operand)
        }
        return try parseAccess()
    }

    // @ operator (left-associative, between unary and dice)
    private mutating func parseAccess() throws -> Expression {
        var left = try parseDice()
        while currentKind == .at {
            _ = advance()
            let right = try parseDice()
            left = .accessOp(left, right)
        }
        return left
    }

    // Precedence 8: d operator (highest binary precedence)
    // NdX where N is optional
    private mutating func parseDice() throws -> Expression {
        // Check for bare `d` at the start (no count, e.g., `d6`)
        if currentKind == .d {
            _ = advance()
            let sides = try parseAtom()
            return .diceOp(nil, sides)
        }

        let left = try parseAtom()

        // Check for `N d X` pattern
        if currentKind == .d {
            _ = advance()
            let sides = try parseAtom()
            return .diceOp(left, sides)
        }

        return left
    }

    // MARK: - Atoms

    private mutating func parseAtom() throws -> Expression {
        switch currentKind {
        case .number(let n):
            _ = advance()
            return .numberLiteral(n)

        case .variable(let name):
            _ = advance()
            return .variableRef(name)

        case .string(let s):
            _ = advance()
            return .stringLiteral(s)

        case .leftParen:
            _ = advance()
            let expr = try parseExpression()
            _ = try expect(.rightParen)
            return expr

        case .leftBrace:
            return try parseSequenceLiteral()

        case .leftBracket:
            return try parseFunctionCall()

        case .d:
            // bare `d` followed by atom (e.g., `d6`)
            _ = advance()
            let sides = try parseAtom()
            return .diceOp(nil, sides)

        default:
            throw ParseError.unexpectedToken(current)
        }
    }

    // MARK: - Sequence literal: { elements }

    private mutating func parseSequenceLiteral() throws -> Expression {
        _ = try expect(.leftBrace)
        var elements: [SequenceElement] = []
        if currentKind != .rightBrace {
            elements.append(try parseSequenceElement())
            while currentKind == .comma {
                _ = advance()
                elements.append(try parseSequenceElement())
            }
        }
        _ = try expect(.rightBrace)
        return .sequenceLiteral(elements)
    }

    private mutating func parseSequenceElement() throws -> SequenceElement {
        let first = try parseExpression()

        // Check for range: expr..expr
        if currentKind == .dotDot {
            _ = advance()
            let second = try parseExpression()
            let rangeElem = SequenceElement.range(first, second)
            // Check for repetition: {1..3:2}
            if currentKind == .colon {
                _ = advance()
                let count = try parseExpression()
                return .repeated(rangeElem, count)
            }
            return rangeElem
        }

        // Check for repetition: expr:count
        if currentKind == .colon {
            _ = advance()
            let count = try parseExpression()
            return .repeated(.single(first), count)
        }

        return .single(first)
    }

    // MARK: - Function call: [word EXPR word EXPR ...]

    private mutating func parseFunctionCall() throws -> Expression {
        _ = try expect(.leftBracket)

        var words: [String] = []
        var arguments: [Expression] = []
        var signatureParts: [String] = []

        // Parse the interleaved words and expressions, recording the order.
        while currentKind != .rightBracket && currentKind != .eof {
            if case .word(let w) = currentKind {
                words.append(w)
                signatureParts.append(w)
                _ = advance()
            } else {
                arguments.append(try parseExpression())
                signatureParts.append("_")
            }
        }

        _ = try expect(.rightBracket)
        var call = FunctionCallExpr(words: words, arguments: arguments)
        call.signaturePattern = signatureParts.joined(separator: " ")
        return .functionCall(call)
    }
}

// MARK: - Errors

public enum ParseError: Error, CustomStringConvertible {
    case expected(String, got: Token)
    case unexpectedToken(Token)

    public var description: String {
        switch self {
        case .expected(let what, let got):
            return "Expected \(what), got '\(got.kind)' at position \(got.position)"
        case .unexpectedToken(let tok):
            return "Unexpected token '\(tok.kind)' at position \(tok.position)"
        }
    }
}
