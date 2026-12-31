# Editor & UI

## Layout (`quickshell/`)

- **`shell.qml`**: entry point, `Host.files` wiring, and `Quickshell.watchFiles` setup.
- **`Services/`**: `Backend`, `CaptureService`, `ConfigService`, `FilesService`, `HistoryService`, `ThemeService`.
- **`Modules/MainWindow.qml`**: main window, header, shortcuts, toast, modals (`SettingsModal`, `HistoryView`, scan result, shortcuts, file picker).
- **`Modules/HistoryView.qml`**: recent captures drawer (`HistoryActionPill.qml`, `HistoryGridMath.js`, `HistoryThumbTile.qml`).
- **`Modules/Editor/`**: `EditorState`, `EditorCanvas`, `EditorToolbar`, `CropOverlay`, `RadialMenu`, `BackgroundPopover`, `ToolOptionsPopover`, `WatermarkPopover`, and `core/` (`Constants.js`, `CropMath.js`, `DrawingRenderer.js`, `DrawMouseArea.qml`, `Helpers.js`, `InlineTextEditor.qml`, `PalettePresets.js`).
- **`Modules/Floating/PinWindow.qml`**: Wayland layer-shell pin window (wheel zoom, edge-docking pill, GPU frames, portal DnD).
- **`Modules/Settings/`**: `SettingsModal`, `SettingsSidebar`, `SettingsSidebarItem`, `SettingsPage`, `SettingsCard`, `SettingsSectionLabel`, `Settings*Row` primitives, `RadialMenuPreview`, and 10 pages: `General` (`GeneralPage.qml`), `Appearance` (`AppearancePage.qml`), `Motion & A11y` (`MotionA11yPage.qml`), `Tools` (`EditorPage.qml`, includes Toolbar Palette), `Backdrop` (`BackdropPage.qml`), `Watermark` (`WatermarkPage.qml`), `Radial Menu` (`RadialMenuPage.qml`), `Pin` (`PinPage.qml`), `CLI & IPC` (`CliPage.qml`), `About` (`AboutPage.qml`) (plus `ShortcutsData.js` shared with the shortcuts dialog in `MainWindow.qml`).

## Tools (`Constants.js`)

The `eraser` tool was removed; use `Del`/`Backspace` or middle-click on a stroke to delete.

| Tool | Shortcut | Range / Step | Default | Notes |
|---|---|---|---|---|
| `select` | `V`, `Tab` | `1–16 px` | `8` | `Tab` toggles `select` / `lastActiveTool` |
| `pen` | `1` | `1–16 px` | `8` | Thickness |
| `line` | `2` | `1–16 px` | `8` | Thickness |
| `arrow` | `3` | `1–16 px` | `8` | Thickness |
| `rect` | `4` | `1–16 px` | `8` | Thickness |
| `ellipse` | `Q` | `1–16 px` | `8` | Thickness |
| `text` | `W` | `12–96 px` (step `2`) | `36` | Font size |
| `pixelate` | `E` | `4–16 px` (step `2`) | `8` | Intensity (no color) |
| `redact` | `R` | `4–16 px` | `8` | No intensity slider |
| `stamp` (`Step`) | `A` | `1–8 px` | `8` | Stamp size |
| `highlighter` | `S` | `1–16 px` | `8` | Rendered with `4×` scale |
| `spotlight` | `D` | `10–100 %` (step `5`) | `50` | Dimming (no color) |
| `callout` | `Z` | `100–400 %` (step `10`) | `150` | Zoom (border `1–10 px`) |
| `crop` | `Ctrl+X` | `1–40 px` | `8` | No color; shared with scan region |
| `colorpicker` | `5` | `1–40 px` | `8` | Not in `ToolbarToolOrder`; copies hex |

## Rendering Notes

