# Pipelines, CLI & Performance

Copy-ready screenshot pipelines, CLI/IPC usage, and measured runtime decisions. See [architecture.md](architecture.md) for the full IPC route table.

## Screenshot Pipelines

```sh
# DMS -> Editor / Pin
dms screenshot region --stdout | dux-annotate -
dms screenshot full --stdout | dux-annotate -
dms screenshot window --stdout | dux-annotate -
dms screenshot region --stdout | dux-annotate pin -
dms screenshot full --stdout | dux-annotate pin -

# grim + slurp -> Editor / Pin
grim -g "$(slurp)" - | dux-annotate -
grim -g "$(slurp)" - | dux-annotate pin -
grim - | dux-annotate -
```

## CLI Commands & Flags

| Command / Flag | Purpose |
|---|---|
| `dux-annotate [file\|-]` | Show window if no args; otherwise open file or stdin in editor |
| `dux-annotate open <file\|->` | Open image file or stdin stream in editor |
| `dux-annotate pin <file\|->` | Pin image file or stdin stream to `PinWindow` |
| `dux-annotate ipc <method> [k=v...]` | Call IPC method (`DUX_ANNOTATE_SOCKET` overrides socket lookup); JSON-typed values when valid |
| `dux-annotate run` | Launch backend + UI |
| `dux-annotate restart` / `kill` | Restart or stop running instance |
| `dux-annotate version` | Print version, commit, and build time |
| `dux-annotate completion <shell>` | Generate shell completion script (`bash`, `zsh`, `fish`, etc.) |
| `-c, --config <dir>` | Use external UI config dir containing `shell.qml` (env: `DUX_ANNOTATE_SHELL_DIR`) |

## Common IPC Examples

```sh
dux-annotate ipc ui.show                           # ui.hide | ui.toggle | ui.quit
dux-annotate ipc pin.open path=/path/to/image.png  # or pin.openClipboard | pin.insets
dux-annotate ipc editor.openClipboard              # or editor.get
dux-annotate ipc tools.scan srcPath=/path/to/a.png # QR first, OCR fallback
dux-annotate ipc tools.ocr srcPath=/path/to/a.png  # OCR only
dux-annotate ipc tools.qr srcPath=/path/to/a.png   # QR only
dux-annotate ipc config.get                        # or config.set closeOnCopy=true
dux-annotate ipc history.list                      # history.delete id=<id> | history.clear
dux-annotate ipc theme.get
```

## Runtime Pipeline Overview

```mermaid
flowchart LR
    A["Launch (dux-go/shellapp)"] --> B["Open / Decode (Go + QML)"]
    B --> C["Live Editor (Canvas.Image)"]
    C --> D["Export: BMP -> Go -> Copy/Save/Scan"]
    C --> E["Float: PinWindow (GPU frame)"]
    E --> F["Portal DnD (lazy PNG)"]
```

## Performance & Design Decisions

Status: **Done** (shipped) · **Open** (remaining bottleneck) · **Rejected** (do not retry without new constraints).

