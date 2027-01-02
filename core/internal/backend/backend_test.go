package backend

import (
	"bufio"
	"bytes"
	"context"
	"encoding/base64"
	"encoding/binary"
	"encoding/json"
	"hash/crc32"
	"image"
	"image/color"
	"image/png"
	"net"
	"os"
	"path/filepath"
	"testing"
	"time"

	"github.com/duxlabs-dev/dux-go/ipc"
	kwebp "github.com/kolesa-team/go-webp/v2/webp"
	qr "github.com/piglig/go-qr/v2"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
	"golang.org/x/image/bmp"
)

func startBackend(t *testing.T) *Backend {
	t.Helper()
	tmp := t.TempDir()
	t.Setenv("XDG_RUNTIME_DIR", tmp)
	t.Setenv("XDG_CONFIG_HOME", filepath.Join(tmp, "config"))
	t.Setenv("XDG_DATA_HOME", filepath.Join(tmp, "data"))
	t.Setenv("XDG_CACHE_HOME", filepath.Join(tmp, "cache"))
	b, err := Start(context.Background(), "dux-annotate", "test")
	require.NoError(t, err)
	t.Cleanup(b.Close)
	return b
}

func callError(t *testing.T, b *Backend, method string, params map[string]any) string {
	t.Helper()
	client, err := ipc.Dial(b.SocketPath())
	require.NoError(t, err)
	defer client.Close()

	resp, err := client.Call(ipc.Request{ID: 1, Method: method, Params: params})
	require.NoError(t, err)
	return resp.Error
}

func call(t *testing.T, b *Backend, method string, params map[string]any) map[string]any {
	t.Helper()
	client, err := ipc.Dial(b.SocketPath())
	require.NoError(t, err)
	defer client.Close()

	resp, err := client.Call(ipc.Request{ID: 1, Method: method, Params: params})
	require.NoError(t, err)
	require.Empty(t, resp.Error)
	result, ok := (*resp.Result).(map[string]any)
	require.True(t, ok)
	return result
}

func makeTestPNG(t *testing.T, w, h int) []byte {
	t.Helper()
	img := image.NewRGBA(image.Rect(0, 0, w, h))
	img.Set(0, 0, color.RGBA{R: 255, A: 255})
	var buf bytes.Buffer
	require.NoError(t, png.Encode(&buf, img))
	return buf.Bytes()
}

func TestEditorOpenAndReplay(t *testing.T) {
	b := startBackend(t)
	imgPath := filepath.Join(t.TempDir(), "sample.png")
	require.NoError(t, os.WriteFile(imgPath, makeTestPNG(t, 32, 24), 0o644))

	res := call(t, b, "editor.open", map[string]any{"path": imgPath, "source": "file"})
	assert.Equal(t, imgPath, res["path"])
	assert.Equal(t, float64(32), res["width"])
	assert.Equal(t, float64(24), res["height"])

	txtPath := filepath.Join(t.TempDir(), "notes.txt")
	require.NoError(t, os.WriteFile(txtPath, []byte("not an image"), 0o644))
	errMsg := callError(t, b, "editor.open", map[string]any{"path": txtPath, "source": "file"})
	assert.Contains(t, errMsg, "unsupported or invalid image")

	conn, err := net.Dial("unix", b.SocketPath())
	require.NoError(t, err)
	defer conn.Close()
	lines := bufio.NewScanner(conn)
	require.True(t, lines.Scan(), "capabilities line")

	_, err = conn.Write([]byte(`{"id":1,"method":"subscribe","params":{"topics":["editor"]}}` + "\n"))
	require.NoError(t, err)
	require.True(t, lines.Scan(), "subscribe response")
	require.True(t, lines.Scan(), "replayed editor event")

	var ev struct {
		Event string `json:"event"`
		Data  struct {
			Action string `json:"action"`
			Path   string `json:"path"`
			Width  int    `json:"width"`
		} `json:"data"`
	}
	require.NoError(t, json.Unmarshal(lines.Bytes(), &ev))
	assert.Equal(t, "editor", ev.Event)
	assert.Equal(t, "open", ev.Data.Action)
	assert.Equal(t, imgPath, ev.Data.Path)
	assert.Equal(t, 32, ev.Data.Width)
}

func TestExportSaveAndHistory(t *testing.T) {
	b := startBackend(t)
	pngBytes := makeTestPNG(t, 16, 12)
	outPath := filepath.Join(t.TempDir(), "out.png")

	res := call(t, b, "export.save", map[string]any{
		"dataUrl":    "data:image/png;base64," + base64.StdEncoding.EncodeToString(pngBytes),
		"outputPath": outPath,
		"format":     "png",
	})
	assert.Equal(t, true, res["ok"])
	assert.Equal(t, outPath, res["path"])
	assert.Equal(t, float64(16), res["width"])

	hist := call(t, b, "history.list", nil)
	items, ok := hist["items"].([]any)
	require.True(t, ok)
	require.Len(t, items, 1)
}

func TestConfigGetAndSet(t *testing.T) {
	b := startBackend(t)

	cfg := call(t, b, "config.get", nil)
	assert.Equal(t, "png", cfg["defaultFormat"])

	updated := call(t, b, "config.set", map[string]any{
		"defaultFormat": "webp",
		"closeOnCopy":   true,
	})
	assert.Equal(t, "webp", updated["defaultFormat"])
	assert.Equal(t, true, updated["closeOnCopy"])
}

func TestUnknownMethodIsAnError(t *testing.T) {
	b := startBackend(t)

	errMsg := callError(t, b, "nope", nil)
	assert.Contains(t, errMsg, "unknown method")
}

func TestEditorGetEmptyAndHistoryDeleteClear(t *testing.T) {
	b := startBackend(t)

	empty := call(t, b, "editor.get", nil)
	assert.Equal(t, "empty", empty["action"])

	pngBytes := makeTestPNG(t, 8, 8)
	out1 := filepath.Join(t.TempDir(), "one.png")
	out2 := filepath.Join(t.TempDir(), "two.png")
	call(t, b, "export.save", map[string]any{
		"dataBase64": base64.StdEncoding.EncodeToString(pngBytes),
		"outputPath": out1,
		"format":     "png",
	})
	call(t, b, "export.save", map[string]any{
		"dataBase64": base64.StdEncoding.EncodeToString(pngBytes),
		"outputPath": out2,
		"format":     "png",
	})

	hist := call(t, b, "history.list", nil)
	items := hist["items"].([]any)
	require.Len(t, items, 2)
	firstID := items[0].(map[string]any)["id"].(string)

	afterDel := call(t, b, "history.delete", map[string]any{"id": firstID})
	require.Len(t, afterDel["items"].([]any), 1)

	afterClear := call(t, b, "history.clear", nil)
	require.Empty(t, afterClear["items"].([]any))
}

