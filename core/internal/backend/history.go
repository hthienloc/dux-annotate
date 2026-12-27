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
	mu       sync.RWMutex
	writeMu  sync.Mutex
	path     string
	seq      uint64
	items    []HistoryItem
	dirtySeq uint64
	savedSeq uint64
	closed   bool
	saveCh   chan struct{}
	stopCh   chan struct{}
	stopOnce sync.Once
	wg       sync.WaitGroup
}

func newHistoryStore() *historyStore {
	dataDir, err := paths.New("dux-annotate").DataDir()
	if err != nil {
		dataDir = filepath.Join(os.TempDir(), "dux-annotate")
	}
	s := &historyStore{
		path:   filepath.Join(dataDir, "history.json"),
		saveCh: make(chan struct{}, 1),
		stopCh: make(chan struct{}),
	}
	s.load()
	s.wg.Add(1)
	go s.saveLoop()
	return s
}

func (s *historyStore) saveLoop() {
	defer s.wg.Done()
	for {
		select {
		case <-s.saveCh:
			s.flushDirty()
		case <-s.stopCh:
			s.flushDirty()
			return
		}
	}
}

func (s *historyStore) writeSnapshot(snap []HistoryItem, seq uint64) {
	s.writeMu.Lock()
	defer s.writeMu.Unlock()

	s.mu.RLock()
	alreadySaved := seq <= s.savedSeq
	s.mu.RUnlock()
	if alreadySaved {
		return
	}
	if err := writeJSONFile(s.path, snap); err != nil {
		log.Warnf("failed to persist %s: %v", s.path, err)
		return
	}
	s.mu.Lock()
	if seq > s.savedSeq {
		s.savedSeq = seq
	}
	s.mu.Unlock()
}

func (s *historyStore) flushDirty() {
	s.mu.RLock()
	if s.dirtySeq <= s.savedSeq {
		s.mu.RUnlock()
		return
	}
	seq := s.dirtySeq
	snap := cloneHistory(s.items)
	s.mu.RUnlock()
	s.writeSnapshot(snap, seq)
}

func (s *historyStore) markDirtyLocked() (snap []HistoryItem, seq uint64, syncWrite bool) {
	s.dirtySeq++
	if s.closed {
		return cloneHistory(s.items), s.dirtySeq, true
	}
	select {
	case s.saveCh <- struct{}{}:
	default:
	}
	return nil, s.dirtySeq, false
}

func (s *historyStore) close() {
	s.mu.Lock()
	s.closed = true
	s.mu.Unlock()
	s.stopOnce.Do(func() {
		close(s.stopCh)
	})
	s.wg.Wait()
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

func (s *historyStore) add(item HistoryItem) []HistoryItem {
	s.mu.Lock()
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
	s.items = next
	res := cloneHistory(s.items)
	snap, seq, syncWrite := s.markDirtyLocked()
	s.mu.Unlock()
	if syncWrite {
		s.writeSnapshot(snap, seq)
	}
	return res
}

func (s *historyStore) remove(id string) []HistoryItem {
	s.mu.Lock()
	filtered := slices.DeleteFunc(slices.Clone(s.items), func(it HistoryItem) bool {
		return it.ID == id
	})
	if len(filtered) == len(s.items) {
		res := cloneHistory(s.items)
		s.mu.Unlock()
		return res
	}
	if filtered == nil {
		filtered = []HistoryItem{}
	}
	s.items = filtered
	res := cloneHistory(s.items)
	snap, seq, syncWrite := s.markDirtyLocked()
	s.mu.Unlock()
	if syncWrite {
		s.writeSnapshot(snap, seq)
	}
	return res
}

func (s *historyStore) clear() []HistoryItem {
	s.mu.Lock()
	if len(s.items) == 0 {
		s.mu.Unlock()
		return []HistoryItem{}
	}
	s.items = nil
	snap, seq, syncWrite := s.markDirtyLocked()
	s.mu.Unlock()
	if syncWrite {
		s.writeSnapshot(snap, seq)
	}
	return []HistoryItem{}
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
	items := b.history.remove(id)
	b.publishHistory(items)
	w.Respond(req.ID, map[string]any{"items": items})
}

func (b *Backend) handleHistoryClear(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	items := b.history.clear()
	b.publishHistory(items)
	w.Respond(req.ID, map[string]any{"items": items})
}
