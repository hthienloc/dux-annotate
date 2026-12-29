package backend

import (
	"context"
	"os"
	"path/filepath"
	"slices"
	"strings"
	"sync"
	"syscall"

	"github.com/duxlabs-dev/dux-go/files"
	"github.com/duxlabs-dev/dux-go/ipc"
	"github.com/duxlabs-dev/dux-go/wlclipboard"
)

// APIVersion is the IPC protocol version advertised by the backend.
const APIVersion = 1

// Backend hosts the dux-annotate IPC server, state stores, and background watchers.
type Backend struct {
	version     string
	bus         *ipc.EventBus
	server      *ipc.Server
	done        chan error
	cancel      context.CancelFunc
	wg          sync.WaitGroup
	editor      editorState
	portal      portalState
	cacheDir    string
	filesMu     sync.RWMutex
	filesClosed bool
	files       *files.Service
	config      *configStore
	history     *historyStore
	theme       *themeStore
	clipMu      sync.Mutex
	clipOwner   *wlclipboard.Owner
}

// Start initializes stores, starts the IPC server and theme watcher, and returns a running Backend.
func Start(ctx context.Context, appID, version string) (*Backend, error) {
	watchCtx, cancel := context.WithCancel(ctx)
	cacheBase, err := os.UserCacheDir()
	if err != nil || cacheBase == "" {
		cacheBase = os.TempDir()
	}
	bus := ipc.NewEventBus()
	b := &Backend{
		version:  version,
		bus:      bus,
		done:     make(chan error, 1),
		cancel:   cancel,
		cacheDir: filepath.Join(cacheBase, "dux-annotate"),
		config:   newConfigStore(),
		history:  newHistoryStore(),
		theme:    newThemeStore(),
	}
	b.server = ipc.NewServer(ipc.Config{
		AppName:                appID,
		APIVersion:             APIVersion,
		Capabilities:           []string{"subscribe", "ui", "editor", "export", "tools", "config", "history", "theme", "pin", "files"},
		DefaultSubscribeTopics: []string{"ui", "editor", "config", "theme"},
		Bus:                    b.bus,
		OnSubscribe:            b.replayState,
	}, b.routes().ServeIPC)

	if err := b.server.Listen(); err != nil {
		cancel()
		b.closeFiles()
		return nil, err
	}
	b.wg.Add(1)
	go func() {
		defer b.wg.Done()
		b.watchTheme(watchCtx)
	}()
	go func() { b.done <- b.server.Serve(ctx) }()
	return b, nil
}

// SocketPath returns the Unix domain socket path the IPC server is listening on.
func (b *Backend) SocketPath() string { return b.server.SocketPath() }

// Done returns a channel that receives the IPC server's exit error when serving stops.
func (b *Backend) Done() <-chan error { return b.done }

// Close stops background watchers and closes the IPC server.
func (b *Backend) Close() {
	if b.cancel != nil {
		b.cancel()
	}
	b.portal.mu.Lock()
	b.portal.closed = true
	b.portal.stopLocked()
	b.portal.mu.Unlock()
	b.clipMu.Lock()
	if b.clipOwner != nil {
		b.clipOwner.Close()
		b.clipOwner = nil
	}
	b.clipMu.Unlock()
	b.server.Close()
	b.closeFiles()
	b.wg.Wait()
}

func (b *Backend) setClipboard(offers []wlclipboard.Offer) error {
	b.clipMu.Lock()
	defer b.clipMu.Unlock()
	if b.clipOwner == nil {
		o, err := wlclipboard.NewOwner()
		if err != nil {
			return err
		}
		b.clipOwner = o
	}
	if err := b.clipOwner.Set(offers); err != nil {
		b.clipOwner.Close()
		b.clipOwner = nil
		return err
	}
	return nil
}

func (b *Backend) replayState(topics []string, _ *ipc.Subscriber) {
	if slices.Contains(topics, "editor") {
		b.publishEditor(b.editor.get())
	}
	if slices.Contains(topics, "config") {
		b.publishConfig(b.config.get())
	}
	if slices.Contains(topics, "history") {
		b.publishHistory(b.history.list())
	}
	if slices.Contains(topics, "theme") {
		b.publishTheme(b.theme.get())
	}
}

