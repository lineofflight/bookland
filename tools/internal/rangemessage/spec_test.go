package rangemessage

import (
	"bytes"
	"encoding/json"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"testing"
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

type decodedISBN struct {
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
	Expected *decodedISBN `json:"expected"`
}

func TestRootRangesAndConformanceSpec(t *testing.T) {
	t.Parallel()
	root := filepath.Join("..", "..", "..")
	rangesBytes, err := os.ReadFile(filepath.Join(root, "ranges.json"))
	if err != nil {
		t.Fatalf("read ranges.json: %v", err)
	}
	ranges, err := Load(rangesBytes)
	if err != nil {
		t.Fatalf("Load(ranges.json): %v", err)
	}
	if err := ranges.Validate(); err != nil {
		t.Fatalf("ranges.json failed Validate: %v", err)
	}
	if !bytes.Equal(ranges.JSON(), rangesBytes) {
		t.Fatal("ranges.json is not in canonical deterministic format")
	}

	specBytes, err := os.ReadFile(filepath.Join(root, "spec", "tests.json"))
	if err != nil {
		t.Fatalf("read spec/tests.json: %v", err)
	}
	dec := json.NewDecoder(bytes.NewReader(specBytes))
	dec.DisallowUnknownFields()
	var suite conformanceSuite
	if err := dec.Decode(&suite); err != nil {
		t.Fatalf("decode spec/tests.json: %v", err)
	}

	if len(suite.Clean) == 0 || len(suite.CheckDigit10) == 0 || len(suite.CheckDigit13) == 0 ||
		len(suite.Valid10) == 0 || len(suite.Valid13) == 0 || len(suite.Valid) == 0 ||
		len(suite.ValidCheck) == 0 || len(suite.Parse) == 0 || len(suite.To13) == 0 || len(suite.To10) == 0 ||
		len(suite.Hyphenate) == 0 || len(suite.Decode) == 0 || len(suite.Language) == 0 ||
		len(suite.Groups) == 0 {
		t.Fatal("every section in spec/tests.json must be non-empty")
	}

	for _, tc := range suite.Clean {
		if got := refClean(tc.Input); got != tc.Expected {
			t.Errorf("clean(%q) = %q; spec has %q", tc.Input, got, tc.Expected)
		}
	}
	for _, tc := range suite.CheckDigit10 {
		got := refCheckDigit10(tc.Input)
		if !optEqual(got, tc.Expected) {
			t.Errorf("check_digit_10(%q) = %v; spec has %v", tc.Input, fmtOpt(got), fmtOpt(tc.Expected))
		}
	}
	for _, tc := range suite.CheckDigit13 {
		got := refCheckDigit13(tc.Input)
		if !optEqual(got, tc.Expected) {
			t.Errorf("check_digit_13(%q) = %v; spec has %v", tc.Input, fmtOpt(got), fmtOpt(tc.Expected))
		}
	}
	for _, tc := range suite.Valid10 {
		if got := refValid10(ranges, tc.Input); got != tc.Expected {
			t.Errorf("valid_10(%q) = %v; spec has %v", tc.Input, got, tc.Expected)
		}
	}
	for _, tc := range suite.Valid13 {
		if got := refValid13(ranges, tc.Input); got != tc.Expected {
			t.Errorf("valid_13(%q) = %v; spec has %v", tc.Input, got, tc.Expected)
		}
	}
	for _, tc := range suite.Valid {
		if got := refValid10(ranges, tc.Input) || refValid13(ranges, tc.Input); got != tc.Expected {
			t.Errorf("valid(%q) = %v; spec has %v", tc.Input, got, tc.Expected)
		}
	}
	for _, tc := range suite.ValidCheck {
		if got := refValidCheckDigit(tc.Input); got != tc.Expected {
			t.Errorf("valid_check_digit(%q) = %v; spec has %v", tc.Input, got, tc.Expected)
		}
	}
	for _, tc := range suite.Parse {
		got := refParse(ranges, tc.Input)
		got.Input = tc.Input
		if got != tc {
			t.Errorf("parse(%q) = %+v; spec has %+v", tc.Input, got, tc)
		}
	}
	for _, tc := range suite.To13 {
		got := refTo13(ranges, tc.Input)
		if !optEqual(got, tc.Expected) {
			t.Errorf("to_13(%q) = %v; spec has %v", tc.Input, fmtOpt(got), fmtOpt(tc.Expected))
		}
	}
	for _, tc := range suite.To10 {
		got := refTo10(ranges, tc.Input)
		if !optEqual(got, tc.Expected) {
			t.Errorf("to_10(%q) = %v; spec has %v", tc.Input, fmtOpt(got), fmtOpt(tc.Expected))
		}
	}
	for _, tc := range suite.Hyphenate {
		if got := refHyphenate(ranges, tc.Input); got != tc.Expected {
			t.Errorf("hyphenate(%q) = %q; spec has %q", tc.Input, got, tc.Expected)
		}
	}
	for _, tc := range suite.Decode {
		got := refDecode(ranges, tc.Input)
		gotJSON, _ := json.Marshal(got)
		wantJSON, _ := json.Marshal(tc.Expected)
		if !bytes.Equal(gotJSON, wantJSON) {
			t.Errorf("decode(%q) =\n  %s\nspec has:\n  %s", tc.Input, gotJSON, wantJSON)
		}
	}
	for _, tc := range suite.Language {
		got := refLanguage(tc.Input)
		if !optEqual(got, tc.Expected) {
			t.Errorf("language(%q) = %v; spec has %v", tc.Input, fmtOpt(got), fmtOpt(tc.Expected))
		}
	}
	for _, tc := range suite.Groups {
		var got *string
		if g, ok := ranges.Groups[tc.Input]; ok {
			got = strPtr(g.Name)
		}
		if !optEqual(got, tc.Expected) {
			t.Errorf("groups(%q) = %v; spec has %v", tc.Input, fmtOpt(got), fmtOpt(tc.Expected))
		}
	}
}

var refLabel = regexp.MustCompile(`(?i)^\s*isbn(?:-?1[03])?\s*:?`)

func refClean(s string) string {
	s = refLabel.ReplaceAllString(s, "")
	var b strings.Builder
	for _, r := range s {
		switch {
		case r == '-' || r == ' ' || r == '\u00a0' || (r >= '\u2010' && r <= '\u2015') || r == '\u2212' || r == '\t':
		case r == 'x':
			b.WriteByte('X')
		default:
			b.WriteRune(r)
		}
	}
	return b.String()
}

func refIsDigits(s string) bool {
	if s == "" {
		return false
	}
	for i := range len(s) {
		if s[i] < '0' || s[i] > '9' {
			return false
		}
	}
	return true
}

func refIs13Shaped(c string) bool {
	return len(c) == 13 && refIsDigits(c) && (strings.HasPrefix(c, "978") || strings.HasPrefix(c, "979"))
}

func refIs10Shaped(c string) bool {
	return len(c) == 10 && refIsDigits(c[:9]) && ((c[9] >= '0' && c[9] <= '9') || c[9] == 'X')
}

func refCheckDigit10(first9 string) *string {
	if len(first9) != 9 || !refIsDigits(first9) {
		return nil
	}
	sum := 0
	for i := range 9 {
		sum += int(first9[i]-'0') * (10 - i)
	}
	check := (11 - sum%11) % 11
	out := string(byte('0' + check))
	if check == 10 {
		out = "X"
	}
	return &out
}

func refCheckDigit13(first12 string) *string {
	if len(first12) != 12 || !refIsDigits(first12) {
		return nil
	}
	sum := 0
	for i := range 12 {
		d := int(first12[i] - '0')
		if i%2 == 1 {
			d *= 3
		}
		sum += d
	}
	out := string(byte('0' + (10-sum%10)%10))
	return &out
}

func refValidCheckDigit(s string) bool {
	c := refClean(s)
	switch {
	case refIs13Shaped(c):
		return *refCheckDigit13(c[:12]) == c[12:]
	case refIs10Shaped(c):
		return *refCheckDigit10(c[:9]) == c[9:]
	default:
		return false
	}
}

func refAssigned(r *Ranges, first12 string) bool {
	_, _, _, publication := refParts(r, first12+"0")
	return publication != ""
}

func refValid10(r *Ranges, s string) bool {
	c := refClean(s)
	return refIs10Shaped(c) && refValidCheckDigit(c) && refAssigned(r, "978"+c[:9])
}

func refValid13(r *Ranges, s string) bool {
	c := refClean(s)
	return refIs13Shaped(c) && refValidCheckDigit(c) && refAssigned(r, c[:12])
}

func refParse(r *Ranges, s string) parseCase {
	c := refClean(s)
	switch {
	case refIs13Shaped(c):
		if !refAssigned(r, c[:12]) {
			return parseCase{Status: "unassigned"}
		}
		want := *refCheckDigit13(c[:12])
		if c[12:] != want {
			fixed := c[:12] + want
			return parseCase{Status: "check_digit", Given: c, Corrected: fixed, ISBN13: fixed}
		}
		return parseCase{Status: "valid", ISBN13: c}
	case refIs10Shaped(c):
		if !refAssigned(r, "978"+c[:9]) {
			return parseCase{Status: "unassigned"}
		}
		want := *refCheckDigit10(c[:9])
		f13 := "978" + c[:9] + *refCheckDigit13("978" + c[:9])
		if c[9:] != want {
			return parseCase{Status: "check_digit", Given: c, Corrected: c[:9] + want, ISBN13: f13}
		}
		return parseCase{Status: "valid", ISBN13: f13}
	default:
		return parseCase{Status: "not_isbn"}
	}
}

func refTo13(r *Ranges, s string) *string {
	p := refParse(r, s)
	if p.Status != "valid" {
		return nil
	}
	return &p.ISBN13
}

func refTo10(r *Ranges, s string) *string {
	p := refParse(r, s)
	if p.Status != "valid" || !strings.HasPrefix(p.ISBN13, "978") {
		return nil
	}
	out := p.ISBN13[3:12] + *refCheckDigit10(p.ISBN13[3:12])
	return &out
}

func refParts(r *Ranges, isbn13 string) (prefix, group, registrant, publication string) {
	prefix = isbn13[:3]
	group = refMatchPart(r.Prefixes[prefix], isbn13[3:12])
	if group == "" {
		return prefix, "", "", ""
	}
	rest := isbn13[3+len(group) : 12]
	registrant = refMatchPart(r.Groups[prefix+"-"+group].Rules, rest)
	if registrant == "" || len(registrant) >= len(rest) {
		return prefix, group, "", ""
	}
	return prefix, group, registrant, rest[len(registrant):]
}

func refMatchPart(rules []Rule, digits string) string {
	seven := digits
	if len(seven) > 7 {
		seven = seven[:7]
	}
	val, err := strconv.Atoi(seven + strings.Repeat("0", 7-len(seven)))
	if err != nil {
		return ""
	}
	for _, rule := range rules {
		if val >= rule.Low && val <= rule.High {
			if rule.Length > len(digits) {
				return ""
			}
			return digits[:rule.Length]
		}
	}
	return ""
}

func refHyphenate(r *Ranges, s string) string {
	c := refClean(s)
	var as13 string
	switch {
	case refIs13Shaped(c):
		as13 = c
	case refIs10Shaped(c):
		as13 = "978" + c[:9] + "0"
	default:
		return c
	}
	prefix, group, registrant, publication := refParts(r, as13)
	if publication == "" {
		return c
	}
	parts := []string{prefix, group, registrant, publication, c[len(c)-1:]}
	if len(c) == 10 {
		parts = parts[1:]
	}
	return strings.Join(parts, "-")
}

func refDecode(r *Ranges, s string) *decodedISBN {
	p := refParse(r, s)
	if p.Status != "valid" {
		return nil
	}
	isbn13 := p.ISBN13
	prefix, group, registrant, publication := refParts(r, isbn13)
	return &decodedISBN{
		ISBN13:      isbn13,
		ISBN10:      refTo10(r, isbn13),
		Hyphenated:  strings.Join([]string{prefix, group, registrant, publication, isbn13[12:]}, "-"),
		Prefix:      prefix,
		Group:       strPtr(group),
		GroupName:   strPtr(r.Groups[prefix+"-"+group].Name),
		Registrant:  strPtr(registrant),
		Publication: strPtr(publication),
		CheckDigit:  isbn13[12:],
		Assigned:    true,
		Language:    refLanguage(isbn13),
	}
}

var refLanguages = func() map[string]string {
	m := map[string]string{}
	for lang, prefixes := range map[string][]string{
		"en": {"9780", "9781", "9798"},
		"fr": {"9782", "97910"},
		"de": {"9783"},
		"ja": {"9784"},
		"zh": {"9787", "978957", "978986"},
		"no": {"97882"},
		"pl": {"97883"},
		"es": {"97884", "978950", "978956", "978958", "978959", "978968", "978970", "978987", "978607"},
		"pt": {"97885", "97865", "978972", "978989"},
		"da": {"97887"},
		"it": {"97888", "97912"},
		"ko": {"97889", "97911"},
		"nl": {"97890", "97894"},
		"sv": {"97891"},
		"fi": {"978951", "978952"},
		"el": {"978960", "978618"},
		"hu": {"978963", "978615"},
		"tr": {"978975", "978605", "978625"},
		"ro": {"978973", "978606"},
	} {
		for _, p := range prefixes {
			m[p] = lang
		}
	}
	return m
}()

func refLanguage(s string) *string {
	c := refClean(s)
	var as13 string
	switch {
	case refIs13Shaped(c):
		as13 = c
	case refIs10Shaped(c):
		as13 = "978" + c[:9] + "0"
	default:
		return nil
	}
	for n := 6; n >= 4; n-- {
		if lang, ok := refLanguages[as13[:n]]; ok {
			return strPtr(lang)
		}
	}
	return nil
}

func strPtr(s string) *string { return &s }

func optEqual(a, b *string) bool {
	if a == nil || b == nil {
		return a == b
	}
	return *a == *b
}

func fmtOpt(s *string) string {
	if s == nil {
		return "<nil>"
	}
	return strconv.Quote(*s)
}
