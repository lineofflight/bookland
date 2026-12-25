# Bookland

Validate, convert, and hyphenate ISBNs offline, using the official ISBN ranges. Available for nine languages: Go, Ruby, Python, JavaScript/TypeScript, Rust, Elixir, Java, C#/.NET, and PHP.

Every implementation ships an embedded snapshot of the International ISBN Agency's range table ([`ranges.json`](ranges.json)), runs entirely offline with no runtime dependencies or mutable global state, and passes the shared conformance suite in [`spec/tests.json`](spec/tests.json). An explicit JSON loader lets callers supply a fresher `ranges.json` snapshot without mutating the embedded default.

Bookland powers the ISBN checks on [isbn.io](https://isbn.io), an open ISBN database with live book metadata, edition records, and library catalogue lookups.

## Capabilities

- Clean formatted strings, labels (`ISBN`, `ISBN-10`, `ISBN-13`), spaces, and ASCII or Unicode hyphens.
- Compute and verify ISBN-10 and ISBN-13 check digits.
- Validate against the assigned ranges, so that a well-formed number no agency has given out, such as a `979-0` ISMN for printed music, is not taken for an ISBN.
- Parse any ISBN-10 or ISBN-13 to canonical ISBN-13, distinguishing non-ISBN inputs, unassigned numbers, and mistyped check digits (`given`, `corrected`, `isbn13`).
- Convert between ISBN-10 and `978` ISBN-13.
- Hyphenate ISBN-10 and ISBN-13 values according to official International ISBN Agency registration group and registrant ranges.
- List the registration groups in a range snapshot, with their Agency names.
- Decode an ISBN into its prefix, registration group and Agency name, registrant, publication element, check digit, and registration-group language (ISO 639-1).

## Validity

A number is valid only when it has the right check digit and falls in a range the International ISBN Agency has assigned. Validity therefore depends on the range snapshot: a number in a newly assigned range is invalid until you update the package or load a fresher `ranges.json`. Every package also has a check that looks at shape and check digit alone (`valid_check_digit`, named to suit each language).

## Packages

| Language | Path | Package |
| --- | --- | --- |
| [Go](go/README.md) | `go/` | `github.com/lineofflight/bookland/go/v2` |
| [Ruby](ruby/README.md) | `ruby/` | `bookland` |
| [Python](python/README.md) | `python/` | `bookland` |
| [JavaScript / TypeScript](js/README.md) | `js/` | `@lineofflight/bookland` |
| [Rust](rust/README.md) | `rust/` | `bookland` |
| [Elixir](elixir/README.md) | `elixir/` | `bookland` |
| [Java](java/README.md) | `java/` | `io.github.lineofflight:bookland` |
| [C# / .NET](dotnet/README.md) | `dotnet/` | `Bookland` |
| [PHP](php/README.md) | `php/` | `lineofflight/bookland` |

## Updating Ranges

A nightly workflow fetches the Agency's range table, syncs it into every package, bumps `PATCH` versions, and publishes when ranges change. To run it locally:

```bash
(cd tools && go run ./cmd/update-ranges --if-changed --sync)
```

## License

[MIT](LICENSE)
