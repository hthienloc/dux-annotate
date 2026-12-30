package backend

import (
	"context"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"strings"

	"github.com/duxlabs-dev/dux-go/ipc"
	qr "github.com/piglig/go-qr/v2"
)

// prepareToolImagePath returns a file path Tesseract/Leptonica can read directly.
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

// scanQR decodes QR codes in pure Go via piglig/go-qr/v2, which natively handles
// dark-mode/inverted, mirrored, perspective-skewed, and multiple symbols.
func scanQR(ctx context.Context, imgPath string) ([]string, error) {
	img, _, err := decodeImageFromParams(map[string]any{"srcPath": imgPath})
	if err != nil {
		return nil, err
	}
	results, err := qr.DecodeAllContext(ctx, img)
	if err != nil && !errors.Is(err, qr.ErrNotFound) {
		return nil, err
	}
	codes := make([]string, 0, len(results))
	for _, r := range results {
		text := strings.TrimSpace(r.Text)
		if text != "" {
			codes = append(codes, text)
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

// handleToolsScan runs pure-Go QR detection first and falls back to OCR when no QR code is found.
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
		if text == "" && qrErr != nil {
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
