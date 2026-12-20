package bookland

import (
	_ "embed"
	"encoding/json"
	"errors"
	"fmt"
	"maps"
	"os"
	"slices"
	"strings"
	"sync"
)

//go:embed ranges.json
var embeddedRanges string

var defaultRanges = sync.OnceValue(func() *Ranges {
	r, err := Load([]byte(embeddedRanges))
	if err != nil {
		panic("bookland: embedded ranges.json: " + err.Error())
	}
	return r
})

// Default returns the immutable International ISBN Agency range table embedded
// in the package.
func Default() *Ranges {
	return defaultRanges()
}

// Info holds the structural segments and metadata decoded from a valid ISBN.
// Optional fields that do not apply (ISBN10 for 979 prefixes and Language for
// multilingual registration groups) are "". Assigned is always true, since only
// an ISBN in an assigned range decodes.
type Info struct {
	ISBN13      string
	ISBN10      string
	Hyphenated  string
	Prefix      string
	Group       string
	GroupName   string
	Registrant  string
	Publication string
	CheckDigit  string
	Assigned    bool
	Language    string
}

// Ranges is an immutable snapshot of the International ISBN Agency range table.
type Ranges struct {
	source   string
	serial   string
	date     string
	prefixes map[string][]rule
	groups   map[string]group
}

// Source returns the upstream URL recorded in the range snapshot.
func (r *Ranges) Source() string { return r.source }

// Serial returns the International ISBN Agency message serial number recorded
// in the range snapshot.
func (r *Ranges) Serial() string { return r.serial }

// Date returns the International ISBN Agency message date recorded in the range
// snapshot.
func (r *Ranges) Date() string { return r.date }

// Group is a registration group in a range snapshot. Prefix and Group hold the
// same values as in [Info], such as "979" and "8", and Name is the Agency's
// name for the group, such as "United States".
type Group struct {
	Prefix string
	Group  string
	Name   string
}

// Groups returns the registration groups in r, sorted by prefix and then by
// group as strings, so "979-10" comes before "979-8". Each call returns a new
// slice.
func (r *Ranges) Groups() []Group {
	keys := slices.Sorted(maps.Keys(r.groups))
	groups := make([]Group, len(keys))
	for i, key := range keys {
		prefix, grp, _ := strings.Cut(key, "-")
		groups[i] = Group{Prefix: prefix, Group: grp, Name: r.groups[key].name}
	}
	return groups
}

type group struct {
	name  string
	rules []rule
}

type rule struct {
	low    int
	high   int
	length int
}

func (r *rule) UnmarshalJSON(b []byte) error {
	var a []int
	if err := json.Unmarshal(b, &a); err != nil {
		return err
	}
	if len(a) != 3 {
		return fmt.Errorf("bookland: range rule must have 3 integers, got %d", len(a))
	}
	if a[0] < 0 || a[1] < a[0] || a[1] > 9999999 || a[2] < 1 || a[2] > 7 {
		return fmt.Errorf("bookland: invalid range rule [%d,%d,%d]", a[0], a[1], a[2])
	}
	r.low, r.high, r.length = a[0], a[1], a[2]
	return nil
}

type rawRanges struct {
	Source   string              `json:"source"`
	Serial   string              `json:"serial"`
	Date     string              `json:"date"`
	Prefixes map[string][]rule   `json:"prefixes"`
	Groups   map[string]rawGroup `json:"groups"`
}

type rawGroup struct {
	Name  string `json:"name"`
	Rules []rule `json:"ranges"`
}

// Load parses a ranges.json payload into an immutable [Ranges] value without
// modifying [Default].
func Load(b []byte) (*Ranges, error) {
	var raw rawRanges
	if err := json.Unmarshal(b, &raw); err != nil {
		return nil, err
	}
	if len(raw.Prefixes) == 0 || len(raw.Groups) == 0 {
		return nil, errors.New("bookland: ranges payload must contain prefixes and groups")
	}
	groups := make(map[string]group, len(raw.Groups))
	for k, g := range raw.Groups {
		groups[k] = group{name: g.Name, rules: g.Rules}
	}
	return &Ranges{
		source:   raw.Source,
		serial:   raw.Serial,
		date:     raw.Date,
		prefixes: raw.Prefixes,
		groups:   groups,
	}, nil
}

// LoadFile reads a ranges.json file from path and parses it via [Load] without
// modifying [Default].
func LoadFile(path string) (*Ranges, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	return Load(b)
}

// Hyphenate cleans s and separates an ISBN-13 or ISBN-10 into its hyphenated
// segments using [Default]. Unassigned ranges and non-ISBN inputs are returned
// cleaned and unhyphenated. It does not check the check digit.
func Hyphenate(s string) string {
	return Default().Hyphenate(s)
}

// Hyphenate cleans s and separates an ISBN-13 or ISBN-10 into its hyphenated
// segments using r. Unassigned ranges and non-ISBN inputs are returned cleaned
// and unhyphenated. It does not check the check digit.
func (r *Ranges) Hyphenate(s string) string {
	c := Clean(s)
	var prefix12 string
	switch {
	case isISBN13Shaped(c):
		prefix12 = c[:12]
	case isISBN10Shaped(c):
		prefix12 = "978" + c[:9]
	default:
		return c
	}
	prefix, grp, registrant, publication := r.parts(prefix12)
	if publication == "" {
		return c
	}
	check := c[len(c)-1:]
	if len(c) == 10 {
		return grp + "-" + registrant + "-" + publication + "-" + check
	}
	return prefix + "-" + grp + "-" + registrant + "-" + publication + "-" + check
}

