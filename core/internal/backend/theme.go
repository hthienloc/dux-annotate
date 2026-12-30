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
	"github.com/fsnotify/fsnotify"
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
	mu       sync.RWMutex
	reloadMu sync.Mutex
	path     string
	lastMod  time.Time
	current  ThemePayload
}

func findDMSColorsPath() string {
	return findDMSFile(paths.XDGCacheHome(), "dms-colors.json")
}

func newThemeStore() *themeStore {
	s := &themeStore{
		current: ThemePayload{Mode: "dark", Palette: map[string]string{}},
	}
	s.reload()
	return s
}

func (s *themeStore) reload() bool {
	s.reloadMu.Lock()
	defer s.reloadMu.Unlock()

	pathChanged := false
	s.mu.RLock()
	curPath := s.path
	s.mu.RUnlock()
	if curPath == "" {
		curPath = findDMSColorsPath()
		if curPath == "" {
			return false
		}
		s.mu.Lock()
		s.path = curPath
		s.mu.Unlock()
		pathChanged = true
	}
	info, err := os.Stat(curPath)
	if err != nil {
		if alt := findDMSColorsPath(); alt != "" && alt != curPath {
			curPath = alt
			s.mu.Lock()
			s.path = curPath
			s.mu.Unlock()
			pathChanged = true
			info, err = os.Stat(curPath)
		}
		if err != nil {
			return false
		}
	}
	s.mu.RLock()
	unchanged := !pathChanged && !s.lastMod.IsZero() && info.ModTime().Equal(s.lastMod)
	s.mu.RUnlock()
	if unchanged {
		return false
	}

	raw, err := os.ReadFile(curPath)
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

func (s *themeStore) filePath() string {
	s.mu.RLock()
	p := s.path
	s.mu.RUnlock()
	return p
}

func (b *Backend) publishTheme(t ThemePayload) {
	b.bus.Publish("theme", t)
}

func (b *Backend) handleThemeGet(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	b.theme.reload()
	w.Respond(req.ID, b.theme.get())
}

func (b *Backend) pollTheme(ctx context.Context) {
	ticker := time.NewTicker(themePollInterval)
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

func (b *Backend) watchTheme(ctx context.Context) {
	watcher, err := fsnotify.NewWatcher()
	if err != nil {
		b.pollTheme(ctx)
		return
	}
	defer func() { _ = watcher.Close() }()

	watchedDir := ""
	ensureWatch := func() bool {
		p := b.theme.filePath()
		if p == "" {
			return false
		}
		dir := filepath.Dir(p)
		if dir == watchedDir {
			if _, err := os.Stat(watchedDir); err == nil {
				return true
			}
			_ = watcher.Remove(watchedDir)
			watchedDir = ""
		}
		if watchedDir != "" {
			_ = watcher.Remove(watchedDir)
		}
		if err := watcher.Add(dir); err != nil {
			watchedDir = ""
			return false
		}
		watchedDir = dir
		return true
	}

	var ticker *time.Ticker
	var fallback <-chan time.Time
	setFallback := func(on bool) {
		if on && ticker == nil {
			ticker = time.NewTicker(themePollInterval)
			fallback = ticker.C
		} else if !on && ticker != nil {
			ticker.Stop()
			ticker = nil
			fallback = nil
		}
	}
	defer setFallback(false)

	if !ensureWatch() {
		setFallback(true)
	}

	for {
		select {
		case <-ctx.Done():
			return
		case ev, ok := <-watcher.Events:
			if !ok {
				return
			}
			if watchedDir != "" && filepath.Clean(ev.Name) == filepath.Clean(watchedDir) && ev.Op&(fsnotify.Remove|fsnotify.Rename) != 0 {
				_ = watcher.Remove(watchedDir)
				watchedDir = ""
				if ensureWatch() {
					setFallback(false)
					if b.theme.reload() {
						b.publishTheme(b.theme.get())
					}
				} else {
					setFallback(true)
				}
				continue
			}
			if filepath.Base(ev.Name) != "dms-colors.json" {
				continue
			}
			if ev.Op&(fsnotify.Write|fsnotify.Create|fsnotify.Rename) == 0 {
				continue
			}
			if b.theme.reload() {
				b.publishTheme(b.theme.get())
			}
			if ensureWatch() {
				setFallback(false)
			} else {
				setFallback(true)
			}
		case _, ok := <-watcher.Errors:
			if !ok {
				return
			}
		case <-fallback:
			if b.theme.reload() {
				b.publishTheme(b.theme.get())
			}
			if ensureWatch() {
				setFallback(false)
			}
		}
	}
}
