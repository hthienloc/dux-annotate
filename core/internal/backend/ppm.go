package backend

import (
	"bufio"
	"errors"
	"fmt"
	"image"
	"image/color"
	"io"
	"strconv"
)

const maxPPMDim = 1 << 15

func init() {
	image.RegisterFormat("ppm", "P6", decodePPM, decodePPMConfig)
}

func isPPMWhitespace(b byte) bool {
	return b == ' ' || b == '\t' || b == '\r' || b == '\n'
}

// readPPMToken skips leading whitespace and '#' comments, then reads one token
// and leaves the single trailing delimiter byte to be inspected by the caller.
func readPPMToken(br *bufio.Reader) (string, byte, error) {
	for {
		b, err := br.ReadByte()
		if err != nil {
			return "", 0, err
		}
		if isPPMWhitespace(b) {
			continue
		}
		if b == '#' {
			for {
				c, err := br.ReadByte()
				if err != nil {
					return "", 0, err
				}
				if c == '\n' {
					break
				}
			}
			continue
		}
		tok := []byte{b}
		for {
			c, err := br.ReadByte()
			if err != nil {
				return "", 0, err
			}
			if isPPMWhitespace(c) {
				return string(tok), c, nil
			}
			if c == '#' {
				if err := br.UnreadByte(); err != nil {
					return "", 0, err
				}
				return string(tok), 0, nil
			}
			tok = append(tok, c)
			if len(tok) > 32 {
				return "", 0, errors.New("ppm: header token too long")
			}
		}
	}
}

func readPPMHeader(r io.Reader) (width, height int, br *bufio.Reader, err error) {
	if existing, ok := r.(*bufio.Reader); ok {
		br = existing
	} else {
		br = bufio.NewReader(r)
	}
	magic, _, err := readPPMToken(br)
	if err != nil {
		return 0, 0, nil, fmt.Errorf("ppm: read magic: %w", err)
	}
	if magic != "P6" {
		return 0, 0, nil, fmt.Errorf("ppm: unsupported magic %q", magic)
	}
	wTok, _, err := readPPMToken(br)
	if err != nil {
		return 0, 0, nil, fmt.Errorf("ppm: read width: %w", err)
	}
	hTok, _, err := readPPMToken(br)
	if err != nil {
		return 0, 0, nil, fmt.Errorf("ppm: read height: %w", err)
	}
	mTok, delim, err := readPPMToken(br)
	if err != nil {
		return 0, 0, nil, fmt.Errorf("ppm: read maxval: %w", err)
	}
	width, err = strconv.Atoi(wTok)
	if err != nil || width <= 0 || width > maxPPMDim {
		return 0, 0, nil, fmt.Errorf("ppm: invalid width %q", wTok)
	}
	height, err = strconv.Atoi(hTok)
	if err != nil || height <= 0 || height > maxPPMDim {
		return 0, 0, nil, fmt.Errorf("ppm: invalid height %q", hTok)
	}
	maxVal, err := strconv.Atoi(mTok)
	if err != nil || maxVal != 255 {
		return 0, 0, nil, fmt.Errorf("ppm: unsupported maxval %q", mTok)
	}
	// If maxval was followed immediately by '#', consume up to the newline ending the comment.
	if delim == 0 {
		for {
			c, err := br.ReadByte()
			if err != nil {
				return 0, 0, nil, fmt.Errorf("ppm: read header comment: %w", err)
			}
			if c == '\n' {
				break
			}
		}
	}
	return width, height, br, nil
}

func decodePPMConfig(r io.Reader) (image.Config, error) {
	w, h, _, err := readPPMHeader(r)
	if err != nil {
		return image.Config{}, err
	}
	return image.Config{
		ColorModel: color.RGBAModel,
		Width:      w,
		Height:     h,
	}, nil
}

func decodePPM(r io.Reader) (image.Image, error) {
	w, h, br, err := readPPMHeader(r)
	if err != nil {
		return nil, err
	}
	img := image.NewRGBA(image.Rect(0, 0, w, h))
	row := make([]byte, w*3)
	for y := range h {
		if _, err := io.ReadFull(br, row); err != nil {
			return nil, fmt.Errorf("ppm: read row %d: %w", y, err)
		}
		dst := img.Pix[y*img.Stride : y*img.Stride+w*4]
		for x := range w {
			si, di := x*3, x*4
			dst[di+0] = row[si+0]
			dst[di+1] = row[si+1]
			dst[di+2] = row[si+2]
			dst[di+3] = 0xFF
		}
	}
	return img, nil
}
