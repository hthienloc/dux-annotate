package backend

import (
	"context"
	"encoding/json"
	"fmt"
	"maps"
	"os"
	"path/filepath"
	"strings"
	"sync"

	"github.com/duxlabs-dev/dux-go/atomicfile"
	"github.com/duxlabs-dev/dux-go/ipc"
	"github.com/duxlabs-dev/dux-go/log"
	"github.com/duxlabs-dev/dux-go/paths"
)

// Config holds persisted backend settings and UI-owned preferences.
type Config struct {
	SaveDir          string `json:"saveDir"`
	DefaultFormat    string `json:"defaultFormat"`
	JpegQuality      int    `json:"jpegQuality"`
	WebpQuality      int    `json:"webpQuality"`
	CloseOnSave      bool   `json:"closeOnSave"`
	CloseOnCopy      bool   `json:"closeOnCopy"`
	OcrLang          string `json:"ocrLang"`
	FilenameTemplate string `json:"filenameTemplate"`
	StripExif        bool   `json:"stripExif"`
	// Prefs holds UI preferences (editor, pin, appearance, ...) keyed by name;
	// the UI owns the schema, the backend only persists and publishes it.
	Prefs map[string]any `json:"prefs"`
}

func defaultSaveDir() string {
	home, err := os.UserHomeDir()
	if err != nil || home == "" {
		return os.TempDir()
	}
	return filepath.Join(home, "Pictures", "Screenshots")
}

// normalizeSaveDir trims whitespace and expands a leading "~" or "~/".
func normalizeSaveDir(raw string) string {
	dir := strings.TrimSpace(raw)
	if dir == "" {
		return ""
	}
	if dir == "~" || strings.HasPrefix(dir, "~/") {
		if home, err := os.UserHomeDir(); err == nil && home != "" {
			if dir == "~" {
				return home
			}
			return filepath.Join(home, dir[2:])
		}
	}
	return dir
}

func defaultConfig() Config {
	return Config{
		SaveDir:          "",
		DefaultFormat:    defaultFormat,
		JpegQuality:      defaultJPEGQuality,
		WebpQuality:      defaultWebPQuality,
		CloseOnSave:      true,
		CloseOnCopy:      true,
		OcrLang:          defaultOCRLang,
		FilenameTemplate: defaultFilenameTemplate,
		StripExif:        false,
		Prefs:            map[string]any{},
	}
}

type configStore struct {
	mu   sync.RWMutex
	path string
	data Config
}

func newConfigStore() *configStore {
	cfgDir, err := paths.New(AppID).ConfigDir()
	if err != nil {
		cfgDir = filepath.Join(os.TempDir(), AppID)
	}
	s := &configStore{
		path: filepath.Join(cfgDir, "config.json"),
		data: defaultConfig(),
	}
	s.load()
	return s
}

func (s *configStore) load() {
	raw, err := os.ReadFile(s.path)
	if err != nil {
		return
	}
	cfg := defaultConfig()
	if err := json.Unmarshal(raw, &cfg); err != nil {
		bakPath := s.path + ".bak"
		if bakErr := os.WriteFile(bakPath, raw, 0o644); bakErr != nil {
			log.Warnf("config backup failed (%s): %v", bakPath, bakErr)
		}
		log.Warnf("config parse failed (%s, backed up to %s): %v", s.path, bakPath, err)
		return
	}
	cfg.SaveDir = normalizeSaveDir(cfg.SaveDir)
	cfg.DefaultFormat = normalizeFormat(cfg.DefaultFormat)
	if !isSupportedFormat(cfg.DefaultFormat) {
		cfg.DefaultFormat = defaultFormat
	}
	if cfg.JpegQuality < minImageQuality || cfg.JpegQuality > maxImageQuality {
		cfg.JpegQuality = defaultJPEGQuality
	}
	if cfg.WebpQuality < minImageQuality || cfg.WebpQuality > maxImageQuality {
		cfg.WebpQuality = defaultWebPQuality
	}
	if cfg.Prefs == nil {
		cfg.Prefs = map[string]any{}
	}
	s.data = cfg
}

func (s *configStore) get() Config {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.data
}

func (s *configStore) update(patch map[string]any) (Config, error) {
	s.mu.Lock()
	defer s.mu.Unlock()

	curBytes, err := json.Marshal(s.data)
	if err != nil {
		return s.data, err
	}
	var merged map[string]any
	if err := json.Unmarshal(curBytes, &merged); err != nil {
		return s.data, err
	}
	for k, v := range patch {
		if k == "prefs" {
			if incoming, ok := v.(map[string]any); ok {
				v = mergePrefs(merged["prefs"], incoming)
			}
		}
		merged[k] = v
	}
	nextBytes, err := json.Marshal(merged)
	if err != nil {
		return s.data, err
	}
	next := defaultConfig()
	if err := json.Unmarshal(nextBytes, &next); err != nil {
		return s.data, err
	}
	if next.JpegQuality < minImageQuality || next.JpegQuality > maxImageQuality {
		return s.data, fmt.Errorf("jpegQuality must be between %d and %d", minImageQuality, maxImageQuality)
	}
	if next.WebpQuality < minImageQuality || next.WebpQuality > maxImageQuality {
		return s.data, fmt.Errorf("webpQuality must be between %d and %d", minImageQuality, maxImageQuality)
	}
	next.SaveDir = normalizeSaveDir(next.SaveDir)
	next.DefaultFormat = normalizeFormat(next.DefaultFormat)
	if !isSupportedFormat(next.DefaultFormat) {
		return s.data, fmt.Errorf("unsupported defaultFormat: %s", next.DefaultFormat)
	}
	if next.Prefs == nil {
		next.Prefs = map[string]any{}
	}
	if err := writeJSONFile(s.path, next); err != nil {
		return s.data, err
	}
	s.data = next
	return s.data, nil
}

// normalizeFormat lowercases an image format string, strips any leading dot, and maps "jpeg" to "jpg".
func normalizeFormat(format string) string {
	format = strings.ToLower(strings.TrimPrefix(format, "."))
	if format == "jpeg" {
		return "jpg"
	}
	return format
}

// mergePrefs overlays incoming keys onto the stored prefs map; a nil value deletes the key.
func mergePrefs(current any, incoming map[string]any) map[string]any {
	out := map[string]any{}
	if cur, ok := current.(map[string]any); ok {
		maps.Copy(out, cur)
	}
	for k, v := range incoming {
		if v == nil {
			delete(out, k)
			continue
		}
		out[k] = v
	}
	return out
}

// writeJSONFile marshals v as indented JSON and writes it atomically via dux-go/atomicfile.
func writeJSONFile(path string, v any) error {
	raw, err := json.MarshalIndent(v, "", "  ")
	if err != nil {
		return err
	}
	return atomicfile.WriteFileMkdir(path, raw, 0o644, 0o755)
}

func (b *Backend) publishConfig(cfg Config) {
	b.bus.Publish("config", cfg)
}

func (b *Backend) handleConfigGet(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	w.Respond(req.ID, b.config.get())
}

func (b *Backend) handleConfigSet(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	cfg, err := b.config.update(req.Params)
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}
	b.publishConfig(cfg)
	w.Respond(req.ID, cfg)
}
