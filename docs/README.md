# dux-annotate Docs

Concise reference for **dux-annotate** (Go daemon + Quickshell/`dux-qt-runtime` Wayland screenshot annotator).

| Document | Scope |
|---|---|
| [architecture.md](architecture.md) | Go backend modules, IPC routes, frame/export pipeline, defaults |
| [editor-and-ui.md](editor-and-ui.md) | QML layout, rendering model, controls & shortcuts |
| [pipelines.md](pipelines.md) | Pipeline diagrams, benchmarks, open bottlenecks, rejected approaches |
| [testing.md](testing.md) | Build, lint, test commands, and manual smoke checks |

## Commands

```sh
make run              # Dev mode (hot-reload quickshell/)
make fmt vet test     # Format, vet, test Go (CGO_ENABLED=0)
make build            # Release build with embedded QML (run standalone)
make QTRUNTIME=1      # Release build with embedded dux-qt-runtime
sudo make install     # Install binary and desktop entry
```
