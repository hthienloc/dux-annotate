package backend

import (
	"context"
	"encoding/binary"
	"errors"
	"fmt"
	"image"
	"os"
	"os/exec"
	"strings"

	"github.com/duxlabs-dev/dux-go/ipc"
)

// prepareToolImagePath returns a file path Tesseract/Leptonica or zbarimg can read directly.
// Passing an existing srcPath (including .bmp) skips Go read/decode/PNG-reencode and temp-file writes.
func prepareToolImagePath(params map[string]any) (string, func(), error) {
	if srcPath, _ := params["srcPath"].(string); srcPath != "" {
		absPath, err := resolveExistingFile(srcPath)
		if err != nil {
			return "", nil, err
		}
		deleteTemp, _ := params["deleteTemp"].(bool)
		cleanup := func() {}
		if isTempExportFile(absPath, deleteTemp) {
			cleanup = func() { _ = os.Remove(absPath) }
		}
		return absPath, cleanup, nil
	}
	raw, err := decodeRawImagePayload(params)
	if err != nil {
		return "", nil, err
	}
	ext := ".png"
	if isBMP(raw) {
		ext = ".bmp"
	}
	tmpPath, err := writeTempFile(TempPrefixGeneric+"*"+ext, raw)
	if err != nil {
		return "", nil, err
	}
	return tmpPath, func() { _ = os.Remove(tmpPath) }, nil
}

func resolveOCRLang(params map[string]any, configured string) string {
	if lang, _ := params["lang"].(string); lang != "" {
		return lang
	}
	if configured != "" {
		return configured
	}
	return defaultOCRLang
}

func runOCR(ctx context.Context, imgPath, lang string) (string, error) {
	cmd := exec.CommandContext(ctx, "tesseract", imgPath, "stdout", "-l", lang)
	var stderr strings.Builder
	cmd.Stderr = &stderr
	out, err := cmd.Output()
	if err != nil {
		if errors.Is(err, exec.ErrNotFound) {
			return "", fmt.Errorf("tesseract: %w", err)
		}
		return "", fmt.Errorf("tesseract failed: %v (%s)", err, strings.TrimSpace(stderr.String()))
	}
	return strings.TrimSpace(string(out)), nil
}

func (b *Backend) handleToolsOCR(ctx context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	imgPath, cleanup, err := prepareToolImagePath(req.Params)
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}
	defer cleanup()

	text, err := runOCR(ctx, imgPath, resolveOCRLang(req.Params, b.config.get().OcrLang))
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}
	w.Respond(req.ID, map[string]any{"text": text})
}

func runZbarimg(ctx context.Context, imgPath string) ([]string, error) {
	cmd := exec.CommandContext(ctx, "zbarimg", "--raw", "-q", imgPath)
	out, err := cmd.Output()
	if err != nil {
		if errors.Is(err, exec.ErrNotFound) {
			return nil, fmt.Errorf("zbarimg: %w", err)
		}
		// zbarimg exits with status 4 when no barcode is found in the image.
		var exitErr *exec.ExitError
		if errors.As(err, &exitErr) && exitErr.ExitCode() == 4 {
			return []string{}, nil
		}
		return nil, fmt.Errorf("zbarimg failed: %v", err)
	}
	lines := strings.Split(strings.TrimSpace(string(out)), "\n")
	codes := make([]string, 0, len(lines))
	for _, line := range lines {
		line = strings.TrimSpace(line)
		if line != "" {
			codes = append(codes, line)
		}
	}
	return codes, nil
}

