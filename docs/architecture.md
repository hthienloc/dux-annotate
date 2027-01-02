# Architecture

Two layers over a Unix-socket IPC server (`dux-go/ipc`, API version `1`, `maxIPCLineSize = 64 MiB`):
- **Go daemon (`core/internal/backend/`)**: image I/O, frame/shadow compositing, clipboard, export, notifications, OCR/QR, portal DnD, config, history, theme, DMS insets, files.
- **Quickshell UI (`quickshell/`)**: M3 Expressive editor canvas, tools, popovers, settings, history, and `PinWindow`.

CLI entry points live in `core/cmd/dux-annotate/` (`main.go`, `commands.go`, `ipc.go`, `shellapp.go`).

## Backend Modules

| File | Responsibility |
|---|---|
| `backend.go` | IPC mux, lifecycle, pending UI/pin queue, state replay, shutdown |
| `config.go` | Atomic `config.json` store, validation, `prefs` merge (`nil` deletes key) |
| `constants.go` | Shared app/desktop IDs, temp prefixes, defaults, shadow/frame constants, timeouts |
| `dms.go` | DMS IPC client (`clipboard.copyFileContents`, `clipboard.copy`) |
| `dms_insets.go` | Reads DMS `settings.json` to compute bar/dock `WorkAreaInsets` |
| `editor.go` | Active image session, cached decode, `samplePixel`, clipboard image read (`wlclipboard` + `wl-paste` fallback) |
| `export.go` | `export.copy`, `export.copyText`, `export.save`, BMP/PNG/JPEG/WebP/PDF, chunk-level PNG metadata strip |
| `files.go` | `files.info` and lazy-initialized `dux-go/files` delegation (`showHidden` alias) |
| `frame.go` | Parallel solid/gradient frame fill, downsampled separable Gaussian shadow, rounded-rect clip |
| `history.go` | Bounded `history.json` store (max `100` items), prunes missing temp entries |
| `notify.go` | Direct D-Bus `org.freedesktop.Notifications.Notify` (preserves `desktop-entry` and `image-path`) |
| `portal_transfer.go` | `org.freedesktop.portal.FileTransfer` DnD sessions, lazy `.bmp`→`.png`, `5 min` temp cleanup delay |
| `theme.go` | Watches `dms-colors.json` via `fsnotify` (falls back to `2s` poll when dir is absent) |
| `tools.go` | Pure-Go QR decode (`piglig/go-qr/v2`), `tesseract` OCR, `tools.scan` |

## IPC Routes

Registered on `mux` in `core/internal/backend/backend.go` (38 methods):

| Group | Methods |
|---|---|
| App | `version`, `ui.show`, `ui.hide`, `ui.toggle`, `ui.quit` |
| Pin | `pin.open`, `pin.openClipboard`, `pin.cleanup`, `pin.insets` |
| Editor | `editor.open`, `editor.openClipboard`, `editor.get`, `editor.samplePixel` |
| Export | `export.copy`, `export.copyText`, `export.save`, `export.startPortalTransfer`, `export.stopPortalTransfer` |
| Tools | `tools.ocr`, `tools.qr`, `tools.scan` |
| Config | `config.get`, `config.set` |
| History | `history.list`, `history.delete`, `history.clear` |
| Files | `files.info`, `files.list`, `files.stat`, `files.watch`, `files.unwatch`, `files.thumbnail`, `files.icon`, `files.count`, `files.userDirs`, `files.mounts`, `files.mkdir` |
| Theme | `theme.get` |

## Export & Pin Flow

1. `exportCanvas` divides `width`/`height` by the window's effective `devicePixelRatio` and scales `ctx` by `1/dpr` for exact 1:1 pixel output.
2. For `copy`, `save`, and `pin`, QML saves a raw cropped `.bmp` (no decorative frame) under `TMPDIR` (default `/tmp`):
   - `dux-annotate-export-*.bmp` for `copy`/`save` (deleted on read by `isTempExportFile`).
   - `dux-annotate-pin-*.bmp` for `pin` (protected from `isTempExportFile`; removed via `pin.cleanup` when safe).
3. Go `export.save` branches by format:
   - `jpg` / `pdf` / `webp`: decodes raw image, applies frame if present, encodes directly in pure Go (`image/jpeg`, single-page PDF DCTDecode, or `kolesa-team/go-webp/v2` lossy VP8 with alpha; omits EXIF/ICC tags).
   - `png`: streams BMP/frame and encodes via `encodePNGFast` (`Up` filter + `klauspost/compress/zlib` `BestSpeed`, stdlib fallback for non-opaque `RGBA`). If `stripExif` is set on a non-fresh PNG, strips ancillary chunks without re-encoding (`stripImageMetadata`).
4. `export.copy` tries DMS clipboard first, then native Wayland `wlclipboard`, then `wl-copy`.
5. When `closeOnCopy` / `closeOnSave` is enabled, QML hides the window before calling IPC and requests a D-Bus notification (`exportToast` pref); PDF saves omit the preview image.
6. `PinWindow` renders frames on GPU; Go composites frame/shadow lazily on `export.copy`, `export.save`, or portal DnD.

## Defaults

Backend defaults (`core/internal/backend/config.go`, `constants.go`), mirrored in `quickshell/Services/ConfigService.qml`:

| Key | Default | Notes |
|---|---|---|
| `saveDir` | `""` | Trims whitespace and expands `~/`; empty resolves to `~/Pictures/Screenshots` (fallback: `os.TempDir()`) |
| `defaultFormat` | `"png"` | `png`, `jpg` (`jpeg` normalized), `webp`, `pdf` |
| `jpegQuality` / `webpQuality` | `92` / `80` | Bounds: `1–100` |
| `closeOnCopy` / `closeOnSave` | `true` / `true` | Hide/close after export |
| `filenameTemplate` | `"screenshot_{date}_{time}"` | Supports `{date}`, `{time}`, `{year}`, `{month}`, `{day}`, `{hour}`, `{minute}`, `{second}` |
| `ocrLang` | `"eng"` | Passed to `tesseract -l` |
| `stripExif` | `false` | Strips PNG ancillary chunks (pure-Go `go-webp/v2` always omits EXIF/XMP/ICC) |
| `defaultTool` (pref) | `"arrow"` | Stored under `config.prefs` |
| `defaultBackdropShadow` (pref) | `50` | Stored under `config.prefs` |
| `closeBehavior` (pref) | `"hide"` | `"hide"` or `"quit"` (on Wayland, `"quit"` drops clipboard data unless a clipboard manager holds it) |
| `exportToast` (pref) | `true` | Controls toast and export notification |

See [editor-and-ui.md](editor-and-ui.md) for UI structure and [pipelines.md](pipelines.md) for CLI/IPC workflows and performance notes.