// Valid10 cleans s and reports whether it is a valid ISBN-10: one with the
// right check digit, inside a range r lists as assigned.
func (r *Ranges) Valid10(s string) bool {
	c := Clean(s)
	return isISBN10Shaped(c) && checkDigit10Unchecked(c[:9]) == c[9] && r.assigned("978"+c[:9])
}

// Valid13 cleans s and reports whether it is a valid 978 or 979 ISBN-13: one
// with the right check digit, inside a range r lists as assigned.
func (r *Ranges) Valid13(s string) bool {
	c := Clean(s)
	return isISBN13Shaped(c) && checkDigit13Unchecked(c[:12]) == c[12] && r.assigned(c[:12])
}

// Valid cleans s and reports whether it is a valid ISBN-10 or ISBN-13: one
// with the right check digit, inside a range r lists as assigned.
func (r *Ranges) Valid(s string) bool {
	_, err := r.Parse(s)
	return err == nil
}

// Parse cleans s and returns its canonical 13-digit ISBN-13. It returns
// [ErrNotISBN] when s is not shaped like an ISBN, [ErrUnassigned] when it is
// outside the ranges r lists as assigned, and [*CheckDigitError] when it is
// inside one with the wrong check digit, so a correction is always an ISBN.
func (r *Ranges) Parse(s string) (string, error) {
	c := Clean(s)
	switch {
	case isISBN13Shaped(c):
		if !r.assigned(c[:12]) {
			return "", ErrUnassigned
		}
		want := checkDigit13Unchecked(c[:12])
		if c[12] != want {
			fixed := c[:12] + string(want)
			return "", &CheckDigitError{Given: c, Corrected: fixed, ISBN13: fixed}
		}
		return c, nil
	case isISBN10Shaped(c):
		prefix12 := "978" + c[:9]
		if !r.assigned(prefix12) {
			return "", ErrUnassigned
		}
		want := checkDigit10Unchecked(c[:9])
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

// To13 cleans and validates s using r, converting a valid ISBN-10 to its 978
// ISBN-13 and returning a valid ISBN-13 as 13 digits. Invalid shapes,
// unassigned ranges, and mistyped check digits return ("", false).
func (r *Ranges) To13(s string) (string, bool) {
	isbn13, err := r.Parse(s)
	if err != nil {
		return "", false
	}
	return isbn13, true
}

// To10 cleans and validates s using r, converting a valid 978 ISBN-13 to its
// 10-character ISBN-10 and returning a valid ISBN-10 as 10 characters. 979
// ISBNs, invalid shapes, unassigned ranges, and mistyped check digits return
// ("", false).
func (r *Ranges) To10(s string) (string, bool) {
	isbn13, err := r.Parse(s)
	if err != nil || !strings.HasPrefix(isbn13, "978") {
		return "", false
	}
	return isbn13[3:12] + string(checkDigit10Unchecked(isbn13[3:12])), true
}

// Decode parses and validates s, then decodes its structural segments using
// [Default]. Invalid shapes, unassigned ranges, and mistyped check digits
// return (Info{}, false).
func Decode(s string) (Info, bool) {
	return Default().Decode(s)
}

// Decode parses and validates s, then decodes its structural segments using r.
// Invalid shapes, unassigned ranges, and mistyped check digits return
// (Info{}, false).
func (r *Ranges) Decode(s string) (Info, bool) {
	isbn13, err := r.Parse(s)
	if err != nil {
		return Info{}, false
	}
	var isbn10 string
	if strings.HasPrefix(isbn13, "978") {
		isbn10 = isbn13[3:12] + string(checkDigit10Unchecked(isbn13[3:12]))
	}
	prefix, grp, registrant, publication := r.parts(isbn13[:12])
	check := isbn13[12:]
	return Info{
		ISBN13:      isbn13,
		ISBN10:      isbn10,
		Hyphenated:  prefix + "-" + grp + "-" + registrant + "-" + publication + "-" + check,
		Prefix:      prefix,
		Group:       grp,
		GroupName:   r.groups[prefix+"-"+grp].name,
		Registrant:  registrant,
		Publication: publication,
		CheckDigit:  check,
		Assigned:    true,
		Language:    Language(isbn13),
	}, true
}

// assigned reports whether prefix12, the first 12 digits of an ISBN-13, falls
// in a registrant range r lists, leaving at least one publication digit.
func (r *Ranges) assigned(prefix12 string) bool {
	_, _, _, publication := r.parts(prefix12)
	return publication != ""
}

func (r *Ranges) parts(prefix12 string) (prefix, grp, registrant, publication string) {
	prefix = prefix12[:3]
	grp = matchPart(r.prefixes[prefix], prefix12[3:12])
	if grp == "" || len(grp) >= 9 {
		return prefix, "", "", ""
	}
	g, ok := r.groups[prefix+"-"+grp]
	if !ok {
		return prefix, "", "", ""
	}
	rest := prefix12[3+len(grp) : 12]
	registrant = matchPart(g.rules, rest)
	if registrant == "" || len(registrant) >= len(rest) {
		return prefix, grp, "", ""
	}
	return prefix, grp, registrant, rest[len(registrant):]
}

func matchPart(rules []rule, digits string) string {
	val := 0
	for i := range 7 {
		val *= 10
		if i < len(digits) {
			val += int(digits[i] - '0')
		}
	}
	for _, rl := range rules {
		if val >= rl.low && val <= rl.high {
			if rl.length > len(digits) {
				return ""
			}
			return digits[:rl.length]
		}
	}
	return ""
}
