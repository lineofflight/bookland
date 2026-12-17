# Bookland Ruby Gem

- Target: Ruby >= 3.2, zero runtime dependencies, `frozen_string_literal: true`, immutable `Data.define` value types.
- Version: `Bookland::VERSION` in `lib/bookland/version.rb` uses plain SemVer (`4.0.0`), with patch bumps for range updates.
- Embedded ranges: `lib/bookland/data/ranges.json` must match root `../../ranges.json` byte for byte.
- API: `Bookland.parse`, `Bookland::ISBN` (`parse`, `valid?`, `valid_10?`, `valid_13?`, `clean`, `check_digit_10`, `check_digit_13`, `hyphenate`, `language`, `#to_s`, `#to_10`, `#assigned?`, `#language`), `Bookland::Ranges` (`default`, `from_json`, `from_file`, `#groups`, `#hyphenate`, `#decode`), `Bookland::Group`, and `Bookland::Error` (`InvalidISBN`, `InvalidCheckDigit`).
- Types & style: inline RBS annotations across `lib/` (with `Data.define` shims in `sig/`) checked by Steep, plus RuboCop (`rubocop-shopify` preset with `def self.` class methods).
- Commands: `bundle exec rake` (runs `rubocop`, `steep`, and `test`), `bundle exec rubocop`, `bundle exec steep check`, `bundle exec rake test`, and `gem build bookland.gemspec`.
