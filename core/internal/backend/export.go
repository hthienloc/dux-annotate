package backend

import (
	"bufio"
	"bytes"
	"context"
	"encoding/base64"
	"encoding/binary"
	"errors"
	"fmt"
	"hash/crc32"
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
	"github.com/klauspost/compress/zlib"
	"github.com/kolesa-team/go-webp/v2/encoder"
	kwebp "github.com/kolesa-team/go-webp/v2/webp"
	"golang.org/x/image/bmp"
)

func isBMP(raw []byte) bool {
	return len(raw) >= 2 && raw[0] == 'B' && raw[1] == 'M'
}

// needsPNGTranscode reports whether raw must be re-encoded before it is handed out as PNG.
func needsPNGTranscode(raw []byte) bool {
	return !bytes.HasPrefix(raw, pngSignature)
}

// tempExtFor returns the temp-file extension matching a raw BMP/PPM capture (PNG otherwise).
func tempExtFor(raw []byte) string {
	switch {
	case isBMP(raw):
		return ".bmp"
	case IsPPM(raw):
		return ".ppm"
	}
	return ".png"
}

func writePNGChunk(buf *bytes.Buffer, name string, data []byte) {
	var hdr [4]byte
	binary.BigEndian.PutUint32(hdr[:], uint32(len(data)))
	buf.Write(hdr[:])
	buf.WriteString(name)
	buf.Write(data)
	crc := crc32.Update(0, crc32.IEEETable, []byte(name))
	crc = crc32.Update(crc, crc32.IEEETable, data)
	binary.BigEndian.PutUint32(hdr[:], crc)
	buf.Write(hdr[:])
}

// encodePNGFast writes a standard RGBA PNG using a single Up row filter and
// zlib BestSpeed, avoiding stdlib image/png's per-row multi-filter trials.
// Falls back to stdlib png.Encoder for non-straight-alpha or exotic types.
func encodePNGFast(img image.Image) ([]byte, error) {
	var (
		pix     []byte
		stride  int
		bounds  image.Rectangle
		baseOff int
	)
	switch v := img.(type) {
	case *image.NRGBA:
		pix, stride, bounds = v.Pix, v.Stride, v.Bounds()
		baseOff = v.PixOffset(bounds.Min.X, bounds.Min.Y)
	case *image.RGBA:
		if v.Opaque() {
			pix, stride, bounds = v.Pix, v.Stride, v.Bounds()
			baseOff = v.PixOffset(bounds.Min.X, bounds.Min.Y)
		}
	}
	if pix == nil || bounds.Empty() {
		var buf bytes.Buffer
		enc := png.Encoder{CompressionLevel: png.BestSpeed}
		if err := enc.Encode(&buf, img); err != nil {
			return nil, err
		}
		return buf.Bytes(), nil
	}

	w, h := bounds.Dx(), bounds.Dy()
	rowBytes := w * 4
	var zbuf bytes.Buffer
	zbuf.Grow(max(1024, w*h/2))
	zw, err := zlib.NewWriterLevel(&zbuf, zlib.BestSpeed)
	if err != nil {
		return nil, err
	}
	row := make([]byte, 1+rowBytes)
	row[0] = 2 // PNG Up filter (effective for UI screenshots, text, and gradients)
	for y := 0; y < h; y++ {
		off := baseOff + y*stride
		src := pix[off : off+rowBytes]
		if y == 0 {
			copy(row[1:], src)
		} else {
			prev := pix[off-stride : off-stride+rowBytes]
			for i := 0; i < rowBytes; i++ {
				row[1+i] = src[i] - prev[i]
			}
		}
		if _, err := zw.Write(row); err != nil {
			_ = zw.Close()
			return nil, err
		}
	}
	if err := zw.Close(); err != nil {
		return nil, err
	}

	var out bytes.Buffer
	out.Grow(zbuf.Len() + 128)
	out.Write(pngSignature)
	var ihdr [13]byte
	binary.BigEndian.PutUint32(ihdr[0:4], uint32(w))
	binary.BigEndian.PutUint32(ihdr[4:8], uint32(h))
	ihdr[8] = 8 // bit depth
	ihdr[9] = 6 // color type: RGBA (straight alpha)
	writePNGChunk(&out, "IHDR", ihdr[:])
	writePNGChunk(&out, "IDAT", zbuf.Bytes())
	writePNGChunk(&out, "IEND", nil)
	return out.Bytes(), nil
}

