package backend

import (
	"context"
	"os"
	"sync"
	"testing"

	"github.com/duxlabs-dev/dux-go/ipc"
	"github.com/stretchr/testify/assert"
	"github.com/stretchr/testify/require"
)

func TestDMSPreferredServices(t *testing.T) {
	tmp := t.TempDir()
	t.Setenv("XDG_RUNTIME_DIR", tmp)

	// Without a running DMS server, dmsCall fails cleanly so callers fall back.
	assert.Error(t, dmsCopyText("hello"))

	var mu sync.Mutex
	var calls []string
	var gotFileBytes []byte

	mux := ipc.NewMux()
	mux.Handle("clipboard.copyFileContents", func(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
		fp, _ := req.Params["filePath"].(string)
		mime, _ := req.Params["mimeType"].(string)
		data, err := os.ReadFile(fp)
		if err != nil {
			w.RespondError(req.ID, err.Error())
			return
		}
		mu.Lock()
		calls = append(calls, req.Method+":"+mime)
		gotFileBytes = data
		mu.Unlock()
		w.Respond(req.ID, map[string]any{"success": true})
	})
	mux.Handle("clipboard.copy", func(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
		text, _ := req.Params["text"].(string)
		mu.Lock()
		calls = append(calls, req.Method+":"+text)
		mu.Unlock()
		w.Respond(req.ID, map[string]any{"success": true})
	})
	mux.Handle("notify.send", func(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
		summary, _ := req.Params["summary"].(string)
		mu.Lock()
		calls = append(calls, req.Method+":"+summary)
		mu.Unlock()
		w.Respond(req.ID, map[string]any{"id": 1})
	})

	srv := ipc.NewServer(ipc.Config{AppName: "dms", APIVersion: 1}, mux.ServeIPC)
	require.NoError(t, srv.Listen())
	ctx, cancel := context.WithCancel(context.Background())
	defer cancel()
	go func() { _ = srv.Serve(ctx) }()
	defer srv.Close()

	samplePNG := makeTestPNG(t, 4, 4)
	require.NoError(t, dmsCopyImage(samplePNG))
	require.NoError(t, dmsCopyText("copied text"))

	mu.Lock()
	defer mu.Unlock()
	assert.Equal(t, samplePNG, gotFileBytes)
	assert.Equal(t, []string{
		"clipboard.copyFileContents:image/png",
		"clipboard.copy:copied text",
	}, calls)
}
