# Dux Annotate

<div align="center">
  <img src="assets/org.duxlabs.annotate.svg" alt="Dux Annotate" width="128">
  <p>Wayland screenshot annotator built with <a href="https://github.com/duxlabs-dev/dux-qt-runtime">dux-qt-runtime</a> and <a href="https://go.dev/">Go</a>.</p>
  <img src="assets/preview.jpg" alt="Dux Annotate" width="840">
</div>

## Features

Annotate, crop, redact, backdrop, watermark, pin, OCR, and QR scan with instant copy/save & native PDF export.

## Install

Requires Go and `dux-qt-runtime`. Optional: `tesseract`, `zbarimg`, `magick`, `wl-clipboard`.

```bash
git clone --recurse-submodules https://github.com/hthienloc/dux-annotate.git
cd dux-annotate
make && sudo make install
```

Use `make QTRUNTIME=1` to embed `dux-qt-runtime`.

## Usage

```bash
dux-annotate                               # Show window
dux-annotate image.png                     # Edit file
grim -g "$(slurp)" - | dux-annotate -      # Pipe to editor
grim -g "$(slurp)" - | dux-annotate pin -  # Pipe to Pin
dux-annotate ipc pin.openClipboard         # Pin clipboard
dux-annotate restart | kill
```

Dev mode (hot reload): `make run` · Checks: `make fmt vet test` · Docs: [docs/README.md](docs/README.md)

## License

MIT
