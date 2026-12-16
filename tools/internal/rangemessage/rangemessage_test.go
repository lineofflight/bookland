package rangemessage

import (
	"context"
	"fmt"
	"io"
	"net/http"
	"os"
	"strings"
	"testing"
)

func TestParseAndJSON(t *testing.T) {
	t.Parallel()
	raw, err := os.ReadFile("testdata/RangeMessage.xml")
	if err != nil {
		t.Fatal(err)
	}
	r, err := Parse(raw)
	if err != nil {
		t.Fatal(err)
	}
	if r.Source != URL || r.Serial != "test-serial-001" || r.Date != "Wed, 16 Dec 2026 09:00:00 UTC" {
		t.Fatalf("unexpected provenance: %+v", r)
	}
	if got := r.Prefixes["978"]; len(got) != 2 || got[1] != (Rule{Low: 7000000, High: 7999999, Length: 1}) {
		t.Fatalf("978 rules = %v", got)
	}
	if got := r.Prefixes["979"]; len(got) != 2 || got[0] != (Rule{Low: 1000000, High: 1299999, Length: 2}) {
		t.Fatalf("979 rules = %v", got)
	}
	if g := r.Groups["978-0"]; g.Name != "English language" || len(g.Rules) != 2 {
		t.Fatalf("978-0 = %+v", g)
	}
	if g := r.Groups["978-611"]; g.Name != "Thailand" || len(g.Rules) != 0 {
		t.Fatalf("978-611 = %+v", g)
	}

	out := r.JSON()
	wantOrder := `"prefixes": {
    "978": [[0,5999999,1],[7000000,7999999,1]],
    "979": [[1000000,1299999,2],[8000000,8999999,1]]
  },
  "groups": {
    "978-0": {"name": "English language", "ranges": [[0,1999999,2],[2000000,6999999,3]]},
    "978-611": {"name": "Thailand", "ranges": []},
    "979-8": {"name": "United States", "ranges": [[8850000,8999999,5]]}
  }`
	if !strings.Contains(string(out), wantOrder) {
		t.Fatalf("deterministic JSON mismatch:\n%s", out)
	}

	roundTrip, err := Load(out)
	if err != nil {
		t.Fatalf("Load(JSON): %v", err)
	}
	if !r.Equal(roundTrip) {
		t.Fatal("round-tripped ranges not semantically equal")
	}
	if string(roundTrip.JSON()) != string(out) {
		t.Fatal("re-marshaled JSON differs from first JSON output")
	}
}

func TestParseRejectsJunk(t *testing.T) {
	t.Parallel()
	bad := []string{
		"",
		"<html>forbidden</html>",
		"<ISBNRangeMessage></ISBNRangeMessage>",
		`<ISBNRangeMessage><EAN.UCCPrefixes><EAN.UCC><Prefix>978</Prefix><Rules><Rule><Range>bad</Range><Length>1</Length></Rule></Rules></EAN.UCC></EAN.UCCPrefixes><RegistrationGroups><Group><Prefix>978-0</Prefix><Agency>X</Agency></Group></RegistrationGroups></ISBNRangeMessage>`,
		`<ISBNRangeMessage><EAN.UCCPrefixes><EAN.UCC><Prefix>978</Prefix><Rules><Rule><Range>500-100</Range><Length>1</Length></Rule></Rules></EAN.UCC></EAN.UCCPrefixes><RegistrationGroups><Group><Prefix>978-0</Prefix><Agency>X</Agency></Group></RegistrationGroups></ISBNRangeMessage>`,
	}
	for _, in := range bad {
		if _, err := Parse([]byte(in)); err == nil {
			t.Errorf("Parse(%q) unexpectedly succeeded", in)
		}
	}
}

func validSample() *Ranges {
	groups := make(map[string]Group, MinGroups+2)
	groups["978-0"] = Group{Name: "English language", Rules: []Rule{{Low: 0, High: 1999999, Length: 2}}}
	groups["979-8"] = Group{Name: "United States", Rules: []Rule{{Low: 0, High: 9999999, Length: 4}}}
	for i := range MinGroups {
		key := fmt.Sprintf("978-99%03d", i)
		groups[key] = Group{Name: fmt.Sprintf("Group %d", i), Rules: []Rule{}}
	}
	return &Ranges{
		Source: URL,
		Serial: "serial-123",
		Date:   "Wed, 16 Dec 2026 09:00:00 UTC",
		Prefixes: map[string][]Rule{
			"978": {{Low: 0, High: 5999999, Length: 1}},
			"979": {{Low: 8000000, High: 8999999, Length: 1}},
		},
		Groups: groups,
	}
}

