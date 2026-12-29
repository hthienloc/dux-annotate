# Pipelines & Performance Log

Map of every major pipeline in `dux-annotate`, what has already been optimized (with measured numbers), what remains unoptimized, and approaches already tried and rejected.

Status tags: **Done** (shipped) · **Open** (known bottleneck) · **Rejected** (tried, do not re-try without new constraints)

---

## 1. Overview

```mermaid
flowchart LR
    A["Launch (dux-go/shellapp)"] --> B["Open / Decode (Go + QML)"]
    B --> C["Live Editor (QML Canvas)"]
    C --> D["Export: Copy / Save / OCR / QR"]
    C --> E["Float: PinWindow"]
    E --> F["Portal DnD (lazy PNG)"]
```

---

## 2. Cold Start & Launch

```mermaid
flowchart LR
    S1["CLI / Daemon start"] --> S2["Spawn qs (ready pipe fd 3)"]
    S2 --> S3["Qt / QML init & cache"]
    S3 --> S4["backend.Start()"]
    S4 --> S5["ui:show"]
```

| Stage | Status | Result / Notes |
|---|---|---|
| `dux-go` cold-start wait (`shellapp`) | **Done** (`dux-go` `7f516ed`, bumped `d001510`) | Ready pipe replaced fixed `250ms` sleep: stub `qs` `258.5 → 14.6 ms` (`-94.3%`, `n=6`). |
| `backend.Start()` | **Done** (`8a8e7f0`) | Lazy-init files service: cold `p50` `3.94 → 1.24 ms` (NVMe `btrfs`). |
| Qt / Quickshell init & QML load | **Open** | Dominant remaining startup cost. |

**Rejected:**
- `2x` exponential backoff (`15 → 250 ms`) in `dux-go`: overshot `dux-files` (`max=726 ms`) and `dux-calendar` (`739.7` vs `514.1 ms`).
- Speculative ready-pipe guards (`readyPipeReadLimit`, `S_IFIFO`, `stripEnvKey`, clean-EOF `CallUI` retry): removed in `dux-go` `a5dc235`.

---

## 3. Open File & Image Decode

```mermaid
flowchart LR
    O1["editor.open (Go)"] --> O2["ui:show (non-blocking)"]
    O1 --> O3["Image async decode (QML)"]
    O3 --> O4["drawingCanvas repaint"]
```

| Stage | Status | Result / Notes |
|---|---|---|
| `editor.open → ui:show` | **Done** (`8a8e7f0`) | `1080p`: `4.05 → 0.30 ms`; `4K`: `4.06 → 0.24 ms` (NVMe `btrfs`). |
| QML `Image` decode (4K PNG) | **Done** (`50c0ffc`) | Sync blocked GUI `58.20 ms` → `asynchronous: true` `0.00 ms` (ready `71.20 ms`). |
| Eager `Canvas.loadImage` on open | **Done** (`50c0ffc`) | Removed eager load, saving `50.80 ms` on file open. Shifts cold load (`~136–165 ms` at 4K) to first export/float. |

**Rejected:**
- Lazy `Loader`s for `exportCanvas`, `radialMenu`, `toolOptions`, `subOptionsPill`, `menuCol`, `magnifierItem`, async `historyStore` writer, `_hasContent` flags on `drawingCanvas`/`handlesCanvas`, and `EditorState._resetting`: reverted in `82a2f98` / `a6e0282` (low gain vs added complexity and first-pin blank regression).

---

## 4. Live Editor Render & Interaction

```mermaid
flowchart LR
    I1["Pointer move"] --> I2{"Action?"}
    I2 -->|"Move whole stroke (select)"| I3["GPU translate handlesCanvas (0 onPaint)"]
    I2 -->|"Resize / Rotate (select)"| I4["handlesCanvas.onPaint (Canvas.Image)"]
    I2 -->|"Draw new stroke"| I5["overlayCanvas.onPaint (Canvas.Image)"]
    I2 -->|"Alt-move (non-select, overlay-safe)"| I3
    I2 -->|"Alt-move (pixelate/spotlight)"| I6["replaceStroke + drawingCanvas.onPaint"]
    I3 -->|"Release"| I7["handlesCanvas.onPaint (1x)"]
```

