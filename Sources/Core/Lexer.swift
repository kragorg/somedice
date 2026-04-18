public enum TokenKind: Equatable, CustomStringConvertible {
    // Literals
    case number(Int)
    case string(String)         // "quoted string" (may contain [VAR] interpolation markers)

    // Identifiers
    case variable(String)       // UPPERCASE_WORDS
    case word(String)           // lowercase words (function name parts, keywords)

    // Operators
    case plus, minus, star, slash, caret
    case at, hash
    case equal, notEqual, less, greater, lessEqual, greaterEqual
    case ampersand, pipe, bang
    case d                      // the d operator

    // Punctuation
    case leftParen, rightParen
    case leftBrace, rightBrace
    case leftBracket, rightBracket
    case comma, colon, dotDot

    // Special
    case eof

    public var description: String {
        switch self {
        case .number(let n): return "number(\(n))"
        case .string(let s): return "string(\"\(s)\")"
        case .variable(let v): return "var(\(v))"
        case .word(let w): return "word(\(w))"
        case .plus: return "+"
        case .minus: return "-"
        case .star: return "*"
        case .slash: return "/"
        case .caret: return "^"
        case .at: return "@"
        case .hash: return "#"
        case .equal: return "="
        case .notEqual: return "!="
        case .less: return "<"
        case .greater: return ">"
        case .lessEqual: return "<="
        case .greaterEqual: return ">="
        case .ampersand: return "&"
        case .pipe: return "|"
        case .bang: return "!"
        case .d: return "d"
        case .leftParen: return "("
        case .rightParen: return ")"
        case .leftBrace: return "{"
        case .rightBrace: return "}"
        case .leftBracket: return "["
        case .rightBracket: return "]"
        case .comma: return ","
        case .colon: return ":"
        case .dotDot: return ".."
        case .eof: return "EOF"
        }
    }
}

public struct Token: CustomStringConvertible {
    public let kind: TokenKind
    public let position: Int     // byte offset in source

    public var description: String { kind.description }
}

public struct Lexer {
    private let source: [Character]
    private var pos: Int = 0

    public init(_ source: String) {
        self.source = Array(source)
    }

    public mutating func tokenize() throws -> [Token] {
        var tokens: [Token] = []
        while pos < source.count {
            skipWhitespace()
            if pos >= source.count { break }

            let start = pos
            let ch = source[pos]

            // Comments: \ ... \
            if ch == "\\" {
                pos += 1
                while pos < source.count && source[pos] != "\\" {
                    pos += 1
                }
                if pos < source.count { pos += 1 } // skip closing \
                continue
            }

            // Numbers
            if ch.isNumber {
                let n = readNumber()
                tokens.append(Token(kind: .number(n), position: start))
                continue
            }

            // Strings
            if ch == "\"" {
                let s = try readString()
                tokens.append(Token(kind: .string(s), position: start))
                continue
            }

            // Identifiers and keywords
            if ch.isLetter || ch == "_" {
                // Special handling for 'd' — the dice operator when followed by digit, (, or {
                if (ch == "d" || ch == "D") && pos + 1 < source.count {
                    let next = source[pos + 1]
                    if next.isNumber || next == "(" || next == "{" {
                        tokens.append(Token(kind: .d, position: start))
                        pos += 1
                        continue
                    }
                }
                let ident = readIdentifier()
                if ident == "d" {
                    tokens.append(Token(kind: .d, position: start))
                } else if ident.allSatisfy({ $0.isUppercase || $0 == "_" || $0.isNumber }) && ident.first!.isUppercase {
                    tokens.append(Token(kind: .variable(ident), position: start))
                } else {
                    tokens.append(Token(kind: .word(ident.lowercased()), position: start))
                }
                continue
            }

            // Two-character operators
            if ch == "!" && pos + 1 < source.count && source[pos + 1] == "=" {
                tokens.append(Token(kind: .notEqual, position: start))
                pos += 2
                continue
            }
            if ch == "<" && pos + 1 < source.count && source[pos + 1] == "=" {
                tokens.append(Token(kind: .lessEqual, position: start))
                pos += 2
                continue
            }
            if ch == ">" && pos + 1 < source.count && source[pos + 1] == "=" {
                tokens.append(Token(kind: .greaterEqual, position: start))
                pos += 2
                continue
            }
            if ch == "." && pos + 1 < source.count && source[pos + 1] == "." {
                tokens.append(Token(kind: .dotDot, position: start))
                pos += 2
                continue
            }

            // Single-character operators and punctuation
            pos += 1
            switch ch {
            case "+": tokens.append(Token(kind: .plus, position: start))
            case "-": tokens.append(Token(kind: .minus, position: start))
            case "*": tokens.append(Token(kind: .star, position: start))
            case "/": tokens.append(Token(kind: .slash, position: start))
            case "^": tokens.append(Token(kind: .caret, position: start))
            case "@": tokens.append(Token(kind: .at, position: start))
            case "#": tokens.append(Token(kind: .hash, position: start))
            case "=": tokens.append(Token(kind: .equal, position: start))
            case "<": tokens.append(Token(kind: .less, position: start))
            case ">": tokens.append(Token(kind: .greater, position: start))
            case "&": tokens.append(Token(kind: .ampersand, position: start))
            case "|": tokens.append(Token(kind: .pipe, position: start))
            case "!": tokens.append(Token(kind: .bang, position: start))
            case "(": tokens.append(Token(kind: .leftParen, position: start))
            case ")": tokens.append(Token(kind: .rightParen, position: start))
            case "{": tokens.append(Token(kind: .leftBrace, position: start))
            case "}": tokens.append(Token(kind: .rightBrace, position: start))
            case "[": tokens.append(Token(kind: .leftBracket, position: start))
            case "]": tokens.append(Token(kind: .rightBracket, position: start))
            case ",": tokens.append(Token(kind: .comma, position: start))
            case ":": tokens.append(Token(kind: .colon, position: start))
            default:
                throw LexerError.unexpectedCharacter(ch, position: start)
            }
        }
        tokens.append(Token(kind: .eof, position: pos))
        return tokens
    }

    private mutating func skipWhitespace() {
        while pos < source.count && (source[pos].isWhitespace || source[pos].isNewline) {
            pos += 1
        }
    }

    private mutating func readNumber() -> Int {
        var n = 0
        while pos < source.count && source[pos].isNumber {
            n = n * 10 + source[pos].wholeNumberValue!
            pos += 1
        }
        return n
    }

    private mutating func readString() throws -> String {
        pos += 1 // skip opening "
        var result = ""
        while pos < source.count && source[pos] != "\"" {
            result.append(source[pos])
            pos += 1
        }
        if pos >= source.count {
            throw LexerError.unterminatedString
        }
        pos += 1 // skip closing "
        return result
    }

    private mutating func readIdentifier() -> String {
        var result = ""
        while pos < source.count && (source[pos].isLetter || source[pos] == "_" || source[pos].isNumber) {
            // Stop before 'd' followed by a digit — that's the dice operator
            if (source[pos] == "d" || source[pos] == "D") && !result.isEmpty
                && pos + 1 < source.count && source[pos + 1].isNumber {
                break
            }
            result.append(source[pos])
            pos += 1
        }
        return result
    }
}

public enum LexerError: Error, CustomStringConvertible {
    case unexpectedCharacter(Character, position: Int)
    case unterminatedString

    public var description: String {
        switch self {
        case .unexpectedCharacter(let ch, let pos):
            return "Unexpected character '\(ch)' at position \(pos)"
        case .unterminatedString:
            return "Unterminated string literal"
        }
    }
}
