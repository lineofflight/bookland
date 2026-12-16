package bookland

import (
	"errors"
	"regexp"
	"strings"
)

// ErrNotISBN indicates that an input is not shaped like an ISBN-10 or a
// 978/979 ISBN-13.
var ErrNotISBN = errors.New("not an ISBN")

// CheckDigitError indicates that an input is shaped like an ISBN-10 or 978/979
// ISBN-13, but its final character does not match the expected check digit.
// Given is the cleaned input, Corrected is the input in its original length
// with the right check digit, and ISBN13 is the canonical 13-digit ISBN.
type CheckDigitError struct {
	Given     string
	Corrected string
	ISBN13    string
}

func (e *CheckDigitError) Error() string {
	if e == nil || e.Corrected == "" {
		return "bad check digit"
	}
	return "bad check digit: " + e.Given + " should end in " + e.Corrected[len(e.Corrected)-1:]
}

var labelPattern = regexp.MustCompile(`(?i)\A\s*isbn(?:-?1[03])?\s*:?`)

// Clean strips a leading ISBN label, removes ASCII and Unicode hyphens, dashes,
// spaces, tabs, and no-break spaces, and normalizes lowercase 'x' to 'X'.
// Other characters, including newlines, are preserved.
func Clean(s string) string {
	s = labelPattern.ReplaceAllString(s, "")
	var b strings.Builder
	b.Grow(len(s))
	for _, r := range s {
		switch {
		case r == '-' || r == ' ' || r == '\t' || r == '\u00a0' || (r >= '\u2010' && r <= '\u2015') || r == '\u2212':
		case r == 'x':
			b.WriteByte('X')
		default:
			b.WriteRune(r)
		}
	}
	return b.String()
}

// CheckDigit10 computes the modulo-11 check character ('0'..'9' or 'X') for
// exactly 9 ASCII digits. It returns (0, false) for any other input.
func CheckDigit10(first9 string) (byte, bool) {
	if len(first9) != 9 || !isDigits(first9) {
		return 0, false
	}
	return checkDigit10Unchecked(first9), true
}

func checkDigit10Unchecked(first9 string) byte {
	sum := 0
	for i := range 9 {
		sum += int(first9[i]-'0') * (10 - i)
	}
	check := (11 - sum%11) % 11
	if check == 10 {
		return 'X'
	}
	return byte('0' + check)
}

// CheckDigit13 computes the modulo-10 (weights 1 and 3) check digit ('0'..'9')
// for exactly 12 ASCII digits. It returns (0, false) for any other input.
func CheckDigit13(first12 string) (byte, bool) {
	if len(first12) != 12 || !isDigits(first12) {
		return 0, false
	}
	return checkDigit13Unchecked(first12), true
}

func checkDigit13Unchecked(first12 string) byte {
	sum := 0
	for i := range 12 {
		d := int(first12[i] - '0')
		if i%2 == 1 {
			d *= 3
		}
		sum += d
	}
	return byte('0' + (10-sum%10)%10)
}

// Valid10 cleans s and reports whether it is a valid ISBN-10.
func Valid10(s string) bool {
	c := Clean(s)
	return isISBN10Shaped(c) && checkDigit10Unchecked(c[:9]) == c[9]
}

// Valid13 cleans s and reports whether it is a valid 978 or 979 ISBN-13.
func Valid13(s string) bool {
	c := Clean(s)
	return isISBN13Shaped(c) && checkDigit13Unchecked(c[:12]) == c[12]
}

// Valid cleans s and reports whether it is a valid ISBN-10 or ISBN-13.
func Valid(s string) bool {
	c := Clean(s)
	switch {
	case isISBN13Shaped(c):
		return checkDigit13Unchecked(c[:12]) == c[12]
	case isISBN10Shaped(c):
		return checkDigit10Unchecked(c[:9]) == c[9]
	default:
		return false
	}
}