func TestHistoryPrunesMissingTempEntries(t *testing.T) {
	t.Setenv("XDG_RUNTIME_DIR", t.TempDir())
	appTmpDir, err := EnsureTempDir()
	require.NoError(t, err)
	dirInfo, err := os.Stat(appTmpDir)
	require.NoError(t, err)
	assert.Equal(t, os.FileMode(0o700), dirInfo.Mode().Perm())

	tmpFile, err := os.CreateTemp(appTmpDir, "dms_capture_*.png")
	require.NoError(t, err)
	liveTmpPath := tmpFile.Name()
	require.NoError(t, tmpFile.Close())
	t.Cleanup(func() { _ = os.Remove(liveTmpPath) })

	missingTmpPath := filepath.Join(appTmpDir, "dms_capture_missing_12345.png")
	_ = os.Remove(missingTmpPath)

	missingUserPath := filepath.Join(t.TempDir(), "saved_missing.png")
	storePath := filepath.Join(t.TempDir(), "history.json")
	initial := []HistoryItem{
		{ID: "live-tmp", Kind: "image", Path: liveTmpPath},
		{ID: "dead-tmp", Kind: "image", Path: missingTmpPath},
		{ID: "dead-user", Kind: "image", Path: missingUserPath},
	}
	require.NoError(t, writeJSONFile(storePath, initial))

	s := &historyStore{path: storePath}
	s.load()
	got := s.list()
	require.Len(t, got, 2)
	assert.Equal(t, "live-tmp", got[0].ID)
	assert.Equal(t, "dead-user", got[1].ID)

	// Confirm the pruned list was persisted back to disk.
	reloaded := &historyStore{path: storePath}
	reloaded.load()
	require.Len(t, reloaded.list(), 2)

	// Runtime deletion in TempDir() is pruned on pruneMissingTemp().
	require.NoError(t, os.Remove(liveTmpPath))
	after, changed := s.pruneMissingTemp()
	require.True(t, changed)
	require.Len(t, after, 1)
	assert.Equal(t, "dead-user", after[0].ID)
}

func TestFilesInfoListAndStat(t *testing.T) {
	b := startBackend(t)
	dir := t.TempDir()

	require.NoError(t, os.Mkdir(filepath.Join(dir, "subdir"), 0o755))
	require.NoError(t, os.WriteFile(filepath.Join(dir, "a.png"), makeTestPNG(t, 4, 4), 0o644))
	require.NoError(t, os.WriteFile(filepath.Join(dir, "b.txt"), []byte("hi"), 0o644))
	require.NoError(t, os.WriteFile(filepath.Join(dir, ".hidden.png"), []byte("x"), 0o644))

	info := call(t, b, "files.info", nil)
	assert.NotEmpty(t, info["home"])
	assert.NotEmpty(t, info["userDirs"])

	listed := call(t, b, "files.list", map[string]any{
		"path":       dir,
		"showHidden": false,
		"filters":    []string{"*.png"},
	})
	entries := listed["entries"].([]any)
	require.Len(t, entries, 2)
	assert.Equal(t, "subdir", entries[0].(map[string]any)["name"])
	assert.Equal(t, true, entries[0].(map[string]any)["isDir"])
	assert.Equal(t, "a.png", entries[1].(map[string]any)["name"])
	assert.Equal(t, "image/png", entries[1].(map[string]any)["mime"])

	withHidden := call(t, b, "files.list", map[string]any{
		"path":       dir,
		"showHidden": true,
		"filters":    []string{"*.png"},
	})
	require.Len(t, withHidden["entries"].([]any), 3)

	st := call(t, b, "files.stat", map[string]any{"path": filepath.Join(dir, "a.png")})
	entry := st["entry"].(map[string]any)
	assert.Equal(t, "a.png", entry["name"])
	assert.Equal(t, "png", entry["extension"])

	assert.NotEmpty(t, callError(t, b, "files.stat", map[string]any{"path": filepath.Join(dir, "missing.png")}))
}

func TestThemeGetAndReload(t *testing.T) {
	b := startBackend(t)

	initial := call(t, b, "theme.get", nil)
	assert.Equal(t, false, initial["available"])
	assert.Equal(t, "dark", initial["mode"])

	colorsPath := filepath.Join(os.Getenv("XDG_CACHE_HOME"), "dms", "dms-colors.json")
	require.NoError(t, os.MkdirAll(filepath.Dir(colorsPath), 0o755))
	require.NoError(t, os.WriteFile(colorsPath, []byte(`{
		"mode": "light",
		"colors": {
			"light": {"primary": "#112233"},
			"dark": {"primary": "#aabbcc"}
		}
	}`), 0o644))

	loaded := call(t, b, "theme.get", nil)
	assert.Equal(t, true, loaded["available"])
	assert.Equal(t, "light", loaded["mode"])
	palette := loaded["palette"].(map[string]any)
	assert.Equal(t, "#112233", palette["primary"])

	// Unchanged mtime should not reload.
	assert.False(t, b.theme.reload())

	// Updated content with a newer mtime triggers reload.
	require.NoError(t, os.WriteFile(colorsPath, []byte(`{
		"mode": "dark",
		"colors": {
			"dark": {"primary": "#445566"}
		}
	}`), 0o644))
	future := time.Now().Add(2 * time.Second)
	require.NoError(t, os.Chtimes(colorsPath, future, future))

	reloaded := call(t, b, "theme.get", nil)
	assert.Equal(t, "dark", reloaded["mode"])
	assert.Equal(t, "#445566", reloaded["palette"].(map[string]any)["primary"])
}

