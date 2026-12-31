package backend

import (
	"bytes"
	"image"
	"os"
	"path/filepath"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestDecodePPMAndComments(t *testing.T) {
	// Leading pixel byte '\n' (0x0A) must not be consumed as header whitespace.
	raw := []byte("P6\n# comment\n2 1\n255\n\n\x01\x02\x10\x20\x30")

	cfg, format, err := image.DecodeConfig(bytes.NewReader(raw))
	require.NoError(t, err)
	assert.Equal(t, "ppm", format)
	assert.Equal(t, 2, cfg.Width)
	assert.Equal(t, 1, cfg.Height)

	img, format, err := image.Decode(bytes.NewReader(raw))
	require.NoError(t, err)
	assert.Equal(t, "ppm", format)
	rgba, ok := img.(*image.RGBA)
	require.True(t, ok)
	assert.Equal(t, []byte{0x0A, 0x01, 0x02, 0xFF, 0x10, 0x20, 0x30, 0xFF}, rgba.Pix[:8])

	// Comment immediately after maxval without space.
	rawInlineComment := []byte("P6\n1 1\n255#end\n\x11\x22\x33")
	img2, _, err := image.Decode(bytes.NewReader(rawInlineComment))
	require.NoError(t, err)
	rgba2 := img2.(*image.RGBA)
	assert.Equal(t, []byte{0x11, 0x22, 0x33, 0xFF}, rgba2.Pix[:4])

	// Unsupported maxval and truncated pixels fail cleanly.
	_, _, err = image.Decode(bytes.NewReader([]byte("P6\n1 1\n65535\n\x00\x00\x00\x00\x00\x00")))
	assert.Error(t, err)
	_, _, err = image.Decode(bytes.NewReader([]byte("P6\n2 1\n255\n\x01\x02\x03")))
	assert.Error(t, err)

	// editor.open reads PPM dimensions via image.DecodeConfig.
	b := startBackend(t)
	ppmPath := filepath.Join(t.TempDir(), "shot.ppm")
	require.NoError(t, os.WriteFile(ppmPath, raw, 0o600))
	res := call(t, b, "editor.open", map[string]any{"path": ppmPath, "source": "file"})
	assert.Equal(t, float64(2), res["width"])
	assert.Equal(t, float64(1), res["height"])
}
