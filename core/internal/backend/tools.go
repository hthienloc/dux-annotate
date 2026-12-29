package backend

import (
	"context"
	"errors"
	"fmt"
	"os"
	"os/exec"
	"strings"

	"github.com/duxlabs-dev/dux-go/ipc"
)

func writeTempImageFromParams(params map[string]any) (string, error) {
	rawBytes, _, err := decodeImagePayload(params)
	if err != nil {
		return "", err
	}
	return writeTempFile(TempPrefixGeneric+"*.png", rawBytes)
}

// prepareOCRImagePath returns a file path Tesseract/Leptonica can read directly.
// Passing an existing srcPath (including .bmp) skips Go read/decode/PNG-reencode and temp-file writes.
func prepareOCRImagePath(params map[string]any) (string, func(), error) {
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

func (b *Backend) handleToolsOCR(ctx context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	imgPath, cleanup, err := prepareOCRImagePath(req.Params)
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}
	defer cleanup()

	lang, _ := req.Params["lang"].(string)
	if lang == "" {
		lang = b.config.get().OcrLang
	}
	if lang == "" {
		lang = defaultOCRLang
	}

	cmd := exec.CommandContext(ctx, "tesseract", imgPath, "stdout", "-l", lang)
	var stderr strings.Builder
	cmd.Stderr = &stderr
	out, err := cmd.Output()
	if err != nil {
		w.RespondError(req.ID, fmt.Sprintf("tesseract failed: %v (%s)", err, strings.TrimSpace(stderr.String())))
		return
	}
	w.Respond(req.ID, map[string]any{"text": strings.TrimSpace(string(out))})
}

func runZbarimg(ctx context.Context, imgPath string) ([]string, error) {
	cmd := exec.CommandContext(ctx, "zbarimg", "--raw", "-q", imgPath)
	out, err := cmd.Output()
	if err != nil {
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

func (b *Backend) handleToolsQR(ctx context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	tmpPNG, err := writeTempImageFromParams(req.Params)
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}
	defer func() { _ = os.Remove(tmpPNG) }()

	codes, err := runZbarimg(ctx, tmpPNG)
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}

	// Retry with grayscale + negated threshold for dark-mode / light-on-dark QR codes.
	if len(codes) == 0 {
		if _, lookErr := exec.LookPath("magick"); lookErr == nil {
			invPNG := tmpPNG + ".inv.png"
			defer func() { _ = os.Remove(invPNG) }()
			prep := exec.CommandContext(ctx, "magick", tmpPNG, "-colorspace", "Gray", "-negate", "-threshold", "50%", invPNG)
			if prep.Run() == nil {
				if retryCodes, retryErr := runZbarimg(ctx, invPNG); retryErr == nil && len(retryCodes) > 0 {
					codes = retryCodes
				}
			}
		}
	}

	w.Respond(req.ID, map[string]any{"codes": codes})
}