func TestExportCopyTextAndCopy(t *testing.T) {
	b := startBackend(t)

	assert.Contains(t, callError(t, b, "export.copyText", nil), "text is required")

	binDir := t.TempDir()
	outFile := filepath.Join(binDir, "wl-copy.out")
	argsFile := filepath.Join(binDir, "wl-copy.args")
	script := filepath.Join(binDir, "wl-copy")
	require.NoError(t, os.WriteFile(script, []byte(
		"#!/bin/sh\nprintf '%s' \"$*\" > \""+argsFile+"\"\ncat > \""+outFile+"\"\n",
	), 0o755))
	t.Setenv("PATH", binDir+string(os.PathListSeparator)+os.Getenv("PATH"))

	res := call(t, b, "export.copyText", map[string]any{"text": "hello world"})
	assert.Equal(t, true, res["ok"])
	gotArgs, err := os.ReadFile(argsFile)
	require.NoError(t, err)
	assert.Equal(t, "--type text/plain", string(gotArgs))
	gotOut, err := os.ReadFile(outFile)
	require.NoError(t, err)
	assert.Equal(t, "hello world", string(gotOut))

	pngBytes := makeTestPNG(t, 4, 4)
	resImg := call(t, b, "export.copy", map[string]any{
		"dataBase64": base64.StdEncoding.EncodeToString(pngBytes),
	})
	assert.Equal(t, true, resImg["ok"])
	gotArgs, err = os.ReadFile(argsFile)
	require.NoError(t, err)
	assert.Equal(t, "--type image/png", string(gotArgs))
	gotOut, err = os.ReadFile(outFile)
	require.NoError(t, err)
	assert.Equal(t, pngBytes, gotOut)
}

func TestExportSavePDF(t *testing.T) {
	b := startBackend(t)
	outPath := filepath.Join(t.TempDir(), "out.pdf")
	pngBytes := makeTestPNG(t, 8, 6)
	res := call(t, b, "export.save", map[string]any{
		"dataBase64": base64.StdEncoding.EncodeToString(pngBytes),
		"outputPath": outPath,
		"format":     "pdf",
	})
	assert.Equal(t, outPath, res["path"])
	pdfBytes, err := os.ReadFile(outPath)
	require.NoError(t, err)
	assert.True(t, len(pdfBytes) > 50)
	assert.Equal(t, "%PDF-1.4", string(pdfBytes[:8]))
	assert.Contains(t, string(pdfBytes), "/ColorSpace /DeviceRGB")
	assert.Contains(t, string(pdfBytes), "%%EOF")
}

func TestExportSaveGrayscalePDF(t *testing.T) {
	b := startBackend(t)
	img := image.NewGray(image.Rect(0, 0, 8, 6))
	img.SetGray(0, 0, color.Gray{Y: 128})
	var buf bytes.Buffer
	require.NoError(t, png.Encode(&buf, img))

	outPath := filepath.Join(t.TempDir(), "gray.pdf")
	res := call(t, b, "export.save", map[string]any{
		"dataBase64": base64.StdEncoding.EncodeToString(buf.Bytes()),
		"outputPath": outPath,
		"format":     "pdf",
	})
	assert.Equal(t, outPath, res["path"])
	pdfBytes, err := os.ReadFile(outPath)
	require.NoError(t, err)
	assert.Contains(t, string(pdfBytes), "/ColorSpace /DeviceGray")
	assert.NotContains(t, string(pdfBytes), "/ColorSpace /DeviceRGB")
}

func TestEditorSamplePixel(t *testing.T) {
	b := startBackend(t)
	img := image.NewRGBA(image.Rect(0, 0, 2, 2))
	img.Set(0, 0, color.RGBA{R: 255, A: 255})
	img.Set(1, 0, color.RGBA{G: 255, A: 255})
	img.Set(0, 1, color.RGBA{B: 255, A: 255})
	img.Set(1, 1, color.RGBA{R: 255, G: 255, A: 255})
	var buf bytes.Buffer
	require.NoError(t, png.Encode(&buf, img))

	imgPath := filepath.Join(t.TempDir(), "2x2.png")
	require.NoError(t, os.WriteFile(imgPath, buf.Bytes(), 0o644))
	call(t, b, "editor.open", map[string]any{"path": imgPath, "source": "file"})

	px := call(t, b, "editor.samplePixel", map[string]any{"x": 0, "y": 0})
	assert.Equal(t, "#FF0000", px["hex"])

	// 90 deg rotation maps (0,0) -> (0, 1) which is blue.
	pxRot := call(t, b, "editor.samplePixel", map[string]any{"x": 0, "y": 0, "rotation": 90})
	assert.Equal(t, "#0000FF", pxRot["hex"])

	// flipH maps (0,0) -> (1,0) which is green.
	pxFlip := call(t, b, "editor.samplePixel", map[string]any{"x": 0, "y": 0, "flipH": true})
	assert.Equal(t, "#00FF00", pxFlip["hex"])

	// Out-of-bounds coordinates clamp to (1,1) which is yellow.
	pxClamp := call(t, b, "editor.samplePixel", map[string]any{"x": 99, "y": 99})
	assert.Equal(t, "#FFFF00", pxClamp["hex"])
}

func TestConfigValidation(t *testing.T) {
	b := startBackend(t)

	assert.Contains(t, callError(t, b, "config.set", map[string]any{"jpegQuality": 0}), "jpegQuality")
	assert.Contains(t, callError(t, b, "config.set", map[string]any{"jpegQuality": 101}), "jpegQuality")
	assert.Contains(t, callError(t, b, "config.set", map[string]any{"defaultFormat": "bmp"}), "defaultFormat")
}

func TestFilenameTemplateAndStrip(t *testing.T) {
	now := time.Date(2026, 1, 2, 3, 4, 5, 0, time.UTC)
	assert.Equal(t, "shot-2026-01-02-03-04-05", expandFilenameTemplate("shot-{date}-{time}", now))
	assert.Equal(t, "2026-01-02_03-04-05", expandFilenameTemplate("{year}-{month}-{day}_{hour}-{minute}-{second}", now))
	assert.Equal(t, "screenshot_2026-01-02_03-04-05", expandFilenameTemplate("", now))
	assert.Equal(t, "a_b", expandFilenameTemplate("a/b", now))

	b := startBackend(t)
	call(t, b, "config.set", map[string]any{"filenameTemplate": "x-{date}", "stripExif": true})
	dir := t.TempDir()
	call(t, b, "config.set", map[string]any{"saveDir": dir})
	res := call(t, b, "export.save", map[string]any{
		"dataUrl": "data:image/png;base64," + base64.StdEncoding.EncodeToString(makeTestPNG(t, 4, 4)),
		"format":  "png",
	})
	assert.Equal(t, filepath.Join(dir, "x-"+time.Now().Format("2006-01-02")+".png"), res["path"])
}

