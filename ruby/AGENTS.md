# Bookland Ruby Gem

- Target: Ruby >= 3.2, zero runtime dependencies, `frozen_string_literal: true`, immutable `Data.define` value types.
- Version: `Bookland::VERSION` in `lib/bookland/version.rb` uses plain SemVer (`5.0.0`), with patch bumps for range updates.
- Embedded ranges: `lib/bookland/data/ranges.json` must match root `../../ranges.json` byte for byte.
- API: `Bookland.parse`, `Bookland::ISBN` (`parse`, `valid?`, `valid_10?`, `valid_13?`, `valid_check_digit?`, `clean`, `check_digit_10`, `check_digit_13`, `hyphenate`, `language`, `#to_s`, `#to_10`, `#assigned?`, `#language`), `Bookland::Ranges` (`default`, `from_json`, `from_file`, `#groups`, `#hyphenate`, `#valid?`, `#valid_10?`, `#valid_13?`, `#parse`, `#decode`), `Bookland::Group`, and `Bookland::Error` (`InvalidISBN`, `UnassignedISBN`, `InvalidCheckDigit`).
- Validity: `valid?`, `valid_10?`, `valid_13?`, `parse` and `decode` need an assigned range and take the snapshot from `ranges:` or the receiving `Ranges`; `valid_check_digit?` never reads ranges. `parse` checks shape, then assignment, then check digit.
- Types & style: inline RBS annotations across `lib/` (with `Data.define` shims in `sig/`) checked by Steep, plus RuboCop (`rubocop-shopify` preset with `def self.` class methods).
- Commands: `bundle exec rake` (runs `rubocop`, `steep`, and `test`), `bundle exec rubocop`, `bundle exec steep check`, `bundle exec rake test`, and `gem build bookland.gemspec`.
