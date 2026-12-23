package backend

import (
	"bytes"
	"context"
	"encoding/base64"
	"fmt"
	"image"
	"image/jpeg"
	"image/png"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strings"
	"time"

	"github.com/duxlabs-dev/dux-go/atomicfile"
	"github.com/duxlabs-dev/dux-go/ipc"
	"github.com/duxlabs-dev/dux-go/log"
	"github.com/duxlabs-dev/dux-go/wlclipboard"
	"golang.org/x/image/bmp"
)

func maybeTranscodeBMPToPNG(raw []byte) ([]byte, bool, error) {
	if len(raw) < 2 || raw[0] != 'B' || raw[1] != 'M' {
		return raw, false, nil
	}
	img, err := bmp.Decode(bytes.NewReader(raw))
	if err != nil {
		return nil, false, fmt.Errorf("failed to decode BMP payload: %w", err)
	}
	var buf bytes.Buffer
	enc := png.Encoder{CompressionLevel: png.BestSpeed}
	if err := enc.Encode(&buf, img); err != nil {
		return nil, false, fmt.Errorf("failed to encode PNG from BMP: %w", err)
	}
	return buf.Bytes(), true, nil
}

func isTempExportFile(srcPath string, allowPNG bool) bool {
	if srcPath == "" {
		return false
	}
	base := filepath.Base(srcPath)
	if filepath.Dir(filepath.Clean(srcPath)) != filepath.Clean(os.TempDir()) ||
		!strings.HasPrefix(base, "dux-annotate-export-") {
		return false
	}
	return strings.HasSuffix(base, ".bmp") || (allowPNG && strings.HasSuffix(base, ".png"))
}

func decodeRawImagePayload(params map[string]any) ([]byte, error) {
	var raw []byte
	var err error
	if dataURL, _ := params["dataUrl"].(string); dataURL != "" {
		if idx := strings.Index(dataURL, ","); idx >= 0 {
			dataURL = dataURL[idx+1:]
		}
		raw, err = base64.StdEncoding.DecodeString(dataURL)
	} else if b64, _ := params["dataBase64"].(string); b64 != "" {
		raw, err = base64.StdEncoding.DecodeString(b64)
	} else if srcPath, _ := params["srcPath"].(string); srcPath != "" {
		raw, err = os.ReadFile(srcPath)
		deleteTemp, _ := params["deleteTemp"].(bool)
		if isTempExportFile(srcPath, deleteTemp) {
			_ = os.Remove(srcPath)
		}
	} else {
		return nil, fmt.Errorf("missing image payload (dataUrl, dataBase64, or srcPath)")
	}
	if err != nil {
		return nil, err
	}
	return raw, nil
}

func decodeImagePayloadWithFrame(params map[string]any) ([]byte, bool, error) {
	raw, err := decodeRawImagePayload(params)
	if err != nil {
		return nil, false, err
	}
	frameOpts, err := parseFrameOptions(params["frame"])
	if err != nil {
		return nil, false, err
	}
	if frameOpts == nil {
		return maybeTranscodeBMPToPNG(raw)
	}
	var img image.Image
	if len(raw) >= 2 && raw[0] == 'B' && raw[1] == 'M' {
		img, err = bmp.Decode(bytes.NewReader(raw))
	} else {
		img, _, err = image.Decode(bytes.NewReader(raw))
	}
	if err != nil {
		return nil, false, fmt.Errorf("failed to decode image payload: %w", err)
	}
	framed := applyFrame(img, frameOpts)
	var buf bytes.Buffer
	enc := png.Encoder{CompressionLevel: png.BestSpeed}
	if err := enc.Encode(&buf, framed); err != nil {
		return nil, false, fmt.Errorf("failed to encode framed PNG: %w", err)
	}
	return buf.Bytes(), true, nil
}

func decodeImagePayload(params map[string]any) ([]byte, bool, error) {
	raw, err := decodeRawImagePayload(params)
	if err != nil {
		return nil, false, err
	}
	return maybeTranscodeBMPToPNG(raw)
}

func runWlCopy(ctx context.Context, mimeType string, data []byte) error {
	cmd := exec.CommandContext(ctx, "wl-copy", "--type", mimeType)
	cmd.Stdin = bytes.NewReader(data)
	if out, err := cmd.CombinedOutput(); err != nil {
		return fmt.Errorf("wl-copy failed: %v (%s)", err, strings.TrimSpace(string(out)))
	}
	return nil
}

func (b *Backend) handleExportComposite(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	pngBytes, _, err := decodeImagePayloadWithFrame(req.Params)
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}
	outPath, err := writeTempFile("dux-annotate-pin-*.png", pngBytes)
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}
	w.Respond(req.ID, map[string]any{"ok": true, "path": outPath})
}