func TestNormalizeSaveDirAndFallback(t *testing.T) {
	home := t.TempDir()
	t.Setenv("HOME", home)

	assert.Equal(t, "", normalizeSaveDir(""))
	assert.Equal(t, "", normalizeSaveDir("   "))
	assert.Equal(t, home, normalizeSaveDir("~"))
	assert.Equal(t, filepath.Join(home, "MyShots"), normalizeSaveDir("  ~/MyShots  "))
	assert.Equal(t, "/tmp/custom", normalizeSaveDir(" /tmp/custom "))

	b := startBackend(t)
	assert.Equal(t, "", call(t, b, "config.get", nil)["saveDir"])

	// Whitespace normalizes to "" and falls back to defaultSaveDir().
	cfg := call(t, b, "config.set", map[string]any{"saveDir": "   "})
	assert.Equal(t, "", cfg["saveDir"])

	// Leading "~/" expands cleanly and is used by export.save.
	cfg = call(t, b, "config.set", map[string]any{"saveDir": "~/CustomShots", "filenameTemplate": "t"})
	assert.Equal(t, filepath.Join(home, "CustomShots"), cfg["saveDir"])

	res := call(t, b, "export.save", map[string]any{
		"dataUrl": "data:image/png;base64," + base64.StdEncoding.EncodeToString(makeTestPNG(t, 4, 4)),
		"format":  "png",
	})
	assert.Equal(t, filepath.Join(home, "CustomShots", "t.png"), res["path"])

	// Saving again with the same template appends -1, -2 instead of overwriting.
	res2 := call(t, b, "export.save", map[string]any{
		"dataUrl": "data:image/png;base64," + base64.StdEncoding.EncodeToString(makeTestPNG(t, 4, 4)),
		"format":  "png",
	})
	assert.Equal(t, filepath.Join(home, "CustomShots", "t-1.png"), res2["path"])
	res3 := call(t, b, "export.save", map[string]any{
		"dataUrl": "data:image/png;base64," + base64.StdEncoding.EncodeToString(makeTestPNG(t, 4, 4)),
		"format":  "png",
	})
	assert.Equal(t, filepath.Join(home, "CustomShots", "t-2.png"), res3["path"])
}

func TestEditorSamplePixelTransformsAndCacheInvalidation(t *testing.T) {
	b := startBackend(t)
	img := image.NewRGBA(image.Rect(0, 0, 2, 2))
	img.Set(0, 0, color.RGBA{R: 255, A: 255})         // red
	img.Set(1, 0, color.RGBA{G: 255, A: 255})         // green
	img.Set(0, 1, color.RGBA{B: 255, A: 255})         // blue
	img.Set(1, 1, color.RGBA{R: 255, G: 255, A: 255}) // yellow
	var buf bytes.Buffer
	require.NoError(t, png.Encode(&buf, img))

	imgPath := filepath.Join(t.TempDir(), "quad.png")
	require.NoError(t, os.WriteFile(imgPath, buf.Bytes(), 0o644))
	call(t, b, "editor.open", map[string]any{"path": imgPath, "source": "file"})

	// 180 deg maps (0,0) -> (1,1) yellow.
	assert.Equal(t, "#FFFF00", call(t, b, "editor.samplePixel", map[string]any{"x": 0, "y": 0, "rotation": 180})["hex"])
	// 270 deg and -90 deg both map (0,0) -> (1,0) green.
	assert.Equal(t, "#00FF00", call(t, b, "editor.samplePixel", map[string]any{"x": 0, "y": 0, "rotation": 270})["hex"])
	assert.Equal(t, "#00FF00", call(t, b, "editor.samplePixel", map[string]any{"x": 0, "y": 0, "rotation": -90})["hex"])
	// flipV maps (0,0) -> (0,1) blue.
	assert.Equal(t, "#0000FF", call(t, b, "editor.samplePixel", map[string]any{"x": 0, "y": 0, "flipV": true})["hex"])
	// flipH + flipV maps (0,0) -> (1,1) yellow.
	assert.Equal(t, "#FFFF00", call(t, b, "editor.samplePixel", map[string]any{"x": 0, "y": 0, "flipH": true, "flipV": true})["hex"])

	// Overwrite the same path on disk and re-open: cache must be invalidated.
	img2 := image.NewRGBA(image.Rect(0, 0, 2, 2))
	img2.Set(0, 0, color.RGBA{R: 18, G: 52, B: 86, A: 255})
	var buf2 bytes.Buffer
	require.NoError(t, png.Encode(&buf2, img2))
	require.NoError(t, os.WriteFile(imgPath, buf2.Bytes(), 0o644))
	call(t, b, "editor.open", map[string]any{"path": imgPath, "source": "file"})
	assert.Equal(t, "#123456", call(t, b, "editor.samplePixel", map[string]any{"x": 0, "y": 0})["hex"])
}

func TestConfigWebpQualityAndNormalizeFormat(t *testing.T) {
	assert.Equal(t, "png", normalizeFormat(".PNG"))
	assert.Equal(t, "jpg", normalizeFormat("JPEG"))
	assert.Equal(t, "jpg", normalizeFormat(".jpeg"))
	assert.Equal(t, "webp", normalizeFormat("WebP"))

	b := startBackend(t)
	assert.Contains(t, callError(t, b, "config.set", map[string]any{"webpQuality": 0}), "webpQuality")
	assert.Contains(t, callError(t, b, "config.set", map[string]any{"webpQuality": 101}), "webpQuality")

	updated := call(t, b, "config.set", map[string]any{
		"defaultFormat": ".JPEG",
		"webpQuality":   65,
		"prefs":         map[string]any{"a": 1, "b": 2},
	})
	assert.Equal(t, "jpg", updated["defaultFormat"])
	assert.Equal(t, float64(65), updated["webpQuality"])

	// Deleting a key with nil removes only that key.
	merged := call(t, b, "config.set", map[string]any{"prefs": map[string]any{"a": nil, "c": 3}})
	assert.Equal(t, map[string]any{"b": float64(2), "c": float64(3)}, merged["prefs"])

	// Setting prefs to null persists an empty map rather than null.
	cleared := call(t, b, "config.set", map[string]any{"prefs": nil})
	assert.Equal(t, map[string]any{}, cleared["prefs"])
}

func TestConfigLoadNormalizesAndHandlesNullPrefs(t *testing.T) {
	tmp := t.TempDir()
	t.Setenv("XDG_CONFIG_HOME", tmp)
	cfgPath := filepath.Join(tmp, "dux-annotate", "config.json")
	require.NoError(t, os.MkdirAll(filepath.Dir(cfgPath), 0o755))
	require.NoError(t, os.WriteFile(cfgPath, []byte(`{"defaultFormat": ".JPEG", "prefs": null}`), 0o644))

	s := newConfigStore()
	cfg := s.get()
	assert.Equal(t, "jpg", cfg.DefaultFormat)
	assert.NotNil(t, cfg.Prefs)
	assert.Empty(t, cfg.Prefs)
}

