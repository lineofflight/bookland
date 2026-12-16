// Command update-ranges fetches or reads the International ISBN Agency's
// RangeMessage.xml, validates it, and writes deterministic root ranges.json.
// With --sync it also copies ranges.json into every language package, and
// --check-sync verifies those copies offline.
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"os/signal"
	"path/filepath"
	"syscall"

	"github.com/lineofflight/bookland/tools/internal/rangemessage"
)

func main() {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	if err := run(ctx, os.Args[1:], os.Stdout); err != nil {
		fmt.Fprintf(os.Stderr, "update-ranges: %v\n", err)
		os.Exit(1)
	}
}

func run(ctx context.Context, args []string, stdout io.Writer) error {
	fs := flag.NewFlagSet("update-ranges", flag.ContinueOnError)
	from := fs.String("from", "", "read RangeMessage.xml from local path instead of fetching")
	out := fs.String("out", "../ranges.json", "path to write ranges.json")
	ifChanged := fs.Bool("if-changed", false, "compare semantic ranges and skip writing when unchanged")
	sync := fs.Bool("sync", false, "sync ranges.json into every language package next to --out")
	check := fs.Bool("check-sync", false, "verify language packages match ranges.json next to --out without fetching")
	if err := fs.Parse(args); err != nil {
		return err
	}
	if fs.NArg() > 0 {
		return fmt.Errorf("unexpected arguments: %v", fs.Args())
	}
	root := filepath.Dir(*out)
	if *check {
		if *sync || *from != "" || *ifChanged {
			return errors.New("--check-sync cannot be combined with --sync, --from, or --if-changed")
		}
		return checkSync(root, stdout)
	}

	var (
		raw []byte
		err error
	)
	if *from != "" {
		raw, err = os.ReadFile(*from)
	} else {
		raw, err = rangemessage.Fetch(ctx, nil)
	}
	if err != nil {
		return err
	}

	next, err := rangemessage.Parse(raw)
	if err != nil {
		return err
	}
	if err := next.Validate(); err != nil {
		return fmt.Errorf("sanity check failed: %w", err)
	}

	changed := true
	if *ifChanged {
		prev, err := rangemessage.LoadFile(*out)
		if err != nil && !errors.Is(err, os.ErrNotExist) {
			return fmt.Errorf("reading existing %s: %w", *out, err)
		}
		changed = err != nil || !prev.Equal(next)
	}

	if changed {
		if err := writeAtomic(*out, next.JSON()); err != nil {
			return err
		}
	}
	if *sync {
		if err := syncRanges(root); err != nil {
			return err
		}
	}
	if *ifChanged {
		status := "unchanged"
		if changed {
			status = "changed"
		}
		_, err := fmt.Fprintln(stdout, status)
		return err
	}
	return nil
}

func writeAtomic(path string, data []byte) error {
	dir := filepath.Dir(path)
	tmp, err := os.CreateTemp(dir, "."+filepath.Base(path)+".*")
	if err != nil {
		return err
	}
	tmpName := tmp.Name()
	cleanup := true
	defer func() {
		if cleanup {
			_ = os.Remove(tmpName)
		}
	}()

	if _, err := tmp.Write(data); err != nil {
		_ = tmp.Close()
		return err
	}
	if err := tmp.Chmod(0o644); err != nil {
		_ = tmp.Close()
		return err
	}
	if err := tmp.Close(); err != nil {
		return err
	}
	if err := os.Rename(tmpName, path); err != nil {
		return err
	}
	cleanup = false
	return nil
}