func maybeTranscodeToPNG(raw []byte) ([]byte, bool, error) {
	if !needsPNGTranscode(raw) {
		return raw, false, nil
	}
	img, err := decodeImageBytes(raw)
	if err != nil {
		return nil, false, err
	}
	encoded, err := encodePNGFast(img)
	if err != nil {
		return nil, false, fmt.Errorf("failed to encode PNG: %w", err)
	}
	return encoded, true, nil
}

func isManagedTempFile(srcPath, prefix string) bool {
	if srcPath == "" {
		return false
	}
	clean := filepath.Clean(srcPath)
	return filepath.Dir(clean) == filepath.Clean(TempDir()) &&
		strings.HasPrefix(filepath.Base(clean), prefix)
}

func isTempExportFile(srcPath string, allowPNG bool) bool {
	if !isManagedTempFile(srcPath, TempPrefixExport) {
		return false
	}
	base := filepath.Base(srcPath)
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
		safePath, resolveErr := resolveExistingFile(srcPath)
		if resolveErr != nil {
			return nil, resolveErr
		}
		raw, err = os.ReadFile(safePath)
		deleteTemp, _ := params["deleteTemp"].(bool)
		if isTempExportFile(safePath, deleteTemp) {
			_ = os.Remove(safePath)
		}
	} else {
		return nil, fmt.Errorf("missing image payload (dataUrl, dataBase64, or srcPath)")
	}
	if err != nil {
		return nil, err
	}
	return raw, nil
}

func decodeImageBytes(raw []byte) (image.Image, error) {
	return decodeImageBuffered(bufio.NewReader(bytes.NewReader(raw)), isBMP(raw))
}

func transcodePNGWithFrame(raw []byte, frameOpts *frameOptions) ([]byte, bool, error) {
	if frameOpts == nil {
		return maybeTranscodeToPNG(raw)
	}
	img, err := decodeImageBytes(raw)
	if err != nil {
		return nil, false, err
	}
	encoded, err := encodePNGFast(applyFrame(img, frameOpts))
	if err != nil {
		return nil, false, fmt.Errorf("failed to encode PNG: %w", err)
	}
	return encoded, true, nil
}

func hasInlineImagePayload(params map[string]any) bool {
	if dataURL, _ := params["dataUrl"].(string); dataURL != "" {
		return true
	}
	b64, _ := params["dataBase64"].(string)
	return b64 != ""
}

func decodeImageBuffered(br *bufio.Reader, fileIsBMP bool) (image.Image, error) {
	var (
		img image.Image
		err error
	)
	if fileIsBMP {
		img, err = bmp.Decode(br)
	} else {
		img, _, err = image.Decode(br)
	}
	if err != nil {
		return nil, fmt.Errorf("failed to decode image payload: %w", err)
	}
	return img, nil
}

// decodeImageFile streams BMP/image files directly through a buffered reader
// without deleting the file.
func decodeImageFile(path string) (image.Image, bool, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, false, err
	}
	defer f.Close()
	br := bufio.NewReaderSize(f, 1<<20)
	hdr, _ := br.Peek(2)
	fileIsBMP := isBMP(hdr)
	img, err := decodeImageBuffered(br, fileIsBMP)
	if err != nil {
		return nil, false, err
	}
	return img, fileIsBMP, nil
}

// encodeImageFilePNG reads absPath once, preserving raw bytes for non-BMP/non-PPM files
// when no frame is requested, and encoding BMP, PPM, or framed images as PNG.
func encodeImageFilePNG(absPath string, frameOpts *frameOptions) ([]byte, bool, error) {
	f, err := os.Open(absPath)
	if err != nil {
		return nil, false, err
	}
	defer f.Close()
	br := bufio.NewReaderSize(f, 1<<20)
	hdr, _ := br.Peek(len(pngSignature))
	fileIsBMP := isBMP(hdr)
	if frameOpts == nil && !needsPNGTranscode(hdr) {
		var buf bytes.Buffer
		if info, err := f.Stat(); err == nil && info.Mode().IsRegular() && info.Size() > 0 && info.Size() <= 512<<20 {
			buf.Grow(int(info.Size()))
		}
		if _, err := buf.ReadFrom(br); err != nil {
			return nil, false, err
		}
		return buf.Bytes(), false, nil
	}
	img, err := decodeImageBuffered(br, fileIsBMP)
	if err != nil {
		return nil, false, err
	}
	if frameOpts != nil {
		img = applyFrame(img, frameOpts)
	}
	encoded, err := encodePNGFast(img)
	if err != nil {
		return nil, false, fmt.Errorf("failed to encode PNG: %w", err)
	}
	return encoded, true, nil
}