func injectPNGTextChunk(t *testing.T, src []byte, keyword, value string) []byte {
	t.Helper()
	return injectPNGChunk(t, src, "tEXt", append([]byte(keyword+"\x00"), []byte(value)...))
}

func TestExportSaveStripExifAndInvalidFormat(t *testing.T) {
	b := startBackend(t)
	withMeta := injectPNGTextChunk(t, makeTestPNG(t, 4, 4), "Software", "secret-meta")
	encoded := base64.StdEncoding.EncodeToString(withMeta)

	keptPath := filepath.Join(t.TempDir(), "kept.png")
	call(t, b, "export.save", map[string]any{"dataBase64": encoded, "outputPath": keptPath, "format": "png"})
	keptBytes, err := os.ReadFile(keptPath)
	require.NoError(t, err)
	assert.Contains(t, string(keptBytes), "secret-meta")

	call(t, b, "config.set", map[string]any{"stripExif": true})
	strippedPath := filepath.Join(t.TempDir(), "stripped.png")
	call(t, b, "export.save", map[string]any{"dataBase64": encoded, "outputPath": strippedPath, "format": "png"})
	strippedBytes, err := os.ReadFile(strippedPath)
	require.NoError(t, err)
	assert.NotContains(t, string(strippedBytes), "secret-meta")

	// Invalid format should fail without creating the target parent directory.
	missingDir := filepath.Join(t.TempDir(), "should-not-exist")
	assert.Contains(t, callError(t, b, "export.save", map[string]any{
		"dataBase64": encoded,
		"outputPath": filepath.Join(missingDir, "out.bmp"),
		"format":     "bmp",
	}), "unsupported format")
	_, err = os.Stat(missingDir)
	assert.True(t, os.IsNotExist(err))
}

func injectPNGChunk(t *testing.T, src []byte, chunkType string, payload []byte) []byte {
	t.Helper()
	var chunk bytes.Buffer
	require.NoError(t, binary.Write(&chunk, binary.BigEndian, uint32(len(payload))))
	chunk.WriteString(chunkType)
	chunk.Write(payload)
	crc := crc32.ChecksumIEEE(chunk.Bytes()[4:])
	require.NoError(t, binary.Write(&chunk, binary.BigEndian, crc))
	split := bytes.Index(src, []byte("IDAT")) - 4
	require.Greater(t, split, 8)
	var out bytes.Buffer
	out.Write(src[:split])
	out.Write(chunk.Bytes())
	out.Write(src[split:])
	return out.Bytes()
}

func TestStripImageMetadataChunks(t *testing.T) {
	base := makeTestPNG(t, 8, 6)

	// Clean PNG passes through without re-encoding.
	clean, err := stripImageMetadata(base)
	require.NoError(t, err)
	assert.Equal(t, base, clean)

	// Drops tEXt/eXIf/trailing bytes while keeping tRNS and valid pixels.
	withMeta := injectPNGChunk(t, base, "tEXt", []byte("Author\x00secret"))
	withMeta = injectPNGChunk(t, withMeta, "eXIf", []byte("exif-blob"))
	withMeta = injectPNGChunk(t, withMeta, "tRNS", []byte{0x00, 0x01})
	withMeta = append(withMeta, []byte("trailing-junk")...)

	stripped, err := stripImageMetadata(withMeta)
	require.NoError(t, err)
	assert.NotContains(t, string(stripped), "secret")
	assert.NotContains(t, string(stripped), "exif-blob")
	assert.NotContains(t, string(stripped), "trailing-junk")
	assert.Contains(t, string(stripped), "tRNS")

	origImg, err := png.Decode(bytes.NewReader(base))
	require.NoError(t, err)
	// Verify clean stripped copy (without artificial tRNS payload) decodes pixel-identical.
	onlyMeta := injectPNGChunk(t, base, "tEXt", []byte("Software\x00demo"))
	onlyMetaStripped, err := stripImageMetadata(onlyMeta)
	require.NoError(t, err)
	strippedImg, err := png.Decode(bytes.NewReader(onlyMetaStripped))
	require.NoError(t, err)
	assert.Equal(t, origImg.Bounds(), strippedImg.Bounds())
	assert.Equal(t, origImg.At(0, 0), strippedImg.At(0, 0))

	// Invalid inputs fail loudly.
	_, err = stripImageMetadata([]byte("not-a-png"))
	assert.Error(t, err)
	_, err = stripImageMetadata(base[:20])
	assert.Error(t, err)
	_, err = stripImageMetadata(base[:len(base)-12])
	assert.Error(t, err)
}

func makeTestQRPNG(t *testing.T, text string, inverted bool) []byte {
	t.Helper()
	code, err := qr.Encode(text)
	require.NoError(t, err)
	opts := []qr.RenderOption{qr.WithScale(6), qr.WithQuietZone(4)}
	if inverted {
		opts = append(opts, qr.WithForeground(color.White), qr.WithBackground(color.Black))
	}
	data, err := code.PNG(opts...)
	require.NoError(t, err)
	return data
}

func TestToolsQRPureGoNormalAndInverted(t *testing.T) {
	b := startBackend(t)
	t.Setenv("PATH", t.TempDir())

	for _, tc := range []struct {
		name     string
		inverted bool
	}{
		{"normal", false},
		{"inverted", true},
	} {
		t.Run(tc.name, func(t *testing.T) {
			srcPath := filepath.Join(t.TempDir(), "qr.png")
			require.NoError(t, os.WriteFile(srcPath, makeTestQRPNG(t, "https://example.com/qr", tc.inverted), 0o600))
			res := call(t, b, "tools.qr", map[string]any{"srcPath": srcPath})
			assert.Equal(t, []any{"https://example.com/qr"}, res["codes"])
		})
	}
}

func TestToolsQREmpty(t *testing.T) {
	b := startBackend(t)
	t.Setenv("PATH", t.TempDir())

	pngB64 := base64.StdEncoding.EncodeToString(makeTestPNG(t, 8, 8))
	res := call(t, b, "tools.qr", map[string]any{"dataBase64": pngB64})
	assert.Empty(t, res["codes"].([]any))
}