func (b *Backend) handleExportCopy(ctx context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	pngBytes, _, err := decodeImagePayloadWithFrame(req.Params)
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}
	if err := dmsCopyImage(pngBytes); err != nil {
		if b.setClipboard([]wlclipboard.Offer{{MimeType: "image/png", Data: pngBytes}}) != nil {
			if err := runWlCopy(ctx, "image/png", pngBytes); err != nil {
				w.RespondError(req.ID, err.Error())
				return
			}
		}
	}
	if notify, _ := req.Params["notify"].(bool); notify {
		previewPath := ""
		if tmpPreview, err := writeTempFile("dux-annotate-preview-*.png", pngBytes); err == nil {
			previewPath = tmpPreview
			time.AfterFunc(15*time.Second, func() { _ = os.Remove(tmpPreview) })
		}
		sendDesktopNotification(ctx, "Copied to clipboard", "Screenshot copied to clipboard.", previewPath)
	}
	w.Respond(req.ID, map[string]any{"ok": true})
}

func (b *Backend) handleExportCopyText(ctx context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	text, _ := req.Params["text"].(string)
	if text == "" {
		w.RespondError(req.ID, "text is required")
		return
	}
	if err := dmsCopyText(text); err != nil {
		if b.setClipboard(wlclipboard.TextOffers(text)) != nil {
			if err := runWlCopy(ctx, "text/plain", []byte(text)); err != nil {
				w.RespondError(req.ID, err.Error())
				return
			}
		}
	}
	w.Respond(req.ID, map[string]any{"ok": true})
}

func (b *Backend) handleExportSave(ctx context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	rawBytes, freshPNG, err := decodeImagePayloadWithFrame(req.Params)
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}

	cfg := b.config.get()
	// Freshly transcoded PNGs from BMP already contain no ancillary metadata chunks.
	if cfg.StripExif && !freshPNG {
		if stripped, err := stripImageMetadata(rawBytes); err == nil {
			rawBytes = stripped
		} else {
			log.Warnf("stripImageMetadata failed: %v", err)
		}
	}
	rawFormat, _ := req.Params["format"].(string)
	if rawFormat == "" {
		rawFormat = cfg.DefaultFormat
	}
	format := normalizeFormat(rawFormat)
	switch format {
	case "png", "jpg", "webp", "pdf":
	default:
		w.RespondError(req.ID, fmt.Sprintf("unsupported format: %s", format))
		return
	}

	outPath, _ := req.Params["outputPath"].(string)
	if outPath == "" {
		dir := cfg.SaveDir
		if dir == "" {
			dir = defaultSaveDir()
		}
		outPath = filepath.Join(dir, expandFilenameTemplate(cfg.FilenameTemplate, time.Now())+"."+format)
	}

	if err := os.MkdirAll(filepath.Dir(outPath), 0o755); err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}

	quality := cfg.JpegQuality
	if format == "webp" {
		quality = cfg.WebpQuality
	}
	if err := writeFormattedImage(ctx, rawBytes, outPath, format, quality, cfg.StripExif); err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}

	width, height := probeImageSize(outPath)
	items, err := b.history.add(HistoryItem{
		Kind:   "image",
		Path:   outPath,
		Width:  width,
		Height: height,
	})
	if err == nil {
		b.publishHistory(items)
	} else {
		log.Warnf("history.add failed for %s: %v", outPath, err)
	}

	if notify, _ := req.Params["notify"].(bool); notify {
		previewPath := outPath
		if format == "pdf" {
			previewPath = ""
		}
		sendDesktopNotification(ctx, "Saved screenshot", outPath, previewPath)
	}
	w.Respond(req.ID, map[string]any{
		"ok":     true,
		"path":   outPath,
		"format": format,
		"width":  width,
		"height": height,
	})
}

func writeFormattedImage(ctx context.Context, pngBytes []byte, outPath, format string, quality int, stripExif bool) error {
	if quality <= 0 || quality > 100 {
		quality = 92
	}
	switch format {
	case "png":
		return atomicfile.WriteFile(outPath, pngBytes, 0o644)
	case "jpg":
		if _, err := exec.LookPath("magick"); err == nil {
			return runMagickConvert(ctx, pngBytes, outPath, quality, stripExif)
		}
		img, _, err := image.Decode(bytes.NewReader(pngBytes))
		if err != nil {
			return err
		}
		var jpgBuf bytes.Buffer
		if err := jpeg.Encode(&jpgBuf, img, &jpeg.Options{Quality: quality}); err != nil {
			return err
		}
		return atomicfile.WriteFile(outPath, jpgBuf.Bytes(), 0o644)
	case "webp":
		return runMagickConvert(ctx, pngBytes, outPath, quality, stripExif)
	case "pdf":
		return writeSinglePagePDF(pngBytes, outPath, quality)
	default:
		return fmt.Errorf("unsupported format: %s", format)
	}
}

