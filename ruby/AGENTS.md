# Bookland Ruby Gem

- Target: Ruby >= 3.2, zero runtime dependencies, `frozen_string_literal: true`, immutable `Data.define` value types.
- Version: `Bookland::VERSION` in `lib/bookland/version.rb` uses plain SemVer (`4.0.0`), with patch bumps for range updates.
- Embedded ranges: `lib/bookland/data/ranges.json` must match root `../../ranges.json` byte for byte.
- API: `Bookland.parse`, `Bookland::ISBN` (`parse`, `valid?`, `valid_10?`, `valid_13?`, `clean`, `check_digit_10`, `check_digit_13`, `hyphenate`, `language`, `#to_s`, `#to_10`, `#assigned?`, `#language`), `Bookland::Ranges` (`default`, `from_json`, `from_file`, `#hyphenate`, `#decode`), and `Bookland::Error` (`InvalidISBN`, `InvalidCheckDigit`).
- Commands: `bundle exec rake test` (or `ruby -Ilib:test -e 'Dir.glob("test/**/*_test.rb").sort.each { require_relative _1 }'`) and `gem build bookland.gemspec`.
