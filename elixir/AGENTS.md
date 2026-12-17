# Bookland Elixir Package

- Target: Elixir >= 1.18, zero runtime or dev dependencies (uses stdlib `JSON`), strictly offline and immutable structs.
- Version: `1.0.0` in `mix.exs` using plain SemVer, with patch bumps for range updates.
- Embedded ranges: `priv/ranges.json` (compiled into `Bookland.Ranges.default/0` with `@external_resource`) must match root `../ranges.json` byte for byte.
- API: `Bookland` (`clean/1`, `check_digit_10/1`, `check_digit_13/1`, `valid_10?/1`, `valid_13?/1`, `valid?/1`, `parse/1`, `parse!/1`, `to_13/1`, `to_10/1`, `hyphenate/1..2`, `decode/1..2`, `language/1`), `Bookland.ISBN`, `Bookland.Group`, `Bookland.Ranges` (`default/0`, `from_json/1`, `from_json!/1`, `from_file/1`, `from_file!/1`, `groups/1`, `hyphenate/2`, `decode/2`), `Bookland.CheckDigitError`, `Bookland.InvalidISBNError`, and `Bookland.RangesError`.
- Commands: `mix compile --warnings-as-errors`, `mix format --check-formatted`, and `mix test`.
