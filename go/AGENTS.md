# Bookland Go Module

- Target: Go >= 1.24, module `github.com/lineofflight/bookland/go` (`package bookland`), zero runtime dependencies, immutable value and range types.
- Version: git tags `go/vMAJOR.MINOR.PATCH` starting at `go/v1.0.0`, with patch bumps for range updates.
- Embedded ranges: `ranges.json` (embedded via `//go:embed ranges.json`) must match root `../ranges.json` byte for byte.
- API: `Clean`, `CheckDigit10`, `CheckDigit13`, `Valid10`, `Valid13`, `Valid`, `Parse`, `To13`, `To10`, `Hyphenate`, `Decode`, `Language`, `Default`, `Load`, `LoadFile`, `Ranges` (`Source`, `Serial`, `Date`, `Groups`, `Hyphenate`, `Decode`), `Group`, `Info`, `ErrNotISBN`, and `CheckDigitError`.
- Commands: `go test -race ./...`, `go vet ./...`, and `gofmt -l .`.
