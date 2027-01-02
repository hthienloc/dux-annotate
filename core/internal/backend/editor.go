package backend

import (
	"bytes"
	"context"
	"errors"
	"fmt"
	"image"
	"image/color"
	_ "image/gif"
	_ "image/jpeg"
	_ "image/png"
	"os"
	"os/exec"
	"path/filepath"
	"sync"
	"time"

	"github.com/duxlabs-dev/dux-go/ipc"
	"github.com/duxlabs-dev/dux-go/wlclipboard"
	_ "golang.org/x/image/tiff"
	_ "golang.org/x/image/webp"
)

// EditorSession describes the image currently loaded in the editor.
type EditorSession struct {
	Path     string `json:"path"`
	Source   string `json:"source"`
	Width    int    `json:"width"`
	Height   int    `json:"height"`
	HasAlpha bool   `json:"hasAlpha"`
	OpenedAt int64  `json:"openedAt"`
}

type editorState struct {
	mu         sync.RWMutex
	session    *EditorSession
	cachedPath string
	cachedImg  image.Image
}

func (s *editorState) get() *EditorSession {
	s.mu.RLock()
	defer s.mu.RUnlock()
	if s.session == nil {
		return nil
	}
	cp := *s.session
	return &cp
}

func (s *editorState) set(sess *EditorSession) {
	s.mu.Lock()
	defer s.mu.Unlock()
	s.session = sess
	// Always clear the cached decoded image so re-opening an overwritten path never serves stale pixels.
	s.cachedPath = ""
	s.cachedImg = nil
}

func (s *editorState) decodedImage(path string) (image.Image, error) {
	s.mu.RLock()
	if s.cachedImg != nil && s.cachedPath == path {
		img := s.cachedImg
		s.mu.RUnlock()
		return img, nil
	}
	s.mu.RUnlock()

	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	img, _, err := image.Decode(f)
	if err != nil {
		return nil, err
	}

	s.mu.Lock()
	if s.session != nil && s.session.Path == path {
		s.cachedPath = path
		s.cachedImg = img
	}
	s.mu.Unlock()
	return img, nil
}

func (b *Backend) publishEditor(sess *EditorSession) {
	if sess == nil {
		b.bus.Publish("editor", map[string]any{"action": "empty"})
		return
	}
	b.bus.Publish("editor", map[string]any{
		"action":   "open",
		"path":     sess.Path,
		"source":   sess.Source,
		"width":    sess.Width,
		"height":   sess.Height,
		"hasAlpha": sess.HasAlpha,
		"openedAt": sess.OpenedAt,
	})
}

func (b *Backend) handleEditorOpen(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	rawPath, _ := req.Params["path"].(string)
	if rawPath == "" {
		w.RespondError(req.ID, "path is required")
		return
	}
	absPath, err := filepath.Abs(rawPath)
	if err != nil {
		w.RespondError(req.ID, fmt.Sprintf("invalid path: %v", err))
		return
	}
	info, err := os.Stat(absPath)
	if err != nil {
		if os.IsNotExist(err) {
			w.RespondError(req.ID, fmt.Sprintf("file not found: %s", absPath))
		} else {
			w.RespondError(req.ID, fmt.Sprintf("open file: %v", err))
		}
		return
	}
	if !info.Mode().IsRegular() {
		w.RespondError(req.ID, fmt.Sprintf("not a regular file: %s", absPath))
		return
	}
	f, err := os.Open(absPath)
	if err != nil {
		w.RespondError(req.ID, fmt.Sprintf("open file: %v", err))
		return
	}
	cfg, _, cfgErr := image.DecodeConfig(f)
	f.Close()
	if cfgErr != nil {
		w.RespondError(req.ID, fmt.Sprintf("unsupported or invalid image: %v", cfgErr))
		return
	}
	width, height := cfg.Width, cfg.Height
	hasAlpha := colorModelHasAlpha(cfg.ColorModel)

	source, _ := req.Params["source"].(string)
	if source == "" {
		source = "file"
	}

	sess := b.openEditorSessionWithSize(absPath, source, width, height, hasAlpha)
	w.Respond(req.ID, sess)
}

func (b *Backend) openEditorSessionWithSize(path, source string, width, height int, hasAlpha bool) *EditorSession {
	sess := &EditorSession{
		Path:     path,
		Source:   source,
		Width:    width,
		Height:   height,
		HasAlpha: hasAlpha,
		OpenedAt: time.Now().UnixMilli(),
	}
	b.editor.set(sess)
	b.publishEditor(sess)
	b.deliverUI(map[string]any{"action": "show"})

	// Skip transient /tmp clipboard and stdin images so history.json never records files that disappear on reboot.
	if source != "clipboard" && source != "stdin" {
		if items, err := b.history.add(HistoryItem{
			Kind:   "image",
			Path:   path,
			Width:  width,
			Height: height,
		}); err == nil {
			b.publishHistory(items)
		}
	}
	return sess
}

func (b *Backend) handleEditorGet(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	sess := b.editor.get()
	if sess == nil {
		w.Respond(req.ID, map[string]any{"action": "empty"})
		return
	}
	w.Respond(req.ID, sess)
}

