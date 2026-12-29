package backend

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/duxlabs-dev/dux-go/ipc"
	"github.com/duxlabs-dev/dux-go/log"
	"github.com/godbus/dbus/v5"
)

const (
	portalBusName = "org.freedesktop.portal.Documents"
	portalObjPath = dbus.ObjectPath("/org/freedesktop/portal/documents")
	portalIface   = "org.freedesktop.portal.FileTransfer"
)

type portalState struct {
	mu         sync.Mutex
	closed     bool
	conn       *dbus.Conn
	activePath string
	tempPath   string
	stopGen    uint64
	stopTmr    *time.Timer
	stopCh     chan struct{}
}

func (p *portalState) clearFilesLocked() {
	p.activePath = ""
	if p.tempPath != "" {
		// Delay removal so async upload targets (Discord/browsers) can still read the PNG after drop/TransferClosed.
		stale := p.tempPath
		p.tempPath = ""
		time.AfterFunc(dndTempCleanupDelay, func() { _ = os.Remove(stale) })
	}
}

func (p *portalState) stopLocked() {
	p.stopGen++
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
	p.clearFilesLocked()
}

func (p *portalState) clearIfCurrent(c *dbus.Conn) {
	p.mu.Lock()
	defer p.mu.Unlock()
	if p.conn == c {
		if p.stopTmr != nil {
			p.stopTmr.Stop()
			p.stopTmr = nil
		}
		p.clearFilesLocked()
		p.conn = nil
		p.stopCh = nil
	}
}

func startPortalTransferSession(parentCtx context.Context, absPath string) (*dbus.Conn, string, chan *dbus.Signal, error) {
	ctx, cancel := context.WithTimeout(parentCtx, portalCallTimeout)
	defer cancel()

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
	if err := obj.CallWithContext(ctx, portalIface+".StartTransfer", 0, opts).Store(&key); err != nil {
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
	addErr := obj.CallWithContext(ctx, portalIface+".AddFiles", 0, key, []dbus.UnixFD{dbus.UnixFD(f.Fd())}, map[string]dbus.Variant{}).Err
	_ = f.Close()
	if addErr != nil {
		_ = conn.Close()
		return nil, "", nil, addErr
	}

	if err := conn.AddMatchSignal(
		dbus.WithMatchSender(portalBusName),
		dbus.WithMatchObjectPath(portalObjPath),
		dbus.WithMatchInterface(portalIface),
		dbus.WithMatchMember("TransferClosed"),
	); err != nil {
		log.Warnf("portal AddMatchSignal failed: %v", err)
	}
	sigCh := make(chan *dbus.Signal, 4)
	conn.Signal(sigCh)
	return conn, key, sigCh, nil
}

func preparePortalTransferFile(absPath string, rawFrame any) (transferPath, tempPNG string, err error) {
	frameOpts, err := parseFrameOptions(rawFrame)
	if err != nil {
		return "", "", err
	}
	if frameOpts == nil && !strings.EqualFold(filepath.Ext(absPath), ".bmp") {
		return absPath, "", nil
	}
	raw, err := os.ReadFile(absPath)
	if err != nil {
		return "", "", err
	}
	pngBytes, writePNG, err := transcodePNGWithFrame(raw, frameOpts)
	if err != nil {
		return "", "", err
	}
	if !writePNG {
		return absPath, "", nil
	}
	tmpPath, err := writeTempFile(TempPrefixDnD+"*.png", pngBytes)
	if err != nil {
		return "", "", err
	}
	return tmpPath, tmpPath, nil
}

func (b *Backend) handleExportStartPortalTransfer(ctx context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	fail := func(tempPNG string) {
		if tempPNG != "" {
			_ = os.Remove(tempPNG)
		}
		w.Respond(req.ID, map[string]any{"key": ""})
	}

	rawPath, _ := req.Params["path"].(string)
	absPath, err := resolveExistingFile(rawPath)
	if err != nil {
		fail("")
		return
	}

	b.portal.mu.Lock()
	if b.portal.closed {
		b.portal.mu.Unlock()
		fail("")
		return
	}
	b.portal.stopLocked()
	// Mark activePath immediately so pin.cleanup cannot remove sourcePath while preparing/starting the session.
	gen := b.portal.stopGen
	sourcePath := absPath
	b.portal.activePath = sourcePath
	b.portal.mu.Unlock()

	clearPending := func() {
		b.portal.mu.Lock()
		if b.portal.stopGen == gen {
			b.portal.activePath = ""
		}
		b.portal.mu.Unlock()
	}

	// Composite frame and/or transcode BMP lazily on drag-out so float stays fast while drop targets receive PNG.
	transferPath, tempPNG, err := preparePortalTransferFile(sourcePath, req.Params["frame"])
	if err != nil {
		log.Warnf("portal transfer prepare failed (%s): %v", sourcePath, err)
		clearPending()
		fail("")
		return
	}
	absPath = transferPath

	if ctx.Err() != nil {
		clearPending()
		fail(tempPNG)
		return
	}

	conn, key, sigCh, err := startPortalTransferSession(ctx, absPath)
	if err != nil {
		clearPending()
		fail(tempPNG)
		return
	}

	stopCh := make(chan struct{})
	b.portal.mu.Lock()
	if b.portal.closed || b.portal.stopGen != gen {
		b.portal.mu.Unlock()
		_ = conn.Close()
		fail(tempPNG)
		return
	}
	b.portal.stopLocked()
	b.portal.conn = conn
	b.portal.activePath = sourcePath
	b.portal.tempPath = tempPNG
	b.portal.stopCh = stopCh
	b.wg.Add(1)
	b.portal.mu.Unlock()

	// Keep the private D-Bus connection open until TransferClosed, stopLocked, or 60s timeout
	// because xdg-desktop-portal revokes the key when the sender disconnects.
	go func(c *dbus.Conn, transferKey string, stop <-chan struct{}) {
		defer b.wg.Done()
		defer c.RemoveSignal(sigCh)
		timer := time.NewTimer(portalTransferTTL)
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

	w.Respond(req.ID, map[string]any{"key": key, "path": absPath})
}

func (b *Backend) handleExportStopPortalTransfer(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	delayed, _ := req.Params["delayed"].(bool)
	b.portal.mu.Lock()
	if b.portal.closed {
		b.portal.mu.Unlock()
		w.Respond(req.ID, map[string]any{"ok": true})
		return
	}
	if delayed {
		if b.portal.stopTmr != nil {
			b.portal.stopTmr.Stop()
		}
		b.portal.stopGen++
		gen := b.portal.stopGen
		b.portal.stopTmr = time.AfterFunc(portalDelayedStopDelay, func() {
			b.portal.mu.Lock()
			defer b.portal.mu.Unlock()
			if b.portal.stopGen != gen {
				return
			}
			b.portal.stopLocked()
		})
	} else {
		b.portal.stopLocked()
	}
	b.portal.mu.Unlock()
	w.Respond(req.ID, map[string]any{"ok": true})
}
