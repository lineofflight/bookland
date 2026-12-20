// Command bump-versions prepares a range-update release for every language
// package. It bumps the PATCH version in each package manifest that has
// already been released (its tag exists), computes the next Go and PHP tags
// from git and their version floors, and prints one `<package>_tag=<tag>` line per package, ready to
// append to $GITHUB_OUTPUT.
package main

import (
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"slices"
	"strconv"
	"strings"
)

func main() {
	if err := run(os.Args[1:], os.Stdout); err != nil {
		fmt.Fprintf(os.Stderr, "bump-versions: %v\n", err)
		os.Exit(1)
	}
}

// location is one place a package's version string lives. The pattern's first
// capture group must match the version exactly once in the file.
type location struct {
	path    string
	pattern *regexp.Regexp
}

// manifestPackage is a package whose version lives in its manifests.
type manifestPackage struct {
	name      string
	locations []location
}

var manifestPackages = []manifestPackage{
	{"ruby", []location{
		{"ruby/lib/bookland/version.rb", regexp.MustCompile(`VERSION = "([^"]+)"`)},
	}},
	{"python", []location{
		{"python/pyproject.toml", regexp.MustCompile(`(?m)^version = "([^"]+)"`)},
		{"python/src/bookland/__init__.py", regexp.MustCompile(`(?m)^__version__ = "([^"]+)"`)},
	}},
	{"js", []location{
		{"js/package.json", regexp.MustCompile(`(?m)^  "version": "([^"]+)"`)},
		{"js/package-lock.json", regexp.MustCompile(`(?m)^  "version": "([^"]+)"`)},
		{"js/package-lock.json", regexp.MustCompile(`(?m)^    "": \{\n(?:      .*\n)*?      "version": "([^"]+)"`)},
	}},
	{"rust", []location{
		{"rust/Cargo.toml", regexp.MustCompile(`(?m)^version = "([^"]+)"`)},
		{"rust/Cargo.lock", regexp.MustCompile(`(?m)^name = "bookland"\nversion = "([^"]+)"`)},
	}},
	{"elixir", []location{
		{"elixir/mix.exs", regexp.MustCompile(`@version "([^"]+)"`)},
	}},
	{"java", []location{
		{"java/pom.xml", regexp.MustCompile(`(?m)^  <version>([^<]+)</version>`)},
	}},
	{"dotnet", []location{
		{"dotnet/src/Bookland/Bookland.csproj", regexp.MustCompile(`<Version>([^<]+)</Version>`)},
	}},
}

const (
	goTagPrefix  = "go/v"
	phpTagPrefix = "v"
)

// Go and PHP keep no version in a manifest, so their next tag is the patch
// bump of the highest existing tag, but never below these floors. Raise a
// floor to release a new MAJOR or MINOR; a manifest package does the same by
// editing its manifest. The Go floor's major must match the module path
// suffix in go/go.mod. PHP skips v2 and v3, which the old Ruby gem tagged.
var (
	minGoVersion  = version{2, 0, 0}
	minPHPVersion = version{4, 0, 0}
)

// legacyRootTags predate the PHP package and belong to the old Ruby gem.
var legacyRootTags = []string{
	"v0.1.0", "v0.2.0", "v0.3.0", "v0.3.1",
	"v1.0.0", "v1.0.1", "v1.0.2",
	"v2.0.0", "v3.0.0", "v3.1.0", "v3.2.0", "v3.2.1",
}

func run(args []string, stdout io.Writer) error {
	fs := flag.NewFlagSet("bump-versions", flag.ContinueOnError)
	root := fs.String("root", "..", "repository root")
	if err := fs.Parse(args); err != nil {
		return err
	}
	if fs.NArg() > 0 {
		return fmt.Errorf("unexpected arguments: %v", fs.Args())
	}

	out, err := exec.Command("git", "-C", *root, "tag", "--list").Output()
	if err != nil {
		return fmt.Errorf("listing git tags: %w", err)
	}
	tags := strings.Fields(string(out))

	lines, err := bump(*root, tags)
	if err != nil {
		return err
	}
	for _, line := range lines {
		if _, err := fmt.Fprintln(stdout, line); err != nil {
			return err
		}
	}
	return nil
}