// writeSinglePagePDF encodes pngBytes as a self-contained single-page PDF
// using a JPEG DCTDecode image stream (pure Go, no external img2pdf needed).
func writeSinglePagePDF(pngBytes []byte, outPath string, quality int) error {
	img, _, err := image.Decode(bytes.NewReader(pngBytes))
	if err != nil {
		return err
	}
	var jpgBuf bytes.Buffer
	if err := jpeg.Encode(&jpgBuf, img, &jpeg.Options{Quality: quality}); err != nil {
		return err
	}
	colorSpace := "/DeviceRGB"
	switch img.(type) {
	case *image.Gray, *image.Gray16:
		colorSpace = "/DeviceGray"
	}
	b := img.Bounds()
	w, h := b.Dx(), b.Dy()
	jpgData := jpgBuf.Bytes()

	var pdf bytes.Buffer
	pdf.WriteString("%PDF-1.4\n%\xE2\xE3\xCF\xD3\n")
	offsets := make([]int, 6)

	offsets[1] = pdf.Len()
	pdf.WriteString("1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n")

	offsets[2] = pdf.Len()
	pdf.WriteString("2 0 obj\n<< /Type /Pages /Kids [3 0 R] /Count 1 >>\nendobj\n")

	offsets[3] = pdf.Len()
	fmt.Fprintf(&pdf, "3 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %d %d] /Resources << /XObject << /Im0 4 0 R >> >> /Contents 5 0 R >>\nendobj\n", w, h)

	offsets[4] = pdf.Len()
	fmt.Fprintf(&pdf, "4 0 obj\n<< /Type /XObject /Subtype /Image /Width %d /Height %d /ColorSpace %s /BitsPerComponent 8 /Filter /DCTDecode /Length %d >>\nstream\n", w, h, colorSpace, len(jpgData))
	pdf.Write(jpgData)
	pdf.WriteString("\nendstream\nendobj\n")

	content := fmt.Sprintf("q\n%d 0 0 %d 0 0 cm\n/Im0 Do\nQ\n", w, h)
	offsets[5] = pdf.Len()
	fmt.Fprintf(&pdf, "5 0 obj\n<< /Length %d >>\nstream\n%s\nendstream\nendobj\n", len(content), content)

	xrefPos := pdf.Len()
	pdf.WriteString("xref\n0 6\n0000000000 65535 f \n")
	for i := 1; i <= 5; i++ {
		fmt.Fprintf(&pdf, "%010d 00000 n \n", offsets[i])
	}
	fmt.Fprintf(&pdf, "trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n", xrefPos)

	return atomicfile.WriteFile(outPath, pdf.Bytes(), 0o644)
}

func runMagickConvert(ctx context.Context, pngBytes []byte, outPath string, quality int, stripExif bool) error {
	tmpPNG, err := writeTempFile("dux-annotate-*.png", pngBytes)
	if err != nil {
		return err
	}
	defer func() { _ = os.Remove(tmpPNG) }()
	args := []string{tmpPNG}
	if stripExif {
		args = append(args, "-strip")
	}
	args = append(args, "-quality", fmt.Sprintf("%d", quality), outPath)
	cmd := exec.CommandContext(ctx, "magick", args...)
	if out, err := cmd.CombinedOutput(); err != nil {
		return fmt.Errorf("magick failed: %v (%s)", err, strings.TrimSpace(string(out)))
	}
	return nil
}

func writeTempFile(pattern string, data []byte) (string, error) {
	f, err := os.CreateTemp("", pattern)
	if err != nil {
		return "", err
	}
	name := f.Name()
	if _, err := f.Write(data); err != nil {
		_ = f.Close()
		_ = os.Remove(name)
		return "", err
	}
	if err := f.Close(); err != nil {
		_ = os.Remove(name)
		return "", err
	}
	return name, nil
}

const defaultFilenameTemplate = "dux-annotate-{date}-{time}"

var unsafeFilenameChars = regexp.MustCompile(`[/\\\x00]`)

// expandFilenameTemplate replaces {date} and {time} and sanitizes path separators.
func expandFilenameTemplate(tmpl string, now time.Time) string {
	if strings.TrimSpace(tmpl) == "" {
		tmpl = defaultFilenameTemplate
	}
	name := strings.NewReplacer("{date}", now.Format("20060102"), "{time}", now.Format("150405")).Replace(tmpl)
	name = strings.TrimSpace(unsafeFilenameChars.ReplaceAllString(name, "_"))
	if name == "" || name == "." || name == ".." {
		return expandFilenameTemplate("", now)
	}
	return name
}

// stripImageMetadata re-encodes a PNG, dropping all ancillary metadata chunks.
func stripImageMetadata(pngBytes []byte) ([]byte, error) {
	img, err := png.Decode(bytes.NewReader(pngBytes))
	if err != nil {
		return nil, err
	}
	var buf bytes.Buffer
	if err := png.Encode(&buf, img); err != nil {
		return nil, err
	}
	return buf.Bytes(), nil
}
