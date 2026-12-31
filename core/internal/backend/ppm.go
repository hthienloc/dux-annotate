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

const (
	maxPPMDim         = 1 << 15
	maxPPMPixels      = 1 << 26 // 64 MP cap (~256 MiB RGBA) prevents header allocation bombs.
	maxPPMHeaderBytes = 64 << 10
)

func init() {
	for _, magic := range []string{"P6 ", "P6\t", "P6\r", "P6\n", "P6\v", "P6\f", "P6#"} {
		image.RegisterFormat("ppm", magic, decodePPM, decodePPMConfig)
	}
}

func isPPMWhitespace(b byte) bool {
	return b == ' ' || b == '\t' || b == '\r' || b == '\n' || b == '\v' || b == '\f'
}

// IsPPM reports whether raw begins with a binary P6 PPM magic followed by whitespace or '#'.
func IsPPM(raw []byte) bool {
	return len(raw) >= 3 && raw[0] == 'P' && raw[1] == '6' && (isPPMWhitespace(raw[2]) || raw[2] == '#')
}

func readPPMByte(br *bufio.Reader, remaining *int) (byte, error) {
	if *remaining <= 0 {
		return 0, errors.New("ppm: header exceeds limit")
	}
	b, err := br.ReadByte()
	if err != nil {
		return 0, err
	}
	*remaining--
	return b, nil
}

// skipPPMComment consumes bytes until '\n' (not '\r') so CRLF endings do not leave '\n' as pixel data.
func skipPPMComment(br *bufio.Reader, remaining *int) error {
	for {
		c, err := readPPMByte(br, remaining)
		if err != nil {
			return err
		}
		if c == '\n' {
			return nil
		}
	}
}

// readPPMToken skips leading whitespace and '#' comments, then reads one token
// and returns its single trailing delimiter byte ('#' when unread).
func readPPMToken(br *bufio.Reader, remaining *int) (string, byte, error) {
	for {
		b, err := readPPMByte(br, remaining)
		if err != nil {
			return "", 0, err
		}
		if isPPMWhitespace(b) {
			continue
		}
		if b == '#' {
			if err := skipPPMComment(br, remaining); err != nil {
				return "", 0, err
			}
			continue
		}
		tok := []byte{b}
		for {
			c, err := readPPMByte(br, remaining)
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
				*remaining++
				return string(tok), '#', nil
			}
			tok = append(tok, c)
			if len(tok) > 32 {
				return "", 0, errors.New("ppm: header token too long")
			}
		}
	}
}

// parsePPMUint accepts plain decimal digits only (strconv.Atoi would also allow a sign).
func parsePPMUint(tok string) (int, error) {
	for i := range len(tok) {
		if tok[i] < '0' || tok[i] > '9' {
			return 0, fmt.Errorf("invalid integer %q", tok)
		}
	}
	return strconv.Atoi(tok)
}

func readPPMHeader(r io.Reader) (width, height int, br *bufio.Reader, err error) {
	if existing, ok := r.(*bufio.Reader); ok {
		br = existing
	} else {
		br = bufio.NewReader(r)
	}
	remaining := maxPPMHeaderBytes
	magic, _, err := readPPMToken(br, &remaining)
	if err != nil {
		return 0, 0, nil, fmt.Errorf("ppm: read magic: %w", err)
	}
	if magic != "P6" {
		return 0, 0, nil, fmt.Errorf("ppm: unsupported magic %q", magic)
	}
	wTok, _, err := readPPMToken(br, &remaining)
	if err != nil {
		return 0, 0, nil, fmt.Errorf("ppm: read width: %w", err)
	}
	hTok, _, err := readPPMToken(br, &remaining)
	if err != nil {
		return 0, 0, nil, fmt.Errorf("ppm: read height: %w", err)
	}
	mTok, delim, err := readPPMToken(br, &remaining)
	if err != nil {
		return 0, 0, nil, fmt.Errorf("ppm: read maxval: %w", err)
	}
	width, err = parsePPMUint(wTok)
	if err != nil || width <= 0 || width > maxPPMDim {
		return 0, 0, nil, fmt.Errorf("ppm: invalid width %q", wTok)
	}
	height, err = parsePPMUint(hTok)
	if err != nil || height <= 0 || height > maxPPMDim {
		return 0, 0, nil, fmt.Errorf("ppm: invalid height %q", hTok)
	}
	if int64(width)*int64(height) > maxPPMPixels {
		return 0, 0, nil, fmt.Errorf("ppm: image too large (%dx%d)", width, height)
	}
	maxVal, err := parsePPMUint(mTok)
	if err != nil || maxVal != 255 {
		return 0, 0, nil, fmt.Errorf("ppm: unsupported maxval %q", mTok)
	}
	if delim == '#' {
		if err := skipPPMComment(br, &remaining); err != nil {
			return 0, 0, nil, fmt.Errorf("ppm: read header comment: %w", err)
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
