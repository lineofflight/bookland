// Package rangemessage fetches, parses, validates, and serializes the
// International ISBN Agency's RangeMessage.xml into Bookland's ranges.json.
package rangemessage

import (
	"bytes"
	"context"
	"encoding/json"
	"encoding/xml"
	"fmt"
	"io"
	"maps"
	"net/http"
	"os"
	"slices"
	"sort"
	"strconv"
	"strings"
	"time"
)

// URL is where the International ISBN Agency publishes RangeMessage.xml.
const URL = "https://www.isbn-international.org/export_rangemessage.xml"

// UserAgent identifies Bookland when fetching RangeMessage.xml.
const UserAgent = "bookland (+https://github.com/lineofflight/bookland)"

// MinGroups is the minimum registration group count expected from a full
// International ISBN Agency RangeMessage.xml export.
const MinGroups = 200

// Ranges holds the parsed International ISBN Agency range table.
type Ranges struct {
	Source   string            `json:"source"`
	Serial   string            `json:"serial"`
	Date     string            `json:"date"`
	Prefixes map[string][]Rule `json:"prefixes"`
	Groups   map[string]Group  `json:"groups"`
}

// Group is a registration group's Agency name and assigned registrant ranges.
type Group struct {
	Name  string `json:"name"`
	Rules []Rule `json:"ranges"`
}

// Rule is a seven-digit range [Low, High] and the digit Length of the segment
// that begins there. It serializes as [low,high,length].
type Rule struct {
	Low    int
	High   int
	Length int
}

func (r Rule) MarshalJSON() ([]byte, error) {
	return []byte(fmt.Sprintf("[%d,%d,%d]", r.Low, r.High, r.Length)), nil
}

func (r *Rule) UnmarshalJSON(b []byte) error {
	var a [3]int
	if err := json.Unmarshal(b, &a); err != nil {
		return err
	}
	r.Low, r.High, r.Length = a[0], a[1], a[2]
	return nil
}

// Fetch downloads RangeMessage.xml with Bookland's User-Agent.
func Fetch(ctx context.Context, client *http.Client) ([]byte, error) {
	if client == nil {
		client = &http.Client{Timeout: 60 * time.Second}
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, URL, nil)
	if err != nil {
		return nil, err
	}
	req.Header.Set("User-Agent", UserAgent)
	resp, err := client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != http.StatusOK {
		return nil, fmt.Errorf("GET %s: %s", URL, resp.Status)
	}
	return io.ReadAll(io.LimitReader(resp.Body, 16<<20))
}

type xmlMessage struct {
	XMLName  xml.Name   `xml:"ISBNRangeMessage"`
	Serial   string     `xml:"MessageSerialNumber"`
	Date     string     `xml:"MessageDate"`
	Prefixes []xmlGroup `xml:"EAN.UCCPrefixes>EAN.UCC"`
	Groups   []xmlGroup `xml:"RegistrationGroups>Group"`
}

type xmlGroup struct {
	Prefix string    `xml:"Prefix"`
	Agency string    `xml:"Agency"`
	Rules  []xmlRule `xml:"Rules>Rule"`
}

type xmlRule struct {
	Range  string `xml:"Range"`
	Length int    `xml:"Length"`
}

// Parse decodes RangeMessage.xml bytes into Ranges, dropping unassigned
// (length 0) rules while retaining every registration group's name.
func Parse(b []byte) (*Ranges, error) {
	var msg xmlMessage
	dec := xml.NewDecoder(bytes.NewReader(b))
	dec.Strict = false
	if err := dec.Decode(&msg); err != nil {
		return nil, fmt.Errorf("RangeMessage: %w", err)
	}
	r := &Ranges{
		Source:   URL,
		Serial:   strings.TrimSpace(msg.Serial),
		Date:     strings.TrimSpace(msg.Date),
		Prefixes: make(map[string][]Rule, len(msg.Prefixes)),
		Groups:   make(map[string]Group, len(msg.Groups)),
	}
	for _, p := range msg.Prefixes {
		key := strings.TrimSpace(p.Prefix)
		rules, err := assignedRules(p.Rules)
		if err != nil {
			return nil, fmt.Errorf("RangeMessage %s: %w", key, err)
		}
		r.Prefixes[key] = rules
	}
	for _, g := range msg.Groups {
		key := strings.TrimSpace(g.Prefix)
		rules, err := assignedRules(g.Rules)
		if err != nil {
			return nil, fmt.Errorf("RangeMessage %s: %w", key, err)
		}
		r.Groups[key] = Group{
			Name:  strings.TrimSpace(g.Agency),
			Rules: rules,
		}
	}
	if len(r.Prefixes) == 0 || len(r.Groups) == 0 {
		return nil, fmt.Errorf("RangeMessage: no prefixes or groups")
	}
	return r, nil
}

