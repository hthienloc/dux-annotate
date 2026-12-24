package backend

import (
	"context"
	"encoding/json"
	"math"
	"os"
	"path/filepath"

	"github.com/duxlabs-dev/dux-go/ipc"
	"github.com/duxlabs-dev/dux-go/paths"
)

// WorkAreaInsets describes the reserved screen edges (in logical pixels) for DMS bars and docks.
type WorkAreaInsets struct {
	Top    float64 `json:"top"`
	Bottom float64 `json:"bottom"`
	Left   float64 `json:"left"`
	Right  float64 `json:"right"`
}

type dmsBarConfig struct {
	Enabled      *bool    `json:"enabled"`
	Position     int      `json:"position"`
	InnerPadding *float64 `json:"innerPadding"`
	Spacing      *float64 `json:"spacing"`
	BottomGap    *float64 `json:"bottomGap"`
}

type dmsSettingsFile struct {
	FrameEnabled        bool           `json:"frameEnabled"`
	FrameThickness      float64        `json:"frameThickness"`
	FrameBarSize        float64        `json:"frameBarSize"`
	BarConfigs          []dmsBarConfig `json:"barConfigs"`
	DockEnabled         bool           `json:"dockEnabled"`
	DockPosition        int            `json:"dockPosition"`
	DockIconSize        *float64       `json:"dockIconSize"`
	DockSpacing         *float64       `json:"dockSpacing"`
	DockBorderEnabled   bool           `json:"dockBorderEnabled"`
	DockBorderThickness *float64       `json:"dockBorderThickness"`
	DockBottomGap       *float64       `json:"dockBottomGap"`
	DockMargin          *float64       `json:"dockMargin"`
}

func optFloat(p *float64, fallback float64) float64 {
	if p == nil || math.IsNaN(*p) || math.IsInf(*p, 0) {
		return fallback
	}
	return *p
}

func findDMSSettingsPath() string {
	cfgHome := paths.XDGConfigHome()
	candidates := []string{
		filepath.Join(cfgHome, "DankMaterialShell", "settings.json"),
		filepath.Join(cfgHome, "dms", "settings.json"),
	}
	for _, p := range candidates {
		if _, err := os.Stat(p); err == nil {
			return p
		}
	}
	return ""
}

func computeDMSInsets(raw []byte) WorkAreaInsets {
	var cfg dmsSettingsFile
	if err := json.Unmarshal(raw, &cfg); err != nil {
		return WorkAreaInsets{}
	}
	var out WorkAreaInsets
	addEdge := func(pos int, thickness float64) {
		if thickness <= 0 {
			return
		}
		switch pos {
		case 0:
			out.Top += thickness
		case 1:
			out.Bottom += thickness
		case 2:
			out.Left += thickness
		case 3:
			out.Right += thickness
		}
	}

	var barTop, barBottom, barLeft, barRight float64
	if cfg.FrameEnabled && cfg.FrameThickness > 0 {
		barTop = cfg.FrameThickness
		barBottom = cfg.FrameThickness
		barLeft = cfg.FrameThickness
		barRight = cfg.FrameThickness
	}
	for _, bc := range cfg.BarConfigs {
		if bc.Enabled != nil && !*bc.Enabled {
			continue
		}
		var thickness float64
		if cfg.FrameEnabled && cfg.FrameBarSize > 0 {
			thickness = cfg.FrameBarSize
		} else {
			innerPad := optFloat(bc.InnerPadding, 4)
			spacing := optFloat(bc.Spacing, 4)
			bottomGap := optFloat(bc.BottomGap, 0)
			widgetThickness := math.Max(20, 26+innerPad*0.6)
			barHeight := 36.0
			eff := math.Max(widgetThickness+innerPad+4, barHeight-4-(8-innerPad))
			thickness = eff + spacing + bottomGap
		}
		switch bc.Position {
		case 0:
			barTop = math.Max(barTop, thickness)
		case 1:
			barBottom = math.Max(barBottom, thickness)
		case 2:
			barLeft = math.Max(barLeft, thickness)
		case 3:
			barRight = math.Max(barRight, thickness)
		}
	}
	addEdge(0, barTop)
	addEdge(1, barBottom)
	addEdge(2, barLeft)
	addEdge(3, barRight)

	if cfg.DockEnabled {
		iconSize := optFloat(cfg.DockIconSize, 40)
		spacing := optFloat(cfg.DockSpacing, 4)
		border := 0.0
		if cfg.DockBorderEnabled {
			border = optFloat(cfg.DockBorderThickness, 1)
		}
		body := iconSize + spacing*2 + border*2
		reserve := optFloat(cfg.DockBottomGap, 0)
		margin := optFloat(cfg.DockMargin, 0)
		addEdge(cfg.DockPosition, body+reserve+margin+8)
	}
	return out
}

func (b *Backend) handlePinGetInsets(_ context.Context, w *ipc.ConnWriter, req ipc.Request, _ *ipc.Subscriber) {
	path := findDMSSettingsPath()
	if path == "" {
		w.Respond(req.ID, WorkAreaInsets{})
		return
	}
	raw, err := os.ReadFile(path)
	if err != nil {
		w.Respond(req.ID, WorkAreaInsets{})
		return
	}
	w.Respond(req.ID, computeDMSInsets(raw))
}
