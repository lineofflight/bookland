# Bookland for Python

Immutable, offline ISBN-10 and ISBN-13 library for Python 3.10+. Bookland ships an embedded snapshot of the International ISBN Agency range table for offline hyphenation and structural decoding, with an explicit JSON loader when you want to supply a newer snapshot without mutating global state.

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
isbn.assigned                 # True, always: only assigned ISBNs parse
isbn.language                 # "en"
```

`bookland.ISBN` is a frozen, slotted dataclass. Both ISBN-10 and ISBN-13 inputs normalize to canonical 13-digit ISBN-13 values on parse (`to_10()` returns `None` for `979` prefixes).

### Validation and Helpers

```python
bookland.valid("0-8044-2957-x")              # True
bookland.valid_10("0-8044-2957-x")           # True
bookland.valid_13("9798886451740")           # True
bookland.valid("9790006500017")              # False, an ISMN
bookland.valid_check_digit("9790006500017")  # True
```

A number is valid only when it has the right check digit and falls in a range the International ISBN Agency has assigned. Unassigned numbers, such as `979-0` ISMNs for printed music, are not ISBNs. Validity therefore depends on the range snapshot: a number in a newly assigned range is invalid until you update the package or load a fresher `ranges.json`. `valid_check_digit` checks shape and check digit alone.

```python
bookland.clean("ISBN-10: 0-8044-2957-x")   # "080442957X"
bookland.check_digit_10("080442957")       # "X"
bookland.check_digit_13("978014143951")    # "8"
bookland.to_13("0-8044-2957-x")            # "9780804429573"
bookland.to_10("978-0-8044-2957-3")        # "080442957X"
bookland.hyphenate("0141439513")           # "0-14-143951-3"
bookland.decode("9780141439518")           # ISBN(...), or None when not valid
bookland.language("979-10-375-0000-7")     # "fr"
```

### Errors

`bookland.parse` raises one of three errors, each a `BooklandError` (a `ValueError`), checked in this order:

- `bookland.InvalidISBNError` when the input is not shaped like an ISBN.
- `bookland.UnassignedISBNError` when it is shaped like one but falls outside the assigned ranges.
- `bookland.InvalidCheckDigitError` when it is in an assigned range with the wrong check digit, with `given`, `corrected`, and canonical `isbn13` attributes.

Bad check digits are never silently repaired, and `corrected` is always a valid ISBN: an unassigned number with a wrong check digit raises `UnassignedISBNError`.

```python
try:
    bookland.parse("0-8044-2957-3")
except bookland.InvalidCheckDigitError as err:
    err.given      # "0804429573"
    err.corrected  # "080442957X"
    err.isbn13     # "9780804429573"

try:
    bookland.parse("979-0-0065-0001-7")
except bookland.UnassignedISBNError:
    ...  # an ISMN, not an ISBN
```

`to_13`, `to_10`, and `decode` return `None` in all three cases.

### Custom Range Snapshots

`bookland.Ranges.default()` is lazily loaded from the embedded `ranges.json` snapshot in a thread-safe singleton. Load a custom snapshot from a JSON string, UTF-8 bytes, or file path without mutating `Ranges.default()`:

```python
ranges = bookland.Ranges.from_file("/path/to/ranges.json")
ranges.serial
ranges.date
ranges.groups()  # (Group(prefix="978", group="0", name="English language"), ...)
ranges.valid("9780141439518")    # True when this snapshot assigns the range
ranges.parse("9780141439518")    # ISBN, or raises as bookland.parse does
ranges.decode("9780141439518")   # ISBN or None
ranges.hyphenate("9780141439518")
bookland.valid("9780141439518", ranges=ranges)
bookland.parse("9780141439518", ranges=ranges)
```

`Ranges` also has `valid_10`, `valid_13`, `to_13`, and `to_10`, and every top-level function that consults ranges takes the same optional `ranges=` argument.

## License

[MIT](https://github.com/lineofflight/bookland/blob/main/LICENSE)
