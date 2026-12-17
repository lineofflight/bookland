# Bookland for Go

Immutable, offline ISBN-10 and ISBN-13 library for Go 1.24+. Bookland embeds a snapshot of the International ISBN Agency range table for offline hyphenation and structural decoding, with an explicit JSON loader when you want to supply a newer snapshot without mutating global state.

For live book metadata, edition records, and library catalogue lookups, see [isbn.io](https://isbn.io).

## Installation

```bash
go get github.com/lineofflight/bookland/go
```

## Usage

```go
package main

import (
	"fmt"

	"github.com/lineofflight/bookland/go"
)

func main() {
	isbn13, err := bookland.Parse("ISBN 0-8044-2957-x")
	fmt.Println(isbn13, err) // 9780804429573 <nil>

	info, ok := bookland.Decode("978-0-14-143951-8")
	if ok {
		fmt.Println(info.ISBN13)      // 9780141439518
		fmt.Println(info.ISBN10)      // 0141439513
		fmt.Println(info.Hyphenated)  // 978-0-14-143951-8
		fmt.Println(info.Prefix)      // 978
		fmt.Println(info.Group)       // 0
		fmt.Println(info.GroupName)   // English language
		fmt.Println(info.Registrant)  // 14
		fmt.Println(info.Publication) // 143951
		fmt.Println(info.CheckDigit)  // 8
		fmt.Println(info.Assigned)    // true
		fmt.Println(info.Language)    // en
	}
}
```

### Validation and Helpers

```go
bookland.Valid("0-8044-2957-x")         // true
bookland.Valid10("0-8044-2957-x")       // true
bookland.Valid13("9798886451740")       // true
bookland.Clean("ISBN-10: 0-8044-2957-x") // "080442957X"
bookland.CheckDigit10("080442957")      // 'X', true
bookland.CheckDigit13("978014143951")   // '8', true
bookland.To13("0-8044-2957-x")          // "9780804429573", true
bookland.To10("978-0-14-143951-8")      // "0141439513", true
bookland.Hyphenate("0141439513")        // "0-14-143951-3"
bookland.Language("979-10-375-0000-7")  // "fr"
```

### Errors

Bad check digits are never silently repaired. `Parse` returns `*bookland.CheckDigitError` with `Given`, `Corrected`, and canonical `ISBN13` fields, or `bookland.ErrNotISBN` when the input is not shaped like an ISBN:

```go
_, err := bookland.Parse("0-8044-2957-3")
var cdErr *bookland.CheckDigitError
if errors.As(err, &cdErr) {
	fmt.Println(cdErr.Given)     // 0804429573
	fmt.Println(cdErr.Corrected) // 080442957X
	fmt.Println(cdErr.ISBN13)    // 9780804429573
}
```

### Custom Range Snapshots

`bookland.Default()` is lazy-loaded once from the embedded `ranges.json` snapshot. Load a custom snapshot from bytes or a file without mutating `Default()`:

```go
ranges, err := bookland.LoadFile("/path/to/ranges.json")
if err != nil {
	log.Fatal(err)
}
ranges.Serial()
ranges.Date()
ranges.Hyphenate("9780141439518")
ranges.Decode("9780141439518")
```

List the registration groups in a snapshot, sorted by prefix and group:

```go
for _, g := range ranges.Groups() {
	fmt.Println(g.Prefix, g.Group, g.Name) // 978 0 English language, ...
}
```

## License

[MIT](https://github.com/lineofflight/bookland/blob/main/LICENSE)
