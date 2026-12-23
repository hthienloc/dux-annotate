# Architecture & Go Backend

`dux-annotate` splits responsibilities across two layers connected by a Unix-socket IPC server (`dux-go/ipc`):
- **Go daemon (`core/internal/backend/`)**: image I/O, pixel sampling, clipboard, export, PDF generation, desktop notifications, OCR/QR, portal DnD, config, history, theme watching, and file browsing.
- **Quickshell UI (`quickshell/`)**: interactive M3 Expressive canvas, tools, popovers, settings, history, and floating pin windows.

## Backend Modules (`core/internal/backend/`)

| File | Responsibility |
|---|---|
| `backend.go` | Lifecycle, IPC mux routing, state replay on subscribe, clean shutdown (`portal`, `files`, clipboard owner) |
| `config.go` | JSON config store (`config.json`), validation (`jpegQuality`, `webpQuality`, `defaultFormat`), `mergePrefs` via `maps.Copy` |
| `editor.go` | Active image session, cached decoded image, `samplePixel` (rotation/flip aware), clipboard open |
| `dms.go` | DMS-first IPC client (`clipboard.copyFileContents`, `clipboard.copy`, `notify.send`) via `dux-go/ipc` |
| `export.go` | `export.copy`, `export.copyText`, `export.save`, BMP→PNG fast transcode, temp BMP cleanup, pure-Go single-page PDF, metadata stripping |
| `notify.go` | DMS `notify.send` first, fallback to `org.freedesktop.Notifications.Notify` D-Bus (2s timeout) |
| `portal_transfer.go` | `xdg-desktop-portal` document file-transfer sessions for dragging pinned images into browsers |
| `tools.go` | `tesseract` OCR and `zbarimg` QR scanning (with negated-grayscale retry via `magick` for dark-mode QR) |
| `history.go` | Bounded history store (`history.json`, max 100 items) using `slices.Clone` / `slices.DeleteFunc` |
| `theme.go` | Polls `dms-colors.json` and publishes `theme` updates |
| `files.go` | `files.info` + delegates `files.*` to `dux-go/files` |

## IPC Routes

| Group | Methods |
|---|---|
| App | `version`, `ui.show`, `ui.hide`, `ui.toggle`, `ui.quit` |
| Pin | `pin.open`, `pin.openClipboard` |
| Editor | `editor.open`, `editor.openClipboard`, `editor.get`, `editor.samplePixel` |
| Export | `export.copy`, `export.copyText`, `export.save`, `export.startPortalTransfer`, `export.stopPortalTransfer` |
| Tools | `tools.ocr`, `tools.qr` |
| State | `config.get`, `config.set`, `history.list`, `history.delete`, `history.clear`, `theme.get` |
| Files | `files.info`, `files.list`, `files.stat`, `files.watch`, `files.unwatch`, `files.thumbnail`, `files.icon`, `files.count`, `files.userDirs`, `files.mounts`, `files.mkdir` |

## Export & Close Pipeline

1. `exportCanvas` pins `canvasSize = Qt.size(w, h)` so HiDPI `devicePixelRatio` never doubles output dimensions.
2. For `copyComposite()` and `saveComposite()`, QML saves an **uncompressed `.bmp`** to `/tmp/dux-annotate-export-<ts>.bmp` so `Canvas.save()` returns in milliseconds instead of blocking on Qt's synchronous PNG encoder.
3. When `closeOnCopy` / `closeOnSave` is enabled, `window.visible = false` runs immediately before the IPC call.
4. Go reads the `.bmp`, deletes the temp file, transcodes to PNG (`png.BestSpeed`, skips redundant `stripImageMetadata`), writes/copies the output, sends a D-Bus notification if `notify: true`, and responds. QML then calls `Backend.quit()`.

> **Caveat:** `golang.org/x/image/bmp` forces alpha to `0xFF` for 24-bpp BMPs and 32-bpp BMPs with a 40-byte `BITMAPINFOHEADER`. Alpha is only preserved when `infoLen > 40`.

## Key Defaults (`config.go` & `ConfigService.qml`)

| Key | Default |
|---|---|
| `defaultFormat` | `"png"` |
| `jpegQuality` / `webpQuality` | `92` / `80` |
| `closeOnCopy` / `closeOnSave` | `true` / `true` |
| `filenameTemplate` | `"dux-annotate-{date}-{time}"` |
| `ocrLang` | `"eng"` |
| `defaultTool` (pref) | `"arrow"` |
| `defaultBackdropShadow` (pref) | `35` |
| `exportToast` (pref) | `true` |
