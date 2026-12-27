package backend

import (
	"context"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"slices"
	"strings"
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
	dataDir, err := paths.New("dux-annotate").DataDir()
	if err != nil {
		dataDir = filepath.Join(os.TempDir(), "dux-annotate")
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
	tmpDir := filepath.Clean(os.TempDir())
	s.items = slices.DeleteFunc(items, func(it HistoryItem) bool {
		if filepath.Dir(filepath.Clean(it.Path)) != tmpDir {
			return false
		}
		base := filepath.Base(it.Path)
		if !strings.HasPrefix(base, "dux-annotate-clipboard-") && !strings.HasPrefix(base, "dux-annotate-stdin-") {
			return false
		}
		_, err := os.Stat(it.Path)
		return err != nil
	})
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
	w.Respond(req.ID, map[string]any{"items": b.history.list()})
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
