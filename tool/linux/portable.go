// Build beside bundle.zip. Flutter resolves assets relative to the inner ELF.
package main

import (
	"archive/zip"
	"bytes"
	_ "embed"
	"fmt"
	"os"
	"os/exec"
	"os/signal"
	"path/filepath"
	"syscall"
)

//go:embed bundle.zip
var bundle []byte

func launch() (int, error) {
	z, err := zip.NewReader(bytes.NewReader(bundle), int64(len(bundle)))
	if err != nil {
		return 1, err
	}
	dir, err := os.MkdirTemp("", "polar-")
	if err != nil {
		return 1, err
	}
	defer os.RemoveAll(dir)
	if err = os.CopyFS(dir, z); err != nil {
		return 1, err
	}
	path := filepath.Join(dir, "polar")
	if err = os.Chmod(path, 0700); err != nil {
		return 1, err
	}
	cmd := exec.Command(path, os.Args[1:]...)
	cmd.Stdin, cmd.Stdout, cmd.Stderr = os.Stdin, os.Stdout, os.Stderr
	signals := make(chan os.Signal, 1)
	signal.Notify(signals, syscall.SIGINT, syscall.SIGTERM, syscall.SIGHUP)
	defer signal.Stop(signals)
	if err = cmd.Start(); err != nil {
		return 1, fmt.Errorf("%w (check that TMPDIR allows execution)", err)
	}
	done := make(chan error, 1)
	go func() { done <- cmd.Wait() }()
	for {
		select {
		case sig := <-signals:
			_ = cmd.Process.Signal(sig)
		case err := <-done:
			if exit, ok := err.(*exec.ExitError); ok {
				if status := exit.Sys().(syscall.WaitStatus); status.Signaled() {
					return 128 + int(status.Signal()), nil
				}
				return exit.ExitCode(), nil
			}
			return 0, err
		}
	}
}
func main() {
	code, err := launch()
	if err != nil {
		fmt.Fprintln(os.Stderr, "Polar:", err)
		os.Exit(1)
	}
	os.Exit(code)
}