| Stage | Status | Result / Notes |
|---|---|---|
| Backing store (`drawingCanvas`, `overlayCanvas`, `handlesCanvas`) | **Done** (`a675f7d`) | `Canvas.FramebufferObject` → `Canvas.Image`. At 4K `scale: 2` (`1409×809` logical = `2818×1618` physical, ~18.2 MB, Intel `Y_TILED_CCS`): `handlesCanvas` `frameDt` `p50` `49 ms` (20 FPS) → `33 ms` (30 FPS), `p95` `81 → 64 ms`, `gap` `p50` `22 → 19 ms` (`js p50=1 ms`). |
| Pre-split `selectedStroke` + `selectStrokeForEditing` guard | **Done** (`a675f7d`) | Overlay-safe `selectedStroke` renders on `handlesCanvas` immediately on selection; guard `selectionChanged \|\| pushUndo` eliminates the `60–98 ms` drag start/end hitch (`0` `drawingCanvas` repaints during `drag=true`). |
| Whole-stroke move drag (`select`) | **Done** (`a675f7d`) | GPU `x/y` translate via `dragOffsetX/Y * displayScale`: `0` mid-drag repaints across 10 drags (`1,711` events: `[143, 363, 123, 167, 223, 258, 104, 109, 82, 139]`). |
| JS/QML hot-path cleanup | **Done** (`831a665`) | `-906` net lines: hoisted `pixelate` transform out of inner loop; single-pass `measureTextLayout`; `findStrokeAt` reuses text bounds/frame and drops `searchOrder` alloc; `getTextTransformFrame` early-return on `angle === 0`; stopped `InlineTextEditor` keystrokes from repainting `drawingCanvas`; skipped `getImageData` when no annotations/watermark; `requestLivePaint(window.copiedStroke)` avoids cloning paste preview per move. |
| Resize handle & `overlayCanvas` draw | **Done** (`32441eb`) | Bucketed `128 px` bbox sizing on `overlayCanvas` and `handlesCanvas` (idle shrinks to `1×1`, freeing ~32 MB VRAM; keeps `DrawingRenderer.js` 100% shared; `callout` uses 4-point bbox once placed). Measured on Intel 4K `scale: 2` (`jsAvg=0.0–0.8 ms`): `overlayCanvas` `rect` `1270×713` (`34.8–38.1 ms`) → `arrow` `256×384` (**`16.5 ms`**, ~60 FPS), `redact` `384×256` (`24.9 ms`); `handlesCanvas` `1366×809` (`33.3–35.5 ms`) → `384×384`/`640×256–384` (**`17.7–21.1 ms`**, 47–56 FPS), `callout` `598×512` (`30.7–33.2 ms` vs `41.1–48.1 ms`). Also added `clampMoveDelta()` so moved strokes stay inside canvas bounds, excluded `callout` from GPU-translate move so magnified content updates live, and kept `handlesCanvas` synced during `pixelate` drag. |
| `Alt`-move outside `select` tool | **Done** (`2f44ac8`) | Overlay-safe strokes use GPU translate via `handlesCanvas` (`isAltGpuMove`) with `finishAltMove()` cleanup on release/cancel/tool switch. Measured (`rect`, `294` events, `1,066 ms`): `drawingPaints=1`, `handlesPaints=1` (`0` mid-drag repaints; previously repainted `drawingCanvas` every frame). `pixelate`, `spotlight`, and `callout` keep their live-repaint path. |
| `pixelate` block loop | **Rejected** (measured) | `DrawMouseArea.qml` always sets `randomize: true` (no UI toggle), so a `!stroke.randomize` offscreen downscale/upscale path would be dead code. Measured (`1768×203`, `rand=true`): `block=19` (`1,034` blocks) `js=5–7 ms`, `block=29` (`488`) `2 ms`, `block=48` (`185`) `0–1 ms`; full `drawingCanvas` upload dominates instead. Also capped `Constants.js` `pixelate.max` `40 → 16` to match `EditorPage.qml`. |
| `getPastePreviewStroke()` | **Done** (`5760366`) | Cached by `(copiedStroke, absPt.x, absPt.y, color, stampKey)` inside `EditorState.qml` (cleared on paste/cancel), eliminating repeated `getStrokeBBox` + `cloneStroke` calls across `requestHandlesPaint()`, `handlesCanvas.onPaint`, `drawAnnotations`, and `_activePastePreview` within the same cursor position. |
| `editor.samplePixel` (color picker / loupe swatch) | **Done** (measured, no change needed) | Loupe zoom already uses GPU `ShaderEffectSource`; `EditorState.qml` coalesces IPC via `_sampleInFlight` + `_pendingSample` and caches last `(sx, sy, rot, flipH, flipV)`. Measured end-to-end Unix socket IPC (`n=200` warm, `n=5` cold, `p50`): warm `0.057–0.078 ms` (`p95=0.105–0.159 ms`, `At+Convert=169–517 ns`). Cold 1st decode (`b.editor.decodedImage`): `1080p` PNG `107.16 ms` / BMP `12.92 ms`; `4K` PNG `434.06 ms` / BMP `50.32 ms`. Note: `cachedImg` (~32 MB at 4K) stays in Go RAM until next `editor.open`. |