func (b *Backend) routes() *ipc.Mux {
	mux := ipc.NewMux()
	mux.Handle("version", b.handleVersion)
	mux.Handle("ui.show", b.handleShow)
	mux.Handle("ui.hide", b.handleHide)
	mux.Handle("ui.toggle", b.handleToggle)
	mux.Handle("ui.quit", b.handleQuit)

	mux.Handle("pin.open", b.handlePinOpen)
	mux.Handle("pin.openClipboard", b.handlePinOpenClipboard)
	mux.Handle("pin.cleanup", b.handlePinCleanup)
	mux.Handle("pin.insets", b.handlePinGetInsets)

	mux.Handle("editor.open", b.handleEditorOpen)
	mux.Handle("editor.openClipboard", b.handleEditorOpenClipboard)
	mux.Handle("editor.get", b.handleEditorGet)
	mux.Handle("editor.samplePixel", b.handleEditorSamplePixel)

	mux.Handle("export.copy", b.handleExportCopy)
	mux.Handle("export.copyText", b.handleExportCopyText)
	mux.Handle("export.save", b.handleExportSave)
	mux.Handle("export.composite", b.handleExportComposite)
	mux.Handle("export.startPortalTransfer", b.handleExportStartPortalTransfer)
	mux.Handle("export.stopPortalTransfer", b.handleExportStopPortalTransfer)

	mux.Handle("tools.ocr", b.handleToolsOCR)
	mux.Handle("tools.qr", b.handleToolsQR)

	mux.Handle("config.get", b.handleConfigGet)
	mux.Handle("config.set", b.handleConfigSet)

	mux.Handle("history.list", b.handleHistoryList)
	mux.Handle("history.delete", b.handleHistoryDelete)
	mux.Handle("history.clear", b.handleHistoryClear)

	mux.Handle("files.info", b.handleFilesInfo)
	mux.Handle("files.list", b.handleFilesDelegate)
	mux.Handle("files.stat", b.handleFilesDelegate)
	mux.Handle("files.watch", b.handleFilesDelegate)
	mux.Handle("files.unwatch", b.handleFilesDelegate)
	mux.Handle("files.thumbnail", b.handleFilesDelegate)
	mux.Handle("files.icon", b.handleFilesDelegate)
	mux.Handle("files.count", b.handleFilesDelegate)
	mux.Handle("files.userDirs", b.handleFilesDelegate)
	mux.Handle("files.mounts", b.handleFilesDelegate)
	mux.Handle("files.mkdir", b.handleFilesDelegate)

	mux.Handle("theme.get", b.handleThemeGet)
	return mux
}

func (b *Backend) handleVersion(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	w.Respond(req.ID, map[string]any{"version": b.version, "apiVersion": APIVersion})
}

func (b *Backend) handleShow(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	b.bus.Publish("ui", map[string]any{"action": "show"})
	w.Respond(req.ID, map[string]any{"ok": true})
}

func (b *Backend) handleHide(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	b.bus.Publish("ui", map[string]any{"action": "hide"})
	w.Respond(req.ID, map[string]any{"ok": true})
}

func (b *Backend) handleToggle(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	b.bus.Publish("ui", map[string]any{"action": "toggle"})
	w.Respond(req.ID, map[string]any{"ok": true})
}

func resolveExistingFile(rawPath string) (string, error) {
	if rawPath == "" {
		return "", os.ErrInvalid
	}
	absPath, err := filepath.Abs(rawPath)
	if err != nil {
		return "", err
	}
	info, err := os.Stat(absPath)
	if err != nil || info.IsDir() {
		return "", os.ErrNotExist
	}
	return absPath, nil
}

func findDMSFile(baseDir, filename string) string {
	p := filepath.Join(baseDir, "dms", filename)
	if _, err := os.Stat(p); err == nil {
		return p
	}
	return ""
}

func (b *Backend) handlePinOpen(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	rawPath, _ := req.Params["path"].(string)
	if rawPath == "" {
		w.RespondError(req.ID, "path is required")
		return
	}
	absPath, err := resolveExistingFile(rawPath)
	if err != nil {
		w.RespondError(req.ID, "image file not found: "+rawPath)
		return
	}
	restoreEditor, _ := req.Params["restoreEditor"].(bool)
	payload := map[string]any{"action": "open", "path": absPath, "restoreEditor": restoreEditor}
	if frame, ok := req.Params["frame"]; ok && frame != nil {
		payload["frame"] = frame
	}
	b.bus.Publish("pin", payload)
	w.Respond(req.ID, map[string]any{"ok": true, "path": absPath})
}

func (b *Backend) handlePinOpenClipboard(ctx context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	data, ext := readClipboardImage(ctx)
	if len(data) == 0 {
		w.RespondError(req.ID, "no image found in clipboard")
		return
	}
	tmpPath, err := writeTempFile("dux-annotate-pin-*"+ext, data)
	if err != nil {
		w.RespondError(req.ID, "write clipboard image: "+err.Error())
		return
	}
	b.bus.Publish("pin", map[string]any{"action": "open", "path": tmpPath})
	w.Respond(req.ID, map[string]any{"ok": true, "path": tmpPath})
}

func isManagedPinTempFile(path string) bool {
	if path == "" {
		return false
	}
	clean := filepath.Clean(path)
	if filepath.Dir(clean) != filepath.Clean(os.TempDir()) {
		return false
	}
	return strings.HasPrefix(filepath.Base(clean), "dux-annotate-pin-")
}

func (b *Backend) handlePinCleanup(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	rawPath, _ := req.Params["path"].(string)
	clean := filepath.Clean(rawPath)
	if !isManagedPinTempFile(clean) {
		w.Respond(req.ID, map[string]any{"ok": true, "removed": false})
		return
	}
	b.portal.mu.Lock()
	inUse := b.portal.activePath == clean || b.portal.tempPath == clean
	b.portal.mu.Unlock()
	if inUse {
		w.Respond(req.ID, map[string]any{"ok": true, "removed": false})
		return
	}
	info, err := os.Lstat(clean)
	if err != nil || !info.Mode().IsRegular() {
		w.Respond(req.ID, map[string]any{"ok": true, "removed": false})
		return
	}
	removed := os.Remove(clean) == nil
	w.Respond(req.ID, map[string]any{"ok": true, "removed": removed})
}

func (b *Backend) handleQuit(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	w.Respond(req.ID, map[string]any{"ok": true})
	_ = syscall.Kill(os.Getpid(), syscall.SIGTERM)
}
