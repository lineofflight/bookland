# Bookland Go Module

- Target: Go >= 1.24, module `github.com/lineofflight/bookland/go/v2` (`package bookland`), zero runtime dependencies, immutable value and range types.
- Version: git tags `go/vMAJOR.MINOR.PATCH`, with patch bumps for range updates. The major version is also the module path suffix (`/v2`), so a new major changes `go.mod`, the imports, and the floor in `tools/cmd/bump-versions`.
- Embedded ranges: `ranges.json` (embedded via `//go:embed ranges.json`) must match root `../ranges.json` byte for byte.
- API: `Clean`, `CheckDigit10`, `CheckDigit13`, `Valid10`, `Valid13`, `Valid`, `ValidCheckDigit`, `Parse`, `To13`, `To10`, `Hyphenate`, `Decode`, `Language`, `Default`, `Load`, `LoadFile`, `Ranges` (`Source`, `Serial`, `Date`, `Groups`, `Valid10`, `Valid13`, `Valid`, `Parse`, `To13`, `To10`, `Hyphenate`, `Decode`), `Group`, `Info`, `ErrNotISBN`, `ErrUnassigned`, and `CheckDigitError`.
- Validity: `Valid`, `Valid10`, `Valid13`, `Parse`, `To13`, `To10`, and `Decode` accept only numbers in a range the snapshot lists as assigned; the package-level functions use `Default()`, the `Ranges` methods their own table. `ValidCheckDigit` checks shape and check digit alone.
- Commands: `go test -race ./...`, `go vet ./...`, and `gofmt -l .`.