func shouldRemoveTempExport(safePath string, params map[string]any, err error) bool {
	if keepTemp, _ := params["keepTemp"].(bool); keepTemp {
		return false
	}
	deleteTemp, _ := params["deleteTemp"].(bool)
	if !isTempExportFile(safePath, deleteTemp) {
		return false
	}
	var pathErr *os.PathError
	return !errors.As(err, &pathErr) || pathErr.Op != "open"
}

// decodeImageFromParams streams BMP files directly through a buffered reader
// to avoid allocating an extra full-size []byte copy alongside image.Image.
func decodeImageFromParams(params map[string]any) (image.Image, bool, error) {
	if srcPath, _ := params["srcPath"].(string); srcPath != "" && !hasInlineImagePayload(params) {
		safePath, err := resolveExistingFile(srcPath)
		if err != nil {
			return nil, false, err
		}
		img, wasBMP, err := decodeImageFile(safePath)
		if shouldRemoveTempExport(safePath, params, err) {
			_ = os.Remove(safePath)
		}
		return img, wasBMP, err
	}
	raw, err := decodeRawImagePayload(params)
	if err != nil {
		return nil, false, err
	}
	img, err := decodeImageBytes(raw)
	return img, isBMP(raw), err
}

func decodeImagePayloadWithFrame(params map[string]any) ([]byte, bool, error) {
	frameOpts, err := parseFrameOptions(params["frame"])
	if err != nil {
		return nil, false, err
	}
	if srcPath, _ := params["srcPath"].(string); srcPath != "" && !hasInlineImagePayload(params) {
		safePath, err := resolveExistingFile(srcPath)
		if err != nil {
			return nil, false, err
		}
		data, writePNG, err := encodeImageFilePNG(safePath, frameOpts)
		if shouldRemoveTempExport(safePath, params, err) {
			_ = os.Remove(safePath)
		}
		return data, writePNG, err
	}
	raw, err := decodeRawImagePayload(params)
	if err != nil {
		return nil, false, err
	}
	return transcodePNGWithFrame(raw, frameOpts)
}

func runWlCopy(ctx context.Context, mimeType string, data []byte) error {
	cmd := exec.CommandContext(ctx, "wl-copy", "--type", mimeType)
	cmd.Stdin = bytes.NewReader(data)
	// wl-copy forks into the background to serve selections and may keep stderr open on compositors without ext-data-control-v1.
	cmd.WaitDelay = 200 * time.Millisecond
	if err := cmd.Run(); err != nil {
		return fmt.Errorf("wl-copy failed: %w", err)
	}
	return nil
}

func isSupportedFormat(format string) bool {
	switch format {
	case "png", "jpg", "webp", "pdf":
		return true
	default:
		return false
	}
}

func (b *Backend) copyWithFallback(ctx context.Context, mimeType string, data []byte, dmsCopy func() error, offers []wlclipboard.Offer) error {
	if dmsCopy() == nil {
		return nil
	}
	if b.setClipboard(offers) == nil {
		return nil
	}
	return runWlCopy(ctx, mimeType, data)
}

func (b *Backend) handleExportCopy(ctx context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	pngBytes, freshPNG, err := decodeImagePayloadWithFrame(req.Params)
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}
	if b.config.get().StripExif && !freshPNG {
		if stripped, err := stripImageMetadata(pngBytes); err == nil {
			pngBytes = stripped
		} else {
			log.Warnf("stripImageMetadata failed: %v", err)
		}
	}
	if err := b.copyWithFallback(ctx, "image/png", pngBytes, func() error { return dmsCopyImage(pngBytes) }, []wlclipboard.Offer{{MimeType: "image/png", Data: pngBytes}}); err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}
	if notify, _ := req.Params["notify"].(bool); notify {
		go func(data []byte) {
			previewPath := ""
			if tmpPreview, err := writeTempFile(TempPrefixPreview+"*.png", data); err == nil {
				previewPath = tmpPreview
				time.AfterFunc(copyPreviewCleanupDelay, func() { _ = os.Remove(tmpPreview) })
			}
			body := ""
			if width, height := probeImageSizeBytes(data); width > 0 && height > 0 {
				body = fmt.Sprintf("%d × %d PNG", width, height)
			}
			sendDesktopNotification(context.Background(), "Copied to clipboard", body, previewPath)
		}(pngBytes)
	}
	w.Respond(req.ID, map[string]any{"ok": true})
}

func (b *Backend) handleExportCopyText(ctx context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	text, _ := req.Params["text"].(string)
	if text == "" {
		w.RespondError(req.ID, "text is required")
		return
	}
	if err := b.copyWithFallback(ctx, "text/plain", []byte(text), func() error { return dmsCopyText(text) }, wlclipboard.TextOffers(text)); err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}
	w.Respond(req.ID, map[string]any{"ok": true})
}

