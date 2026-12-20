# Bookland Elixir Package

- Target: Elixir >= 1.18, zero runtime or dev dependencies (uses stdlib `JSON`), strictly offline and immutable structs.
- Version: `2.0.0` in `mix.exs` using plain SemVer, with patch bumps for range updates.
- Embedded ranges: `priv/ranges.json` (compiled into `Bookland.Ranges.default/0` with `@external_resource`) must match root `../ranges.json` byte for byte.
- API: `Bookland` (`clean/1`, `check_digit_10/1`, `check_digit_13/1`, `valid_check_digit?/1`, `valid_10?/1..2`, `valid_13?/1..2`, `valid?/1..2`, `parse/1..2`, `parse!/1..2`, `to_13/1..2`, `to_10/1..2`, `hyphenate/1..2`, `decode/1..2`, `language/1`; the optional last argument is a `%Bookland.Ranges{}`), `Bookland.ISBN`, `Bookland.Group`, `Bookland.Ranges` (`default/0`, `from_json/1`, `from_json!/1`, `from_file/1`, `from_file!/1`, `groups/1`, `valid_10?/2`, `valid_13?/2`, `valid?/2`, `parse/2`, `parse!/2`, `to_13/2`, `to_10/2`, `hyphenate/2`, `decode/2`), `Bookland.CheckDigitError`, `Bookland.InvalidISBNError`, `Bookland.UnassignedISBNError`, and `Bookland.RangesError`.
- Validity: `valid?`, `parse`, `to_13`, `to_10`, and `decode` accept only numbers in an assigned range (the `Bookland.Ranges.default/0` snapshot or the given `%Bookland.Ranges{}`). `parse` returns `{:error, :not_isbn}`, then `{:error, :unassigned}`, then `{:error, %Bookland.CheckDigitError{}}`, so a correction is always an ISBN. `valid_check_digit?/1` checks shape and check digit alone.
- Commands: `mix compile --warnings-as-errors`, `mix format --check-formatted`, and `mix test`.