**Rejected:**
- Porting `DrawingRenderer.js` / hit-test / `CropMath.js` to Go: 2-process JSON IPC adds latency on interactive drag/hover and forces maintaining 2 renderers (JS preview + Go export).
- Earlier C++ `DuxAnnotateCanvas` experiment: abandoned for maintenance cost.
- Reverting `Canvas.Image` back to `Canvas.FramebufferObject`: regresses drag/resize from `33 ms` back to `49 ms` on Intel Wayland `Y_TILED_CCS`.

---

## 5. Export (`copy`, `save`, `OCR`, `QR`)

```mermaid
flowchart LR
    X1["exportCanvas.loadImage (lazy)"] --> X2["exportCanvas.onPaint"]
    X2 --> X3["Canvas.save(.bmp)"]
    X3 --> X4["Go bmp.Decode + applyFrame (parallel)"]
    X4 --> X5["Go encodePNGFast / JPEG / WebP / PDF"]
```

| Stage | Status | Result / Notes |
|---|---|---|
| Go `export.save` (1080p) | **Done** (`8a8e7f0`) | `9.08 → 6.31 ms` (NVMe `btrfs`). |
| Raw cropped `.bmp` handoff | **Done** (`831a665`) | Removed `frameCacheCanvas` and `includeFrame` plumbing; `copy`, `save`, `OCR`, `QR` all export raw cropped images. |
| `export.save` skip PNG round-trip (`jpg`/`pdf`/`webp`) | **Done** (`48f1a20`) | Direct `image.Image → jpeg.Encode` for `jpg`/`pdf` (also drops `magick` on `jpg`) and direct `srcPath` (`.bmp`) → `magick` for frameless `webp`. Measured at 4K `3840×2160` (`n=5`, `p50`, see table below): `flat-ui-4k` `JPG` `643.7 → 233.3 ms` (**`2.76×`**), `PDF` `465.7 → 265.7 ms` (**`1.75×`**), `WebP` `1,401.0 → 954.5 ms` (**`1.47×`**); `complex-4k` `JPG` `1,698.7 → 478.0 ms` (**`3.55×`**), `PDF` `1,836.9 → 492.8 ms` (**`3.73×`**), `WebP` `3,187.1 → 2,066.6 ms` (**`1.54×`**). Trade-off: Go `jpeg.Encode` always strips EXIF/ICC/orientation tags, composites transparency over black, and produces slightly larger flat-UI JPEGs (`234 → 318 KB`) vs `magick` (complex: `3,100 → 3,042 KB`). |
| `computeRoundedRectShadow` downsample (`frame.go`) | **Done** (`48f1a20`) | Downsamples blur mask `2×` when `fullSigma >= 4`, `4×` when `fullSigma >= 8` with bilinear `shadowBuffer.at(x, y)`. Measured at 4K `3840×2160` (`pad=160, r=40, n=5`, `p50`): `shadow=20` (`2×`) `108.8 → 23.6 ms` (**`4.6×`**), `shadow=35` (`4×`) `134.8 → 9.1 ms` (**`14.9×`**), `shadow=60` (`4×`) `188.5 → 9.2 ms` (**`20.6×`**), `shadow=100` (`4×`) `188.2 → 7.7 ms` (**`24.4×`**). Max alpha diff `< 0.59/255` (`0` pixels `> 1/255` out of `2,579,200` sampled per strength). |
| `stripImageMetadata` chunk-level PNG strip | **Done** (`c90ed40`) | Drops ancillary PNG chunks (keeping critical chunks + `tRNS` and trimming bytes after `IEND`) without `png.Decode` / `png.Encode`; also removed dead `writeFormattedImage` / `writeSinglePagePDF`. Measured at 4K `3840×2160` with `tEXt` (`n=5`, `p50`): `flat-ui-4k` `252.3 → 0.121 ms` (**`2,085×`**, `0.17 → 0.15 MB`), `complex-4k` `2,076.9 → 2.540 ms` (**`818×`**, `13.63 → 13.08 MB`). |
| `tools.ocr` / `tools.qr` direct file path (skip BMP→PNG) | **Done** (`9751514`, `4057e6c`) | `prepareToolImagePath()` passes existing `srcPath` (including `.bmp`) straight to `tesseract` / `zbarimg` (and `magick` dark-mode QR retry using temp `os.CreateTemp`), deleting managed temp exports after exit. `tesseract 5.5.5`: `3840×2160` complex `BMP file` `1,987.7 ms` vs `PNG file` `2,804.9 ms` + Go transcode (`stdin` rejected). `zbarimg 0.23.95` (`BMP` vs `PNG + PIL L1`, `n=5`): `400×400` `−2.1 ms`, `800×800` `−6.8 ms`, `1920×1080` `−20.8 ms`, `3840×2160` `−74.8 ms` (larger vs Go transcode). |
| Cold `exportCanvas.loadImage` (4K) | **Open** | `~136–165 ms` on first export/float per image (warm: `0 ms`). |
| `exportCanvas.save(".bmp")` (4K) | **Open** | `~85–109 ms` to write ~31.5 MB uncompressed BMP to `/tmp`. |