func assignedRules(in []xmlRule) ([]Rule, error) {
	out := []Rule{}
	for _, rule := range in {
		if rule.Length <= 0 {
			continue
		}
		lowStr, highStr, ok := strings.Cut(strings.TrimSpace(rule.Range), "-")
		if !ok {
			return nil, fmt.Errorf("bad range %q", rule.Range)
		}
		low, err1 := strconv.Atoi(lowStr)
		high, err2 := strconv.Atoi(highStr)
		if err1 != nil || err2 != nil || low < 0 || high < low {
			return nil, fmt.Errorf("bad range %q", rule.Range)
		}
		out = append(out, Rule{Low: low, High: high, Length: rule.Length})
	}
	return out, nil
}

// Validate checks that r satisfies the sanity invariants expected of an
// International ISBN Agency export: non-empty serial and date, exact prefixes
// 978 and 979 (both non-empty), at least MinGroups groups, and non-empty names
// for every group.
func (r *Ranges) Validate() error {
	if r == nil {
		return fmt.Errorf("nil ranges")
	}
	if r.Serial == "" {
		return fmt.Errorf("empty serial")
	}
	if r.Date == "" {
		return fmt.Errorf("empty date")
	}
	if len(r.Prefixes) != 2 || len(r.Prefixes["978"]) == 0 || len(r.Prefixes["979"]) == 0 {
		return fmt.Errorf("expected non-empty prefixes 978 and 979, got %v", sortedKeys(r.Prefixes))
	}
	if len(r.Groups) < MinGroups {
		return fmt.Errorf("expected at least %d groups, got %d", MinGroups, len(r.Groups))
	}
	for _, key := range sortedKeys(r.Groups) {
		g := r.Groups[key]
		if key == "" {
			return fmt.Errorf("empty group key")
		}
		if g.Name == "" {
			return fmt.Errorf("group %s has empty name", key)
		}
	}
	return nil
}

// Load parses a ranges.json byte slice.
func Load(b []byte) (*Ranges, error) {
	var r Ranges
	if err := json.Unmarshal(b, &r); err != nil {
		return nil, err
	}
	if len(r.Prefixes) == 0 || len(r.Groups) == 0 {
		return nil, fmt.Errorf("no ranges")
	}
	for k, g := range r.Groups {
		if g.Rules == nil {
			g.Rules = []Rule{}
			r.Groups[k] = g
		}
	}
	return &r, nil
}

// LoadFile reads and parses a ranges.json file.
func LoadFile(path string) (*Ranges, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	return Load(b)
}

// Equal reports whether r and other have identical semantic range content
// (prefixes and groups), ignoring source, serial, and date.
func (r *Ranges) Equal(other *Ranges) bool {
	if r == nil || other == nil {
		return r == other
	}
	if !maps.EqualFunc(r.Prefixes, other.Prefixes, slices.Equal) {
		return false
	}
	return maps.EqualFunc(r.Groups, other.Groups, func(a, b Group) bool {
		return a.Name == b.Name && slices.Equal(a.Rules, b.Rules)
	})
}

// JSON formats r deterministically with sorted keys and one prefix or group
// per line, matching the canonical ranges.json layout.
func (r *Ranges) JSON() []byte {
	var b bytes.Buffer
	str := func(s string) string { j, _ := json.Marshal(s); return string(j) }
	rules := func(rs []Rule) string {
		if rs == nil {
			rs = []Rule{}
		}
		j, _ := json.Marshal(rs)
		return string(j)
	}
	fmt.Fprintf(&b, "{\n  \"source\": %s,\n  \"serial\": %s,\n  \"date\": %s,\n", str(r.Source), str(r.Serial), str(r.Date))
	b.WriteString("  \"prefixes\": {\n")
	pKeys := sortedKeys(r.Prefixes)
	for i, k := range pKeys {
		fmt.Fprintf(&b, "    %s: %s%s\n", str(k), rules(r.Prefixes[k]), comma(i, len(pKeys)))
	}
	b.WriteString("  },\n  \"groups\": {\n")
	gKeys := sortedKeys(r.Groups)
	for i, k := range gKeys {
		g := r.Groups[k]
		fmt.Fprintf(&b, "    %s: {\"name\": %s, \"ranges\": %s}%s\n", str(k), str(g.Name), rules(g.Rules), comma(i, len(gKeys)))
	}
	b.WriteString("  }\n}\n")
	return b.Bytes()
}

func comma(i, n int) string {
	if i < n-1 {
		return ","
	}
	return ""
}

func sortedKeys[V any](m map[string]V) []string {
	keys := make([]string, 0, len(m))
	for k := range m {
		keys = append(keys, k)
	}
	sort.Strings(keys)
	return keys
}
