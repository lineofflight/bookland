// Command update-ranges fetches or reads the International ISBN Agency's
// RangeMessage.xml, validates it, and writes deterministic root ranges.json.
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
	if err := fs.Parse(args); err != nil {
		return err
	}
	if fs.NArg() > 0 {
		return fmt.Errorf("unexpected arguments: %v", fs.Args())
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

	if *ifChanged {
		prev, err := rangemessage.LoadFile(*out)
		if err != nil && !errors.Is(err, os.ErrNotExist) {
			return fmt.Errorf("reading existing %s: %w", *out, err)
		}
		if err == nil && prev.Equal(next) {
			_, err := fmt.Fprintln(stdout, "unchanged")
			return err
		}
	}

	if err := writeAtomic(*out, next.JSON()); err != nil {
		return err
	}
	if *ifChanged {
		_, err := fmt.Fprintln(stdout, "changed")
		return err
	}
	return nil
}

func writeAtomic(path string, data []byte) error {
	dir := filepath.Dir(path)
	tmp, err := os.CreateTemp(dir, ".ranges.json.*")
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
