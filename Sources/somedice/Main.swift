import ArgumentParser
import Core
import Foundation

@main
struct SomeDice: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "somedice",
        abstract: "AnyDice-compatible dice probability calculator"
    )

    @Argument(help: "Path to .dice file, or - for stdin")
    var file: String

    @Option(name: .long, help: "Display mode: normal, at-least, at-most, transposed, summary")
    var mode: String = "normal"

    @Flag(name: .long, help: "Output in CSV format")
    var export: Bool = false

    func run() throws {
        let source: String
        if file == "-" {
            source = readStdin()
        } else {
            source = try String(contentsOfFile: file, encoding: .utf8)
        }

        // Lex
        var lexer = Lexer(source)
        let tokens = try lexer.tokenize()

        // Parse
        var parser = Parser(tokens)
        let program = try parser.parseProgram()

        // Interpret
        let interpreter = Interpreter()
        try interpreter.run(program)

        // Print warnings
        for warning in interpreter.env.warnings {
            FileHandle.standardError.write(Data("warning: \(warning)\n".utf8))
        }

        // Format output
        guard let outputMode = OutputMode(rawValue: mode) else {
            throw ValidationError("Unknown mode: \(mode). Use: normal, at-least, at-most, transposed, summary")
        }
        let fmt = Formatter(mode: outputMode, format: export ? .csv : .table)
        let result = fmt.format(outputs: interpreter.env.outputs)
        print(result, terminator: "")
    }

    private func readStdin() -> String {
        var data = Data()
        let buf = UnsafeMutablePointer<UInt8>.allocate(capacity: 4096)
        defer { buf.deallocate() }
        while true {
            let n = fread(buf, 1, 4096, stdin)
            if n == 0 { break }
            data.append(buf, count: n)
        }
        return String(data: data, encoding: .utf8) ?? ""
    }
}
