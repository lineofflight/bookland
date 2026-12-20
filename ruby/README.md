# Bookland for Ruby

Immutable, offline ISBN-10 and ISBN-13 library for Ruby 3.2+. Bookland ships an embedded snapshot of the International ISBN Agency range table for offline hyphenation and structural decoding, with an explicit JSON loader when you want to supply a newer snapshot without mutating global state.

For live book metadata, edition records, and library catalogue lookups, see [isbn.io](https://isbn.io).

## Installation

```ruby
gem "bookland"
```

## Usage

```ruby
require "bookland"

isbn = Bookland.parse("ISBN 978-0-14-143951-8")
isbn.isbn13                  # => "9780141439518"
isbn.to_s                    # => "9780141439518"
isbn.to_s(hyphenated: true)  # => "978-0-14-143951-8"
isbn.to_10                   # => "0141439513"
isbn.to_10(hyphenated: true) # => "0-14-143951-3"
isbn.prefix                  # => "978"
isbn.group                   # => "0"
isbn.group_name              # => "English language"
isbn.registrant              # => "14"
isbn.publication             # => "143951"
isbn.check_digit             # => "8"
isbn.assigned?               # => true
isbn.language                # => "en"
```

`Bookland::ISBN` is an immutable `Data.define` value object. Both ISBN-10 and ISBN-13 inputs normalize to canonical 13-digit ISBN-13 values on parse (`to_10` returns `nil` for `979` prefixes). `assigned?` is always true for a parsed ISBN.

### Validation and Helpers

```ruby
Bookland::ISBN.valid?("0-8044-2957-x")                # => true
Bookland::ISBN.valid_10?("0-8044-2957-x")             # => true
Bookland::ISBN.valid_13?("9798886451740")             # => true
Bookland::ISBN.valid?("979-0-0065-0001-7")            # => false
Bookland::ISBN.valid_check_digit?("979-0-0065-0001-7") # => true
Bookland::ISBN.clean("ISBN-10: 0-8044-2957-x")        # => "080442957X"
Bookland::ISBN.check_digit_10("080442957")            # => "X"
Bookland::ISBN.check_digit_13("978014143951")         # => "8"
Bookland::ISBN.hyphenate("0141439513")                # => "0-14-143951-3"
Bookland::ISBN.language("979-10-375-0000-7")          # => "fr"
```

A number is valid only when it has the right check digit and falls in a range the International ISBN Agency has assigned. Unassigned numbers, such as `979-0` ISMNs for printed music, are not ISBNs. Validity therefore depends on the range snapshot: a number in a newly assigned range is invalid until you update the gem or load a fresher `ranges.json`. `valid_check_digit?` checks shape and check digit alone.

### Errors

`Bookland.parse` raises one of three `Bookland::Error` subclasses:

- `Bookland::InvalidISBN` when the input is not shaped like an ISBN.
- `Bookland::UnassignedISBN` when it is shaped like one but lies outside the assigned ranges, whatever its check digit.
- `Bookland::InvalidCheckDigit` when it is in an assigned range with the wrong check digit. It carries `given`, `corrected`, and canonical `isbn13` attributes, and `corrected` is always a real ISBN. Bad check digits are never silently repaired.

```ruby
begin
  Bookland.parse("0-8044-2957-3")
rescue Bookland::InvalidCheckDigit => e
  e.given     # => "0804429573"
  e.corrected # => "080442957X"
  e.isbn13    # => "9780804429573"
end

Bookland.parse("979-0-0065-0001-7") # raises Bookland::UnassignedISBN
Bookland.parse("foucault")          # raises Bookland::InvalidISBN
```

### Custom Range Snapshots

`Bookland::Ranges.default` is lazy-loaded from the embedded `ranges.json` snapshot and deeply frozen. Load a custom snapshot from a JSON string or file without mutating `Ranges.default`:

```ruby
ranges = Bookland::Ranges.from_file("/path/to/ranges.json")
ranges.serial
ranges.date
ranges.groups # => [#<data Bookland::Group prefix="978", group="0", name="English language">, ...]
ranges.hyphenate("9780141439518")
ranges.valid?("9780141439518")  # also valid_10? and valid_13?
ranges.parse("9780141439518")   # => Bookland::ISBN, or raises like Bookland.parse
ranges.decode("9780141439518")  # => Bookland::ISBN or nil
Bookland.parse("9780141439518", ranges: ranges)
Bookland::ISBN.valid?("9780141439518", ranges: ranges)
```

## License

[MIT](https://github.com/lineofflight/bookland/blob/main/LICENSE)
