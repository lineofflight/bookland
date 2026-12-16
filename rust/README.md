# Bookland for Rust

Zero-dependency, immutable, offline ISBN-10 and ISBN-13 library for Rust. Bookland embeds a snapshot of the International ISBN Agency range table for offline hyphenation and structural decoding, with an explicit JSON loader when you want to supply a newer snapshot without mutating global state.

For live book metadata, edition records, and library catalogue lookups, see [isbn.io](https://isbn.io).

## Installation

```toml
[dependencies]
bookland = "1.0"
```

## Usage

```rust
use bookland::{decode, hyphenate, language, parse, to_10, to_13, valid};

assert!(valid("ISBN 978-0-14-143951-8"));
assert_eq!(parse("0-8044-2957-x").unwrap(), "9780804429573");
assert_eq!(to_13("0141439513").as_deref(), Some("9780141439518"));
assert_eq!(to_10("978-0-8044-2957-3").as_deref(), Some("080442957X"));
assert_eq!(hyphenate("0141439513"), "0-14-143951-3");
assert_eq!(language("979-10-375-0000-7"), Some("fr"));

let info = decode("ISBN 978-0-14-143951-8").unwrap();
assert_eq!(info.isbn13, "9780141439518");
assert_eq!(info.isbn10.as_deref(), Some("0141439513"));
assert_eq!(info.hyphenated, "978-0-14-143951-8");
assert_eq!(info.prefix, "978");
assert_eq!(info.group.as_deref(), Some("0"));
assert_eq!(info.group_name.as_deref(), Some("English language"));
assert_eq!(info.registrant.as_deref(), Some("14"));
assert_eq!(info.publication.as_deref(), Some("143951"));
assert_eq!(info.check_digit, "8");
assert!(info.assigned);
assert_eq!(info.language, Some("en"));
```

### Check Digits and Cleaning

```rust
use bookland::{check_digit_10, check_digit_13, clean, valid_10, valid_13};

assert_eq!(clean("ISBN-10: 0-8044-2957-x"), "080442957X");
assert_eq!(check_digit_10("080442957"), Some('X'));
assert_eq!(check_digit_13("978014143951"), Some('8'));
assert!(valid_10("0-8044-2957-x"));
assert!(valid_13("9798886451740"));
```

### Errors

Bad check digits are never silently repaired. `bookland::parse` returns `ParseError::CheckDigit` with `given`, `corrected`, and canonical `isbn13` fields, or `ParseError::NotIsbn` when the input is not shaped like an ISBN:

```rust
use bookland::{parse, ParseError};

match parse("0-8044-2957-3") {
    Err(ParseError::CheckDigit { given, corrected, isbn13 }) => {
        assert_eq!(given, "0804429573");
        assert_eq!(corrected, "080442957X");
        assert_eq!(isbn13, "9780804429573");
    }
    other => panic!("unexpected result: {other:?}"),
}
```

### Custom Range Snapshots

`Ranges::default()` initializes once from the embedded `ranges.json` snapshot via `OnceLock`. Load a custom snapshot from a JSON string or file without mutating `Ranges::default()`:

```rust
use bookland::Ranges;

let ranges = Ranges::from_file("/path/to/ranges.json")?;
println!("{} ({})", ranges.serial(), ranges.date());
let hyphenated = ranges.hyphenate("9780141439518");
let decoded = ranges.decode("9780141439518");
```

## Versioning

`bookland` follows plain SemVer (`MAJOR.MINOR.PATCH`). Refreshes to the embedded International ISBN Agency `ranges.json` snapshot ship as patch version bumps.

## License

MIT.
