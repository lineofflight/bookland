package main

import (
	"os"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"testing"
)

var fixtures = map[string]string{
	"ruby/lib/bookland/version.rb":    "# frozen_string_literal: true\n\nmodule Bookland\n  VERSION = \"4.0.0\" #: String\nend\n",
	"python/pyproject.toml":           "[project]\nname = \"bookland\"\nversion = \"1.0.0\"\nrequires-python = \">=3.10\"\n\n[tool.mypy]\npython_version = \"3.10\"\n",
	"python/src/bookland/__init__.py": "from .ranges import Ranges\n\n__version__ = \"1.0.0\"\n",
	"js/package.json":                 "{\n  \"name\": \"@lineofflight/bookland\",\n  \"version\": \"1.0.0\",\n  \"devDependencies\": {\n    \"typescript\": \"^7.0.2\"\n  }\n}\n",
	"js/package-lock.json": `{
  "name": "@lineofflight/bookland",
  "version": "1.0.0",
  "lockfileVersion": 3,
  "packages": {
    "": {
      "name": "@lineofflight/bookland",
      "version": "1.0.0",
      "license": "MIT"
    },
    "node_modules/typescript": {
      "version": "1.0.0"
    }
  }
}
`,
	"rust/Cargo.toml":                     "[package]\nname = \"bookland\"\nversion = \"1.0.0\"\nedition = \"2021\"\n",
	"rust/Cargo.lock":                     "version = 3\n\n[[package]]\nname = \"bookland\"\nversion = \"1.0.0\"\n",
	"elixir/mix.exs":                      "defmodule Bookland.MixProject do\n  @version \"1.0.0\"\nend\n",
	"java/pom.xml":                        "<project>\n  <artifactId>bookland</artifactId>\n  <version>1.0.0</version>\n  <dependencies>\n    <dependency>\n      <version>5.14.5</version>\n    </dependency>\n  </dependencies>\n</project>\n",
	"dotnet/src/Bookland/Bookland.csproj": "<Project Sdk=\"Microsoft.NET.Sdk\">\n  <PropertyGroup>\n    <Version>1.0.0</Version>\n  </PropertyGroup>\n</Project>\n",
}

func writeFixtures(t *testing.T) string {
	t.Helper()
	root := t.TempDir()
	for p, content := range fixtures {
		path := filepath.Join(root, p)
		if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
			t.Fatal(err)
		}
		if err := os.WriteFile(path, []byte(content), 0o644); err != nil {
			t.Fatal(err)
		}
	}
	return root
}

func readFile(t *testing.T, root, p string) string {
	t.Helper()
	b, err := os.ReadFile(filepath.Join(root, p))
	if err != nil {
		t.Fatal(err)
	}
	return string(b)
}

func TestBumpFirstRelease(t *testing.T) {
	t.Parallel()
	root := writeFixtures(t)
	tags := append([]string{"v2.0.0.beta"}, legacyRootTags...)

	got, err := bump(root, tags)
	if err != nil {
		t.Fatal(err)
	}
	want := []string{
		"go_tag=go/v2.0.0",
		"ruby_tag=ruby/v4.0.0",
		"python_tag=python/v1.0.0",
		"js_tag=js/v1.0.0",
		"rust_tag=rust/v1.0.0",
		"elixir_tag=elixir/v1.0.0",
		"java_tag=java/v1.0.0",
		"dotnet_tag=dotnet/v1.0.0",
		"php_tag=v4.0.0",
	}
	if !slices.Equal(got, want) {
		t.Fatalf("bump() = %q; want %q", got, want)
	}
	for p, content := range fixtures {
		if readFile(t, root, p) != content {
			t.Errorf("%s changed on first release", p)
		}
	}
}

