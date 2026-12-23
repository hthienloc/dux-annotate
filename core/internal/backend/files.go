package backend

import (
	"context"
	"os"
	"path/filepath"

	"github.com/duxlabs-dev/dux-go/ipc"
)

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
		"userDirs": userDirs,
	})
}

func (b *Backend) handleFilesDelegate(ctx context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	// Accept legacy "showHidden" alias expected by existing UI callers.
	if req.Params != nil {
		if _, has := req.Params["includeHidden"]; !has {
			if showHidden, ok := req.Params["showHidden"]; ok {
				req.Params["includeHidden"] = showHidden
			}
		}
	}
	b.files.Handle(ctx, w, req)
}
