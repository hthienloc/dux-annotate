# Testing & Verification

## Automated Checks

Run from the repository root:

```sh
make fmt vet test dev            # Format, vet, unit tests (CGO_ENABLED=0), dev binary
cd core && CGO_ENABLED=1 go test -race ./...  # Race detector
```

Optional QML syntax check:

```sh
qmllint --import disable --unresolved-type disable --unqualified disable --required disable \
  -I quickshell quickshell/shell.qml quickshell/Modules/MainWindow.qml \
  quickshell/Modules/Editor/EditorCanvas.qml quickshell/Modules/Floating/PinWindow.qml
```

## Key Manual Checks

- **Export speed & notifications**: `Ctrl+C` / `Ctrl+S` with `closeOnCopy` / `closeOnSave` enabled hides the window immediately, removes temp `/tmp/dux-annotate-export-*.bmp`, and emits a desktop notification.
- **HiDPI export size**: Exported PNG matches the logical image dimensions (not doubled 2x).
- **Settings reset buttons**: Changing any setting shows the `restart_alt` button; clicking it reverts to the documented default.
- **Zoom & drawing**: Scrolling past 300% zooms around the cursor smoothly; drawing strokes stays responsive.
- **Text & stamps**: Double-click edits existing text; `Ctrl+B/I/U` toggles style; undo/redo reindexes step stamps accurately.
- **Crop & OCR/QR**: Crop preserves prior selection and `Shift` constrains 1:1; OCR/QR are mutually exclusive with crop, retry inverted grayscale for dark-mode QR, toast when empty, and offer `Open` for URLs.
- **PinWindow**: `Ctrl+F` shows without black flash; dragging past a screen edge collapses to an edge-snapped arrow pill that expands on hover; hold-to-DnD exports cleanly.
- **Runtime logs**: `make run` shows no `WARN scene`, `TypeError`, `ReferenceError`, or binding loops.