// Parse cleans s and returns its canonical 13-digit ISBN-13. It returns
// [*CheckDigitError] when s has valid ISBN shape with the wrong check digit,
// and [ErrNotISBN] otherwise.
func Parse(s string) (string, error) {
	c := Clean(s)
	switch {
	case isISBN13Shaped(c):
		want := checkDigit13Unchecked(c[:12])
		if c[12] != want {
			fixed := c[:12] + string(want)
			return "", &CheckDigitError{Given: c, Corrected: fixed, ISBN13: fixed}
		}
		return c, nil
	case isISBN10Shaped(c):
		want := checkDigit10Unchecked(c[:9])
		prefix12 := "978" + c[:9]
		isbn13 := prefix12 + string(checkDigit13Unchecked(prefix12))
		if c[9] != want {
			fixed := c[:9] + string(want)
			return "", &CheckDigitError{Given: c, Corrected: fixed, ISBN13: isbn13}
		}
		return isbn13, nil
	default:
		return "", ErrNotISBN
	}
}

// To13 cleans and validates s, converting a valid ISBN-10 to its 978 ISBN-13
// and returning a valid ISBN-13 as 13 digits. Invalid inputs and mistyped check
// digits return ("", false).
func To13(s string) (string, bool) {
	isbn13, err := Parse(s)
	if err != nil {
		return "", false
	}
	return isbn13, true
}

// To10 cleans and validates s, converting a valid 978 ISBN-13 to its 10-character
// ISBN-10 and returning a valid ISBN-10 as 10 characters. 979 ISBNs, invalid
// shapes, and mistyped check digits return ("", false).
func To10(s string) (string, bool) {
	c := Clean(s)
	switch {
	case isISBN10Shaped(c) && checkDigit10Unchecked(c[:9]) == c[9]:
		return c, true
	case isISBN13Shaped(c) && strings.HasPrefix(c, "978") && checkDigit13Unchecked(c[:12]) == c[12]:
		return c[3:12] + string(checkDigit10Unchecked(c[3:12])), true
	default:
		return "", false
	}
}

var singleLanguageGroups = map[string]string{
	"97887":  "da",
	"9783":   "de",
	"978960": "el",
	"978618": "el",
	"9780":   "en",
	"9781":   "en",
	"9798":   "en",
	"97884":  "es",
	"978950": "es",
	"978956": "es",
	"978958": "es",
	"978959": "es",
	"978968": "es",
	"978970": "es",
	"978987": "es",
	"978607": "es",
	"978951": "fi",
	"978952": "fi",
	"9782":   "fr",
	"97910":  "fr",
	"978963": "hu",
	"978615": "hu",
	"97888":  "it",
	"97912":  "it",
	"9784":   "ja",
	"97889":  "ko",
	"97911":  "ko",
	"97890":  "nl",
	"97894":  "nl",
	"97882":  "no",
	"97883":  "pl",
	"97885":  "pt",
	"97865":  "pt",
	"978972": "pt",
	"978989": "pt",
	"978973": "ro",
	"978606": "ro",
	"97891":  "sv",
	"978975": "tr",
	"978605": "tr",
	"978625": "tr",
	"9787":   "zh",
	"978957": "zh",
	"978986": "zh",
}

// Language cleans s and returns the two-letter ISO 639-1 code for single-language
// ISBN registration groups, or "" when the group is multilingual, unknown, or s
// is not ISBN-shaped. It does not check the check digit.
func Language(s string) string {
	c := Clean(s)
	var prefix12 string
	switch {
	case isISBN13Shaped(c):
		prefix12 = c[:12]
	case isISBN10Shaped(c):
		prefix12 = "978" + c[:9]
	default:
		return ""
	}
	for n := 6; n >= 4; n-- {
		if lang, ok := singleLanguageGroups[prefix12[:n]]; ok {
			return lang
		}
	}
	return ""
}

func isISBN13Shaped(c string) bool {
	return len(c) == 13 && isDigits(c) && (strings.HasPrefix(c, "978") || strings.HasPrefix(c, "979"))
}

func isISBN10Shaped(c string) bool {
	return len(c) == 10 && isDigits(c[:9]) && (isDigit(c[9]) || c[9] == 'X')
}

func isDigits(s string) bool {
	if s == "" {
		return false
	}
	for i := range len(s) {
		if !isDigit(s[i]) {
			return false
		}
	}
	return true
}

func isDigit(b byte) bool {
	return b >= '0' && b <= '9'
}
