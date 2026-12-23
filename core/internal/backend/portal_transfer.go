package backend

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"sync"
	"time"

	"github.com/duxlabs-dev/dux-go/ipc"
	"github.com/godbus/dbus/v5"
)

const (
	portalBusName = "org.freedesktop.portal.Documents"
	portalObjPath = dbus.ObjectPath("/org/freedesktop/portal/documents")
	portalIface   = "org.freedesktop.portal.FileTransfer"
)

type portalState struct {
	mu      sync.Mutex
	conn    *dbus.Conn
	lastKey string
	stopTmr *time.Timer
	stopCh  chan struct{}
}

func (p *portalState) stopLocked() {
	if p.stopTmr != nil {
		p.stopTmr.Stop()
		p.stopTmr = nil
	}
	if p.stopCh != nil {
		close(p.stopCh)
		p.stopCh = nil
	}
	if p.conn != nil {
		_ = p.conn.Close()
		p.conn = nil
	}
	p.lastKey = ""
}

func (p *portalState) clearIfCurrent(c *dbus.Conn) {
	p.mu.Lock()
	defer p.mu.Unlock()
	if p.conn == c {
		p.conn = nil
		p.lastKey = ""
		p.stopCh = nil
	}
}

func startPortalTransferSession(absPath string) (*dbus.Conn, string, chan *dbus.Signal, error) {
	// Use a private session bus connection so closing it tears down only this transfer session.
	conn, err := dbus.SessionBusPrivate()
	if err != nil {
		return nil, "", nil, err
	}
	if err := conn.Auth(nil); err != nil {
		_ = conn.Close()
		return nil, "", nil, err
	}
	if err := conn.Hello(); err != nil {
		_ = conn.Close()
		return nil, "", nil, err
	}

	obj := conn.Object(portalBusName, portalObjPath)

	var key string
	opts := map[string]dbus.Variant{
		"writable": dbus.MakeVariant(false),
		"autostop": dbus.MakeVariant(false),
	}
	if err := obj.Call(portalIface+".StartTransfer", 0, opts).Store(&key); err != nil {
		_ = conn.Close()
		return nil, "", nil, err
	}
	if key == "" {
		_ = conn.Close()
		return nil, "", nil, errors.New("portal returned empty transfer key")
	}

	f, err := os.Open(absPath)
	if err != nil {
		_ = conn.Close()
		return nil, "", nil, err
	}
	addErr := obj.Call(portalIface+".AddFiles", 0, key, []dbus.UnixFD{dbus.UnixFD(f.Fd())}, map[string]dbus.Variant{}).Err
	_ = f.Close()
	if addErr != nil {
		_ = conn.Close()
		return nil, "", nil, addErr
	}

	_ = conn.AddMatchSignal(
		dbus.WithMatchSender(portalBusName),
		dbus.WithMatchObjectPath(portalObjPath),
		dbus.WithMatchInterface(portalIface),
		dbus.WithMatchMember("TransferClosed"),
	)
	sigCh := make(chan *dbus.Signal, 4)
	conn.Signal(sigCh)
	return conn, key, sigCh, nil
}

func (b *Backend) handleExportStartPortalTransfer(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	rawPath, _ := req.Params["path"].(string)
	if rawPath == "" {
		w.Respond(req.ID, map[string]any{"key": ""})
		return
	}
	absPath, err := filepath.Abs(rawPath)
	if err != nil {
		w.Respond(req.ID, map[string]any{"key": ""})
		return
	}
	if info, statErr := os.Stat(absPath); statErr != nil || info.IsDir() {
		w.Respond(req.ID, map[string]any{"key": ""})
		return
	}

	b.portal.mu.Lock()
	b.portal.stopLocked()
	b.portal.mu.Unlock()

	conn, key, sigCh, err := startPortalTransferSession(absPath)
	if err != nil {
		w.Respond(req.ID, map[string]any{"key": ""})
		return
	}

	stopCh := make(chan struct{})
	b.portal.mu.Lock()
	b.portal.stopLocked()
	b.portal.conn = conn
	b.portal.lastKey = key
	b.portal.stopCh = stopCh
	b.portal.mu.Unlock()

	// Keep the private D-Bus connection open until TransferClosed, stopLocked, or 60s timeout
	// because xdg-desktop-portal revokes the key when the sender disconnects.
	go func(c *dbus.Conn, transferKey string, stop <-chan struct{}) {
		defer c.RemoveSignal(sigCh)
		timer := time.NewTimer(60 * time.Second)
		defer timer.Stop()
		for {
			select {
			case <-stop:
				return
			case sig, ok := <-sigCh:
				if !ok {
					b.portal.clearIfCurrent(c)
					return
				}
				if len(sig.Body) > 0 {
					if closedKey, _ := sig.Body[0].(string); closedKey == transferKey {
						b.portal.clearIfCurrent(c)
						_ = c.Close()
						return
					}
				}
			case <-timer.C:
				b.portal.clearIfCurrent(c)
				_ = c.Close()
				return
			}
		}
	}(conn, key, stopCh)

	w.Respond(req.ID, map[string]any{"key": key})
}

func (b *Backend) handleExportStopPortalTransfer(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	delayed, _ := req.Params["delayed"].(bool)
	b.portal.mu.Lock()
	if delayed {
		if b.portal.stopTmr != nil {
			b.portal.stopTmr.Stop()
		}
		b.portal.stopTmr = time.AfterFunc(5*time.Second, func() {
			b.portal.mu.Lock()
			defer b.portal.mu.Unlock()
			b.portal.stopLocked()
		})
	} else {
		b.portal.stopLocked()
	}
	b.portal.mu.Unlock()
	w.Respond(req.ID, map[string]any{"ok": true})
}
