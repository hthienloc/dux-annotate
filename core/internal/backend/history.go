package backend

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"sync"
	"time"

	"github.com/duxlabs-dev/dux-go/ipc"
	"github.com/duxlabs-dev/dux-go/log"
	"github.com/duxlabs-dev/dux-go/paths"
)

const maxHistoryItems = 100

// HistoryItem represents a recently opened or exported image entry.
type HistoryItem struct {
	ID        string `json:"id"`
	Kind      string `json:"kind"`
	Path      string `json:"path"`
	ThumbPath string `json:"thumbPath,omitempty"`
	Width     int    `json:"width,omitempty"`
	Height    int    `json:"height,omitempty"`
	CreatedAt int64  `json:"createdAt"`
}

type historyStore struct {
	mu    sync.RWMutex
	path  string
	seq   uint64
	items []HistoryItem
}

func newHistoryStore() *historyStore {
	dataDir, err := paths.New(AppID).DataDir()
	if err != nil {
		dataDir = filepath.Join(os.TempDir(), AppID)
	}
	s := &historyStore{
		path: filepath.Join(dataDir, "history.json"),
	}
	s.load()
	return s
}

func (s *historyStore) saveLocked(items []HistoryItem) error {
	return writeJSONFile(s.path, items)
}

func isMissingTempEntry(it HistoryItem, tmpDir string) bool {
	if filepath.Dir(filepath.Clean(it.Path)) != tmpDir {
		return false
	}
	info, err := os.Stat(it.Path)
	return err != nil || !info.Mode().IsRegular()
}

func pruneMissingTempItems(items []HistoryItem) ([]HistoryItem, bool) {
	tmpDir := filepath.Clean(os.TempDir())
	before := len(items)
	filtered := slices.DeleteFunc(slices.Clone(items), func(it HistoryItem) bool {
		return isMissingTempEntry(it, tmpDir)
	})
	if len(filtered) == before {
		return items, false
	}
	if filtered == nil {
		filtered = []HistoryItem{}
	}
	return filtered, true
}

func (s *historyStore) load() {
	raw, err := os.ReadFile(s.path)
	if err != nil {
		return
	}
	var items []HistoryItem
	if err := json.Unmarshal(raw, &items); err != nil {
		log.Warnf("failed to parse %s: %v", s.path, err)
		return
	}
	pruned, changed := pruneMissingTempItems(items)
	s.items = pruned
	if changed {
		if err := s.saveLocked(pruned); err != nil {
			log.Warnf("failed to persist pruned history %s: %v", s.path, err)
		}
	}
}

func (s *historyStore) pruneMissingTemp() ([]HistoryItem, bool) {
	tmpDir := filepath.Clean(os.TempDir())
	s.mu.RLock()
	hasMissing := false
	for _, it := range s.items {
		if isMissingTempEntry(it, tmpDir) {
			hasMissing = true
			break
		}
	}
	if !hasMissing {
		out := cloneHistory(s.items)
		s.mu.RUnlock()
		return out, false
	}
	s.mu.RUnlock()

	s.mu.Lock()
	defer s.mu.Unlock()
	pruned, changed := pruneMissingTempItems(s.items)
	if !changed {
		return cloneHistory(s.items), false
	}
	s.items = pruned
	if err := s.saveLocked(pruned); err != nil {
		log.Warnf("failed to persist pruned history %s: %v", s.path, err)
	}
	return cloneHistory(s.items), true
}

func cloneHistory(items []HistoryItem) []HistoryItem {
	if len(items) == 0 {
		return []HistoryItem{}
	}
	return slices.Clone(items)
}

func (s *historyStore) list() []HistoryItem {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return cloneHistory(s.items)
}

func (s *historyStore) add(item HistoryItem) ([]HistoryItem, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if item.ID == "" {
		s.seq++
		item.ID = fmt.Sprintf("%d-%d", time.Now().UnixNano(), s.seq)
	}
	if item.CreatedAt == 0 {
		item.CreatedAt = time.Now().UnixMilli()
	}
	if item.Kind == "" {
		item.Kind = "image"
	}
	cleanPath := filepath.Clean(item.Path)
	next := make([]HistoryItem, 0, min(len(s.items)+1, maxHistoryItems))
	next = append(next, item)
	for _, it := range s.items {
		if filepath.Clean(it.Path) != cleanPath {
			next = append(next, it)
		}
	}
	if len(next) > maxHistoryItems {
		next = next[:maxHistoryItems]
	}
	if err := s.saveLocked(next); err != nil {
		return nil, err
	}
	s.items = next
	return cloneHistory(s.items), nil
}

func (s *historyStore) remove(id string) ([]HistoryItem, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	filtered := slices.DeleteFunc(slices.Clone(s.items), func(it HistoryItem) bool {
		return it.ID == id
	})
	if len(filtered) == len(s.items) {
		return cloneHistory(s.items), nil
	}
	if filtered == nil {
		filtered = []HistoryItem{}
	}
	if err := s.saveLocked(filtered); err != nil {
		return nil, err
	}
	s.items = filtered
	return cloneHistory(s.items), nil
}

func (s *historyStore) clear() ([]HistoryItem, error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if len(s.items) == 0 {
		return []HistoryItem{}, nil
	}
	if err := s.saveLocked([]HistoryItem{}); err != nil {
		return nil, err
	}
	s.items = nil
	return []HistoryItem{}, nil
}

func (b *Backend) publishHistory(items []HistoryItem) {
	b.bus.Publish("history", map[string]any{"items": items})
}

func (b *Backend) handleHistoryList(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	items, changed := b.history.pruneMissingTemp()
	if changed {
		b.publishHistory(items)
	}
	w.Respond(req.ID, map[string]any{"items": items})
}

func (b *Backend) handleHistoryDelete(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	id, _ := req.Params["id"].(string)
	if id == "" {
		w.RespondError(req.ID, "id is required")
		return
	}
	items, err := b.history.remove(id)
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}
	b.publishHistory(items)
	w.Respond(req.ID, map[string]any{"items": items})
}

func (b *Backend) handleHistoryClear(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	items, err := b.history.clear()
	if err != nil {
		w.RespondError(req.ID, err.Error())
		return
	}
	b.publishHistory(items)
	w.Respond(req.ID, map[string]any{"items": items})
}
