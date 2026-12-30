package backend

import (
	"image/color"
	"time"
)

const (
	// App identity shared with cmd/dux-annotate and Quickshell.
	AppID     = "dux-annotate"
	DesktopID = "org.duxlabs.annotate"

	// Temp-file prefixes (keep cross-boundary values in sync with ConfigService.qml).
	TempPrefixPin       = AppID + "-pin-"
	TempPrefixClipboard = AppID + "-clipboard-"
	TempPrefixStdin     = AppID + "-stdin-"
	TempPrefixExport    = AppID + "-export-"
	TempPrefixPreview   = AppID + "-preview-"
	TempPrefixDnD       = AppID + "-dnd-"
	TempPrefixDMSClip   = AppID + "-dms-clip-"
	TempPrefixGeneric   = AppID + "-"
	TempPrefixOutHidden = "." + AppID + "-out-"

	// Config defaults and validation bounds (keep in sync with ConfigService.qml).
	defaultFilenameTemplate = "screenshot_{date}_{time}"
	defaultFormat           = "png"
	defaultJPEGQuality      = 92
	defaultWebPQuality      = 80
	minImageQuality         = 1
	maxImageQuality         = 100
	defaultOCRLang          = "eng"

	// Frame and shadow parity constants (keep shadow curve in sync with Helpers.js:getFrameShadowParams).
	maxFramePad        = 4096
	shadowMaxOpacity   = 0.65
	shadowOpacitySlope = 0.55
	shadowMaxBlur      = 48.0
	shadowBlurRatio    = 0.15
	shadowMaxOffset    = 20.0
	shadowOffsetRatio  = 0.06

	// Internal timeouts and polling intervals.
	portalCallTimeout       = 5 * time.Second
	portalTransferTTL       = 60 * time.Second
	portalDelayedStopDelay  = 5 * time.Second
	dndTempCleanupDelay     = 5 * time.Minute
	notifyCallTimeout       = 2 * time.Second
	notifyExpireTimeoutMS   = 3000
	copyPreviewCleanupDelay = 15 * time.Second
	themePollInterval       = 2 * time.Second
)

// Default frame colors (keep in sync with PalettePresets.js / EditorState.qml / PinWindow.qml).
var (
	defaultFrameSolidColor    = color.NRGBA{R: 0x1e, G: 0x1e, B: 0x2e, A: 0xff}
	defaultFrameGradientStart = color.NRGBA{R: 0x66, G: 0x7e, B: 0xea, A: 0xff}
	defaultFrameGradientEnd   = color.NRGBA{R: 0x76, G: 0x4b, B: 0xa2, A: 0xff}
)
