package main

import (
	"context"
	"sync/atomic"
	"time"

	"github.com/duxlabs-dev/dux-go/shellapp"
	"github.com/hthienloc/dux-annotate/core/internal/backend"
	"github.com/hthienloc/dux-annotate/core/internal/qtruntimeembed"
	"github.com/hthienloc/dux-annotate/core/internal/shellembed"
)

const (
	appID     = backend.AppID
	envPrefix = "DUX_ANNOTATE"
	desktopID = backend.DesktopID
)

var running atomic.Pointer[backend.Backend]

var shellApp = shellapp.New(shellapp.Config{
	ID:         appID,
	EnvPrefix:  envPrefix,
	QSAppID:    desktopID,
	Version:    Version,
	Embedded:   embeddedShell{},
	QtRuntime:  qtruntimeembed.Extract,
	Boot:       bootBackend,
	ShowMethod: "ui.show",
	OnUIExit:   closeBackend,
})

func bootBackend(ctx context.Context) (shellapp.Backend, error) {
	b, err := backend.Start(ctx, appID, Version)
	if err != nil {
		return nil, err
	}
	running.Store(b)
	return b, nil
}

// dux-go exits via os.Exit when the UI process stops, bypassing deferred Close.
func closeBackend(int, time.Duration, string) {
	if b := running.Load(); b != nil {
		b.Close()
	}
}

type embeddedShell struct{}

func (embeddedShell) Available() bool { return shellembed.Available() }

func (embeddedShell) Extract(baseDir string) (string, error) { return shellembed.Extract(baseDir) }

func (embeddedShell) Prune(baseDir, keep string) { shellembed.Prune(baseDir, keep) }
