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

> **Tip:** Add `-f ppm` for faster local piping from `dms` (8-bit P6, skips PNG encode/decode; ~`24 MiB` at 4K). This requires dux-shell streaming PPM straight from `ShmBuffer` ([dux-shell#4890](https://github.com/duxlabs-dev/dux-shell/pull/4890), available on `git`/`master` and in dux-shell **2.3.0+**). On older stable releases (`<= 2.2.x`) `-f ppm` is slower than the default PNG pipe, so keep the old format:
>
> ```sh
> dms screenshot region --stdout | dux-annotate -
> ```
>
> Keep `png` for saving or sharing.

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
flowchart TD
    In["DMS / grim+slurp / File / Clipboard"] --> CLI["CLI / IPC (dux-go/shellapp)"]
    CLI --> Open["editor.open (Go metadata + lazy cached decode)"]
    Open --> QML["EditorCanvas (lazy Loader, async Image)"]

    subgraph Editor["Live Editor (QML Canvas.Image)"]
        QML --> Layers["drawingCanvas / overlayCanvas / handlesCanvas (GPU zoom)"]
        QML --> FrameGPU["GPU Frame / Shadow / Spotlight Shape"]
    end

    Layers --> Export["exportCanvas -> raw .bmp (1:1 DPR)"]

    Export -->|"Ctrl+C (copy)"| CopyGo["Go: bufio BMP stream -> applyFrame (RGBA copy) -> encodePNGFast"]
    CopyGo --> Clip["DMS clipboard -> wlclipboard -> wl-copy"]
    CopyGo -.->|"async goroutine"| Notify["D-Bus Notify (+ preview PNG)"]

    Export -->|"Ctrl+S (save)"| SaveGo{"Format branch"}
    SaveGo -->|"PNG"| PNG["encodePNGFast / chunk strip"]
    SaveGo -->|"JPG / PDF / WebP"| JPG["Go jpeg.Encode / DCTDecode PDF / go-webp"]
    PNG & JPG --> Disk["atomicfile -> SaveDir + history.json"]
    Disk -.->|"async goroutine"| Notify

    Export -->|"Ctrl+F (pin)"| Pin["PinWindow (raw pin BMP + GPU frame)"]
    Pin -->|"Drag start"| DnD["portal_transfer: stream BMP -> lazy PNG (5 min TTL)"]
    Pin -->|"Close"| Clean["pin.cleanup"]

    Export -->|"T (scan)"| Scan["tools.scan: pure-Go go-qr -> tesseract"]
```

## Performance & Design Decisions

Status: **Done** (shipped) · **Open** (remaining bottleneck) · **Rejected** (do not retry without new constraints).

| Area | Status | Notes / Measured Impact (4K `scale: 2` where noted) |
|---|---|---|
| Ready pipe (`dux-go/shellapp`) | **Done** | Replaced fixed `250 ms` sleep: stub `qs` `258.5 → 14.6 ms` (`-94.3%`). |
| Lazy `files.Service` init | **Done** | `backend.Start()` cold `p50` `3.94 → 1.24 ms`. |
| Qt / QML init & load | **Open** | Dominant remaining cold-start cost (`~1.56–1.76 s` cold even after `9ce0684` lazy `editorLoader` and opt-in `watchFiles`; warm daemon opens in `~0.52 s`). |
| Async QML decode & lazy `loadImage` | **Done** | `editor.open → ui:show` `4.06 → 0.24 ms`; removed sync GUI decode (`58.2 ms`) and eager `Canvas.loadImage` (`50.8 ms`). |
| `Canvas.Image` backing store | **Done** | `handlesCanvas` `p50` `49 → 33 ms` vs `FramebufferObject` on Intel `Y_TILED_CCS`. |
| Pre-split stroke + GPU translate | **Done** | `0` mid-drag repaints for `select` whole-stroke move and overlay-safe `Alt`-move. |
| Bucketed `128 px` canvas sizing | **Done** | Idle `overlayCanvas`/`handlesCanvas` shrink to `1×1`; arrow `overlayCanvas` `~16.5 ms`. |
| Cached `getPastePreviewStroke()` | **Done** | Avoids cloning/bbox recomputation across paint calls at the same cursor position. |
| `editor.samplePixel` | **Done** | Warm Unix-socket IPC `p50` `0.057–0.078 ms` (cold 4K PNG decode `434 ms`; cached until next `editor.open`). |
| Direct `jpg` / `pdf` / `webp` | **Done** | Skips PNG round-trip and external `magick`: 4K complex `JPG` `3.55×`, `PDF` `3.73×` faster; pure-Go `kolesa-team/go-webp/v2` (`q=80`, same output size) vs `magick`: `640×480` `28.4 vs 65.2 ms` (`2.3×`), `1080p` `147.9 vs 261.2 ms` (`1.8×`), `4K` `528.3 vs 931.3 ms` (`1.8×`). All omit EXIF/ICC. |
| `Up`-filter PNG encoder + streaming BMP decode | **Done** | `encodePNGFast` (`Up` filter + `klauspost/compress/zlib` `BestSpeed`) `2.66×–8.12×` faster than stdlib `png.Encoder`; `klauspost/zlib` cuts raw deflate latency vs stdlib `zlib` by `5.9%` (`640×480` `3.21→3.02 ms`), `15.2%` (`1080p` `13.97→11.84 ms`), `22.5%` (`4K` `55.10→42.72 ms`). `bufio` streaming `bmp.Decode` `84.4 → 48.9 ms` without the extra 24–32 MiB copy. |
| Downsampled shadow (`frame.go`) | **Done** | `2×` (`sigma >= 4`) / `4×` (`sigma >= 8`) mask: `4.6×–24.4×` faster at 4K (`max alpha diff < 0.59/255`). |
| `applyFrame` RGBA fast-path + async notify | **Done** | Direct `*image.RGBA` slice read + opaque interior row `copy()` eliminates per-pixel `src.At`/`NRGBAModel.Convert`; background goroutine removes D-Bus `notify` wait from IPC response (`998×716` framed gradient save IPC `148 → 77 ms`). |
| Chunk-level PNG metadata strip | **Done** | Drops ancillary chunks without decode/encode: 4K complex `2,076.9 → 2.54 ms` (`818×`). |
| Direct file path for `tools.*` & pure-Go QR | **Done** | `prepareToolImagePath()` feeds `.bmp` straight to `tesseract`; QR scan uses pure-Go `piglig/go-qr/v2` (normal `0.2 ms`, inverted `0.3 ms`, no `zbarimg` or temp BMP): non-QR `640×480` `5.5 vs 39.5 ms` (`7.2×`), `1080p` `28.1 vs 118.9 ms` (`4.2×`), `4K` `103.7 vs 453.7 ms` (`4.4×`). |
| Cold `exportCanvas.loadImage` / `.bmp` write | **Open** | First export per 4K image: `~136–165 ms` `loadImage` + `~85–109 ms` writing ~31.5 MB `.bmp`. A later manual run at `3398×1842` measured `137 ms` total for BMP. Preloading `loadImage` on idle/first stroke hides decode cost at the expense of an extra RGBA copy (`~32 MiB` 4K, `~127 MiB` 8K); `.bmp` write is near the practical floor for QML → `CGO_ENABLED=0` Go without a C++ helper. |
| Raw `.bmp` `PinWindow` + GPU frame | **Done** | `dux-annotate-pin-*.bmp` + lazy `Drag.imageSource` + mapped `img.source`: warm 4K total `2,347 → 385 ms` (frameless) / `1,114 → 401–417 ms` (framed); `createObject` `244–285 → 6–8 ms`. |
| Lazy portal DnD PNG + `pin.cleanup` | **Done** | Transcodes on drag start via streaming `decodeImagePayloadWithFrame` (avoids extra 24–32 MiB `os.ReadFile` copy at 4K); deletes temp DnD PNG after `5 min` (`dndTempCleanupDelay`); `pin.cleanup` removes unused closed pin BMPs. |
| `pin.insets` / `theme.reload` / `history` / `config` | **Done** | All sub-millisecond (`0.002–0.351 ms` `p50`); `theme.go` watches `dms-colors.json` via `fsnotify` (with `2s` poll fallback when the dir is absent), and the others need no extra caching. |

**Rejected approaches:**
- Reusing the editor's QML `sourceImage` directly with `ctx.drawImage(sourceImage, ...)`: with Canvas `loadImage(url)` also active, five sampled pixels matched the URL draw; without Canvas `loadImage(url)`, all five samples were transparent `[0,0,0,0]` even though the QML `Image` was `Ready`. The item path therefore still depends on the Canvas image load and does not remove the duplicate loader. Keep Canvas URL `loadImage()` + `drawImage(url)`.
- Writing regular export composites as PPM: `3398×1842` total export time was `181 ms` vs `137 ms` for BMP. Rejected despite the smaller raw file; preserve BMP for export and pin paths.
- Exponential backoff in `dux-go` and lazy QML `Loader`s for small overlays/canvases (overshoot / first-pin blank regression).
- Porting `DrawingRenderer.js` / hit-test / `CropMath.js` to Go or reverting to `Canvas.FramebufferObject` (IPC overhead / `Y_TILED_CCS` regression).
- `pixelate` non-randomized offscreen fast path (no UI toggle; `randomize` is always `true`).
- Hardcoded `sourceSize` upscale on `PinWindow.qml`, `.bmp` output for framed alpha exports, or reusing `dux-annotate-export-*` prefix for live pins.
