package backend

import (
	"context"
	"encoding/json"
	"os"
	"path/filepath"
	"sync"
	"time"

	"github.com/duxlabs-dev/dux-go/ipc"
	"github.com/duxlabs-dev/dux-go/paths"
)

type dmsColorsFile struct {
	Mode   string                       `json:"mode"`
	Colors map[string]map[string]string `json:"colors"`
}

// ThemePayload carries the active DMS color palette and light/dark mode.
type ThemePayload struct {
	Available bool              `json:"available"`
	Mode      string            `json:"mode"`
	Palette   map[string]string `json:"palette"`
}

type themeStore struct {
	mu      sync.RWMutex
	path    string
	lastMod time.Time
	current ThemePayload
}

func findDMSColorsPath() string {
	cacheHome := paths.XDGCacheHome()
	candidates := []string{
		filepath.Join(cacheHome, "dms", "dms-colors.json"),
		filepath.Join(cacheHome, "DankMaterialShell", "dms-colors.json"),
	}
	for _, p := range candidates {
		if _, err := os.Stat(p); err == nil {
			return p
		}
	}
	return candidates[0]
}

func newThemeStore() *themeStore {
	s := &themeStore{
		path:    findDMSColorsPath(),
		current: ThemePayload{Mode: "dark", Palette: map[string]string{}},
	}
	s.reload()
	return s
}

func (s *themeStore) reload() bool {
	info, err := os.Stat(s.path)
	if err != nil {
		return false
	}
	s.mu.RLock()
	unchanged := !s.lastMod.IsZero() && info.ModTime().Equal(s.lastMod)
	s.mu.RUnlock()
	if unchanged {
		return false
	}

	raw, err := os.ReadFile(s.path)
	if err != nil {
		return false
	}
	var parsed dmsColorsFile
	if err := json.Unmarshal(raw, &parsed); err != nil {
		return false
	}
	mode := parsed.Mode
	if mode != "light" {
		mode = "dark"
	}
	palette := parsed.Colors[mode]
	if len(palette) == 0 {
		return false
	}

	s.mu.Lock()
	s.lastMod = info.ModTime()
	s.current = ThemePayload{
		Available: true,
		Mode:      mode,
		Palette:   palette,
	}
	s.mu.Unlock()
	return true
}

func (s *themeStore) get() ThemePayload {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.current
}

func (b *Backend) publishTheme(t ThemePayload) {
	b.bus.Publish("theme", t)
}

func (b *Backend) handleThemeGet(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	b.theme.reload()
	w.Respond(req.ID, b.theme.get())
}

func (b *Backend) watchTheme(ctx context.Context) {
	ticker := time.NewTicker(2 * time.Second)
	defer ticker.Stop()
	for {
		select {
		case <-ctx.Done():
			return
		case <-ticker.C:
			if b.theme.reload() {
				b.publishTheme(b.theme.get())
			}
		}
	}
}
