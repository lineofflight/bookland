package bookland_test

import (
	"bytes"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"testing"

	"github.com/lineofflight/bookland/go/v2"
)

const customRangesJSON = `{
  "source": "https://example.test/custom-ranges.xml",
  "serial": "custom-serial-001",
  "date": "Wed, 16 Dec 2026 00:00:00 UTC",
  "prefixes": {
    "978": [[0, 5999999, 1], [9990000, 9999999, 5]]
  },
  "groups": {
    "978-0": {
      "name": "Custom English",
      "ranges": [[0, 9999999, 4]]
    },
    "978-99992": {
      "name": "Full Length Registrant",
      "ranges": [[5000000, 5999999, 4]]
    }
  }
}`

func TestEmbeddedRangesMatchesRoot(t *testing.T) {
	t.Parallel()

	embedded, err := os.ReadFile("ranges.json")
	if err != nil {
		t.Fatalf("read go/ranges.json: %v", err)
	}
	canonical, err := os.ReadFile(filepath.Join("..", "ranges.json"))
	if err != nil {
		t.Fatalf("read root ranges.json: %v", err)
	}
	if !bytes.Equal(embedded, canonical) {
		t.Fatal("go/ranges.json differs from canonical ../ranges.json")
	}
}

func TestDefaultRangesMetadata(t *testing.T) {
	t.Parallel()

	d1 := bookland.Default()
	d2 := bookland.Default()
	if d1 == nil {
		t.Fatal("Default() returned nil")
	}
	if d1 != d2 {
		t.Error("Default() did not return singleton *Ranges pointer")
	}
	if got := d1.Source(); got != "https://www.isbn-international.org/export_rangemessage.xml" {
		t.Errorf("Default().Source() = %q", got)
	}
	if d1.Serial() == "" {
		t.Error("Default().Serial() is empty")
	}
	if d1.Date() == "" {
		t.Error("Default().Date() is empty")
	}
}

func TestCustomRangesLoadAndImmutability(t *testing.T) {
	t.Parallel()

	buf := []byte(customRangesJSON)
	custom, err := bookland.Load(buf)
	if err != nil {
		t.Fatalf("Load(custom): %v", err)
	}

	// Mutate input buffer after Load to verify Ranges holds no mutable reference to input bytes.
	for i := range buf {
		buf[i] = 'x'
	}

	if custom.Source() != "https://example.test/custom-ranges.xml" {
		t.Errorf("custom.Source() = %q", custom.Source())
	}
	if custom.Serial() != "custom-serial-001" {
		t.Errorf("custom.Serial() = %q", custom.Serial())
	}
	if custom.Date() != "Wed, 16 Dec 2026 00:00:00 UTC" {
		t.Errorf("custom.Date() = %q", custom.Date())
	}

	// Custom ranges split 978-0 registrant at length 4, while Default() stays length 2.
	if got := custom.Hyphenate("9780141439518"); got != "978-0-1414-3951-8" {
		t.Errorf("custom.Hyphenate = %q; want 978-0-1414-3951-8", got)
	}
	if got := bookland.Hyphenate("9780141439518"); got != "978-0-14-143951-8" {
		t.Errorf("Default Hyphenate mutated: got %q; want 978-0-14-143951-8", got)
	}

	info, ok := custom.Decode("9780141439518")
	if !ok {
		t.Fatal("custom.Decode(9780141439518) returned false")
	}
	if info.GroupName != "Custom English" || info.Registrant != "1414" || info.Publication != "3951" || !info.Assigned {
		t.Errorf("custom.Decode(9780141439518) = %+v", info)
	}

	defInfo, ok := bookland.Decode("9780141439518")
	if !ok || defInfo.GroupName != "English language" || defInfo.Registrant != "14" || defInfo.Publication != "143951" {
		t.Errorf("Default Decode mutated: %+v", defInfo)
	}

	// Prefix rule [0, 5999999, 1] matches digit "3", but "978-3" is absent from custom groups.
	if _, ok := custom.Decode("9783161484100"); ok {
		t.Error("custom.Decode(unassigned group) returned true")
	}

	// Registrant rule of length 4 on 5-digit group 99992 leaves 0 publication digits -> unassigned.
	if _, ok := custom.Decode("9789999250009"); ok {
		t.Error("custom.Decode(zero publication digits) returned true")
	}
	if got := custom.Hyphenate("9789999250009"); got != "9789999250009" {
		t.Errorf("custom.Hyphenate(zero publication digits) = %q; want unhyphenated", got)
	}
}