### Measured Comparison (4K `3840×2160`, `n=5`, `p50`, `pad=160 r=40 shadow=35 angle=45`)

| Variant | `flat-ui-4k` (old → new) | Speedup | `complex-4k` (old → new) | Speedup |
|---|---:|---:|---:|---:|
| `JPG` frameless (`q=92`) | `643.7 → 233.3 ms` (`234 → 318 KB`) | **2.76×** | `1,698.7 → 478.0 ms` (`3,100 → 3,042 KB`) | **3.55×** |
| `JPG` framed (`q=92`) | `990.7 → 836.7 ms` (`286 → 365 KB`) | **1.18×** | `2,170.4 → 1,144.4 ms` (`3,174 → 3,088 KB`) | **1.90×** |
| `PDF` frameless (`q=92`) | `465.7 → 265.7 ms` (`318 → 318 KB`) | **1.75×** | `1,836.9 → 492.8 ms` (`3,043 → 3,043 KB`) | **3.73×** |
| `WebP` frameless (`q=85`) | `1,401.0 → 954.5 ms` (`36 → 36 KB`) | **1.47×** | `3,187.1 → 2,066.6 ms` (`2,111 → 2,111 KB`) | **1.54×** |

Baseline intermediates (`p50`): `flat-ui-4k` `bmp.Decode 41.4 ms`, `encodePNGFast 145.1 ms` (`0.15 MB`), `applyFrame 117.3 ms`, `framedPNG 281.6 ms` (`0.23 MB`); `complex-4k` `bmp.Decode 27.0 ms`, `encodePNGFast 935.6 ms` (`12.83 MB`), `applyFrame 101.5 ms`, `framedPNG 1,114.0 ms` (`13.11 MB`).

