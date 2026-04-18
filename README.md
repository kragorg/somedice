# somedice

An offline [AnyDice](https://anydice.com)-compatible dice probability calculator.

somedice parses AnyDice programs and computes exact probability
distributions locally, with no network access required. It implements
the AnyDice language including dice arithmetic, user-defined functions
with type coercion (`:n`, `:d`, `:s`), recursion, sequences, loops, and
conditionals.

## Usage

```
somedice [--mode <mode>] [--export] <file>
```

`<file>` is a path to a `.dice` file, or `-` to read from stdin.

```
$ somedice examples/explode.dice
6k3 (26.51 / 8.23)
   3    0.00%
   4    0.00%
   5    0.00%
  ...
  24    6.20%  ██
  25    5.61%  ██
  ...

$ echo 'output [highest 3 of 4d6]' | somedice -
output (12.24 / 2.85)
   3    0.08%
   4    0.31%
   5    0.77%
  ...

$ somedice --export --mode at-least examples/warlock.dice
"2x Weapon Attack (+9, 1d8+7)",16.099999999999998,7.930636796626108,0,30
#,%
0,100.0
8,91.0
...
```

### Options

| Flag | Description |
|------|-------------|
| `--mode <mode>` | Display mode: `normal` (default), `at-least`, `at-most`, `transposed`, `summary` |
| `--export` | Output in CSV format (matches AnyDice's export format) |

## Language

somedice implements the [AnyDice documentation](https://anydice.com/docs/) syntax. A quick overview:

```
\ comments are enclosed in backslashes \

\ variables are UPPERCASE \
BONUS: 5
DAMAGE: 1d8 + BONUS

\ output a distribution \
output DAMAGE named "Longsword"

\ functions \
function: attack ROLL:n vs AC:n {
  if ROLL + BONUS >= AC { result: DAMAGE }
  result: 0
}
output [attack d20 vs 15] named "Attack vs AC 15"

\ loops \
loop N over {1..4} {
  output Nd6 named "[N]d6"
}

\ built-in functions \
output [highest 3 of 4d6] named "4d6 drop lowest"
output [explode d6] named "Exploding d6"
output [lowest of d20 and d20] named "Disadvantage"

\ sequences \
output d{1, 2, 2, 3}          \ custom die \
output d{1..6}                 \ same as d6 \

\ settings \
set "explode depth" to 5
set "maximum function depth" to 20
set "position order" to "lowest first"
```

### Parameter types

Function parameters control how dice arguments are handled:

- **`:n`** (number) — If a die is passed, the function is invoked once per face. Results are weighted by probability to produce a new distribution.
- **`:d`** (die) — Numbers are promoted to single-value dice.
- **`:s`** (sequence) — If a dice collection is passed, the function is invoked for every possible sorted roll. Results are weighted to produce a new distribution.

### Built-in functions

`[absolute N]`, `[SEQ contains N]`, `[count VALS in SEQ]`, `[explode DIE]`, `[highest N of DICE]`, `[lowest N of DICE]`, `[middle N of DICE]`, `[highest of A and B]`, `[lowest of A and B]`, `[maximum of DIE]`, `[reverse SEQ]`, `[sort SEQ]`

## Building

Requires [Nix](https://nixos.org) with flakes enabled.

```bash
# Development build
nix develop --command swift build

# Release build
nix develop --command swift build -c release

# Run directly via Nix
nix run . -- examples/dnd3rd.dice

# Install to Nix profile
nix profile install .
```

### Tests

Tests use Swift Testing and require Swift 6+ (system Swift, not the Nix devShell):

```bash
swift test
```

## License

CC0
