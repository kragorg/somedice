// MARK: - Expressions

public indirect enum Expression {
    case numberLiteral(Int)
    case sequenceLiteral([SequenceElement])
    case stringLiteral(String)                    // "text with [VAR] interpolation"
    case variableRef(String)
    case unaryOp(UnaryOperator, Expression)
    case binaryOp(BinaryOperator, Expression, Expression)
    case diceOp(Expression?, Expression)          // [count]d<sides>; count is nil for bare `d6`
    case accessOp(Expression, Expression)         // position @ value
    case lengthOp(Expression)                     // #expr
    case functionCall(FunctionCallExpr)
}

public indirect enum SequenceElement {
    case single(Expression)
    case range(Expression, Expression)            // expr..expr
    case repeated(SequenceElement, Expression)     // element:count
}

public enum UnaryOperator: String {
    case negate = "-"
    case booleanNot = "!"
}

public enum BinaryOperator: String {
    case add = "+"
    case subtract = "-"
    case multiply = "*"
    case divide = "/"
    case power = "^"
    case equal = "="
    case notEqual = "!="
    case less = "<"
    case greater = ">"
    case lessEqual = "<="
    case greaterEqual = ">="
    case booleanAnd = "&"
    case booleanOr = "|"
}

/// A function call like `[highest 3 of 4d6]` or `[add A to B]`.
public struct FunctionCallExpr {
    public var words: [String]
    public var arguments: [Expression]
    /// The signature pattern recorded at parse time, e.g. "highest _ of _"
    public var signaturePattern: String = ""
}

// MARK: - Statements

public indirect enum Statement {
    case output(Expression, String?)              // output EXPR [named "label"]
    case assignment(String, Expression)            // VAR: EXPR
    case ifElse(Expression, [Statement], [Statement]?) // if COND { ... } [else { ... }]
    case loop(String, Expression, [Statement])     // loop VAR over SEQ { ... }
    case functionDef(FunctionDef)
    case setDirective(String, Expression)          // set "setting" to VALUE
    case result(Expression)                        // result: EXPR (inside functions)
}

/// Function definition: `function: name PARAM:type word PARAM:type ... { body }`
public struct FunctionDef {
    public var words: [String]
    public var parameters: [FunctionParam]
    public var body: [Statement]

    /// Canonical pattern like "highest _ of _", set by the parser.
    public var signaturePattern: String = ""
}

public struct FunctionParam {
    public var name: String        // The uppercase variable name
    public var type: ParamType     // :n, :d, :s, or none
}

public enum ParamType {
    case number       // :n
    case die          // :d
    case sequence     // :s
    case untyped      // no annotation (defaults to die-like behavior)
}