func TestValidityFollowsRanges(t *testing.T) {
	t.Parallel()

	custom, err := bookland.Load([]byte(customRangesJSON))
	if err != nil {
		t.Fatalf("Load(custom): %v", err)
	}

	// 978-3 is assigned in Default() but absent from the custom groups.
	const german13, german10 = "9783161484100", "316148410X"
	if !bookland.Valid(german13) || !bookland.Valid13(german13) || !bookland.Valid10(german10) {
		t.Error("Default validity rejects an assigned 978-3 ISBN")
	}
	if custom.Valid(german13) || custom.Valid13(german13) || custom.Valid10(german10) || custom.Valid(german10) {
		t.Error("custom validity accepts an ISBN outside its ranges")
	}
	if !bookland.ValidCheckDigit(german13) || !bookland.ValidCheckDigit(german10) {
		t.Error("ValidCheckDigit rejects a right check digit")
	}
	if _, err := custom.Parse(german13); !errors.Is(err, bookland.ErrUnassigned) {
		t.Errorf("custom.Parse(unassigned) error = %v; want ErrUnassigned", err)
	}
	if got, ok := custom.To13(german10); ok || got != "" {
		t.Errorf("custom.To13(unassigned) = (%q, %v); want (\"\", false)", got, ok)
	}
	if got, ok := custom.To10(german13); ok || got != "" {
		t.Errorf("custom.To10(unassigned) = (%q, %v); want (\"\", false)", got, ok)
	}

	// 978-0 is assigned in both.
	if got, err := custom.Parse("0141439513"); err != nil || got != "9780141439518" {
		t.Errorf("custom.Parse(assigned) = (%q, %v)", got, err)
	}
	if !custom.Valid("9780141439518") || !custom.Valid13("9780141439518") || !custom.Valid10("0141439513") {
		t.Error("custom validity rejects an ISBN inside its ranges")
	}
	if got, ok := custom.To10("9780141439518"); !ok || got != "0141439513" {
		t.Errorf("custom.To10(assigned) = (%q, %v)", got, ok)
	}
	var cdErr *bookland.CheckDigitError
	if _, err := custom.Parse("9780141439510"); !errors.As(err, &cdErr) || cdErr.Corrected != "9780141439518" {
		t.Errorf("custom.Parse(bad check digit) error = %v; want *CheckDigitError", err)
	}

	// A wrong check digit outside the ranges is unassigned: no correction makes it an ISBN.
	if _, err := bookland.Parse("9790006500018"); !errors.Is(err, bookland.ErrUnassigned) {
		t.Errorf("Parse(unassigned, bad check digit) error = %v; want ErrUnassigned", err)
	}
}

func TestGroups(t *testing.T) {
	t.Parallel()

	custom, err := bookland.Load([]byte(customRangesJSON))
	if err != nil {
		t.Fatalf("Load(custom): %v", err)
	}
	want := []bookland.Group{
		{Prefix: "978", Group: "0", Name: "Custom English"},
		{Prefix: "978", Group: "99992", Name: "Full Length Registrant"},
	}
	got := custom.Groups()
	if !slices.Equal(got, want) {
		t.Fatalf("custom.Groups() = %+v; want %+v", got, want)
	}

	got[0].Name = "changed"
	if again := custom.Groups(); !slices.Equal(again, want) {
		t.Errorf("custom.Groups() after mutating a result = %+v; want %+v", again, want)
	}

	groups := bookland.Default().Groups()
	if !slices.IsSortedFunc(groups, func(a, b bookland.Group) int {
		return strings.Compare(a.Prefix+"-"+a.Group, b.Prefix+"-"+b.Group)
	}) {
		t.Error("Default().Groups() is not sorted")
	}
	for _, g := range []bookland.Group{
		{Prefix: "978", Group: "0", Name: "English language"},
		{Prefix: "979", Group: "8", Name: "United States"},
	} {
		if !slices.Contains(groups, g) {
			t.Errorf("Default().Groups() is missing %+v", g)
		}
	}
}

