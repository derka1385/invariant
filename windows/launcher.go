// INVARIANT.exe runs the bundled Windows companion without a separate installation.
package main

import (
	"archive/zip"
	"bufio"
	"bytes"
	_ "embed"
	"fmt"
	"io"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"strings"
)

//go:embed companion.zip
var companion []byte

func main() {
	if err := run(); err != nil {
		fmt.Fprintln(os.Stderr, "INVARIANT:", err)
		fmt.Fprintln(os.Stderr, "Press Enter to close.")
		_, _ = bufio.NewReader(os.Stdin).ReadString('\n')
		os.Exit(1)
	}
}

func run() error {
	root, err := os.MkdirTemp("", "invariant-companion-")
	if err != nil {
		return err
	}
	defer os.RemoveAll(root)

	fmt.Println("Starting INVARIANT…")
	if err := unpack(root); err != nil {
		return err
	}

	// The child shares this console and handles Ctrl+C to shut down SyncHack.
	interrupt := make(chan os.Signal, 1)
	signal.Notify(interrupt, os.Interrupt)
	defer signal.Stop(interrupt)

	node := filepath.Join(root, "runtime", "node.exe")
	entry := filepath.Join(root, "synchack", "client-core", "companion.ts")
	app := exec.Command(node, entry)
	app.Dir = root
	app.Stdin, app.Stdout, app.Stderr = os.Stdin, os.Stdout, os.Stderr
	return app.Run()
}

func unpack(root string) error {
	archive, err := zip.NewReader(bytes.NewReader(companion), int64(len(companion)))
	if err != nil {
		return err
	}
	for _, file := range archive.File {
		name, err := filepath.Localize(strings.TrimSuffix(file.Name, "/"))
		if err != nil {
			return fmt.Errorf("invalid bundle path %q: %w", file.Name, err)
		}
		target := filepath.Join(root, name)
		if file.FileInfo().IsDir() {
			if err := os.MkdirAll(target, 0700); err != nil {
				return err
			}
			continue
		}
		if !file.Mode().IsRegular() {
			return fmt.Errorf("unexpected bundle entry %q", file.Name)
		}
		if err := os.MkdirAll(filepath.Dir(target), 0700); err != nil {
			return err
		}
		if err := writeFile(file, target); err != nil {
			return err
		}
	}
	return nil
}

func writeFile(file *zip.File, target string) error {
	source, err := file.Open()
	if err != nil {
		return err
	}
	defer source.Close()
	destination, err := os.OpenFile(target, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0700)
	if err != nil {
		return err
	}
	_, copyErr := io.Copy(destination, source)
	closeErr := destination.Close()
	if copyErr != nil {
		return copyErr
	}
	return closeErr
}
