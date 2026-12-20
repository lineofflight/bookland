package bookland_test

import (
	"bytes"
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
	"testing"

	"github.com/lineofflight/bookland/go/v2"
)

type conformanceSuite struct {
	Clean        []stringCase `json:"clean"`
	CheckDigit10 []optStrCase `json:"check_digit_10"`
	CheckDigit13 []optStrCase `json:"check_digit_13"`
	Valid10      []boolCase   `json:"valid_10"`
	Valid13      []boolCase   `json:"valid_13"`
	Valid        []boolCase   `json:"valid"`
	ValidCheck   []boolCase   `json:"valid_check_digit"`
	Parse        []parseCase  `json:"parse"`
	To13         []optStrCase `json:"to_13"`
	To10         []optStrCase `json:"to_10"`
	Hyphenate    []stringCase `json:"hyphenate"`
	Decode       []decodeCase `json:"decode"`
	Language     []optStrCase `json:"language"`
	Groups       []optStrCase `json:"groups"`
}

type stringCase struct {
	Input    string `json:"input"`
	Expected string `json:"expected"`
}

type optStrCase struct {
	Input    string  `json:"input"`
	Expected *string `json:"expected"`
}

type boolCase struct {
	Input    string `json:"input"`
	Expected bool   `json:"expected"`
}

type parseCase struct {
	Input     string `json:"input"`
	Status    string `json:"status"`
	ISBN13    string `json:"isbn13,omitempty"`
	Given     string `json:"given,omitempty"`
	Corrected string `json:"corrected,omitempty"`
}

type decodedSpec struct {
	ISBN13      string  `json:"isbn13"`
	ISBN10      *string `json:"isbn10"`
	Hyphenated  string  `json:"hyphenated"`
	Prefix      string  `json:"prefix"`
	Group       *string `json:"group"`
	GroupName   *string `json:"group_name"`
	Registrant  *string `json:"registrant"`
	Publication *string `json:"publication"`
	CheckDigit  string  `json:"check_digit"`
	Assigned    bool    `json:"assigned"`
	Language    *string `json:"language"`
}

type decodeCase struct {
	Input    string       `json:"input"`
	Expected *decodedSpec `json:"expected"`
}

func deref(s *string) string {
	if s == nil {
		return ""
	}
	return *s
}

