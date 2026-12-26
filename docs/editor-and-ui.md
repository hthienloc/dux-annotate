# Editor & UI

## Layout (`quickshell/`)

- **`Services/`**: `Backend`, `CaptureService`, `ConfigService`, `FilesService`, `HistoryService`, `ThemeService`.
- **`Modules/MainWindow.qml`**: main window, header, shortcuts, toast, modals.
- **`Modules/HistoryView.qml`**: recent captures modal.
- **`Modules/Editor/`**: `EditorState`, `EditorCanvas`, `EditorToolbar`, popovers, `RadialMenu`, and `core/` (`Constants.js`, `CropMath.js`, `DrawingRenderer.js`, `Helpers.js`, `PalettePresets.js`, `DrawMouseArea.qml`, `InlineTextEditor.qml`).
- **`Modules/Floating/PinWindow.qml`**: Wayland layer-shell pin window with wheel zoom/opacity, edge-docking pill, and portal DnD.
- **`Modules/Settings/`**: `SettingsModal`, `SettingsSidebar`, reusable `Settings*Row` primitives, and 10 pages (`General`, `Appearance`, `MotionA11y`, `Editor`, `Backdrop`, `Watermark`, `RadialMenu`, `Pin`, `Cli`, `About`).

## Rendering Notes

- **Zoom**: `drawingCanvas` and `overlayCanvas` stay at `fitScale`; zoom uses GPU `Scale { zoomScale }`.
- **Handles & Crop**: drawn on the unclipped `overlayCanvas` so handles remain interactive outside canvas bounds.
- **Paste Preview**: when `pastePreviewActive && copiedStroke`, color, style, and size edits target `copiedStroke` without mutating the source stroke.

## Controls & Shortcuts

| Input | Action |
|---|---|
| `Tab` | Toggle `select` / `lastActiveTool` |
| `V`, `1..4`, `Q`, `W`, `E`, `R`, `A`, `S`, `D`, `Z` | Select tool |
| `Ctrl+1..4`, `Ctrl+Q/W/E/R` | Color slots |
| `Ctrl+Scroll` / scroll zoom chip | Zoom (`Shift` for fine step) |
| `Ctrl+Drag` | Pan canvas |
| Hold `Alt` (with stroke selected) | Move selected stroke with cursor (no click/drag needed) |
| `Ctrl+Double-click` | Toggle zoom / reset |
| Hold `Space` | Peek original image |
| `F` / hold `G` | Color Picker / Magnifier Loupe |
| `B` | Toggle backdrop |
| `C` (with stroke selected) | Copy stroke for paste preview |
| `Ctrl+X` | Crop mode (`Shift` + drag for 1:1) |
| `Ctrl+B` / `Ctrl+I` / `Ctrl+U` | Bold / Italic / Underline text |
| `Ctrl+C` / `Ctrl+S` | Copy / Save |
| `Ctrl+F` | Pin to `PinWindow` |
| `Ctrl+Z` / `Ctrl+Shift+Z` | Undo / Redo |
| `Ctrl+O` / `Ctrl+V` / `Ctrl+H` | Open file / clipboard / history |