func (b *Backend) handleExportSave(ctx context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	cfg := b.config.get()
	rawFormat, _ := req.Params["format"].(string)
	if rawFormat == "" {
		rawFormat = cfg.DefaultFormat
	}
	format := normalizeFormat(rawFormat)
	if !isSupportedFormat(format) {
		w.RespondError(req.ID, fmt.Sprintf("unsupported format: %s", format))
		return
	}

	frameOpts, err := parseFrameOptions(req.Params["frame"])
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}

	outPath, _ := req.Params["outputPath"].(string)
	if outPath == "" {
		dir := normalizeSaveDir(cfg.SaveDir)
		if dir == "" {
			dir = defaultSaveDir()
		}
		outPath = uniqueOutputPath(filepath.Join(dir, expandFilenameTemplate(cfg.FilenameTemplate, time.Now())+"."+format))
	}
	if err := os.MkdirAll(filepath.Dir(outPath), 0o755); err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}

	quality := cfg.JpegQuality
	defaultQuality := defaultJPEGQuality
	if format == "webp" {
		quality = cfg.WebpQuality
		defaultQuality = defaultWebPQuality
	}
	if quality < minImageQuality || quality > maxImageQuality {
		quality = defaultQuality
	}

	var width, height int
	switch format {
	case "jpg", "pdf", "webp":
		// Encode directly from image.Image to skip PNG encode + external process round-trip.
		img, _, err := decodeImageFromParams(req.Params)
		if err != nil {
			w.RespondError(req.ID, err.Error())
			return
		}
		if frameOpts != nil {
			img = applyFrame(img, frameOpts)
		}
		bounds := img.Bounds()
		width, height = bounds.Dx(), bounds.Dy()
		switch format {
		case "jpg":
			err = writeJPEGImage(img, outPath, quality)
		case "pdf":
			err = writeSinglePagePDFImage(img, outPath, quality)
		default: // "webp"
			err = writeWebPImage(ctx, img, outPath, quality)
		}
		if err != nil {
			w.RespondError(req.ID, err.Error())
			return
		}
	default: // "png"
		rawBytes, freshPNG, err := decodeImagePayloadWithFrame(req.Params)
		if err != nil {
			w.RespondError(req.ID, err.Error())
			return
		}
		// Freshly transcoded PNGs from BMP already contain no ancillary metadata chunks.
		if cfg.StripExif && !freshPNG {
			if stripped, err := stripImageMetadata(rawBytes); err == nil {
				rawBytes = stripped
			} else {
				log.Warnf("stripImageMetadata failed: %v", err)
			}
		}
		if err := atomicfile.WriteFile(outPath, rawBytes, 0o644); err != nil {
			w.RespondError(req.ID, err.Error())
			return
		}
		width, height = probeImageSizeBytes(rawBytes)
	}

	if items, err := b.history.add(HistoryItem{
		Kind:   "image",
		Path:   outPath,
		Width:  width,
		Height: height,
	}); err == nil {
		b.publishHistory(items)
	} else {
		log.Warnf("history.add failed for %s: %v", outPath, err)
	}

	if notify, _ := req.Params["notify"].(bool); notify {
		previewPath := outPath
		if format == "pdf" {
			previewPath = ""
		}
		go sendDesktopNotification(context.Background(), "Saved screenshot", outPath, previewPath)
	}
	w.Respond(req.ID, map[string]any{
		"ok":     true,
		"path":   outPath,
		"format": format,
		"width":  width,
		"height": height,
	})
}

func writeJPEGImage(img image.Image, outPath string, quality int) error {
	var jpgBuf bytes.Buffer
	if err := jpeg.Encode(&jpgBuf, img, &jpeg.Options{Quality: quality}); err != nil {
		return err
	}
	return atomicfile.WriteFile(outPath, jpgBuf.Bytes(), 0o644)
}

