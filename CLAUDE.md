# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build & Test Commands

```bash
# Build (uses Nix devShell for Swift 5.10 toolchain)
nix develop --command swift build

# Release build
nix develop --command swift build -c release

# Run tests (use system Swift directly — NOT nix — since Swift Testing requires Swift 6+)
swift test

# Run a single test
swift test --filter testName

# Run a test suite
swift test --filter "SuiteName"

# Run the CLI
nix develop --command .build/debug/somedice examples/explode.dice
nix develop --command .build/debug/somedice --export --mode at-least examples/dnd3rd.dice
echo 'output 3d6' | nix develop --command .build/debug/somedice -

# Run via Nix (builds release automatically)
nix run . -- examples/dnd3rd.dice
```

## Architecture

somedice is an offline AnyDice-compatible dice probability calculator. It interprets `.dice` files and computes exact probability distributions.

**Pipeline**: Source text → `Lexer` → `[Token]` → `Parser` → `[Statement]` (AST) → `Interpreter` → `[(Distribution, label)]` → `Formatter` → output

Tests use Swift Testing (`import Testing`, `@Suite`, `@Test`, `#expect`) in `Tests/CoreTests/`. The test target is `CoreTests` and covers `Distribution` and the full interpreter pipeline.

### Core library (`Sources/Core/`)

- **Distribution.swift** — The central data type: `Distribution` maps `[Int: Double]` (outcome → probability). All arithmetic/comparison/boolean ops work by enumerating outcome pairs. `DiceCollection` wraps an individual die + count to support positional access (`@`, `[highest N of NdX]`) by enumerating sorted rolls.
- **Lexer.swift** — Tokenizer. Special handling: `d` followed by digit/paren/brace splits into the dice operator token; uppercase identifiers stop before `d` + digit (so `Nd6` lexes as variable `N`, `d`, number `6`).
- **AST.swift** — Expression and statement node types. Function signatures use a pattern string like `"highest _ of _"` where `_` marks argument positions.
- **Parser.swift** — Recursive descent. Operator precedence (lowest→highest): `|`, `&`, comparisons, `+`/`-`, `*`/`/`, `^`, unary, `@`, `d`. Function calls are `[words and expressions]` with signature pattern recorded at parse time.
- **Interpreter.swift** — Tree-walking evaluator. Key semantics:
  - Number op Number stays as `.number` (not promoted to distribution) — critical for `if`/`&`/`|` which reject dice operands.
  - `:n` parameter + die argument → function invoked per face, results weighted by probability.
  - `:s` parameter + dice collection → function invoked per sorted roll outcome.
  - `Environment` has parent-chain scoping so functions access global variables.
- **Environment.swift** — `Environment` class: holds variables, functions, outputs, warnings, and settings. Parent-chain scoping via `childScope()`/`mergeBack(from:)`.
- **Builtins.swift** — Built-in functions registered by signature pattern (e.g., `"explode _"`, `"highest _ of _"`).
- **Formatter.swift** — Text table or CSV output. Modes: normal, at-least, at-most, transposed, summary.

### Executable (`Sources/somedice/`)

- **Main.swift** — ArgumentParser CLI. Accepts file path or `-` for stdin, `--mode`, `--export`.

### Type system

`Value` is the runtime type: `.number(Int)`, `.die(Distribution)`, `.dice(DiceCollection)`, `.sequence([Int])`. The `.dice` variant preserves collection structure (individual die + count) so that `@` and `[highest/lowest/middle N of NdX]` can enumerate sorted rolls rather than just seeing the sum distribution.

## AnyDice Language Reference

The `.dice` language follows [AnyDice](https://anydice.com/docs/) syntax. Key features: `\backslash comments\`, `UPPERCASE` variables, `output EXPR named "label"`, `function: name PARAM:type { body }` with `:n`/`:d`/`:s` type annotations, `loop VAR over SEQ { }`, `if/else`, `set "setting" to value`, `result: EXPR`.