func TestValidate(t *testing.T) {
	t.Parallel()
	if err := validSample().Validate(); err != nil {
		t.Fatalf("validSample failed Validate: %v", err)
	}

	t.Run("missing serial", func(t *testing.T) {
		r := validSample()
		r.Serial = ""
		if err := r.Validate(); err == nil {
			t.Error("expected error for empty serial")
		}
	})

	t.Run("missing date", func(t *testing.T) {
		r := validSample()
		r.Date = ""
		if err := r.Validate(); err == nil {
			t.Error("expected error for empty date")
		}
	})

	t.Run("missing 979 prefix", func(t *testing.T) {
		r := validSample()
		delete(r.Prefixes, "979")
		if err := r.Validate(); err == nil {
			t.Error("expected error when 979 prefix is missing")
		}
	})

	t.Run("extra prefix", func(t *testing.T) {
		r := validSample()
		r.Prefixes["977"] = []Rule{{Low: 0, High: 9999999, Length: 2}}
		if err := r.Validate(); err == nil {
			t.Error("expected error for unexpected prefix")
		}
	})

	t.Run("too few groups", func(t *testing.T) {
		raw, err := os.ReadFile("testdata/RangeMessage.xml")
		if err != nil {
			t.Fatal(err)
		}
		r, err := Parse(raw)
		if err != nil {
			t.Fatal(err)
		}
		if err := r.Validate(); err == nil {
			t.Error("expected error for fixture with < 200 groups")
		}
	})

	t.Run("empty group name", func(t *testing.T) {
		r := validSample()
		r.Groups["978-0"] = Group{Name: "", Rules: []Rule{{Low: 0, High: 1999999, Length: 2}}}
		if err := r.Validate(); err == nil {
			t.Error("expected error for empty group name")
		}
	})
}

func TestEqualIgnoresSerialAndDate(t *testing.T) {
	t.Parallel()
	a := validSample()
	b := validSample()
	b.Serial = "different-serial"
	b.Date = "Thu, 17 Dec 2026 09:00:00 UTC"
	b.Source = "local"
	if !a.Equal(b) {
		t.Fatal("expected Equal to ignore provenance fields")
	}

	b.Groups["978-0"] = Group{Name: "English", Rules: a.Groups["978-0"].Rules}
	if a.Equal(b) {
		t.Fatal("expected Equal to detect group name difference")
	}

	c := validSample()
	c.Groups["978-0"] = Group{Name: "English language", Rules: []Rule{{Low: 0, High: 1999999, Length: 3}}}
	if a.Equal(c) {
		t.Fatal("expected Equal to detect group rule difference")
	}
}

type roundTripFunc func(*http.Request) (*http.Response, error)

func (f roundTripFunc) RoundTrip(r *http.Request) (*http.Response, error) { return f(r) }

func TestFetchUserAgentAndStatus(t *testing.T) {
	t.Parallel()
	var gotUA, gotURL string
	client := &http.Client{Transport: roundTripFunc(func(r *http.Request) (*http.Response, error) {
		gotUA, gotURL = r.Header.Get("User-Agent"), r.URL.String()
		return &http.Response{
			StatusCode: http.StatusOK,
			Status:     "200 OK",
			Body:       io.NopCloser(strings.NewReader("<ISBNRangeMessage/>")),
		}, nil
	})}
	body, err := Fetch(context.Background(), client)
	if err != nil || string(body) != "<ISBNRangeMessage/>" {
		t.Fatalf("Fetch = %q, %v", body, err)
	}
	if gotUA != UserAgent || gotURL != URL {
		t.Fatalf("fetched %q with UA %q; want %q with %q", gotURL, gotUA, URL, UserAgent)
	}

	client.Transport = roundTripFunc(func(r *http.Request) (*http.Response, error) {
		return &http.Response{
			StatusCode: http.StatusServiceUnavailable,
			Status:     "503 Service Unavailable",
			Body:       io.NopCloser(strings.NewReader("")),
		}, nil
	})
	if _, err := Fetch(context.Background(), client); err == nil {
		t.Fatal("expected error on HTTP 503")
	}
}
