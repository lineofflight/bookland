# Bookland for Python

Zero-dependency, immutable, offline ISBN-10 and ISBN-13 toolkit for Python 3.10+. Bookland ships an embedded snapshot of the International ISBN Agency range table for offline hyphenation and structural decoding, with an explicit JSON loader when you want to supply a newer snapshot without mutating global state.

For live book metadata, edition records, and library catalogue lookups, see [isbn.io](https://isbn.io).

## Installation

```bash
pip install bookland
```

## Usage

```python
import bookland

isbn = bookland.parse("ISBN 978-0-14-143951-8")
isbn.isbn13                   # "9780141439518"
str(isbn)                     # "9780141439518"
isbn.hyphenated               # "978-0-14-143951-8"
isbn.format(hyphenated=True)  # "978-0-14-143951-8"
isbn.to_10()                  # "0141439513"
isbn.to_10(hyphenated=True)   # "0-14-143951-3"
isbn.prefix                   # "978"
isbn.group                    # "0"
isbn.group_name               # "English language"
isbn.registrant               # "14"
isbn.publication              # "143951"
isbn.check_digit              # "8"
isbn.assigned                 # True
isbn.language                 # "en"
```

`bookland.ISBN` is a frozen, slotted dataclass. Both ISBN-10 and ISBN-13 inputs normalize to canonical 13-digit ISBN-13 values on parse (`to_10()` returns `None` for `979` prefixes).

### Validation and Helpers

```python
bookland.valid("0-8044-2957-x")            # True
bookland.valid_10("0-8044-2957-x")         # True
bookland.valid_13("9798886451740")         # True
bookland.clean("ISBN-10: 0-8044-2957-x")   # "080442957X"
bookland.check_digit_10("080442957")       # "X"
bookland.check_digit_13("978014143951")    # "8"
bookland.to_13("0-8044-2957-x")            # "9780804429573"
bookland.to_10("978-0-8044-2957-3")        # "080442957X"
bookland.hyphenate("0141439513")           # "0-14-143951-3"
bookland.decode("9780141439518")           # ISBN(...) or None
bookland.language("979-10-375-0000-7")     # "fr"
```

### Errors

Bad check digits are never silently repaired. `bookland.parse` raises `bookland.InvalidCheckDigitError` (`< BooklandError < ValueError`) with `given`, `corrected`, and canonical `isbn13` attributes, or `bookland.InvalidISBNError` (`< BooklandError < ValueError`) when the input is not shaped like an ISBN:

```python
try:
    bookland.parse("0-8044-2957-3")
except bookland.InvalidCheckDigitError as err:
    err.given      # "0804429573"
    err.corrected  # "080442957X"
    err.isbn13     # "9780804429573"
```

### Custom Range Snapshots

`bookland.Ranges.default()` is lazily loaded from the embedded `ranges.json` snapshot in a thread-safe singleton. Load a custom snapshot from a JSON string, UTF-8 bytes, or file path without mutating `Ranges.default()`:

```python
ranges = bookland.Ranges.from_file("/path/to/ranges.json")
ranges.serial
ranges.date
ranges.hyphenate("9780141439518")
ranges.decode("9780141439518")  # ISBN or None
bookland.parse("9780141439518", ranges=ranges)
```

## Versioning

`bookland` follows plain SemVer (`MAJOR.MINOR.PATCH`). Refreshes to the embedded International ISBN Agency `ranges.json` snapshot ship as patch version bumps.

## License

MIT.