- **Zoom**: `drawingCanvas`, `overlayCanvas`, and `handlesCanvas` stay at `fitScale` (`canvasScale`); zoom uses GPU `Scale { zoomScale }`.
- **Backing store**: all canvases use `Canvas.Image` (do not revert to `Canvas.FramebufferObject`; on Intel Wayland `Y_TILED_CCS` at 4K `scale: 2`, `FBO` regressed `handlesCanvas` frame time).
- **Overlay & handles**: live overlay-safe strokes draw on `overlayCanvas`; selection/hover handles live on the unclipped `handlesCanvas` (while `hs.liveStroke` clips to the crop rect with `effectiveRadius`). Crop and scan regions use Scene Graph `CropOverlay.qml`.
- **Bucketed sizing**: `overlayCanvas` and `handlesCanvas` resize to `128 px` bbox buckets and shrink to `1×1` when idle.
- **Pre-split selected stroke**: while `currentTool === "select"` (and not in paste preview), an overlay-safe `selectedStroke` skips `drawingCanvas` and renders on `handlesCanvas` immediately on selection. `EditorState.selectStrokeForEditing` avoids repainting both canvases when the selection is unchanged and no undo snapshot is pushed.
- **GPU-translated moves**: dragging a whole overlay-safe stroke in `select` mode (`isGpuTranslatingMove`) or `Alt`-moving outside `select` (`isAltGpuMove`) translates `handlesCanvas.x/y` by `dragOffset * canvasScale * zoomScale` with zero mid-drag `onPaint` calls, repainting once on release. `handlesCanvas.onPaint` subtracts `dragOffsetX/Y` while `isGpuTranslatingMove` is active.
- **Paste preview**: `getPastePreviewStroke()` is cached in `EditorState.qml`; while `pastePreviewActive` is true, the original selected stroke remains visible on `drawingCanvas` and style/size/color edits target `copiedStroke`.

## Controls & Shortcuts

### Mouse Button Conventions

- **Left-click**: primary action (draw, select/drag, place pasted stroke).
- **Right-click**: secondary / expand actions (open radial menu, `Shift`+right-click tool options, context menus).
- **Middle-click**: destructive actions (delete stroke under cursor, cancel active paste preview).

| Input | Action |
|---|---|
| `1–4`, `Q/W/E/R`, `A/S/D/Z` | Select drawing tool (see table above) |
| `V` / `Tab` | Select tool (`Tab` toggles `select` / `lastActiveTool`) |
| `5` | Color Picker (copy hex) |
| `T` | Scan QR / OCR (select region) |
| `Ctrl+1..4`, `Ctrl+Q/W/E/R` | Color slots 1–8 |
| `[` / `]` | Tool size / intensity (`±2`); scroll adjusts step (`Shift+Scroll` `±1`) |
| Hold `F` | Magnifier Loupe |
| `B` / `M` / `X` | Toggle backdrop popover / watermark overlay / annotations |
| `Ctrl+Z` / `Ctrl+Shift+Z`, `Ctrl+Y` | Undo / Redo |
| `Ctrl+B` / `Ctrl+I` / `Ctrl+U` | Bold / Italic / Underline text |
| `Shift+Enter` / `Ctrl+Enter` | Insert newline while typing |
| `Ctrl+D` | Duplicate selected stroke |
| `C` | Copy selected stroke for paste preview |
| `Arrow` / `Shift+Arrow` | Nudge selection (`1 px` / `10 px`) |
| `Del` / `Backspace` / Middle-click | Delete selection or middle-clicked stroke (cancels active paste preview) |
| `Ctrl+Drag` | Pan canvas |
| Hold `Alt` | Move stroke with cursor (GPU translate for overlay-safe strokes) |
| Hold `Space` | Peek original image (hides annotations) |
| `Ctrl+Scroll`, `+` / `-`, `Ctrl++` / `Ctrl+-` | Zoom in / out (`Shift+Scroll` on zoom chip uses `1.05×` fine step) |
| `Ctrl+Double-click` (or empty double-click) | Toggle zoom / reset (`select` / `text` for empty double-click) |
| `0`, `Ctrl+0` | Reset zoom |
| `Ctrl+X` | Crop mode (`Shift` + drag for 1:1) |
| `Enter` | Apply active crop or confirm scan region |
| `Esc` | Close modal, cancel scan/pan/paste preview, or deselect |
| `Ctrl+←` / `Ctrl+→` | Rotate 90° left / right |
| `Shift+H` / `Shift+V` | Flip horizontal / vertical |
| `Ctrl+C` / `Ctrl+S` | Copy / Save image |
| `Ctrl+F` | Pin to `PinWindow` |
| `Ctrl+O` / `Ctrl+V` / `Ctrl+H` | Open file / clipboard / history drawer |