func TestConformanceSpec(t *testing.T) {
	t.Parallel()

	raw, err := os.ReadFile(filepath.Join("..", "spec", "tests.json"))
	if err != nil {
		t.Fatalf("read spec/tests.json: %v", err)
	}
	dec := json.NewDecoder(bytes.NewReader(raw))
	dec.DisallowUnknownFields()
	var suite conformanceSuite
	if err := dec.Decode(&suite); err != nil {
		t.Fatalf("decode spec/tests.json: %v", err)
	}

	t.Run("clean", func(t *testing.T) {
		if len(suite.Clean) == 0 {
			t.Fatal("empty clean cases")
		}
		for _, tc := range suite.Clean {
			if got := bookland.Clean(tc.Input); got != tc.Expected {
				t.Errorf("Clean(%q) = %q; want %q", tc.Input, got, tc.Expected)
			}
		}
	})

	t.Run("check_digit_10", func(t *testing.T) {
		if len(suite.CheckDigit10) == 0 {
			t.Fatal("empty check_digit_10 cases")
		}
		for _, tc := range suite.CheckDigit10 {
			got, ok := bookland.CheckDigit10(tc.Input)
			if tc.Expected == nil {
				if ok || got != 0 {
					t.Errorf("CheckDigit10(%q) = (%q, %v); want (0, false)", tc.Input, got, ok)
				}
				continue
			}
			if !ok || string(got) != *tc.Expected {
				t.Errorf("CheckDigit10(%q) = (%q, %v); want (%q, true)", tc.Input, got, ok, *tc.Expected)
			}
		}
	})

	t.Run("check_digit_13", func(t *testing.T) {
		if len(suite.CheckDigit13) == 0 {
			t.Fatal("empty check_digit_13 cases")
		}
		for _, tc := range suite.CheckDigit13 {
			got, ok := bookland.CheckDigit13(tc.Input)
			if tc.Expected == nil {
				if ok || got != 0 {
					t.Errorf("CheckDigit13(%q) = (%q, %v); want (0, false)", tc.Input, got, ok)
				}
				continue
			}
			if !ok || string(got) != *tc.Expected {
				t.Errorf("CheckDigit13(%q) = (%q, %v); want (%q, true)", tc.Input, got, ok, *tc.Expected)
			}
		}
	})

	t.Run("valid_10", func(t *testing.T) {
		if len(suite.Valid10) == 0 {
			t.Fatal("empty valid_10 cases")
		}
		for _, tc := range suite.Valid10 {
			if got := bookland.Valid10(tc.Input); got != tc.Expected {
				t.Errorf("Valid10(%q) = %v; want %v", tc.Input, got, tc.Expected)
			}
			if got := bookland.Default().Valid10(tc.Input); got != tc.Expected {
				t.Errorf("Default().Valid10(%q) = %v; want %v", tc.Input, got, tc.Expected)
			}
		}
	})

	t.Run("valid_13", func(t *testing.T) {
		if len(suite.Valid13) == 0 {
			t.Fatal("empty valid_13 cases")
		}
		for _, tc := range suite.Valid13 {
			if got := bookland.Valid13(tc.Input); got != tc.Expected {
				t.Errorf("Valid13(%q) = %v; want %v", tc.Input, got, tc.Expected)
			}
			if got := bookland.Default().Valid13(tc.Input); got != tc.Expected {
				t.Errorf("Default().Valid13(%q) = %v; want %v", tc.Input, got, tc.Expected)
			}
		}
	})

	t.Run("valid", func(t *testing.T) {
		if len(suite.Valid) == 0 {
			t.Fatal("empty valid cases")
		}
		for _, tc := range suite.Valid {
			if got := bookland.Valid(tc.Input); got != tc.Expected {
				t.Errorf("Valid(%q) = %v; want %v", tc.Input, got, tc.Expected)
			}
			if got := bookland.Default().Valid(tc.Input); got != tc.Expected {
				t.Errorf("Default().Valid(%q) = %v; want %v", tc.Input, got, tc.Expected)
			}
		}
	})

	t.Run("valid_check_digit", func(t *testing.T) {
		if len(suite.ValidCheck) == 0 {
			t.Fatal("empty valid_check_digit cases")
		}
		for _, tc := range suite.ValidCheck {
			if got := bookland.ValidCheckDigit(tc.Input); got != tc.Expected {
				t.Errorf("ValidCheckDigit(%q) = %v; want %v", tc.Input, got, tc.Expected)
			}
		}
	})

	t.Run("parse", func(t *testing.T) {
		if len(suite.Parse) == 0 {
			t.Fatal("empty parse cases")
		}
		for _, tc := range suite.Parse {
			got, err := bookland.Parse(tc.Input)
			if gotDef, errDef := bookland.Default().Parse(tc.Input); gotDef != got || (errDef == nil) != (err == nil) {
				t.Errorf("Parse(%q) != Default().Parse(%q)", tc.Input, tc.Input)
			}
			switch tc.Status {
			case "valid":
				if err != nil || got != tc.ISBN13 {
					t.Errorf("Parse(%q) = (%q, %v); want (%q, nil)", tc.Input, got, err, tc.ISBN13)
				}
			case "not_isbn":
				if got != "" || !errors.Is(err, bookland.ErrNotISBN) {
					t.Errorf("Parse(%q) = (%q, %v); want (\"\", ErrNotISBN)", tc.Input, got, err)
				}
			case "unassigned":
				if got != "" || !errors.Is(err, bookland.ErrUnassigned) {
					t.Errorf("Parse(%q) = (%q, %v); want (\"\", ErrUnassigned)", tc.Input, got, err)
				}
			case "check_digit":
				var cdErr *bookland.CheckDigitError
				if got != "" || !errors.As(err, &cdErr) {
					t.Errorf("Parse(%q) = (%q, %v); want *CheckDigitError", tc.Input, got, err)
					continue
				}
				if cdErr.Given != tc.Given || cdErr.Corrected != tc.Corrected || cdErr.ISBN13 != tc.ISBN13 {
					t.Errorf("Parse(%q) CheckDigitError = %+v; want Given=%q Corrected=%q ISBN13=%q",
						tc.Input, cdErr, tc.Given, tc.Corrected, tc.ISBN13)
				}
				if cdErr.Error() == "" {
					t.Errorf("Parse(%q) CheckDigitError.Error() is empty", tc.Input)
				}
			default:
				t.Fatalf("unknown parse status %q", tc.Status)
			}
		}
	})

	t.Run("to_13", func(t *testing.T) {
		if len(suite.To13) == 0 {
			t.Fatal("empty to_13 cases")
		}
		for _, tc := range suite.To13 {
			got, ok := bookland.To13(tc.Input)
			if tc.Expected == nil {
				if ok || got != "" {
					t.Errorf("To13(%q) = (%q, %v); want (\"\", false)", tc.Input, got, ok)
				}
				continue
			}
			if !ok || got != *tc.Expected {
				t.Errorf("To13(%q) = (%q, %v); want (%q, true)", tc.Input, got, ok, *tc.Expected)
			}
		}
	})

	t.Run("to_10", func(t *testing.T) {
		if len(suite.To10) == 0 {
			t.Fatal("empty to_10 cases")
		}
		for _, tc := range suite.To10 {
			got, ok := bookland.To10(tc.Input)
			if tc.Expected == nil {
				if ok || got != "" {
					t.Errorf("To10(%q) = (%q, %v); want (\"\", false)", tc.Input, got, ok)
				}
				continue
			}
			if !ok || got != *tc.Expected {
				t.Errorf("To10(%q) = (%q, %v); want (%q, true)", tc.Input, got, ok, *tc.Expected)
			}
		}
	})

	t.Run("hyphenate", func(t *testing.T) {
		if len(suite.Hyphenate) == 0 {
			t.Fatal("empty hyphenate cases")
		}
		for _, tc := range suite.Hyphenate {
			if got := bookland.Hyphenate(tc.Input); got != tc.Expected {
				t.Errorf("Hyphenate(%q) = %q; want %q", tc.Input, got, tc.Expected)
			}
			if got := bookland.Default().Hyphenate(tc.Input); got != tc.Expected {
				t.Errorf("Default().Hyphenate(%q) = %q; want %q", tc.Input, got, tc.Expected)
			}
		}
	})

	t.Run("decode", func(t *testing.T) {
		if len(suite.Decode) == 0 {
			t.Fatal("empty decode cases")
		}
		for _, tc := range suite.Decode {
			got, ok := bookland.Decode(tc.Input)
			gotDef, okDef := bookland.Default().Decode(tc.Input)
			if got != gotDef || ok != okDef {
				t.Errorf("Decode(%q) != Default().Decode(%q)", tc.Input, tc.Input)
			}
			if tc.Expected == nil {
				if ok || got != (bookland.Info{}) {
					t.Errorf("Decode(%q) = (%+v, %v); want (Info{}, false)", tc.Input, got, ok)
				}
				continue
			}
			want := bookland.Info{
				ISBN13:      tc.Expected.ISBN13,
				ISBN10:      deref(tc.Expected.ISBN10),
				Hyphenated:  tc.Expected.Hyphenated,
				Prefix:      tc.Expected.Prefix,
				Group:       deref(tc.Expected.Group),
				GroupName:   deref(tc.Expected.GroupName),
				Registrant:  deref(tc.Expected.Registrant),
				Publication: deref(tc.Expected.Publication),
				CheckDigit:  tc.Expected.CheckDigit,
				Assigned:    tc.Expected.Assigned,
				Language:    deref(tc.Expected.Language),
			}
			if !ok || got != want {
				t.Errorf("Decode(%q) = (%+v, %v); want (%+v, true)", tc.Input, got, ok, want)
			}
		}
	})

	t.Run("language", func(t *testing.T) {
		if len(suite.Language) == 0 {
			t.Fatal("empty language cases")
		}
		for _, tc := range suite.Language {
			want := deref(tc.Expected)
			if got := bookland.Language(tc.Input); got != want {
				t.Errorf("Language(%q) = %q; want %q", tc.Input, got, want)
			}
		}
	})
	t.Run("groups", func(t *testing.T) {
		if len(suite.Groups) == 0 {
			t.Fatal("empty groups cases")
		}
		names := map[string]string{}
		for _, g := range bookland.Default().Groups() {
			names[g.Prefix+"-"+g.Group] = g.Name
		}
		for _, tc := range suite.Groups {
			got, ok := names[tc.Input]
			if ok != (tc.Expected != nil) || got != deref(tc.Expected) {
				t.Errorf("Groups()[%q] = (%q, %v); want %q", tc.Input, got, ok, deref(tc.Expected))
			}
		}
	})
}