// writeSinglePagePDFImage encodes img as a self-contained single-page PDF
// using a JPEG DCTDecode image stream (pure Go, no external img2pdf needed).
func writeSinglePagePDFImage(img image.Image, outPath string, quality int) error {
	var jpgBuf bytes.Buffer
	if err := jpeg.Encode(&jpgBuf, img, &jpeg.Options{Quality: quality}); err != nil {
		return err
	}
	colorSpace := "/DeviceRGB"
	if _, isGray := img.(*image.Gray); isGray {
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

// writeWebPImage encodes img directly in pure Go via go-webp (lossy VP8 with alpha),
// always omitting EXIF/XMP/ICC metadata.
func writeWebPImage(ctx context.Context, img image.Image, outPath string, quality int) error {
	opts, err := encoder.NewLossyEncoderOptions(encoder.PresetDefault, float32(quality))
	if err != nil {
		return err
	}
	var buf bytes.Buffer
	if err := kwebp.EncodeContext(ctx, &buf, img, opts); err != nil {
		return err
	}
	return atomicfile.WriteFile(outPath, buf.Bytes(), 0o644)
}

func writeTempFile(pattern string, data []byte) (string, error) {
	dir, err := EnsureTempDir()
	if err != nil {
		return "", err
	}
	f, err := os.CreateTemp(dir, pattern)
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

var unsafeFilenameChars = regexp.MustCompile(`[/\\\x00]`)

// uniqueOutputPath appends -1, -2, ... before the extension when path already exists.
func uniqueOutputPath(path string) string {
	if _, err := os.Stat(path); err != nil {
		return path
	}
	ext := filepath.Ext(path)
	base := strings.TrimSuffix(path, ext)
	for i := 1; ; i++ {
		candidate := fmt.Sprintf("%s-%d%s", base, i, ext)
		if _, err := os.Stat(candidate); err != nil {
			return candidate
		}
	}
}

// expandFilenameTemplate replaces date/time tokens and sanitizes path separators.
func expandFilenameTemplate(tmpl string, now time.Time) string {
	if strings.TrimSpace(tmpl) == "" {
		tmpl = defaultFilenameTemplate
	}
	name := strings.NewReplacer(
		"{date}", now.Format("2006-01-02"),
		"{time}", now.Format("15-04-05"),
		"{year}", now.Format("2006"),
		"{month}", now.Format("01"),
		"{day}", now.Format("02"),
		"{hour}", now.Format("15"),
		"{minute}", now.Format("04"),
		"{second}", now.Format("05"),
	).Replace(tmpl)
	name = strings.TrimSpace(unsafeFilenameChars.ReplaceAllString(name, "_"))
	if name == "" || name == "." || name == ".." {
		return expandFilenameTemplate("", now)
	}
	return name
}

var pngSignature = []byte("\x89PNG\r\n\x1a\n")

// stripImageMetadata drops ancillary PNG chunks (keeping critical chunks and tRNS
// for transparency) without decoding or re-encoding image pixels.
func stripImageMetadata(pngBytes []byte) ([]byte, error) {
	if len(pngBytes) < len(pngSignature) || !bytes.Equal(pngBytes[:len(pngSignature)], pngSignature) {
		return nil, fmt.Errorf("invalid PNG signature")
	}
	var (
		out      bytes.Buffer
		dropped  bool
		seenIHDR bool
		seenIDAT bool
		seenIEND bool
	)
	pos := len(pngSignature)
	for pos < len(pngBytes) {
		if len(pngBytes)-pos < 12 {
			return nil, fmt.Errorf("truncated PNG chunk header at offset %d", pos)
		}
		length := binary.BigEndian.Uint32(pngBytes[pos : pos+4])
		if uint64(length) > uint64(len(pngBytes)-pos-12) {
			return nil, fmt.Errorf("truncated PNG chunk payload at offset %d", pos)
		}
		chunkType := string(pngBytes[pos+4 : pos+8])
		end := pos + 12 + int(length)
		if !seenIHDR {
			if chunkType != "IHDR" || length != 13 {
				return nil, fmt.Errorf("invalid PNG IHDR chunk")
			}
			seenIHDR = true
		} else if chunkType == "IDAT" {
			seenIDAT = true
		} else if chunkType == "IEND" && length != 0 {
			return nil, fmt.Errorf("invalid PNG IEND chunk length: %d", length)
		}
		keep := chunkType[0]&0x20 == 0 || chunkType == "tRNS"
		if keep {
			if dropped {
				out.Write(pngBytes[pos:end])
			}
		} else if !dropped {
			out.Grow(len(pngBytes) - (end - pos))
			out.Write(pngBytes[:pos])
			dropped = true
		}
		pos = end
		if chunkType == "IEND" {
			seenIEND = true
			break
		}
	}
	if !seenIHDR || !seenIDAT || !seenIEND {
		return nil, fmt.Errorf("incomplete PNG stream (ihdr=%v idat=%v iend=%v)", seenIHDR, seenIDAT, seenIEND)
	}
	if !dropped {
		return pngBytes[:pos], nil
	}
	return out.Bytes(), nil
}
