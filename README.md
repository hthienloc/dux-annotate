# Dux Annotate

<div align="center">
  <img src="assets/org.duxlabs.annotate.svg" alt="Dux Annotate" width="128">
  <p>Wayland screenshot annotator built with <a href="https://github.com/duxlabs-dev/dux-qt-runtime">dux-qt-runtime</a> and <a href="https://go.dev/">Go</a>.</p>
  <img src="assets/preview.jpg" alt="Dux Annotate" width="840">
</div>

## Features

Annotate, crop, redact, pixelate, spotlight, callout, backdrop, watermark, pin, color picker, OCR, and QR scan with instant copy/save (PNG, JPEG, WebP, single-page PDF).

## Install

Requires Go and `dux-qt-runtime` at runtime (unless embedded). Optional: `tesseract` (OCR), `zbarimg` (QR), `magick` (WebP export and dark-mode QR retry), `wl-clipboard` (clipboard fallback when DMS and native Wayland clipboard are unavailable).

### GitHub Releases

Download `dux-annotate-linux-amd64.tar.gz` or `dux-annotate-linux-arm64.tar.gz` (plus `.gz`, `.sha256`, shell completions, and vendored source tarball) from [Releases](https://github.com/hthienloc/dux-annotate/releases).

### From Source

```sh
git clone --recurse-submodules https://github.com/hthienloc/dux-annotate.git
cd dux-annotate
make && sudo make install
```

Use `make QTRUNTIME=1` to embed `dux-qt-runtime` (requires `cmake` and `ninja`).

## Usage

```sh
dux-annotate                                      # Show window
dux-annotate open image.png                       # Edit file (or: dux-annotate image.png)
dms screenshot region --stdout | dux-annotate -   # DMS region -> editor
grim -g "$(slurp)" - | dux-annotate -             # grim+slurp -> editor
grim -g "$(slurp)" - | dux-annotate pin -         # grim+slurp -> PinWindow
dux-annotate ipc pin.openClipboard                # Pin clipboard image
dux-annotate restart | kill | version             # Daemon control & version
```

Use `-c <dir>` (or `DUX_ANNOTATE_SHELL_DIR`) to run against an external `quickshell/` directory, and `dux-annotate completion <bash|zsh|fish>` for shell completions.

## Development

```sh
make run              # Dev build with hot-reload quickshell/
make fmt vet test     # Format, vet, and test Go (CGO_ENABLED=0)
make lint             # Run golangci-lint
```

See [docs/README.md](docs/README.md) for architecture, tools/shortcuts, pipelines, IPC, and testing.

## License

MIT
