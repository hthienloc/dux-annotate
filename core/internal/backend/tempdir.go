package backend

import (
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"time"
)

const staleTempMaxAge = time.Hour

// TempDir returns the private per-user temporary directory for dux-annotate.
// Prefers $XDG_RUNTIME_DIR/dux-annotate when XDG_RUNTIME_DIR is an absolute path,
// falling back to <os.TempDir()>/dux-annotate-<uid>.
func TempDir() string {
	if rt := os.Getenv("XDG_RUNTIME_DIR"); rt != "" && filepath.IsAbs(rt) {
		return filepath.Join(rt, AppID)
	}
	return filepath.Join(os.TempDir(), fmt.Sprintf("%s-%d", AppID, os.Getuid()))
}

// EnsureTempDir creates TempDir() with mode 0700 and enforces 0700 permissions on existing directories.
func EnsureTempDir() (string, error) {
	dir := TempDir()
	if err := os.MkdirAll(dir, 0o700); err != nil {
		return "", err
	}
	if err := os.Chmod(dir, 0o700); err != nil {
		return "", err
	}
	return dir, nil
}

// cleanupTempDir removes regular managed temp files in TempDir() older than maxAge.
// Passing maxAge == 0 removes all regular managed temp files.
func cleanupTempDir(maxAge time.Duration) {
	dir := TempDir()
	entries, err := os.ReadDir(dir)
	if err != nil {
		return
	}
	cutoff := time.Now().Add(-maxAge)
	for _, entry := range entries {
		name := entry.Name()
		if !strings.HasPrefix(name, TempPrefixGeneric) {
			continue
		}
		full := filepath.Join(dir, name)
		info, err := os.Lstat(full)
		if err != nil || !info.Mode().IsRegular() {
			continue
		}
		if maxAge > 0 && info.ModTime().After(cutoff) {
			continue
		}
		_ = os.Remove(full)
	}
}
