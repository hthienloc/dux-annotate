package backend

import (
	"context"
	"os"
	"path/filepath"

	"github.com/duxlabs-dev/dux-go/files"
	"github.com/duxlabs-dev/dux-go/ipc"
)

func (b *Backend) filesService() (*files.Service, func()) {
	b.filesMu.RLock()
	if b.filesClosed {
		b.filesMu.RUnlock()
		return nil, nil
	}
	if b.files != nil {
		return b.files, b.filesMu.RUnlock
	}
	b.filesMu.RUnlock()

	b.filesMu.Lock()
	if b.filesClosed {
		b.filesMu.Unlock()
		return nil, nil
	}
	if b.files == nil {
		b.files = files.NewService(b.bus, b.cacheDir, nil)
	}
	svc := b.files
	b.filesMu.Unlock()

	// Re-acquire RLock so closeFiles waits for this Handle call before closing svc.
	b.filesMu.RLock()
	if b.filesClosed || b.files != svc {
		b.filesMu.RUnlock()
		return nil, nil
	}
	return svc, b.filesMu.RUnlock
}

func (b *Backend) closeFiles() {
	b.filesMu.Lock()
	b.filesClosed = true
	f := b.files
	b.files = nil
	b.filesMu.Unlock()
	if f != nil {
		f.Close()
	}
}

func (b *Backend) handleFilesInfo(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	home, _ := os.UserHomeDir()
	userDirs := []map[string]any{
		{"key": "home", "name": filepath.Base(home), "path": home, "iconName": "user-home"},
		{"key": "pictures", "name": "Pictures", "path": filepath.Join(home, "Pictures"), "iconName": "folder-pictures"},
		{"key": "download", "name": "Downloads", "path": filepath.Join(home, "Downloads"), "iconName": "folder-download"},
		{"key": "documents", "name": "Documents", "path": filepath.Join(home, "Documents"), "iconName": "folder-documents"},
		{"key": "videos", "name": "Videos", "path": filepath.Join(home, "Videos"), "iconName": "folder-videos"},
	}
	w.Respond(req.ID, map[string]any{
		"home":     home,
		"tempDir":  TempDir(),
		"userDirs": userDirs,
	})
}

func (b *Backend) handleFilesDelegate(ctx context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	svc, release := b.filesService()
	if svc == nil {
		w.RespondError(req.ID, "backend closing")
		return
	}
	defer release()
	// Accept legacy "showHidden" alias expected by existing UI callers.
	if req.Params != nil {
		if _, has := req.Params["includeHidden"]; !has {
			if showHidden, ok := req.Params["showHidden"]; ok {
				req.Params["includeHidden"] = showHidden
			}
		}
	}
	svc.Handle(ctx, w, req)
}
