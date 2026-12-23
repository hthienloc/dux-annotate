# Testing

```sh
make fmt vet test                             # Format, vet, unit tests (CGO_ENABLED=0)
cd core && CGO_ENABLED=1 go test -race ./...  # Race detector
make build                                    # Release binary with embedded QML
```

## Smoke Checks

- **Export & HiDPI**: `Ctrl+C` / `Ctrl+S` hides immediately (when `closeOn*` is on), removes `/tmp/dux-annotate-export-*.bmp`, sends notification with preview, and keeps exact 1:1 pixel dimensions.
- **Frame composite**: solid/gradient + shadow export quickly and match the editor preview.
- **PinWindow**: `Ctrl+F` opens immediately; wheel zooms, edge-drag docks to pill, portal DnD works.
- **Paste preview & select**: `C` copies stroke and style/size edits affect only the preview; switching to `select` mid-drag re-anchors smoothly without jumping.
- **Zoom**: `Ctrl+Scroll`, `Ctrl+Double-click`, and scrolling the zoom chip all zoom cleanly.
- **Runtime logs**: `make run` has no `WARN scene`, `TypeError`, `ReferenceError`, or binding loops.