// writeInvertedThresholdBMP decodes imgPath in Go and writes a bottom-up 8-bit
// grayscale BMP (inverted and thresholded at 50% luminance).
func writeInvertedThresholdBMP(imgPath string) (string, error) {
	img, _, err := decodeImageFromParams(map[string]any{"srcPath": imgPath})
	if err != nil {
		return "", err
	}
	b := img.Bounds()
	w, h := b.Dx(), b.Dy()
	if w <= 0 || h <= 0 {
		return "", fmt.Errorf("empty image")
	}

	const headerSize = 14 + 40
	const paletteSize = 256 * 4
	const offBits = headerSize + paletteSize
	rowStride := (w + 3) &^ 3
	pixSize := rowStride * h
	buf := make([]byte, offBits+pixSize)

	// BITMAPFILEHEADER
	buf[0], buf[1] = 'B', 'M'
	binary.LittleEndian.PutUint32(buf[2:6], uint32(len(buf)))
	binary.LittleEndian.PutUint32(buf[10:14], offBits)

	// BITMAPINFOHEADER
	binary.LittleEndian.PutUint32(buf[14:18], 40)
	binary.LittleEndian.PutUint32(buf[18:22], uint32(w))
	binary.LittleEndian.PutUint32(buf[22:26], uint32(h))
	binary.LittleEndian.PutUint16(buf[26:28], 1)
	binary.LittleEndian.PutUint16(buf[28:30], 8)
	binary.LittleEndian.PutUint32(buf[34:38], uint32(pixSize))
	binary.LittleEndian.PutUint32(buf[46:50], 256)

	// 256-entry grayscale palette
	for i := 0; i < 256; i++ {
		p := headerSize + i*4
		buf[p], buf[p+1], buf[p+2] = byte(i), byte(i), byte(i)
	}

	var pix []byte
	var stride, baseOff int
	baseX, baseY := b.Min.X, b.Min.Y
	switch v := img.(type) {
	case *image.RGBA:
		pix, stride, baseOff = v.Pix, v.Stride, v.PixOffset(baseX, baseY)
	case *image.NRGBA:
		pix, stride, baseOff = v.Pix, v.Stride, v.PixOffset(baseX, baseY)
	}

	parallelRows(h, func(y0, y1 int) {
		for y := y0; y < y1; y++ {
			dstRow := offBits + (h-1-y)*rowStride
			if pix != nil {
				srcRow := baseOff + y*stride
				for x := 0; x < w; x++ {
					si := srcRow + x*4
					lum := (299*int(pix[si]) + 587*int(pix[si+1]) + 114*int(pix[si+2]) + 500) / 1000
					if lum <= 127 {
						buf[dstRow+x] = 255
					}
				}
			} else {
				for x := 0; x < w; x++ {
					r, g, bl, _ := img.At(baseX+x, baseY+y).RGBA()
					lum := (299*int(r>>8) + 587*int(g>>8) + 114*int(bl>>8) + 500) / 1000
					if lum <= 127 {
						buf[dstRow+x] = 255
					}
				}
			}
		}
	})

	return writeTempFile(TempPrefixGeneric+"*.inv.bmp", buf)
}

func scanQR(ctx context.Context, imgPath string) ([]string, error) {
	codes, err := runZbarimg(ctx, imgPath)
	if err != nil {
		return nil, err
	}

	// Retry with grayscale + negated threshold for dark-mode / light-on-dark QR codes.
	if len(codes) == 0 {
		invPath, invErr := writeInvertedThresholdBMP(imgPath)
		if invErr == nil {
			defer func() { _ = os.Remove(invPath) }()
			if retryCodes, retryErr := runZbarimg(ctx, invPath); retryErr == nil && len(retryCodes) > 0 {
				return retryCodes, nil
			}
		}
	}
	return codes, nil
}

func (b *Backend) handleToolsQR(ctx context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	imgPath, cleanup, err := prepareToolImagePath(req.Params)
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}
	defer cleanup()

	codes, err := scanQR(ctx, imgPath)
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}
	w.Respond(req.ID, map[string]any{"codes": codes})
}

// handleToolsScan runs QR detection first and falls back to OCR when no QR code is found.
// If one optional CLI tool is missing from PATH, the other is still attempted.
func (b *Backend) handleToolsScan(ctx context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	imgPath, cleanup, err := prepareToolImagePath(req.Params)
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}
	defer cleanup()

	codes, qrErr := scanQR(ctx, imgPath)
	if qrErr == nil && len(codes) > 0 {
		w.Respond(req.ID, map[string]any{"kind": "qr", "codes": codes})
		return
	}

	text, ocrErr := runOCR(ctx, imgPath, resolveOCRLang(req.Params, b.config.get().OcrLang))
	if ocrErr == nil {
		if text == "" && qrErr != nil && !errors.Is(qrErr, exec.ErrNotFound) {
			w.RespondError(req.ID, qrErr.Error())
			return
		}
		w.Respond(req.ID, map[string]any{"kind": "ocr", "text": text})
		return
	}

	if qrErr != nil {
		w.RespondError(req.ID, fmt.Sprintf("%v; %v", qrErr, ocrErr))
		return
	}
	w.RespondError(req.ID, ocrErr.Error())
}