func TestBumpReleasedPackages(t *testing.T) {
	t.Parallel()
	root := writeFixtures(t)
	tags := append([]string{
		"go/v1.1.1", "go/v2.0.0", "go/v2.0.10", "go/v2.0.9",
		"ruby/v4.0.0",
		"python/v1.0.0",
		"js/v1.0.0",
		"rust/v1.0.0",
		"elixir/v0.9.0",
		"java/v1.0.0",
		"dotnet/v1.0.0",
		"v1.2.1", "v4.0.0", "v4.0.1",
	}, legacyRootTags...)

	got, err := bump(root, tags)
	if err != nil {
		t.Fatal(err)
	}
	want := []string{
		"go_tag=go/v2.0.11",
		"ruby_tag=ruby/v4.0.1",
		"python_tag=python/v1.0.1",
		"js_tag=js/v1.0.1",
		"rust_tag=rust/v1.0.1",
		"elixir_tag=elixir/v1.0.0",
		"java_tag=java/v1.0.1",
		"dotnet_tag=dotnet/v1.0.1",
		"php_tag=v4.0.2",
	}
	if !slices.Equal(got, want) {
		t.Fatalf("bump() = %q; want %q", got, want)
	}

	for p, content := range fixtures {
		got := readFile(t, root, p)
		switch {
		case p == "elixir/mix.exs":
			if got != content {
				t.Errorf("%s changed though elixir/v1.0.0 is unreleased", p)
			}
		case p == "ruby/lib/bookland/version.rb":
			if got != strings.Replace(content, "4.0.0", "4.0.1", 1) {
				t.Errorf("%s = %q", p, got)
			}
		case p == "js/package-lock.json":
			// Both package versions bump; dependency versions stay put.
			if strings.Count(got, `"version": "1.0.1"`) != 2 || !strings.Contains(got, `      "version": "1.0.0"`) {
				t.Errorf("%s = %q", p, got)
			}
		default:
			if got != strings.Replace(content, "1.0.0", "1.0.1", 1) {
				t.Errorf("%s = %q", p, got)
			}
		}
	}
}

// A major release of a tag-versioned package starts at its floor, however high
// the tags of the previous major run.
func TestBumpStartsMajorAtFloor(t *testing.T) {
	t.Parallel()
	root := writeFixtures(t)
	tags := append([]string{"go/v1.0.0", "go/v1.1.1", "v1.1.0", "v1.2.1"}, legacyRootTags...)

	got, err := bump(root, tags)
	if err != nil {
		t.Fatal(err)
	}
	if !slices.Contains(got, "go_tag=go/v2.0.0") || !slices.Contains(got, "php_tag=v4.0.0") {
		t.Fatalf("bump() = %q; want go/v2.0.0 and v4.0.0", got)
	}
}

// The Go major version is part of the module path, so the floor and go.mod
// must agree or the tag would not resolve.
func TestGoFloorMatchesModulePath(t *testing.T) {
	t.Parallel()
	b, err := os.ReadFile(filepath.Join("..", "..", "..", "go", "go.mod"))
	if err != nil {
		t.Fatal(err)
	}
	want := "module github.com/lineofflight/bookland/go/v" + strconv.Itoa(minGoVersion.major) + "\n"
	if !strings.HasPrefix(string(b), want) {
		t.Errorf("go/go.mod does not start with %q", want)
	}
}

