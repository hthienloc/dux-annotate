# Architecture

Two layers over a Unix-socket IPC server (`dux-go/ipc`):
- **Go daemon (`core/internal/backend/`)**: image I/O, frame/shadow compositing, clipboard, export, notifications, OCR/QR, portal DnD, config, history, theme, files.
- **Quickshell UI (`quickshell/`)**: M3 Expressive editor canvas, tools, popovers, settings, history, and `PinWindow`.

## Backend Modules

| File | Responsibility |
|---|---|
| `backend.go` | IPC mux, lifecycle, state replay, clean shutdown |
| `config.go` | `config.json` store and validation |
| `editor.go` | Active image session, cached decode, `samplePixel` |
| `dms.go` | DMS-first IPC client (`clipboard.*`, `notify.send`) |
| `frame.go` | Parallel frame fill, separable Gaussian shadow, rounded-rect clip |
| `export.go` | `export.copy`, `export.copyText`, `export.save`, `export.composite`, BMP→PNG, PDF, metadata strip |
| `notify.go` | DMS `notify.send` with D-Bus `org.freedesktop.Notifications` fallback |
| `portal_transfer.go` | `xdg-desktop-portal` DnD sessions for pinned images |
| `tools.go` | `tesseract` OCR and `zbarimg` QR scanning |
| `history.go` | Bounded history store (`history.json`, max 100 items) |
| `theme.go` | `dms-colors.json` watcher |
| `files.go` | `files.info` + `dux-go/files` delegation |

## IPC Routes

| Group | Methods |
|---|---|
| App | `version`, `ui.show`, `ui.hide`, `ui.toggle`, `ui.quit` |
| Pin | `pin.open`, `pin.openClipboard` |
| Editor | `editor.open`, `editor.openClipboard`, `editor.get`, `editor.samplePixel` |
| Export | `export.copy`, `export.copyText`, `export.save`, `export.composite`, `export.startPortalTransfer`, `export.stopPortalTransfer` |
| Tools | `tools.ocr`, `tools.qr` |
| State | `config.get`, `config.set`, `history.list`, `history.delete`, `history.clear`, `theme.get` |
| Files | `files.info`, `files.list`, `files.stat`, `files.watch`, `files.unwatch`, `files.thumbnail`, `files.icon`, `files.count`, `files.userDirs`, `files.mounts`, `files.mkdir` |

## Export Pipeline

1. `exportCanvas` divides `width`/`height` by `devicePixelRatio` and scales `ctx` by `1/dpr` (never pass `Qt.size(...)` to `Canvas.save()`).
2. For `copy`, `save`, and framed `pin`, QML saves a cropped uncompressed `.bmp` (without decorative frame) to `/tmp/dux-annotate-export-*.bmp`.
3. Go decodes the `.bmp`, deletes the temp file, runs `applyFrame` in parallel when `frame` is provided, and encodes PNG (`png.BestSpeed`) once (or JPEG/WebP/PDF).
4. With `closeOnCopy` / `closeOnSave`, QML hides the window before calling IPC and dispatches a desktop notification with image preview when `exportToast` is enabled.

## Defaults

| Key | Default |
|---|---|
| `defaultFormat` | `"png"` |
| `jpegQuality` / `webpQuality` | `92` / `80` |
| `closeOnCopy` / `closeOnSave` | `true` / `true` |
| `closeBehavior` (pref) | `"hide"` |
| `filenameTemplate` | `"dux-annotate-{date}-{time}"` |
| `ocrLang` | `"eng"` |
| `defaultTool` (pref) | `"arrow"` |
| `defaultBackdropShadow` (pref) | `35` |
| `exportToast` (pref) | `true` |
