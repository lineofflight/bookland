package bookland_test

import (
	"errors"
	"fmt"

	"github.com/lineofflight/bookland/go/v2"
)

func ExampleParse() {
	isbn13, err := bookland.Parse("ISBN 0-8044-2957-x")
	fmt.Println(isbn13, err)

	_, err = bookland.Parse("0-8044-2957-3")
	var cdErr *bookland.CheckDigitError
	if errors.As(err, &cdErr) {
		fmt.Println(cdErr.Given, cdErr.Corrected, cdErr.ISBN13)
	}
	// Output:
	// 9780804429573 <nil>
	// 0804429573 080442957X 9780804429573
}

func ExampleValid() {
	fmt.Println(bookland.Valid("978-0-14-143951-8"))
	// 979-0 holds ISMNs for printed music, which no ISBN range covers.
	fmt.Println(bookland.Valid("9790006500017"))
	fmt.Println(bookland.ValidCheckDigit("9790006500017"))
	_, err := bookland.Parse("9790006500017")
	fmt.Println(errors.Is(err, bookland.ErrUnassigned))
	// Output:
	// true
	// false
	// true
	// true
}

func ExampleHyphenate() {
	fmt.Println(bookland.Hyphenate("9780141439518"))
	fmt.Println(bookland.Hyphenate("0141439513"))
	// Output:
	// 978-0-14-143951-8
	// 0-14-143951-3
}

func ExampleDecode() {
	info, ok := bookland.Decode("0-14-143951-3")
	if ok {
		fmt.Println(info.ISBN13, info.Hyphenated, info.GroupName, info.Language)
	}
	// Output:
	// 9780141439518 978-0-14-143951-8 English language en
}