// bump updates manifests under root and returns `<package>_tag=<tag>` lines in
// the order go, ruby, python, js, rust, elixir, java, dotnet, php.
func bump(root string, tags []string) ([]string, error) {
	var (
		lines   []string
		paths   []string // edited paths, in order
		pending = map[string][]byte{}
	)
	read := func(path string) ([]byte, error) {
		if b, ok := pending[path]; ok {
			return b, nil
		}
		return os.ReadFile(filepath.Join(root, path))
	}

	lines = append(lines, "go_tag="+goTagPrefix+nextTagVersion(tags, goTagPrefix, nil, minGoVersion).String())

	for _, pkg := range manifestPackages {
		var current string
		for _, loc := range pkg.locations {
			b, err := read(loc.path)
			if err != nil {
				return nil, err
			}
			v, err := find(b, loc)
			if err != nil {
				return nil, err
			}
			if current != "" && v != current {
				return nil, fmt.Errorf("%s: version %s in %s does not match %s", pkg.name, v, loc.path, current)
			}
			current = v
		}
		cur, err := parseVersion(current)
		if err != nil {
			return nil, fmt.Errorf("%s: %w", pkg.name, err)
		}

		prefix := pkg.name + "/v"
		next := cur
		if slices.Contains(tags, prefix+cur.String()) {
			next = cur.bumpPatch()
		}
		tag := prefix + next.String()
		if slices.Contains(tags, tag) {
			return nil, fmt.Errorf("%s: tag %s already exists", pkg.name, tag)
		}
		if next != cur {
			for _, loc := range pkg.locations {
				b, err := read(loc.path)
				if err != nil {
					return nil, err
				}
				if _, ok := pending[loc.path]; !ok {
					paths = append(paths, loc.path)
				}
				pending[loc.path] = replace(b, loc, next.String())
			}
		}
		lines = append(lines, pkg.name+"_tag="+tag)
	}

	lines = append(lines, "php_tag="+phpTagPrefix+nextTagVersion(tags, phpTagPrefix, legacyRootTags, minPHPVersion).String())

	// Write only after every package checked out, so a failure edits nothing.
	for _, p := range paths {
		if err := os.WriteFile(filepath.Join(root, p), pending[p], 0o644); err != nil {
			return nil, err
		}
	}
	return lines, nil
}

func find(b []byte, loc location) (string, error) {
	matches := loc.pattern.FindAllSubmatch(b, -1)
	if len(matches) != 1 {
		return "", fmt.Errorf("%s: found %d versions matching %s; want 1", loc.path, len(matches), loc.pattern)
	}
	return string(matches[0][1]), nil
}

func replace(b []byte, loc location, next string) []byte {
	idx := loc.pattern.FindSubmatchIndex(b)
	out := append([]byte{}, b[:idx[2]]...)
	out = append(out, next...)
	return append(out, b[idx[3]:]...)
}

// nextTagVersion returns the patch bump of the highest prefix+MAJOR.MINOR.PATCH
// tag, ignoring tags in skip, or floor when that is higher or there is none.
func nextTagVersion(tags []string, prefix string, skip []string, floor version) version {
	var (
		highest version
		found   bool
	)
	for _, tag := range tags {
		if slices.Contains(skip, tag) {
			continue
		}
		rest, ok := strings.CutPrefix(tag, prefix)
		if !ok {
			continue
		}
		v, err := parseVersion(rest)
		if err != nil {
			continue
		}
		if !found || highest.less(v) {
			highest, found = v, true
		}
	}
	if !found || highest.less(floor) {
		return floor
	}
	return highest.bumpPatch()
}

type version struct{ major, minor, patch int }

var errInvalidVersion = errors.New("invalid version")

func parseVersion(s string) (version, error) {
	parts := strings.Split(s, ".")
	if len(parts) != 3 {
		return version{}, fmt.Errorf("%w %q: want MAJOR.MINOR.PATCH", errInvalidVersion, s)
	}
	var nums [3]int
	for i, p := range parts {
		n, err := strconv.Atoi(p)
		if err != nil || n < 0 || p != strconv.Itoa(n) {
			return version{}, fmt.Errorf("%w %q: want MAJOR.MINOR.PATCH", errInvalidVersion, s)
		}
		nums[i] = n
	}
	return version{nums[0], nums[1], nums[2]}, nil
}

func (v version) String() string { return fmt.Sprintf("%d.%d.%d", v.major, v.minor, v.patch) }

func (v version) bumpPatch() version { return version{v.major, v.minor, v.patch + 1} }

func (v version) less(o version) bool {
	if v.major != o.major {
		return v.major < o.major
	}
	if v.minor != o.minor {
		return v.minor < o.minor
	}
	return v.patch < o.patch
}
