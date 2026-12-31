package main

import (
	"os"
	"path/filepath"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestParseParams(t *testing.T) {
	params, err := parseParams(nil)
	require.NoError(t, err)
	assert.Nil(t, params)

	params, err = parseParams([]string{
		"closeOnCopy=true",
		"jpegQuality=85",
		"saveDir=/tmp/shots",
		`prefs={"theme":"dark"}`,
	})
	require.NoError(t, err)
	assert.Equal(t, map[string]any{
		"closeOnCopy": true,
		"jpegQuality": float64(85),
		"saveDir":     "/tmp/shots",
		"prefs":       map[string]any{"theme": "dark"},
	}, params)

	_, err = parseParams([]string{"missing-equals"})
	assert.Error(t, err)

	_, err = parseParams([]string{"=value"})
	assert.Error(t, err)
}

func TestRunningSocketEnvOverride(t *testing.T) {
	custom := filepath.Join(t.TempDir(), "custom.sock")
	t.Setenv(envPrefix+"_SOCKET", custom)

	got, err := runningSocket()
	require.NoError(t, err)
	assert.Equal(t, custom, got)
}

func TestWriteStdinTempFile(t *testing.T) {
	origStdin := os.Stdin
	t.Cleanup(func() { os.Stdin = origStdin })

	// Empty stdin returns an error.
	rEmpty, wEmpty, err := os.Pipe()
	require.NoError(t, err)
	require.NoError(t, wEmpty.Close())
	os.Stdin = rEmpty
	_, err = writeStdinTempFile()
	require.ErrorContains(t, err, "empty")
	_ = rEmpty.Close()

	// Non-empty stdin writes contents to a temp PNG file.
	want := []byte("fake-png-bytes")
	rData, wData, err := os.Pipe()
	require.NoError(t, err)
	_, err = wData.Write(want)
	require.NoError(t, err)
	require.NoError(t, wData.Close())
	os.Stdin = rData
	tmpPath, err := writeStdinTempFile()
	_ = rData.Close()
	require.NoError(t, err)
	t.Cleanup(func() { _ = os.Remove(tmpPath) })

	got, err := os.ReadFile(tmpPath)
	require.NoError(t, err)
	assert.Equal(t, want, got)
	assert.Equal(t, ".png", filepath.Ext(tmpPath))

	// PPM magic bytes get a .ppm extension and preserve full content after Peek.
	ppm := []byte("P6\n1 1\n255\n\x01\x02\x03")
	rPPM, wPPM, err := os.Pipe()
	require.NoError(t, err)
	_, err = wPPM.Write(ppm)
	require.NoError(t, err)
	require.NoError(t, wPPM.Close())
	os.Stdin = rPPM
	ppmPath, err := writeStdinTempFile()
	_ = rPPM.Close()
	require.NoError(t, err)
	t.Cleanup(func() { _ = os.Remove(ppmPath) })
	assert.Equal(t, ".ppm", filepath.Ext(ppmPath))
	gotPPM, err := os.ReadFile(ppmPath)
	require.NoError(t, err)
	assert.Equal(t, ppm, gotPPM)
}

func TestStdinTempExt(t *testing.T) {
	assert.Equal(t, ".ppm", stdinTempExt([]byte("P6\n10 10\n255\n")))
	assert.Equal(t, ".ppm", stdinTempExt([]byte("P6#comment\n")))
	assert.Equal(t, ".ppm", stdinTempExt([]byte("P6\f1 1\n255\n")))
	assert.Equal(t, ".jpg", stdinTempExt([]byte{0xFF, 0xD8, 0xFF, 0xE0}))
	assert.Equal(t, ".webp", stdinTempExt([]byte("RIFF\x00\x00\x00\x00WEBP")))
	assert.Equal(t, ".bmp", stdinTempExt([]byte("BM\x00\x00")))
	assert.Equal(t, ".png", stdinTempExt([]byte("\x89PNG\r\n\x1a\n")))
	assert.Equal(t, ".png", stdinTempExt([]byte("P6")))
	assert.Equal(t, ".png", stdinTempExt([]byte("P6x")))
}
