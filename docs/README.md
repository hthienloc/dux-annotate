# dux-annotate Docs

Reference documentation for **dux-annotate** (Go daemon + Quickshell/`dux-qt-runtime` Wayland screenshot annotator).

## Contents

| Document | Scope |
|---|---|
| [architecture.md](architecture.md) | Backend modules, IPC routes, export/pin flow, config defaults |
| [editor-and-ui.md](editor-and-ui.md) | QML layout, tools & ranges, rendering notes, shortcuts & gestures |
| [pipelines.md](pipelines.md) | Screenshot pipelines, CLI/IPC examples, performance & design decisions |
| [testing.md](testing.md) | Build/lint/test commands, CI & release workflows, test suites, smoke checks |

## Quick Commands

```sh
make run              # Dev build + run against quickshell/ with hot reload
make dev              # Fast Go build without embedded UI
make fmt vet test     # Format, vet, and unit test (CGO_ENABLED=0)
make lint             # Run golangci-lint
make build            # Release build with embedded QML
make QTRUNTIME=1      # Release build with embedded dux-qt-runtime (cmake + ninja)
sudo make install     # Install binary, icon, and desktop entry under PREFIX (/usr/local)
```

Prebuilt Linux binaries (`amd64`, `arm64`), shell completions, and vendored source tarballs are published via GitHub Releases (`.github/workflows/release.yml`).