---

## 6. Float / `PinWindow` & Portal DnD

```mermaid
flowchart LR
    F1["pinComposite()"] --> F2["Canvas.save(dux-annotate-pin-*.bmp)"]
    F2 --> F3["pin.open (path + optional frame) → PinWindow (GPU frame)"]
    F3 -->|"Drag out"| F4["portal_transfer: lazy .bmp (+applyFrame) → dux-annotate-dnd-*.png"]
    F3 -->|"Copy / Save"| F5["Go export.copy / save (+applyFrame if framed)"]
```

### Measured Comparison (4K `3840×2048`, `hasFrame=false`)

| Variant | Export + Transcode | `PinWindow` `createObject` | Cold total | Warm total | Speedup |
|---|---:|---:|---:|---:|---:|
| Qt `Canvas.save(".png")` (old, 5.7 MB) | `1,723 ms` | `621 ms` | `2,475 ms` | `2,347 ms` | 1.0× |
| `.bmp` → Go `png.BestSpeed` → `PinWindow` | `110 + 625 = 735 ms` | `651 ms` | `1,593 ms` | `1,387 ms` | 1.7× |
| **Direct `.bmp` + lazy DnD PNG (`e85db9d`)** | **`110 ms`** | **`271 ms`** | **`554 ms`** | **`385 ms`** | **6.1×** |

### Measured Comparison (4K `3812×2140`, `hasFrame=true`, pre-`1b6aac0`)

| Variant | `bmpDone` | `goComposite` | `pinOpen` | Total | Speedup |
|---|---:|---:|---:|---:|---:|
| Go `export.composite` → PNG (cold) | `172 ms` | `604 ms` | `473 ms` | `1,249 ms` | 1.0× |
| Go `export.composite` → PNG (warm) | `110 ms` | `549 ms` | `455 ms` | `1,114 ms` | 1.0× |
| GPU frame, no gradient mask (warm, `n=3`) | `96–118 ms` | `0 ms` | `268–289 ms` | `364–405 ms` | **2.8–3.1×** |
| **GPU frame + `MultiEffect` gradient mask (warm, `n=3`)** | **`109–125 ms`** | **`0 ms`** | **`292–296 ms`** | **`401–417 ms`** | **2.7–2.8×** |

| Stage | Status | Result / Notes |
|---|---|---|
| Frameless float via `.bmp` | **Done** (`e85db9d`) | Uses `dux-annotate-pin-` prefix so `isTempExportFile` never deletes live pin BMPs on Copy/Save. |
| Lazy `.bmp → .png` on portal DnD | **Done** (`e85db9d`, `d8e233b`, `89a232d`) | `portal_transfer.go` transcodes on drag start (and runs `applyFrame` when `frame` is provided), returns `{key, path}` so `Drag.mimeData` also advertises PNG, and defers deleting the temp PNG by `5 minutes` (`dndTempCleanupDelay`) so async upload targets (Discord/browsers) finish reading after drop/`TransferClosed`. Note: pending timers do not fire after `b.Close()`/exit (leaves recent DnD PNGs in `/tmp` until OS cleanup so last-second uploads survive). |
| Framed float (`hasFrame=true`) | **Done** (`d8e233b`) | `pinComposite()` always writes raw `dux-annotate-pin-*.bmp` and passes `frame` to `pin.open`; `PinWindow` renders solid/gradient frames, shadow, and rounded corners on GPU (`pinFrameGradMask` + `MultiEffect` clips `Shape` gradient corners because `Rectangle.clip` does not). Warm 4K total dropped `1,114 → 401–417 ms` (`goComposite 549 → 0 ms`, `pinOpen 455 → 292–296 ms`, pre-`1b6aac0`). |
| `PinWindow` `createObject` (4K BMP) | **Done** (`1b6aac0`) | Fixed 3 root causes: (1) lazy `Drag.imageSource` (only while `dndArmed \|\| isExternalDragging`) eliminated two synchronous 4K BMP decode+downscales on the GUI thread (`createObject` for `256×256` and `updateSize()` for `256×229`); (2) `img.asynchronous: true` moved decode off the GUI thread; (3) `PanelWindow.visible: true` (transparent until `imageLoaded`, `dragArea.enabled: pinWindow.imageLoaded`) + deferring `img.source` until mapped (`_awaitingWindowMap` → `width > 0`) eliminated the duplicate async decode (`status=2 → 1`). Measured (`3812×2140`, `n=3`): `createObject` `244–285 → 6–8 ms`, `updateSize()` `70–74 → 0–1 ms`, `img.status=1` (single decode) `246–286 → 93–122 ms` (`327–380 ms` 2nd decode eliminated). |
| Temp `/tmp/dux-annotate-pin-*.bmp` cleanup | **Done** (`d8bab1c`) | Added `pin.cleanup` IPC. Go guards: `os.TempDir()`, `dux-annotate-pin-` prefix, regular file via `os.Lstat`, not active in `portal_transfer`. QML (`shell.qml`) skips cleanup on `edit-open` or when another live pin references the file. Baseline: 4 floats leaked `+55 MB` (`8.1 → 63 MB`, ~`24 MB`/4K 24-bit BMP on disk vs `~31.5 MB` 32-bit RGBA in RAM); after fix: 2/2 closed 4K BMPs removed immediately while active pin stayed on disk. |

