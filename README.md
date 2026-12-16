# Bookland

Immutable, offline ISBN-10 and ISBN-13 library across seven languages: Go, Ruby, Python, JavaScript/TypeScript, Rust, Elixir, and PHP.

Every implementation ships an embedded snapshot of the International ISBN Agency's range table ([`ranges.json`](ranges.json)), runs entirely offline with no runtime dependencies or mutable global state, and passes the shared conformance suite in [`spec/tests.json`](spec/tests.json). An explicit JSON loader lets callers supply a fresher `ranges.json` snapshot without mutating the embedded default.

For live book metadata, edition records, and library catalogue lookups, see [isbn.io](https://isbn.io).

## Capabilities

- Clean formatted strings, labels (`ISBN`, `ISBN-10`, `ISBN-13`), spaces, and ASCII or Unicode hyphens.
- Compute and verify ISBN-10 and ISBN-13 check digits.
- Parse any ISBN-10 or ISBN-13 to canonical ISBN-13, distinguishing non-ISBN inputs from mistyped check digits (`given`, `corrected`, `isbn13`).
- Convert between ISBN-10 and `978` ISBN-13.
- Hyphenate ISBN-10 and ISBN-13 values according to official International ISBN Agency registration group and registrant ranges.
- Decode an ISBN into its prefix, registration group and Agency name, registrant, publication element, check digit, assignment status, and registration-group language (ISO 639-1).

## Packages

| Language | Path | Package |
| --- | --- | --- |
| Go | `go/` | `github.com/lineofflight/bookland/go` |
| Ruby | `ruby/` | `bookland` |
| Python | `python/` | `bookland` |
| JavaScript / TypeScript | `js/` | `@lineofflight/bookland` |
| Rust | `rust/` | `bookland` |
| Elixir | `elixir/` | `bookland` |
| PHP | `php/` (root `composer.json`) | `lineofflight/bookland` |

Each package versions independently using SemVer (`MAJOR.MINOR.PATCH`), bumping `PATCH` on range table updates.

## Updating Ranges

A nightly workflow fetches the Agency's range table, syncs it into every package, bumps `PATCH` versions, and publishes when ranges change. To run it locally:

```bash
(cd tools && go run ./cmd/update-ranges --if-changed --sync)
```

## License

MIT. See [LICENSE](LICENSE).