func TestLoadFile(t *testing.T) {
	t.Parallel()

	rootRanges, err := bookland.LoadFile("ranges.json")
	if err != nil {
		t.Fatalf("LoadFile(ranges.json): %v", err)
	}
	if rootRanges.Serial() != bookland.Default().Serial() || rootRanges.Date() != bookland.Default().Date() {
		t.Errorf("LoadFile metadata = (%q, %q); want (%q, %q)",
			rootRanges.Serial(), rootRanges.Date(), bookland.Default().Serial(), bookland.Default().Date())
	}

	path := filepath.Join(t.TempDir(), "custom.json")
	if err := os.WriteFile(path, []byte(customRangesJSON), 0o600); err != nil {
		t.Fatalf("write temp custom.json: %v", err)
	}
	custom, err := bookland.LoadFile(path)
	if err != nil {
		t.Fatalf("LoadFile(custom.json): %v", err)
	}
	if got := custom.Hyphenate("0141439513"); got != "0-1414-3951-3" {
		t.Errorf("custom.Hyphenate(0141439513) = %q; want 0-1414-3951-3", got)
	}

	if _, err := bookland.LoadFile(filepath.Join(t.TempDir(), "missing.json")); err == nil {
		t.Error("LoadFile(missing.json) succeeded; want error")
	}
}

func TestLoadRejectsInvalidPayloads(t *testing.T) {
	t.Parallel()

	badPayloads := []string{
		``,
		`{`,
		`{}`,
		`{"prefixes": {}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}`,
		`{"prefixes": {"978": [[0,5999999,1]]}, "groups": {}}`,
		`{"prefixes": {"978": [[0,5999999]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}`,
		`{"prefixes": {"978": [[0,5999999,1,2]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}`,
		`{"prefixes": {"978": [[-1,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}`,
		`{"prefixes": {"978": [[6000000,5999999,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}`,
		`{"prefixes": {"978": [[0,10000000,1]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}`,
		`{"prefixes": {"978": [[0,5999999,0]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}`,
		`{"prefixes": {"978": [[0,5999999,8]]}, "groups": {"978-0": {"name": "English", "ranges": [[0,1999999,2]]}}}`,
	}
	for _, payload := range badPayloads {
		if _, err := bookland.Load([]byte(payload)); err == nil {
			t.Errorf("Load(%s) succeeded; want error", payload)
		}
	}
}

func TestConcurrentRangesAndOperations(t *testing.T) {
	t.Parallel()

	custom, err := bookland.Load([]byte(customRangesJSON))
	if err != nil {
		t.Fatalf("Load(custom): %v", err)
	}

	var wg sync.WaitGroup
	for range 16 {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for range 50 {
				if d := bookland.Default(); d.Serial() == "" {
					t.Error("empty serial")
				}
				if got := bookland.Hyphenate("9780141439518"); got != "978-0-14-143951-8" {
					t.Errorf("Hyphenate = %q", got)
				}
				if got := custom.Hyphenate("9780141439518"); got != "978-0-1414-3951-8" {
					t.Errorf("custom.Hyphenate = %q", got)
				}
				if info, ok := bookland.Decode("0-8044-2957-x"); !ok || info.ISBN10 != "080442957X" {
					t.Errorf("Decode = %+v, %v", info, ok)
				}
				if info, ok := custom.Decode("9780141439518"); !ok || info.Registrant != "1414" {
					t.Errorf("custom.Decode = %+v, %v", info, ok)
				}
				if got, err := bookland.Parse("ISBN 978-0-14-143951-8"); err != nil || got != "9780141439518" {
					t.Errorf("Parse = %q, %v", got, err)
				}
				if got := bookland.Language("979-10-375-0000-7"); got != "fr" {
					t.Errorf("Language = %q", got)
				}
			}
		}()
	}
	wg.Wait()
}

func TestOfflineDependencyBoundary(t *testing.T) {
	t.Parallel()

	out, err := exec.Command("go", "list", "-f", "{{join .Deps \"\\n\"}}", ".").CombinedOutput()
	if err != nil {
		t.Fatalf("go list deps: %v\n%s", err, out)
	}
	deps := strings.Split(strings.TrimSpace(string(out)), "\n")
	for _, forbidden := range []string{
		"net/http",
		"net",
		"github.com/lineofflight/bookland/tools/internal/rangemessage",
	} {
		if slices.Contains(deps, forbidden) {
			t.Errorf("package bookland must not depend on %s", forbidden)
		}
	}
}