**Rejected:**
- `sourceSize: Qt.size(resizeMax * 2, resizeMax * 2)` (`2400×2400`) on `PinWindow.qml`: with `PreserveAspectFit`, Qt **upscaled** `3840×2048 → 4500×2400` (~43 MB), slowing `createObject` (`271 → 300 ms`) and warm total (`385 → 412 ms`), and hardcoded `* 2` scale.
- Outputting `.bmp` from framed `export.composite`: `golang.org/x/image/bmp` writes 24-bit BMP without alpha, breaking transparent rounded corners and soft shadows.
- Passing `dux-annotate-export-*.bmp` directly to `pin.open`: `isTempExportFile` (`export.go`) deletes that prefix unconditionally (ignoring `deleteTemp`), breaking subsequent Copy/Save/Drag after the first Copy/Save.
- Always transcoding frameless `.bmp → .png` via Go before `pin.open`: saves vs Qt PNG (`625` vs `1,723 ms`), but Go encode + Qt PNG decode still wastes `~1.1 s` compared to direct `.bmp` (`385 ms`).

---

## 7. Backend Support Paths (Measured & Left As-Is)

| Stage | Status | Result / Notes |
|---|---|---|
| `pin.insets` (`dms_insets.go`) | **Rejected** (caching not worth complexity) | `settings.json` (`12.3 KB`, `n=200`, `p50`): direct `0.144 ms` (`p95=0.238 ms`), IPC `0.249 ms` (`p95=0.394 ms`). Runs once per `PinWindow` open; caching/invalidation not justified. |
| `theme.reload()` `2s` poll (`theme.go`) | **Rejected** (`fsnotify` not worth complexity) | `dms-colors.json` (`3.5 KB`): unchanged `os.Stat` + `ModTime` hit `p50=0.002 ms` (`2.0 µs`, `p95=0.004 ms`); changed reload `p50=0.170 ms` (`p95=0.216 ms`). |
| `history.load()` (`history.go`) | **Done** (measured, fast) | `100` items (`16.5 KB`, `20` stale temp entries, `n=50`): `p50=0.351 ms` (`p95=0.485 ms`) at startup. |
| `config.update()` (`config.go`) | **Done** (measured, fast) | Atomic JSON write (`n=50`): `p50=0.261 ms` (`p95=0.402 ms`). |
| `editor.samplePixel` `cachedImg` release | **Rejected** (minor benefit vs new IPC surface) | Keeping `cachedImg` (~32 MB at 4K) until next `editor.open` only matters when the daemon stays alive (e.g. pin open) after closing the editor after using color picker/loupe; adding a new close/clear IPC route and race guards isn't justified yet. |