func TestExportSaveWebPPureGo(t *testing.T) {
	b := startBackend(t)
	t.Setenv("PATH", t.TempDir())

	outPath := filepath.Join(t.TempDir(), "out.webp")
	pngB64 := base64.StdEncoding.EncodeToString(makeTestPNG(t, 16, 12))
	res := call(t, b, "export.save", map[string]any{
		"dataBase64": pngB64,
		"format":     "webp",
		"outputPath": outPath,
	})
	assert.Equal(t, true, res["ok"])
	assert.Equal(t, "webp", res["format"])
	assert.Equal(t, float64(16), res["width"])
	assert.Equal(t, float64(12), res["height"])

	f, err := os.Open(outPath)
	require.NoError(t, err)
	defer f.Close()
	img, err := kwebp.Decode(f, nil)
	require.NoError(t, err)
	assert.Equal(t, image.Rect(0, 0, 16, 12), img.Bounds())
}

func TestExportSaveTranscodesBMPToPNG(t *testing.T) {
	b := startBackend(t)

	img := image.NewRGBA(image.Rect(0, 0, 6, 4))
	img.SetRGBA(1, 2, color.RGBA{R: 12, G: 34, B: 56, A: 255})
	var bmpBuf bytes.Buffer
	require.NoError(t, bmp.Encode(&bmpBuf, img))

	srcPath := filepath.Join(t.TempDir(), "export.bmp")
	require.NoError(t, os.WriteFile(srcPath, bmpBuf.Bytes(), 0o600))

	outPath := filepath.Join(t.TempDir(), "out.png")
	res := call(t, b, "export.save", map[string]any{"srcPath": srcPath, "outputPath": outPath, "format": "png"})
	assert.Equal(t, outPath, res["path"])
	assert.Equal(t, float64(6), res["width"])
	assert.Equal(t, float64(4), res["height"])

	saved, err := os.ReadFile(outPath)
	require.NoError(t, err)
	decoded, err := png.Decode(bytes.NewReader(saved))
	require.NoError(t, err)
	assert.Equal(t, image.Rect(0, 0, 6, 4), decoded.Bounds())
	r, g, bl, a := decoded.At(1, 2).RGBA()
	assert.Equal(t, uint32(12), r>>8)
	assert.Equal(t, uint32(34), g>>8)
	assert.Equal(t, uint32(56), bl>>8)
	assert.Equal(t, uint32(255), a>>8)
}

func TestDecodeImagePayloadDeleteTemp(t *testing.T) {
	t.Setenv("XDG_RUNTIME_DIR", t.TempDir())
	appTmpDir, err := EnsureTempDir()
	require.NoError(t, err)
	pngBytes := makeTestPNG(t, 2, 2)

	// Temp PNG in TempDir() is kept unless deleteTemp is true.
	fKeep, err := os.CreateTemp(appTmpDir, "dux-annotate-export-*.png")
	require.NoError(t, err)
	keepPath := fKeep.Name()
	require.NoError(t, fKeep.Close())
	require.NoError(t, os.WriteFile(keepPath, pngBytes, 0o600))
	t.Cleanup(func() { _ = os.Remove(keepPath) })

	_, _, err = decodeImagePayloadWithFrame(map[string]any{"srcPath": keepPath})
	require.NoError(t, err)
	_, err = os.Stat(keepPath)
	assert.NoError(t, err)

	// Same temp PNG is removed when deleteTemp is true.
	_, _, err = decodeImagePayloadWithFrame(map[string]any{"srcPath": keepPath, "deleteTemp": true})
	require.NoError(t, err)
	_, err = os.Stat(keepPath)
	assert.True(t, os.IsNotExist(err))

	// Non-matching path is never deleted even when deleteTemp is true.
	otherPath := filepath.Join(t.TempDir(), "user-image.png")
	require.NoError(t, os.WriteFile(otherPath, pngBytes, 0o600))
	_, _, err = decodeImagePayloadWithFrame(map[string]any{"srcPath": otherPath, "deleteTemp": true})
	require.NoError(t, err)
	_, err = os.Stat(otherPath)
	assert.NoError(t, err)

	// Temp BMP in TempDir() is always cleaned up.
	fBMP, err := os.CreateTemp(appTmpDir, "dux-annotate-export-*.bmp")
	require.NoError(t, err)
	bmpPath := fBMP.Name()
	require.NoError(t, fBMP.Close())
	require.NoError(t, os.WriteFile(bmpPath, pngBytes, 0o600))
	_, _, err = decodeImagePayloadWithFrame(map[string]any{"srcPath": bmpPath})
	require.NoError(t, err)
	_, err = os.Stat(bmpPath)
	assert.True(t, os.IsNotExist(err))
}

func TestPinCleanupSafety(t *testing.T) {
	t.Setenv("TMPDIR", t.TempDir())
	t.Setenv("XDG_RUNTIME_DIR", t.TempDir())
	b := startBackend(t)

	createTmp := func(pattern string) string {
		dir, err := EnsureTempDir()
		require.NoError(t, err)
		f, err := os.CreateTemp(dir, pattern)
		require.NoError(t, err)
		p := f.Name()
		require.NoError(t, f.Close())
		t.Cleanup(func() { _ = os.Remove(p) })
		return p
	}

	// Regular managed temp pin file is removed.
	pinPath := createTmp(TempPrefixPin + "*.bmp")
	res := call(t, b, "pin.cleanup", map[string]any{"path": pinPath})
	assert.Equal(t, true, res["removed"])
	_, err := os.Stat(pinPath)
	assert.True(t, os.IsNotExist(err))

	// Wrong prefix in TempDir() is never deleted.
	otherPath := createTmp("other-pin-*.bmp")
	res = call(t, b, "pin.cleanup", map[string]any{"path": otherPath})
	assert.Equal(t, false, res["removed"])
	_, err = os.Stat(otherPath)
	assert.NoError(t, err)

	// Managed prefix outside TempDir() is never deleted.
	userPath := filepath.Join(t.TempDir(), TempPrefixPin+"user.bmp")
	require.NoError(t, os.WriteFile(userPath, []byte("keep"), 0o600))
	res = call(t, b, "pin.cleanup", map[string]any{"path": userPath})
	assert.Equal(t, false, res["removed"])
	_, err = os.Stat(userPath)
	assert.NoError(t, err)

	// Symlink in TempDir() is never deleted.
	targetPath := filepath.Join(t.TempDir(), "real.bmp")
	require.NoError(t, os.WriteFile(targetPath, []byte("keep"), 0o600))
	linkPath := filepath.Join(TempDir(), TempPrefixPin+"symlink-test.bmp")
	require.NoError(t, os.Symlink(targetPath, linkPath))
	t.Cleanup(func() { _ = os.Remove(linkPath) })
	res = call(t, b, "pin.cleanup", map[string]any{"path": linkPath})
	assert.Equal(t, false, res["removed"])
	_, err = os.Lstat(linkPath)
	assert.NoError(t, err)

	// File referenced by active portal transfer is preserved.
	portalPath := createTmp(TempPrefixPin + "*.png")
	b.portal.mu.Lock()
	b.portal.activePath = portalPath
	b.portal.mu.Unlock()
	res = call(t, b, "pin.cleanup", map[string]any{"path": portalPath})
	assert.Equal(t, false, res["removed"])
	_, err = os.Stat(portalPath)
	assert.NoError(t, err)
	b.portal.mu.Lock()
	b.portal.activePath = ""
	b.portal.mu.Unlock()
}

