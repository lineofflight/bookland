package bookland_test

import (
	"strings"
	"testing"

	"github.com/lineofflight/bookland/go/v2"
)

func TestHyphenateAndLanguageIgnoreCheckDigit(t *testing.T) {
	t.Parallel()

	// 0141439510 has wrong check digit (should be 3), but is ISBN-10-shaped.
	if got := bookland.Hyphenate("0141439510"); got != "0-14-143951-0" {
		t.Errorf("Hyphenate(bad check digit ISBN-10) = %q; want 0-14-143951-0", got)
	}
	if got := bookland.Language("0141439510"); got != "en" {
		t.Errorf("Language(bad check digit ISBN-10) = %q; want en", got)
	}

	// 9780141439510 has wrong check digit (should be 8), but is ISBN-13-shaped.
	if got := bookland.Hyphenate("9780141439510"); got != "978-0-14-143951-0" {
		t.Errorf("Hyphenate(bad check digit ISBN-13) = %q; want 978-0-14-143951-0", got)
	}
	if got := bookland.Language("9780141439510"); got != "en" {
		t.Errorf("Language(bad check digit ISBN-13) = %q; want en", got)
	}
}

func TestCheckDigitErrorFormatting(t *testing.T) {
	t.Parallel()

	err := &bookland.CheckDigitError{
		Given:     "0141439510",
		Corrected: "0141439513",
		ISBN13:    "9780141439518",
	}
	if msg := err.Error(); !strings.Contains(msg, "0141439510") || !strings.Contains(msg, "3") {
		t.Errorf("CheckDigitError.Error() = %q; want given and corrected digit", msg)
	}

	var zero bookland.CheckDigitError
	if msg := (&zero).Error(); msg == "" {
		t.Error("zero CheckDigitError.Error() returned empty string")
	}
	var nilErr *bookland.CheckDigitError
	if msg := nilErr.Error(); msg == "" {
		t.Error("nil *CheckDigitError.Error() returned empty string")
	}
}
