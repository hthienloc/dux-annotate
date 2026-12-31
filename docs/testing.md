# Testing & CI

## Commands

```sh
make fmt vet test                             # Format, vet, unit tests (CGO_ENABLED=0)
make lint                                     # Run golangci-lint v2.14.0
cd core && CGO_ENABLED=1 go test -race ./...  # Race detector
make dev                                      # Fast Go build without embedded UI
make build                                    # Release build with embedded QML
make build QTRUNTIME=1                        # Embed dux-qt-runtime (requires cmake + ninja)
make clean                                    # Remove build and embedded artifacts
```

## CI & Release Workflows

| Workflow | Trigger | Checks / Output |
|---|---|---|
| `.github/workflows/go-ci.yml` | Push (`**`), PR (`master`/`main`) | `gofmt -s`, `go vet`, `golangci-lint`, `go test -v ./...`, `make build` (`CGO_ENABLED=0`) |
| `.github/workflows/prek.yml` | Push, PR (`master`/`main`) | Runs `.pre-commit-config.yaml` hooks via `prek-action` |
| `.github/workflows/release.yml` | Tag `v*` | Runs tests; builds `linux-amd64` / `linux-arm64` (`.tar.gz`, `.gz`, `.sha256`), shell completions tarball, vendored source tarball, and icon asset for GitHub Releases |

## Go Test Suites

Under `core/`:

- **`cmd/dux-annotate/main_test.go`**: IPC param parsing, `DUX_ANNOTATE_SOCKET` override, stdin temp-file handling.
- **`internal/backend/backend_test.go`**: editor open/replay/pixel sampling/transforms, config load/validation/normalization (`normalizeSaveDir`, null prefs), export copy/save (PNG/JPEG/WebP/PDF/grayscale PDF/BMP transcode/`stripExif`/temp cleanup), `encodePNGFast` parity, PNG chunk stripping, history prune/delete/clear, files lazy init/list/stat, theme reload & `fsnotify` dir-recreate recovery, `pin.cleanup` safety, `tools.qr` / `tools.scan` fallbacks, `prepareToolImagePath`, `probeImageSizeBytes`.
- **`internal/backend/dms_test.go`**: DMS preferred service behavior.
- **`internal/backend/frame_test.go`**: hex color parsing, solid/gradient frames, non-finite option handling, downsampled shadow.

## Manual Smoke Checks

- **Export & HiDPI**: `Ctrl+C` / `Ctrl+S` hides immediately (when `closeOn*` is on), removes `/tmp/dux-annotate-export-*.bmp`, sends a notification with preview (except PDF), and preserves exact 1:1 pixel dimensions.
- **Frame composite**: solid/gradient + shadow match the editor preview across PNG/JPEG/WebP/PDF.
- **PinWindow**: `Ctrl+F` opens immediately; wheel zooms, edge-drag docks to pill, portal DnD works, closed pin BMPs are cleaned up.
- **Tools & scan**: `5` copies hex; hold `F` opens loupe; `T` scans region (QR first, OCR fallback); `B`/`M`/`X` toggle backdrop/watermark/annotations; `Del`/`Backspace`/middle-click deletes strokes.
- **Paste preview & select**: `C` copies stroke while keeping the original visible; style/size edits affect only the preview; `Alt`-move drags smoothly without jumping.
- **Zoom**: `Ctrl+Scroll`, `Ctrl+Double-click`, and zoom chip scroll (with `Shift` fine step) all zoom cleanly.
- **Runtime logs**: `make run` emits no `WARN scene`, `TypeError`, `ReferenceError`, or binding loops.