func TestFilesServiceLazyInit(t *testing.T) {
	b := startBackend(t)
	b.filesMu.RLock()
	initial := b.files
	b.filesMu.RUnlock()
	assert.Nil(t, initial)

	// files.info does not require initializing files.Service.
	info := call(t, b, "files.info", nil)
	assert.NotEmpty(t, info["home"])
	b.filesMu.RLock()
	afterInfo := b.files
	b.filesMu.RUnlock()
	assert.Nil(t, afterInfo)

	// First delegated files.* call initializes files.Service lazily.
	dir := t.TempDir()
	listed := call(t, b, "files.list", map[string]any{"path": dir})
	assert.NotNil(t, listed["entries"])
	b.filesMu.RLock()
	afterList := b.files
	b.filesMu.RUnlock()
	assert.NotNil(t, afterList)

	// Repeated Backend.Close() must not panic.
	b.Close()
	b.Close()
}

func TestPrepareToolImagePath(t *testing.T) {
	t.Setenv("XDG_RUNTIME_DIR", t.TempDir())
	appTmpDir, err := EnsureTempDir()
	require.NoError(t, err)

	// Managed temp export BMP is passed directly and removed only when cleanup runs.
	f, err := os.CreateTemp(appTmpDir, TempPrefixExport+"*.bmp")
	require.NoError(t, err)
	bmpPath := f.Name()
	require.NoError(t, f.Close())
	got, cleanup, err := prepareToolImagePath(map[string]any{"srcPath": bmpPath})
	require.NoError(t, err)
	assert.Equal(t, bmpPath, got)
	_, err = os.Stat(bmpPath)
	assert.NoError(t, err)
	cleanup()
	_, err = os.Stat(bmpPath)
	assert.True(t, os.IsNotExist(err))

	// Non-managed user file is passed directly and preserved after cleanup.
	userPath := filepath.Join(t.TempDir(), "keep.bmp")
	require.NoError(t, os.WriteFile(userPath, []byte("BM"), 0o600))
	got, cleanup, err = prepareToolImagePath(map[string]any{"srcPath": userPath})
	require.NoError(t, err)
	assert.Equal(t, userPath, got)
	cleanup()
	_, err = os.Stat(userPath)
	assert.NoError(t, err)

	// Missing srcPath errors cleanly.
	_, _, err = prepareToolImagePath(map[string]any{"srcPath": filepath.Join(t.TempDir(), "missing.bmp")})
	assert.Error(t, err)
}

func TestProbeImageSizeBytesInvalid(t *testing.T) {
	w, h := probeImageSizeBytes(nil)
	assert.Equal(t, 0, w)
	assert.Equal(t, 0, h)

	w, h = probeImageSizeBytes([]byte("not an image"))
	assert.Equal(t, 0, w)
	assert.Equal(t, 0, h)

	w, h = probeImageSizeBytes(makeTestPNG(t, 42, 17))
	assert.Equal(t, 42, w)
	assert.Equal(t, 17, h)
}

func TestToolsScanQRFirstAndOCRFallback(t *testing.T) {
	blankPath := filepath.Join(t.TempDir(), "sample.png")
	require.NoError(t, os.WriteFile(blankPath, makeTestPNG(t, 8, 8), 0o600))
	qrPath := filepath.Join(t.TempDir(), "qr.png")
	require.NoError(t, os.WriteFile(qrPath, makeTestQRPNG(t, "https://example.com", false), 0o600))

	writeStub := func(dir, name, body string) {
		t.Helper()
		p := filepath.Join(dir, name)
		require.NoError(t, os.WriteFile(p, []byte("#!/bin/sh\n"+body+"\n"), 0o755))
	}

	b := startBackend(t)

	// 1. Pure-Go QR hit returns kind="qr" without invoking tesseract.
	binOCR := t.TempDir()
	marker := filepath.Join(t.TempDir(), "ocr-called")
	writeStub(binOCR, "tesseract", "touch "+marker+"\necho should-not-run")
	t.Setenv("PATH", binOCR)
	res := call(t, b, "tools.scan", map[string]any{"srcPath": qrPath})
	assert.Equal(t, "qr", res["kind"])
	assert.Equal(t, []any{"https://example.com"}, res["codes"])
	_, err := os.Stat(marker)
	assert.True(t, os.IsNotExist(err))

	// 2. QR miss falls back to OCR.
	binMiss := t.TempDir()
	writeStub(binMiss, "tesseract", "echo Hello OCR")
	t.Setenv("PATH", binMiss)
	res = call(t, b, "tools.scan", map[string]any{"srcPath": blankPath})
	assert.Equal(t, "ocr", res["kind"])
	assert.Equal(t, "Hello OCR", res["text"])

	// 3. Managed TempPrefixExport BMP must survive QR miss so OCR fallback can read it, then be cleaned up.
	var bmpBuf bytes.Buffer
	blankImg := image.NewRGBA(image.Rect(0, 0, 8, 8))
	require.NoError(t, bmp.Encode(&bmpBuf, blankImg))
	appTmpDir, err := EnsureTempDir()
	require.NoError(t, err)
	fBMP, err := os.CreateTemp(appTmpDir, TempPrefixExport+"*.bmp")
	require.NoError(t, err)
	tempBMPPath := fBMP.Name()
	_, err = fBMP.Write(bmpBuf.Bytes())
	require.NoError(t, err)
	require.NoError(t, fBMP.Close())
	t.Cleanup(func() { _ = os.Remove(tempBMPPath) })

	binCheck := t.TempDir()
	writeStub(binCheck, "tesseract", "test -f \"$1\" || exit 2\necho BMP OCR OK")
	t.Setenv("PATH", binCheck)
	res = call(t, b, "tools.scan", map[string]any{"srcPath": tempBMPPath})
	assert.Equal(t, "ocr", res["kind"])
	assert.Equal(t, "BMP OCR OK", res["text"])
	assert.Eventually(t, func() bool {
		_, statErr := os.Stat(tempBMPPath)
		return os.IsNotExist(statErr)
	}, time.Second, 5*time.Millisecond)

	// 4. Missing tesseract returns OCR error when no QR code is present.
	t.Setenv("PATH", t.TempDir())
	errMsg := callError(t, b, "tools.scan", map[string]any{"srcPath": blankPath})
	assert.Contains(t, errMsg, "tesseract")
}

