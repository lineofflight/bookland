package main

import (
	"bytes"
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/lineofflight/bookland/tools/internal/rangemessage"
)

func buildXMLFixture(serial, date string, firstLen int) string {
	var b strings.Builder
	b.WriteString("<?xml version='1.0' encoding='utf-8'?>\n<ISBNRangeMessage>\n")
	fmt.Fprintf(&b, "  <MessageSerialNumber>%s</MessageSerialNumber>\n", serial)
	fmt.Fprintf(&b, "  <MessageDate>%s</MessageDate>\n", date)
	b.WriteString(`  <EAN.UCCPrefixes>
    <EAN.UCC>
      <Prefix>978</Prefix>
      <Rules><Rule><Range>0000000-5999999</Range><Length>1</Length></Rule></Rules>
    </EAN.UCC>
    <EAN.UCC>
      <Prefix>979</Prefix>
      <Rules><Rule><Range>8000000-8999999</Range><Length>1</Length></Rule></Rules>
    </EAN.UCC>
  </EAN.UCCPrefixes>
  <RegistrationGroups>
`)
	fmt.Fprintf(&b, `    <Group>
      <Prefix>978-0</Prefix>
      <Agency>English language</Agency>
      <Rules><Rule><Range>0000000-1999999</Range><Length>%d</Length></Rule></Rules>
    </Group>
`, firstLen)
	for i := range rangemessage.MinGroups {
		fmt.Fprintf(&b, `    <Group>
      <Prefix>978-99%03d</Prefix>
      <Agency>Group %d</Agency>
      <Rules><Rule><Range>0000000-9999999</Range><Length>0</Length></Rule></Rules>
    </Group>
`, i, i)
	}
	b.WriteString("  </RegistrationGroups>\n</ISBNRangeMessage>\n")
	return b.String()
}

func TestRunIfChanged(t *testing.T) {
	t.Parallel()
	dir := t.TempDir()
	outPath := filepath.Join(dir, "ranges.json")
	xml1 := filepath.Join(dir, "v1.xml")
	xml2 := filepath.Join(dir, "v2-same-ranges.xml")
	xml3 := filepath.Join(dir, "v3-updated-range.xml")

	if err := os.WriteFile(xml1, []byte(buildXMLFixture("s1", "Wed, 16 Dec 2026 09:00:00 UTC", 2)), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(xml2, []byte(buildXMLFixture("s2", "Thu, 17 Dec 2026 09:00:00 UTC", 2)), 0o644); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(xml3, []byte(buildXMLFixture("s3", "Fri, 18 Dec 2026 09:00:00 UTC", 3)), 0o644); err != nil {
		t.Fatal(err)
	}

	var stdout bytes.Buffer
	if err := run(context.Background(), []string{"--from", xml1, "--out", outPath, "--if-changed"}, &stdout); err != nil {
		t.Fatalf("first run: %v", err)
	}
	if stdout.String() != "changed\n" {
		t.Fatalf("first stdout = %q; want %q", stdout.String(), "changed\n")
	}
	firstBytes, err := os.ReadFile(outPath)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(firstBytes), `"serial": "s1"`) {
		t.Fatalf("expected s1 in ranges.json:\n%s", firstBytes)
	}

	// Same prefixes and groups, different serial and date: file must stay untouched.
	stdout.Reset()
	if err := run(context.Background(), []string{"--from", xml2, "--out", outPath, "--if-changed"}, &stdout); err != nil {
		t.Fatalf("second run: %v", err)
	}
	if stdout.String() != "unchanged\n" {
		t.Fatalf("second stdout = %q; want %q", stdout.String(), "unchanged\n")
	}
	secondBytes, err := os.ReadFile(outPath)
	if err != nil {
		t.Fatal(err)
	}
	if !bytes.Equal(firstBytes, secondBytes) {
		t.Fatal("ranges.json changed despite unchanged semantic content")
	}

	// Semantic change in 978-0 rule length: file updates and prints changed.
	stdout.Reset()
	if err := run(context.Background(), []string{"--from", xml3, "--out", outPath, "--if-changed"}, &stdout); err != nil {
		t.Fatalf("third run: %v", err)
	}
	if stdout.String() != "changed\n" {
		t.Fatalf("third stdout = %q; want %q", stdout.String(), "changed\n")
	}
	thirdBytes, err := os.ReadFile(outPath)
	if err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(string(thirdBytes), `"serial": "s3"`) {
		t.Fatalf("expected s3 in updated ranges.json")
	}
}

func TestRunRejectsSmallFixtureWithoutClobbering(t *testing.T) {
	t.Parallel()
	dir := t.TempDir()
	outPath := filepath.Join(dir, "ranges.json")
	sentinel := []byte("keep-me")
	if err := os.WriteFile(outPath, sentinel, 0o644); err != nil {
		t.Fatal(err)
	}

	smallFixture := filepath.Join("..", "..", "internal", "rangemessage", "testdata", "RangeMessage.xml")
	var stdout bytes.Buffer
	if err := run(context.Background(), []string{"--from", smallFixture, "--out", outPath}, &stdout); err == nil {
		t.Fatal("expected sanity check failure on small fixture")
	}
	got, err := os.ReadFile(outPath)
	if err != nil || !bytes.Equal(got, sentinel) {
		t.Fatalf("existing file clobbered on failed validation: %q, %v", got, err)
	}
}

func TestRunDefaultOutPath(t *testing.T) {
	root := t.TempDir()
	toolsDir := filepath.Join(root, "tools")
	if err := os.MkdirAll(toolsDir, 0o755); err != nil {
		t.Fatal(err)
	}
	xmlPath := filepath.Join(toolsDir, "RangeMessage.xml")
	if err := os.WriteFile(xmlPath, []byte(buildXMLFixture("s-default", "Wed, 16 Dec 2026 09:00:00 UTC", 2)), 0o644); err != nil {
		t.Fatal(err)
	}

	t.Chdir(toolsDir)
	var stdout bytes.Buffer
	if err := run(context.Background(), []string{"--from", "RangeMessage.xml"}, &stdout); err != nil {
		t.Fatalf("run default --out: %v", err)
	}

	got, err := os.ReadFile(filepath.Join(root, "ranges.json"))
	if err != nil {
		t.Fatalf("read ../ranges.json: %v", err)
	}
	if !strings.Contains(string(got), `"serial": "s-default"`) {
		t.Fatalf("unexpected ranges.json content:\n%s", got)
	}
}