| Area | Status | Notes / Measured Impact (4K `scale: 2` where noted) |
|---|---|---|
| Ready pipe (`dux-go/shellapp`) | **Done** | Replaced fixed `250 ms` sleep: stub `qs` `258.5 → 14.6 ms` (`-94.3%`). |
| Lazy `files.Service` init | **Done** | `backend.Start()` cold `p50` `3.94 → 1.24 ms`. |
| Qt / QML init & load | **Open** | Dominant remaining cold-start cost. |
| Async QML decode & lazy `loadImage` | **Done** | `editor.open → ui:show` `4.06 → 0.24 ms`; removed sync GUI decode (`58.2 ms`) and eager `Canvas.loadImage` (`50.8 ms`). |
| `Canvas.Image` backing store | **Done** | `handlesCanvas` `p50` `49 → 33 ms` vs `FramebufferObject` on Intel `Y_TILED_CCS`. |
| Pre-split stroke + GPU translate | **Done** | `0` mid-drag repaints for `select` whole-stroke move and overlay-safe `Alt`-move. |
| Bucketed `128 px` canvas sizing | **Done** | Idle `overlayCanvas`/`handlesCanvas` shrink to `1×1`; arrow `overlayCanvas` `~16.5 ms`. |
| Cached `getPastePreviewStroke()` | **Done** | Avoids cloning/bbox recomputation across paint calls at the same cursor position. |
| `editor.samplePixel` | **Done** | Warm Unix-socket IPC `p50` `0.057–0.078 ms` (cold 4K PNG decode `434 ms`; cached until next `editor.open`). |
| Direct `jpg` / `pdf` / frameless `webp` | **Done** | Skips PNG round-trip: 4K complex `JPG` `3.55×`, `PDF` `3.73×`, `WebP` `1.54×` faster. Go `jpeg.Encode` always omits EXIF/ICC. |
| `Up`-filter PNG encoder + streaming BMP decode | **Done** | `encodePNGFast` (`Up` filter + `zlib.BestSpeed`) `2.66×–8.12×` faster than stdlib `png.Encoder` (1080p `113 → 43 ms`, 4K UI `292 → 86 ms`, 4K noise `1,208 → 149 ms`); `bufio` streaming `bmp.Decode` `84.4 → 48.9 ms` without the extra 24–32 MiB copy. |
| Downsampled shadow (`frame.go`) | **Done** | `2×` (`sigma >= 4`) / `4×` (`sigma >= 8`) mask: `4.6×–24.4×` faster at 4K (`max alpha diff < 0.59/255`). |
| `applyFrame` RGBA fast-path + async notify | **Done** | Direct `*image.RGBA` slice read + opaque interior row `copy()` eliminates per-pixel `src.At`/`NRGBAModel.Convert`; background goroutine removes D-Bus `notify` wait from IPC response (`998×716` framed gradient save IPC `148 → 77 ms`). |
| Chunk-level PNG metadata strip | **Done** | Drops ancillary chunks without decode/encode: 4K complex `2,076.9 → 2.54 ms` (`818×`). |
| Direct file path for `tools.*` | **Done** | `prepareToolImagePath()` feeds `.bmp` straight to `tesseract` / `zbarimg` / `magick` (used by `tools.ocr`, `tools.qr`, `tools.scan`). |
| Cold `exportCanvas.loadImage` / `.bmp` write | **Open** | First export per 4K image: `~136–165 ms` `loadImage` + `~85–109 ms` writing ~31.5 MB `.bmp`. Preloading `loadImage` on idle/first stroke hides decode cost at the expense of an extra RGBA copy (`~32 MiB` 4K, `~127 MiB` 8K); `.bmp` write is near the practical floor for QML → `CGO_ENABLED=0` Go without a C++ helper. |
| Raw `.bmp` `PinWindow` + GPU frame | **Done** | `dux-annotate-pin-*.bmp` + lazy `Drag.imageSource` + mapped `img.source`: warm 4K total `2,347 → 385 ms` (frameless) / `1,114 → 401–417 ms` (framed); `createObject` `244–285 → 6–8 ms`. |
| Lazy portal DnD PNG + `pin.cleanup` | **Done** | Transcodes on drag start; deletes temp DnD PNG after `5 min` (`dndTempCleanupDelay`); `pin.cleanup` removes unused closed pin BMPs. |
| `pin.insets` / `theme.reload` / `history` / `config` | **Done** | All sub-millisecond (`0.002–0.351 ms` `p50`); no extra caching or `fsnotify` needed. |

**Rejected approaches:**
- Exponential backoff in `dux-go` and lazy QML `Loader`s for small overlays/canvases (overshoot / first-pin blank regression).
- Porting `DrawingRenderer.js` / hit-test / `CropMath.js` to Go or reverting to `Canvas.FramebufferObject` (IPC overhead / `Y_TILED_CCS` regression).
- `pixelate` non-randomized offscreen fast path (no UI toggle; `randomize` is always `true`).
- Hardcoded `sourceSize` upscale on `PinWindow.qml`, `.bmp` output for framed alpha exports, or reusing `dux-annotate-export-*` prefix for live pins.