func TestWatchThemeRecoversAfterDirRecreate(t *testing.T) {
	tmp := t.TempDir()
	cacheDir := filepath.Join(tmp, "cache")
	dmsDir := filepath.Join(cacheDir, "dms")
	colorsPath := filepath.Join(dmsDir, "dms-colors.json")
	require.NoError(t, os.MkdirAll(dmsDir, 0o755))
	writeTheme := func(mode, primary string, mtime time.Time) {
		t.Helper()
		require.NoError(t, os.MkdirAll(dmsDir, 0o755))
		data := `{"mode":"` + mode + `","colors":{"` + mode + `":{"primary":"` + primary + `"}}}`
		require.NoError(t, os.WriteFile(colorsPath, []byte(data), 0o644))
		require.NoError(t, os.Chtimes(colorsPath, mtime, mtime))
	}
	baseTime := time.Now().Truncate(time.Second)
	writeTheme("light", "#111111", baseTime)

	t.Setenv("XDG_RUNTIME_DIR", tmp)
	t.Setenv("XDG_CONFIG_HOME", filepath.Join(tmp, "config"))
	t.Setenv("XDG_DATA_HOME", filepath.Join(tmp, "data"))
	t.Setenv("XDG_CACHE_HOME", cacheDir)
	b, err := Start(context.Background(), "dux-annotate", "test")
	require.NoError(t, err)
	t.Cleanup(b.Close)

	conn, err := net.Dial("unix", b.SocketPath())
	require.NoError(t, err)
	defer conn.Close()
	lines := bufio.NewScanner(conn)
	require.True(t, lines.Scan(), "capabilities line")
	_, err = conn.Write([]byte(`{"id":1,"method":"subscribe","params":{"topics":["theme"]}}` + "\n"))
	require.NoError(t, err)
	require.True(t, lines.Scan(), "subscribe response")

	waitPrimary := func(want string, timeout time.Duration) {
		t.Helper()
		require.NoError(t, conn.SetReadDeadline(time.Now().Add(timeout)))
		for lines.Scan() {
			var ev struct {
				Event string `json:"event"`
				Data  struct {
					Palette map[string]string `json:"palette"`
				} `json:"data"`
			}
			if json.Unmarshal(lines.Bytes(), &ev) == nil && ev.Event == "theme" && ev.Data.Palette["primary"] == want {
				return
			}
		}
		t.Fatalf("timed out waiting for theme primary %s (err=%v)", want, lines.Err())
	}

	waitPrimary("#111111", time.Second)

	// Delete the watched directory, let watchTheme switch to fallback polling, then recreate it.
	require.NoError(t, os.RemoveAll(dmsDir))
	time.Sleep(100 * time.Millisecond)
	writeTheme("dark", "#222222", baseTime.Add(2*time.Second))
	waitPrimary("#222222", 5*time.Second)

	// Subsequent write must arrive via re-attached fsnotify faster than themePollInterval.
	writeTheme("light", "#333333", baseTime.Add(4*time.Second))
	waitPrimary("#333333", time.Second)
}

func TestEncodePNGFastMatchesStdlib(t *testing.T) {
	verify := func(name string, src image.Image) {
		t.Helper()
		t.Run(name, func(t *testing.T) {
			encoded, err := encodePNGFast(src)
			require.NoError(t, err)
			decoded, err := png.Decode(bytes.NewReader(encoded))
			require.NoError(t, err)
			var stdBuf bytes.Buffer
			require.NoError(t, (&png.Encoder{CompressionLevel: png.BestSpeed}).Encode(&stdBuf, src))
			expected, err := png.Decode(bytes.NewReader(stdBuf.Bytes()))
			require.NoError(t, err)
			eb, db := expected.Bounds(), decoded.Bounds()
			require.Equal(t, eb.Dx(), db.Dx())
			require.Equal(t, eb.Dy(), db.Dy())
			for y := 0; y < eb.Dy(); y++ {
				for x := 0; x < eb.Dx(); x++ {
					er, eg, ebv, ea := expected.At(eb.Min.X+x, eb.Min.Y+y).RGBA()
					dr, dg, dbv, da := decoded.At(db.Min.X+x, db.Min.Y+y).RGBA()
					require.Equal(t, [4]uint32{er, eg, ebv, ea}, [4]uint32{dr, dg, dbv, da})
				}
			}
		})
	}

	nrgba := image.NewNRGBA(image.Rect(0, 0, 19, 13))
	for y := 0; y < 13; y++ {
		for x := 0; x < 19; x++ {
			nrgba.SetNRGBA(x, y, color.NRGBA{
				R: uint8((x * 13) % 256),
				G: uint8((y * 19) % 256),
				B: uint8(((x + y) * 11) % 256),
				A: uint8((x*7 + y*17) % 256),
			})
		}
	}
	verify("nrgba-alpha", nrgba)
	verify("nrgba-subimage", nrgba.SubImage(image.Rect(3, 2, 15, 10)))

	opaqueRGBA := image.NewRGBA(image.Rect(0, 0, 17, 11))
	for y := 0; y < 11; y++ {
		for x := 0; x < 17; x++ {
			opaqueRGBA.SetRGBA(x, y, color.RGBA{
				R: uint8((x * 15) % 256),
				G: uint8((y * 23) % 256),
				B: uint8((x ^ y) * 17),
				A: 255,
			})
		}
	}
	verify("rgba-opaque", opaqueRGBA)

	alphaRGBA := image.NewRGBA(image.Rect(0, 0, 5, 5))
	alphaRGBA.SetRGBA(2, 2, color.RGBA{R: 50, G: 0, B: 0, A: 128})
	verify("rgba-alpha-fallback", alphaRGBA)
}
