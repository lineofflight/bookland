# Bookland for Elixir

Zero-dependency, immutable, offline ISBN-10 and ISBN-13 library for Elixir 1.18+. Bookland compiles an embedded snapshot of the International ISBN Agency range table for offline hyphenation and structural decoding, and includes a pure JSON loader when you want to supply a newer snapshot without mutating global state.

For live book metadata, edition records, and library catalogue lookups, see [isbn.io](https://isbn.io).

## Installation

Add `bookland` to your dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:bookland, "~> 1.0"}
  ]
end
```

## Usage

```elixir
{:ok, isbn13} = Bookland.parse("ISBN 978-0-14-143951-8")
isbn13
# => "9780141439518"

Bookland.decode("ISBN 978-0-14-143951-8")
# => %Bookland.ISBN{
#   isbn13: "9780141439518",
#   isbn10: "0141439513",
#   hyphenated: "978-0-14-143951-8",
#   prefix: "978",
#   group: "0",
#   group_name: "English language",
#   registrant: "14",
#   publication: "143951",
#   check_digit: "8",
#   assigned: true,
#   language: "en"
# }
```

### Validation, Conversion, and Helpers

```elixir
Bookland.valid?("0-8044-2957-x")              # => true
Bookland.valid_10?("0-8044-2957-x")           # => true
Bookland.valid_13?("9798886451740")           # => true
Bookland.clean("ISBN-10: 0-8044-2957-x")      # => "080442957X"
Bookland.check_digit_10("080442957")          # => "X"
Bookland.check_digit_13("978014143951")       # => "8"
Bookland.to_13("0-8044-2957-x")               # => "9780804429573"
Bookland.to_10("978-0-8044-2957-3")           # => "080442957X"
Bookland.hyphenate("0141439513")              # => "0-14-143951-3"
Bookland.language("979-10-375-0000-7")        # => "fr"
```

### Errors

Bad check digits are never silently repaired. `Bookland.parse/1` returns `{:error, %Bookland.CheckDigitError{}}` with `given`, `corrected`, and canonical `isbn13` fields, or `{:error, :not_isbn}` when the input is not shaped like an ISBN. `Bookland.parse!/1` unwraps `{:ok, isbn13}` or raises `Bookland.CheckDigitError` / `Bookland.InvalidISBNError`:

```elixir
Bookland.parse("0-8044-2957-3")
# => {:error,
#     %Bookland.CheckDigitError{
#       given: "0804429573",
#       corrected: "080442957X",
#       isbn13: "9780804429573"
#     }}

Bookland.parse("foucault")
# => {:error, :not_isbn}
```

### Custom Range Snapshots

`Bookland.Ranges.default/0` returns the immutable range table embedded at compile time. Load a custom `ranges.json` payload from a string or file without mutating `Ranges.default/0`:

```elixir
{:ok, ranges} = Bookland.Ranges.from_file("/path/to/ranges.json")
ranges.serial
ranges.date
Bookland.hyphenate("9780141439518", ranges)
Bookland.decode("9780141439518", ranges)
Bookland.Ranges.hyphenate(ranges, "9780141439518")
Bookland.Ranges.decode(ranges, "9780141439518")
```

## Versioning

`bookland` follows plain SemVer (`MAJOR.MINOR.PATCH`). Refreshes to the embedded International ISBN Agency `ranges.json` snapshot ship as patch version bumps.

## License

MIT.