var clipboardImageTypes = []struct {
	mime string
	ext  string
}{
	{"image/png", ".png"},
	{"image/jpeg", ".jpg"},
	{"image/webp", ".webp"},
}

func readClipboardImage(ctx context.Context) ([]byte, string) {
	data, mimeType, err := wlclipboard.PasteSelect(func(offered []string) string {
		for _, want := range clipboardImageTypes {
			for _, got := range offered {
				if got == want.mime {
					return want.mime
				}
			}
		}
		return ""
	})
	if err == nil && len(data) > 0 {
		for _, t := range clipboardImageTypes {
			if t.mime == mimeType {
				return data, t.ext
			}
		}
		return data, ".png"
	}
	// Only fall back to wl-paste when the native Wayland backend errors, not when the clipboard has no matching image.
	if err == nil || errors.Is(err, wlclipboard.ErrNoData) {
		return nil, ""
	}
	for _, candidate := range clipboardImageTypes {
		out, cmdErr := exec.CommandContext(ctx, "wl-paste", "--no-newline", "--type", candidate.mime).Output()
		if cmdErr == nil && len(out) > 0 {
			return out, candidate.ext
		}
	}
	return nil, ""
}

func (b *Backend) handleEditorOpenClipboard(ctx context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	data, ext := readClipboardImage(ctx)
	if len(data) == 0 {
		w.RespondError(req.ID, "no image found in clipboard")
		return
	}

	tmpPath, err := writeTempFile(TempPrefixClipboard+"*"+ext, data)
	if err != nil {
		w.RespondError(req.ID, fmt.Sprintf("write clipboard image: %v", err))
		return
	}

	width, height, hasAlpha := probeImageConfigBytes(data)
	sess := b.openEditorSessionWithSize(tmpPath, "clipboard", width, height, hasAlpha)
	w.Respond(req.ID, sess)
}

func (b *Backend) handleEditorSamplePixel(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	path, _ := req.Params["path"].(string)
	if path == "" {
		if sess := b.editor.get(); sess != nil {
			path = sess.Path
		}
	}
	if path == "" {
		w.RespondError(req.ID, "no image open")
		return
	}
	img, err := b.editor.decodedImage(path)
	if err != nil {
		w.RespondError(req.ID, fmt.Sprintf("decode image: %v", err))
		return
	}
	bounds := img.Bounds()
	rawW, rawH := bounds.Dx(), bounds.Dy()
	if rawW <= 0 || rawH <= 0 {
		w.RespondError(req.ID, "empty image")
		return
	}

	rot := normalizeRotation(int(numParam(req.Params, "rotation")))
	flipH, _ := req.Params["flipH"].(bool)
	flipV, _ := req.Params["flipV"].(bool)

	ix, iy := viewToImageCoords(
		int(numParam(req.Params, "x")),
		int(numParam(req.Params, "y")),
		rawW, rawH, rot, flipH, flipV,
	)

	c := color.NRGBAModel.Convert(img.At(bounds.Min.X+ix, bounds.Min.Y+iy)).(color.NRGBA)
	w.Respond(req.ID, map[string]any{
		"r":   c.R,
		"g":   c.G,
		"b":   c.B,
		"a":   c.A,
		"hex": fmt.Sprintf("#%02X%02X%02X", c.R, c.G, c.B),
	})
}

func normalizeRotation(deg int) int {
	rot := deg % 360
	if rot < 0 {
		rot += 360
	}
	return rot
}

func clampIndex(v, limit int) int {
	if v < 0 {
		return 0
	}
	if v >= limit {
		return limit - 1
	}
	return v
}

func viewToImageCoords(vx, vy, rawW, rawH, rot int, flipH, flipV bool) (int, int) {
	viewW, viewH := rawW, rawH
	if rot == 90 || rot == 270 {
		viewW, viewH = rawH, rawW
	}
	vx = clampIndex(vx, viewW)
	vy = clampIndex(vy, viewH)

	ix, iy := vx, vy
	switch rot {
	case 90:
		ix, iy = vy, rawH-1-vx
	case 180:
		ix, iy = rawW-1-vx, rawH-1-vy
	case 270:
		ix, iy = rawW-1-vy, vx
	}
	if flipH {
		ix = rawW - 1 - ix
	}
	if flipV {
		iy = rawH - 1 - iy
	}
	return clampIndex(ix, rawW), clampIndex(iy, rawH)
}

func colorModelHasAlpha(m color.Model) bool {
	switch m {
	case color.NRGBAModel, color.RGBAModel, color.NRGBA64Model, color.RGBA64Model,
		color.AlphaModel, color.Alpha16Model:
		return true
	}
	if _, ok := m.(color.Palette); ok {
		return true
	}
	return false
}

func probeImageConfigBytes(data []byte) (int, int, bool) {
	cfg, _, err := image.DecodeConfig(bytes.NewReader(data))
	if err != nil {
		return 0, 0, false
	}
	return cfg.Width, cfg.Height, colorModelHasAlpha(cfg.ColorModel)
}

func probeImageSizeBytes(data []byte) (int, int) {
	w, h, _ := probeImageConfigBytes(data)
	return w, h
}
