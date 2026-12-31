package backend

import (
	"bytes"
	"image"
	"image/png"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestDecodePPMAndValidation(t *testing.T) {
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

	// Comment immediately after magic and after maxval without space.
	rawInline := []byte("P6#c1\n1 1\n255#end\n\x11\x22\x33")
	img2, _, err := image.Decode(bytes.NewReader(rawInline))
	require.NoError(t, err)
	assert.Equal(t, []byte{0x11, 0x22, 0x33, 0xFF}, img2.(*image.RGBA).Pix[:4])

	// CRLF after comment must not leave '\n' as pixel byte.
	rawCRLF := []byte("P6\r\n1 1\r\n255#end\r\n\x44\x55\x66")
	img3, _, err := image.Decode(bytes.NewReader(rawCRLF))
	require.NoError(t, err)
	assert.Equal(t, []byte{0x44, 0x55, 0x66, 0xFF}, img3.(*image.RGBA).Pix[:4])

	invalid := []struct {
		name string
		data []byte
	}{
		{"allocation_bomb", []byte("P6 32768 32768 255 ")},
		{"zero_width", []byte("P6\n0 1\n255\n")},
		{"signed_width", []byte("P6\n+1 1\n255\n\x00\x00\x00")},
		{"maxval_0", []byte("P6\n1 1\n0\n\x00\x00\x00")},
		{"maxval_254", []byte("P6\n1 1\n254\n\x00\x00\x00")},
		{"maxval_256", []byte("P6\n1 1\n256\n\x00\x00\x00")},
		{"maxval_65535", []byte("P6\n1 1\n65535\n\x00\x00\x00\x00\x00\x00")},
		{"missing_delim", []byte("P6\n1 1\n255")},
		{"truncated_pixels", []byte("P6\n2 1\n255\n\x01\x02\x03")},
		{"unbounded_comment", []byte("P6\n#" + strings.Repeat("a", maxPPMHeaderBytes+16))},
		{"token_too_long", []byte("P6\n" + strings.Repeat("1", 40) + " 1\n255\n")},
	}
	for _, tc := range invalid {
		t.Run(tc.name, func(t *testing.T) {
			_, _, err := image.Decode(bytes.NewReader(tc.data))
			assert.Error(t, err)
		})
	}
}

func TestPPMTranscodeAndEditorOpen(t *testing.T) {
	raw := []byte("P6\n2 1\n255\n\x10\x20\x30\xAA\xBB\xCC")
	ppmPath := filepath.Join(t.TempDir(), "shot.ppm")
	require.NoError(t, os.WriteFile(ppmPath, raw, 0o600))

	// maybeTranscodeToPNG transcodes raw PPM to valid PNG.
	pngBytes, converted, err := maybeTranscodeToPNG(raw)
	require.NoError(t, err)
	assert.True(t, converted)
	decoded, err := png.Decode(bytes.NewReader(pngBytes))
	require.NoError(t, err)
	assert.Equal(t, image.Rect(0, 0, 2, 1), decoded.Bounds())

	// encodeImageFilePNG without frame transcodes PPM file to valid PNG.
	filePNG, converted, err := encodeImageFilePNG(ppmPath, nil)
	require.NoError(t, err)
	assert.True(t, converted)
	_, err = png.Decode(bytes.NewReader(filePNG))
	require.NoError(t, err)

	// editor.open reads PPM dimensions via image.DecodeConfig.
	b := startBackend(t)
	res := call(t, b, "editor.open", map[string]any{"path": ppmPath, "source": "file"})
	assert.Equal(t, float64(2), res["width"])
	assert.Equal(t, float64(1), res["height"])

	// export.save format=png produces a real PNG (not raw P6 bytes).
	outPNG := filepath.Join(t.TempDir(), "out.png")
	call(t, b, "export.save", map[string]any{"srcPath": ppmPath, "outputPath": outPNG, "format": "png"})
	saved, err := os.ReadFile(outPNG)
	require.NoError(t, err)
	_, err = png.Decode(bytes.NewReader(saved))
	require.NoError(t, err)
}
