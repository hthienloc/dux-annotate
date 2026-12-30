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

## Performance

Measured on Fedora 45 / niri Wayland (`1920×1080 @ 2×`, median of 3 runs for 1080p/4K and 2 runs for 8K; process-tree memory via `/proc/<pid>/{status,smaps_rollup}`, excluding GPU VRAM):

| Image | App | Open Time | PSS | Private Anon |
|---|---|---:|---:|---:|
| **1080p** | `dux-annotate` (warm daemon) | **520 ms** | 195.7 MiB | 110.4 MiB |
| **1080p** | `dux-annotate` (cold) | 1,761 ms | 149.0 MiB | 89.1 MiB |
| **1080p** | `satty` 0.20.0 (native) | 847 ms | 116.3 MiB | 56.3 MiB |
| **1080p** | `Gradia` 1.14.0 (Flatpak) | 2,646 ms | 295.9 MiB | 196.2 MiB |
| **4K** | `dux-annotate` (warm daemon) | **527 ms** | 219.3 MiB | 135.2 MiB |
| **4K** | `dux-annotate` (cold) | 1,663 ms | 170.4 MiB | 110.4 MiB |
| **4K** | `satty` 0.20.0 (native) | 965 ms | 134.0 MiB | 74.1 MiB |
| **4K** | `Gradia` 1.14.0 (Flatpak) | 2,625 ms | 318.3 MiB | 219.6 MiB |
| **8K** | `dux-annotate` (warm daemon) | **515 ms** | 315.4 MiB | 229.9 MiB |
| **8K** | `dux-annotate` (cold) | 1,562 ms | 265.9 MiB | 205.6 MiB |
| **8K** | `satty` 0.20.0 (native) | 1,572 ms | 205.3 MiB | 145.3 MiB |
| **8K** | `Gradia` 1.14.0 (Flatpak) | 2,635 ms | 529.7 MiB | 430.6 MiB |

*Note: `Gradia` was measured using the official Flathub Flatpak package. `dux-annotate` (warm) keeps its daemon running in the background (`dux-annotate run --hidden`), opening images in ~0.52 s flat from 1080p to 8K.*

## Development

```sh
make run              # Dev build with hot-reload quickshell/
make fmt vet test     # Format, vet, and test Go (CGO_ENABLED=0)
make lint             # Run golangci-lint
```

See [docs/README.md](docs/README.md) for architecture, tools/shortcuts, pipelines, IPC, and testing.

## License

MIT