func TestBumpRejectsMismatchedVersions(t *testing.T) {
	t.Parallel()
	root := writeFixtures(t)
	path := filepath.Join(root, "python/src/bookland/__init__.py")
	if err := os.WriteFile(path, []byte("__version__ = \"1.0.1\"\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	_, err := bump(root, []string{"ruby/v4.0.0"})
	if err == nil || !strings.Contains(err.Error(), "does not match") {
		t.Fatalf("bump() error = %v; want version mismatch", err)
	}
	// Nothing is written when any package fails.
	if got := readFile(t, root, "ruby/lib/bookland/version.rb"); got != fixtures["ruby/lib/bookland/version.rb"] {
		t.Errorf("ruby version.rb written despite failure: %q", got)
	}
}

func TestBumpRejectsExistingTag(t *testing.T) {
	t.Parallel()
	root := writeFixtures(t)
	_, err := bump(root, []string{"rust/v1.0.0", "rust/v1.0.1"})
	if err == nil || !strings.Contains(err.Error(), "rust/v1.0.1 already exists") {
		t.Fatalf("bump() error = %v; want existing tag error", err)
	}
}

func TestBumpRejectsMissingVersion(t *testing.T) {
	t.Parallel()
	root := writeFixtures(t)
	if err := os.WriteFile(filepath.Join(root, "elixir/mix.exs"), []byte("defmodule X do\nend\n"), 0o644); err != nil {
		t.Fatal(err)
	}
	if _, err := bump(root, nil); err == nil {
		t.Fatal("bump() succeeded without an elixir version")
	}
}

func TestNextTagVersion(t *testing.T) {
	t.Parallel()
	tests := []struct {
		name  string
		tags  []string
		want  string
		floor version
	}{
		{"no tags", nil, "1.0.0", version{1, 0, 0}},
		{"numeric order", []string{"go/v1.0.2", "go/v1.0.10", "go/v1.1.0"}, "1.1.1", version{1, 0, 0}},
		{"ignores other prefixes and junk", []string{"ruby/v9.0.0", "go/v1.2.3-rc.1", "go/v01.0.0", "go/v1.0.0"}, "1.0.1", version{1, 0, 0}},
		{"floor above highest", []string{"go/v1.0.2", "go/v1.1.0"}, "2.0.0", version{2, 0, 0}},
		{"floor already tagged", []string{"go/v1.1.0", "go/v2.0.0"}, "2.0.1", version{2, 0, 0}},
	}
	for _, tt := range tests {
		if got := nextTagVersion(tt.tags, goTagPrefix, nil, tt.floor).String(); got != tt.want {
			t.Errorf("%s: nextTagVersion() = %s; want %s", tt.name, got, tt.want)
		}
	}

	// Root PHP tags skip legacy Ruby tags and never match prefixed tags.
	tags := append([]string{"go/v5.0.0", "ruby/v4.0.0"}, legacyRootTags...)
	if got := nextTagVersion(tags, phpTagPrefix, legacyRootTags, version{1, 1, 0}).String(); got != "1.1.0" {
		t.Errorf("php first = %s; want 1.1.0", got)
	}
	tags = append(tags, "v1.1.0", "v1.1.3")
	if got := nextTagVersion(tags, phpTagPrefix, legacyRootTags, version{1, 1, 0}).String(); got != "1.1.4" {
		t.Errorf("php next = %s; want 1.1.4", got)
	}
	if got := nextTagVersion(tags, phpTagPrefix, legacyRootTags, minPHPVersion).String(); got != "4.0.0" {
		t.Errorf("php major = %s; want 4.0.0", got)
	}
}

func TestParseVersion(t *testing.T) {
	t.Parallel()
	if v, err := parseVersion("4.0.12"); err != nil || v != (version{4, 0, 12}) {
		t.Errorf("parseVersion(4.0.12) = %v, %v", v, err)
	}
	for _, s := range []string{"", "1", "1.0", "1.0.0.0", "1.0.x", "1.0.-1", "1.01.0", "v1.0.0"} {
		if _, err := parseVersion(s); err == nil {
			t.Errorf("parseVersion(%q) succeeded", s)
		}
	}
}

func TestRepositoryManifests(t *testing.T) {
	t.Parallel()
	root := filepath.Join("..", "..", "..")
	for _, pkg := range manifestPackages {
		for _, loc := range pkg.locations {
			b, err := os.ReadFile(filepath.Join(root, loc.path))
			if err != nil {
				t.Fatal(err)
			}
			v, err := find(b, loc)
			if err != nil {
				t.Error(err)
				continue
			}
			if _, err := parseVersion(v); err != nil {
				t.Errorf("%s: %v", loc.path, err)
			}
		}
	}
}
