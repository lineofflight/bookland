# Bookland for Elixir

Validate, convert, and hyphenate ISBNs offline in Elixir 1.18+, using the official ISBN ranges. Bookland compiles an embedded snapshot of the International ISBN Agency range table for offline validation, hyphenation, and structural decoding, and includes a pure JSON loader when you want to supply a newer snapshot without mutating global state.

For live book metadata, edition records, and library catalogue lookups, see [isbn.io](https://isbn.io).

## Installation

Add `bookland` to your dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:bookland, "~> 2.0"}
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
#   language: "en"
# }
```

### Validation, Conversion, and Helpers

```elixir
Bookland.valid?("0-8044-2957-x")              # => true
Bookland.valid_10?("0-8044-2957-x")           # => true
Bookland.valid_13?("9798886451740")           # => true
Bookland.valid?("979-0-0065-0001-7")          # => false
Bookland.valid_check_digit?("9790006500017")  # => true
Bookland.clean("ISBN-10: 0-8044-2957-x")      # => "080442957X"
Bookland.check_digit_10("080442957")          # => "X"
Bookland.check_digit_13("978014143951")       # => "8"
Bookland.to_13("0-8044-2957-x")               # => "9780804429573"
Bookland.to_10("978-0-8044-2957-3")           # => "080442957X"
Bookland.hyphenate("0141439513")              # => "0-14-143951-3"
Bookland.language("979-10-375-0000-7")        # => "fr"
```

A number is valid only when it has the right check digit and falls in a range the International ISBN Agency has assigned. Unassigned numbers, such as `979-0` ISMNs for printed music, are not ISBNs. Validity therefore depends on the range snapshot: a number in a newly assigned range is invalid until you update the package or load a fresher `ranges.json`. `Bookland.valid_check_digit?/1` checks shape and check digit alone.

### Errors

Bad check digits are never silently repaired. `Bookland.parse/1` returns `{:error, :not_isbn}` when the input is not shaped like an ISBN, `{:error, :unassigned}` when it is outside the assigned ranges, and `{:error, %Bookland.CheckDigitError{}}` with `given`, `corrected`, and canonical `isbn13` fields when it is inside one with the wrong check digit, so a correction is always an ISBN. `Bookland.parse!/1` unwraps `{:ok, isbn13}` or raises `Bookland.InvalidISBNError`, `Bookland.UnassignedISBNError`, or `Bookland.CheckDigitError`:

```elixir
Bookland.parse("0-8044-2957-3")
# => {:error,
#     %Bookland.CheckDigitError{
#       given: "0804429573",
#       corrected: "080442957X",
#       isbn13: "9780804429573"
#     }}

Bookland.parse("979-0-0065-0001-7")
# => {:error, :unassigned}

Bookland.parse("foucault")
# => {:error, :not_isbn}

Bookland.parse!("979-0-0065-0001-7")
# ** (Bookland.UnassignedISBNError) unassigned ISBN: "979-0-0065-0001-7"
```

### Custom Range Snapshots

`Bookland.Ranges.default/0` returns the immutable range table embedded at compile time. Load a custom `ranges.json` payload from a string or file without mutating `Ranges.default/0`, then pass it as the last argument or call the `Bookland.Ranges` functions, which validate, parse, convert, hyphenate, and decode against that table:

```elixir
{:ok, ranges} = Bookland.Ranges.from_file("/path/to/ranges.json")
ranges.serial
ranges.date
Bookland.Ranges.groups(ranges) # [%Bookland.Group{prefix: "978", group: "0", name: "English language"}, ...]
Bookland.valid?("9780141439518", ranges)
Bookland.parse("9780141439518", ranges)
Bookland.hyphenate("9780141439518", ranges)
Bookland.decode("9780141439518", ranges)
Bookland.Ranges.valid?(ranges, "9780141439518")
Bookland.Ranges.parse(ranges, "9780141439518")
Bookland.Ranges.to_10(ranges, "9780141439518")
Bookland.Ranges.hyphenate(ranges, "9780141439518")
Bookland.Ranges.decode(ranges, "9780141439518")
```

## License

[MIT](https://github.com/lineofflight/bookland/blob/main/LICENSE)
