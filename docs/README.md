# dux-annotate Docs

Concise reference for **dux-annotate** (Go daemon + Quickshell/`dux-qt-runtime` Wayland screenshot annotator).

| Document | Scope |
|---|---|
| [architecture.md](architecture.md) | Repo layout, Go backend modules, IPC routes, export & notification pipeline, config defaults |
| [editor-and-ui.md](editor-and-ui.md) | QML structure, canvas & rendering model, tools, shortcuts, Settings, PinWindow |
| [testing.md](testing.md) | Smoke gates, manual test checks, and key regression items |
| [cross-cutting-audit.md](cross-cutting-audit.md) | 5-aspect read-only audit (theme hardcodes, sizing, dead code/dups, bugs/lifecycle, UX/a11y/motion) |

## Project Layout

```text
core/
  cmd/dux-annotate/      CLI entrypoint, stdin handling, IPC client
  internal/backend/      Go daemon (config, editor, export, history, notify, portal_transfer, theme, tools, files)
  internal/shellembed/   Embedded QML bundle (release builds)
  internal/qtruntimeembed/ Optional embedded libdux-qt-runtime
quickshell/
  shell.qml              Root Quickshell entrypoint & LazyLoader
  Services/              Singletons (Backend, Capture, Config, Files, History, Theme)
  Modules/
    MainWindow.qml       Main window, header, shortcuts, toast, modals
    HistoryView.qml      Recent captures modal
    Editor/              EditorState, EditorCanvas, EditorToolbar, popovers, RadialMenu
      core/              Constants.js, CropMath.js, DrawingRenderer.js, Helpers.js, PalettePresets.js, DrawMouseArea.qml, InlineTextEditor.qml
    Floating/PinWindow.qml Floating always-on-top pin window (edge-dock pill, Wayland DnD)
    Settings/            SettingsModal, SettingsSidebar, reusable Settings*Row primitives, 7 pages
```

## Common Commands

```sh
make run              # Dev mode (hot-reload quickshell/)
make fmt vet test dev # Format, vet, test Go, rebuild core/bin/dux-annotate
make build            # Release build with embedded QML
make QTRUNTIME=1      # Release build with embedded dux-qt-runtime
```
