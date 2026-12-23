# Editor & UI

## Layers (`quickshell/`)

- **`Services/`**: Singletons wrapping IPC and shared helpers:
  - `Backend.qml` — Unix socket client + pub/sub.
  - `CaptureService.qml` — open/copy/save/OCR/QR helpers (supports optional `notify` flag on copy/save).
  - `ConfigService.qml` — `config` + `prefs`, `configDefaults`, `isConfigModified()`, `isPrefModified()`, `resetConfig()`, `resetPref()`.
  - `FilesService.qml` — directory listing/watching + shared `toFileUri(path)`.
  - `HistoryService.qml` — history list/delete/clear.
  - `ThemeService.qml` — DMS/standalone theme tokens, `springPreset()`.
- **`Modules/Editor/`**:
  - `EditorState.qml` — single state container for image geometry, strokes, undo/redo, transforms, crop, backdrop, and tool options.
  - `EditorCanvas.qml` — GPU-scaled `sourceImage`, `fitScale`-sized `drawingCanvas` & unclipped `overlayCanvas`, and 1:1 `exportCanvas`.
  - `EditorToolbar.qml` / `ToolOptionsPopover.qml` / `BackgroundPopover.qml` / `RadialMenu.qml`.
  - `core/`: JS geometry/rendering libraries kept synchronous for 60–120fps drag & paint (`DrawingRenderer.js`, `Helpers.js`, `CropMath.js`, `Constants.js`, `PalettePresets.js` incl. shared `QuickColors`), plus `DrawMouseArea.qml` and `InlineTextEditor.qml`.
- **`Modules/Settings/`**: `SettingsModal`, `SettingsSidebar`, reusable `Settings*Row` primitives (with per-row `restart_alt` reset button when `modified === true`), and 7 pages (`General`, `Appearance`, `Editor`, `RadialMenu`, `Pin`, `ShortcutsCli`, `About`).
- **`Modules/Floating/PinWindow.qml`**: Wayland layer-shell floating image window with wheel zoom/opacity, hold-to-DnD (`xdg-desktop-portal`), and live edge-docking pill (collapses when dragged past a screen edge, expands on hover).

## Rendering & Performance Model

- **Zoom**: `drawingCanvas` and `overlayCanvas` stay sized to `fitScale`; zooming uses GPU `Scale { zoomScale }` to avoid allocating huge CPU canvas buffers past 300% zoom.
- **Frame & Mask**: Corner radius uses `MultiEffect` (`maskThresholdMin: 0.5, maskSpreadAtMin: 1.0`). Full-board `ElevationShadow` hides during active pan/zoom.
- **Handles & Crop**: Drawn on the unclipped `overlayCanvas` so handles remain visible outside the image bounds.
- **One-shot OCR/QR**: Region scan uses the same drag interaction as crop (mutually exclusive with crop), then shows a toast when empty or a result dialog with an `Open` button when a URL is detected.

## Common Shortcuts

| Shortcut | Action |
|---|---|
| `Tab` | Toggle `select` / `lastActiveTool` |
| `V`, `1..4`, `Q`, `W`, `E`, `R`, `A`, `S`, `D`, `Z` | Select tool |
| `F` / hold `G` | Color Picker (copies hex to clipboard) / Magnifier Loupe |
| `Space` + drag | Pan canvas |
| `Ctrl+X` | Crop mode (`Shift` + drag constrains 1:1) |
| `Ctrl+B` / `Ctrl+I` / `Ctrl+U` | Bold / Italic / Underline text |
| `Ctrl+C` / `Ctrl+S` | Copy / Save (hides immediately + sends D-Bus notification if `closeOn*` enabled) |
| `Ctrl+F` | Pin to floating `PinWindow` |
| `Ctrl+Z` / `Ctrl+Shift+Z` | Undo / Redo |
| `Ctrl+O` / `Ctrl+V` / `Ctrl+H` | Open file / Open clipboard / History |
