package backend

import (
	"fmt"
	"image"
	"image/color"
	"math"
	"runtime"
	"strconv"
	"strings"
	"sync"
)

type frameOptions struct {
	Mode          string
	Pad           int
	Radius        float64
	SolidColor    color.NRGBA
	GradientStart color.NRGBA
	GradientEnd   color.NRGBA
	GradientAngle float64
	Shadow        float64
}

func parseFrameOptions(raw any) (*frameOptions, error) {
	m, ok := raw.(map[string]any)
	if !ok || m == nil {
		return nil, nil
	}
	mode, _ := m["mode"].(string)
	if mode == "" || mode == "none" {
		return nil, nil
	}
	if mode != "solid" && mode != "gradient" {
		return nil, fmt.Errorf("unsupported frame mode: %s", mode)
	}
	opts := &frameOptions{
		Mode:          mode,
		Pad:           max(0, int(math.Round(numParam(m, "pad")))),
		Radius:        max(0, numParam(m, "radius")),
		GradientAngle: numParam(m, "gradientAngle"),
		Shadow:        math.Max(0, math.Min(100, numParam(m, "shadow"))),
	}
	if s, _ := m["solidColor"].(string); s != "" {
		opts.SolidColor = parseHexColor(s, color.NRGBA{R: 0, G: 0, B: 0, A: 255})
	} else {
		opts.SolidColor = color.NRGBA{R: 0, G: 0, B: 0, A: 255}
	}
	if s, _ := m["gradientStart"].(string); s != "" {
		opts.GradientStart = parseHexColor(s, color.NRGBA{R: 102, G: 126, B: 234, A: 255})
	} else {
		opts.GradientStart = color.NRGBA{R: 102, G: 126, B: 234, A: 255}
	}
	if s, _ := m["gradientEnd"].(string); s != "" {
		opts.GradientEnd = parseHexColor(s, color.NRGBA{R: 118, G: 75, B: 162, A: 255})
	} else {
		opts.GradientEnd = color.NRGBA{R: 118, G: 75, B: 162, A: 255}
	}
	return opts, nil
}

func numParam(m map[string]any, key string) float64 {
	var f float64
	switch v := m[key].(type) {
	case float64:
		f = v
	case float32:
		f = float64(v)
	case int:
		return float64(v)
	case int64:
		return float64(v)
	default:
		return 0
	}
	if math.IsNaN(f) || math.IsInf(f, 0) {
		return 0
	}
	return f
}

// parseHexColor parses #RGB, #RRGGBB, or Qt's #AARRGGBB hex format.
func parseHexColor(s string, fallback color.NRGBA) color.NRGBA {
	s = strings.TrimSpace(s)
	s = strings.TrimPrefix(s, "#")
	switch len(s) {
	case 3:
		r, err1 := strconv.ParseUint(s[0:1]+s[0:1], 16, 8)
		g, err2 := strconv.ParseUint(s[1:2]+s[1:2], 16, 8)
		b, err3 := strconv.ParseUint(s[2:3]+s[2:3], 16, 8)
		if err1 != nil || err2 != nil || err3 != nil {
			return fallback
		}
		return color.NRGBA{R: uint8(r), G: uint8(g), B: uint8(b), A: 255}
	case 6:
		v, err := strconv.ParseUint(s, 16, 32)
		if err != nil {
			return fallback
		}
		return color.NRGBA{R: uint8(v >> 16), G: uint8(v >> 8), B: uint8(v), A: 255}
	case 8:
		v, err := strconv.ParseUint(s, 16, 32)
		if err != nil {
			return fallback
		}
		return color.NRGBA{A: uint8(v >> 24), R: uint8(v >> 16), G: uint8(v >> 8), B: uint8(v)}
	default:
		return fallback
	}
}

func roundedRectSDF(px, py, cx, cy, hx, hy, r float64) float64 {
	dx := math.Abs(px-cx) - (hx - r)
	dy := math.Abs(py-cy) - (hy - r)
	ox := math.Max(dx, 0)
	oy := math.Max(dy, 0)
	return math.Hypot(ox, oy) + math.Min(math.Max(dx, dy), 0) - r
}

func roundedRectCoverage(px, py, cx, cy, hx, hy, r float64) float64 {
	d := roundedRectSDF(px, py, cx, cy, hx, hy, r)
	if d <= -0.5 {
		return 1
	}
	if d >= 0.5 {
		return 0
	}
	return 0.5 - d
}

func gaussianKernel1D(sigma float64) []float32 {
	if sigma <= 0 {
		return []float32{1}
	}
	k := int(math.Ceil(3.0 * sigma))
	if k < 1 {
		k = 1
	}
	size := 2*k + 1
	kernel := make([]float32, size)
	denom := 2.0 * sigma * sigma
	var sum float64
	for i := -k; i <= k; i++ {
		v := math.Exp(-float64(i*i) / denom)
		kernel[i+k] = float32(v)
		sum += v
	}
	inv := float32(1.0 / sum)
	for i := range kernel {
		kernel[i] *= inv
	}
	return kernel
}

func parallelRows(h int, fn func(yStart, yEnd int)) {
	workers := runtime.GOMAXPROCS(0)
	if workers < 1 {
		workers = 1
	}
	if workers > h {
		workers = h
	}
	if workers == 1 {
		fn(0, h)
		return
	}
	var wg sync.WaitGroup
	wg.Add(workers)
	for i := 0; i < workers; i++ {
		y0 := i * h / workers
		y1 := (i + 1) * h / workers
		go func(start, end int) {
			defer wg.Done()
			fn(start, end)
		}(y0, y1)
	}
	wg.Wait()
}

type shadowBuffer struct {
	data    []float32
	x0, y0  int
	w, h    int
	opacity float64
}

func (s *shadowBuffer) at(x, y int) float32 {
	if s == nil {
		return 0
	}
	lx := x - s.x0
	ly := y - s.y0
	if lx < 0 || lx >= s.w || ly < 0 || ly >= s.h {
		return 0
	}
	return s.data[ly*s.w+lx]
}

// computeRoundedRectShadow computes the exact separable Gaussian-blurred alpha
// mask of a rounded rectangle shadow matching EditorCanvas.drawFrameShadow.
func computeRoundedRectShadow(totalW, totalH int, pad int, cropW, cropH int, r, strength float64) *shadowBuffer {
	if strength <= 0 {
		return nil
	}
	minSide := float64(min(cropW, cropH))
	opacity := math.Min(0.65, (strength/100.0)*0.55)
	maxBlur := math.Min(48.0, minSide*0.15)
	maxOffset := math.Min(20.0, minSide*0.06)
	blur := (strength / 100.0) * maxBlur
	offsetY := (strength / 100.0) * maxOffset

	sigma := blur / 2.0
	kernel := gaussianKernel1D(sigma)
	k := len(kernel) / 2

	cx := float64(pad) + float64(cropW)/2.0
	cy := float64(pad) + offsetY + float64(cropH)/2.0
	hx := float64(cropW) / 2.0
	hy := float64(cropH) / 2.0

	// Only allocate and evaluate pixels where the shifted rounded rectangle or its Gaussian support is non-zero.
	bx0 := max(0, int(math.Floor(cx-hx))-k-1)
	bx1 := min(totalW, int(math.Ceil(cx+hx))+k+1)
	by0 := max(0, int(math.Floor(cy-hy))-k-1)
	by1 := min(totalH, int(math.Ceil(cy+hy))+k+1)
	bw := bx1 - bx0
	bh := by1 - by0
	if bw <= 0 || bh <= 0 {
		return nil
	}

	mask := make([]float32, bw*bh)
	parallelRows(bh, func(ly0, ly1 int) {
		for ly := ly0; ly < ly1; ly++ {
			py := float64(by0+ly) + 0.5
			row := ly * bw
			for lx := 0; lx < bw; lx++ {
				cov := roundedRectCoverage(float64(bx0+lx)+0.5, py, cx, cy, hx, hy, r)
				if cov > 0 {
					mask[row+lx] = float32(cov)
				}
			}
		}
	})

	if k == 0 {
		return &shadowBuffer{data: mask, x0: bx0, y0: by0, w: bw, h: bh, opacity: opacity}
	}

	// Exact flat-region bounds: inside [midL, midR) the rounded-rect mask is constant across X
	// over the full ±k horizontal kernel; inside [midT, midB) it is constant across Y over ±k.
	// This yields bit-exact results identical to running the full separable convolution.
	midL := int(math.Ceil((cx-hx+r)-float64(bx0))) + k + 1
	midR := int(math.Floor((cx+hx-r)-float64(bx0))) - k - 1
	midT := int(math.Ceil((cy-hy+r)-float64(by0))) + k + 1
	midB := int(math.Floor((cy+hy-r)-float64(by0))) - k - 1
	hasFlatX := midL < midR && midL >= k && midR <= bw-k
	hasFlatY := midT < midB && midT >= k && midB <= bh-k

	convolveH := func(row, lx int) float32 {
		var sum float32
		xMin := lx - k
		xMax := lx + k
		for j := xMin; j <= xMax; j++ {
			if j >= 0 && j < bw {
				sum += mask[row+j] * kernel[j-xMin]
			}
		}
		return sum
	}
	convolveV := func(tmp []float32, ly, lx int) float32 {
		var sum float32
		yMin := ly - k
		yMax := ly + k
		for j := yMin; j <= yMax; j++ {
			if j >= 0 && j < bh {
				sum += tmp[j*bw+lx] * kernel[j-yMin]
			}
		}
		return sum
	}

	tmp := make([]float32, bw*bh)
	parallelRows(bh, func(ly0, ly1 int) {
		for ly := ly0; ly < ly1; ly++ {
			row := ly * bw
			if !hasFlatX {
				for lx := 0; lx < bw; lx++ {
					tmp[row+lx] = convolveH(row, lx)
				}
				continue
			}
			for lx := 0; lx < midL; lx++ {
				tmp[row+lx] = convolveH(row, lx)
			}
			flatVal := mask[row+midL]
			for lx := midL; lx < midR; lx++ {
				tmp[row+lx] = flatVal
			}
			for lx := midR; lx < bw; lx++ {
				tmp[row+lx] = convolveH(row, lx)
			}
		}
	})

	// Reuse mask for the vertical pass output to avoid allocating a third buffer.
	parallelRows(bh, func(ly0, ly1 int) {
		for ly := ly0; ly < ly1; ly++ {
			row := ly * bw
			if hasFlatY && ly >= midT && ly < midB {
				copy(mask[row:row+bw], tmp[row:row+bw])
				continue
			}
			if !hasFlatX {
				for lx := 0; lx < bw; lx++ {
					mask[row+lx] = convolveV(tmp, ly, lx)
				}
				continue
			}
			for lx := 0; lx < midL; lx++ {
				mask[row+lx] = convolveV(tmp, ly, lx)
			}
			flatVal := convolveV(tmp, ly, midL)
			for lx := midL; lx < midR; lx++ {
				mask[row+lx] = flatVal
			}
			for lx := midR; lx < bw; lx++ {
				mask[row+lx] = convolveV(tmp, ly, lx)
			}
		}
	})
	return &shadowBuffer{data: mask, x0: bx0, y0: by0, w: bw, h: bh, opacity: opacity}
}

// applyFrame composites background fill, separable Gaussian-blurred drop shadow,
// and anti-aliased rounded-rect clip around src. Returns src unchanged when opts is nil.
func applyFrame(src image.Image, opts *frameOptions) image.Image {
	if opts == nil || opts.Mode == "" || opts.Mode == "none" {
		return src
	}
	sb := src.Bounds()
	cropW, cropH := sb.Dx(), sb.Dy()
	pad := opts.Pad
	totalW := cropW + pad*2
	totalH := cropH + pad*2
	maxR := float64(min(cropW, cropH)) * 0.5
	r := math.Min(opts.Radius, maxR)

	shadow := computeRoundedRectShadow(totalW, totalH, pad, cropW, cropH, r, opts.Shadow)

	dst := image.NewNRGBA(image.Rect(0, 0, totalW, totalH))
	srcNRGBA, srcIsNRGBA := src.(*image.NRGBA)

	// Precompute linear gradient projection matching EditorCanvas.drawBackgroundFill.
	isGrad := opts.Mode == "gradient"
	gsA := float64(opts.GradientStart.A) / 255.0
	gsR := (float64(opts.GradientStart.R) / 255.0) * gsA
	gsG := (float64(opts.GradientStart.G) / 255.0) * gsA
	gsB := (float64(opts.GradientStart.B) / 255.0) * gsA
	geA := float64(opts.GradientEnd.A) / 255.0
	geR := (float64(opts.GradientEnd.R) / 255.0) * geA
	geG := (float64(opts.GradientEnd.G) / 255.0) * geA
	geB := (float64(opts.GradientEnd.B) / 255.0) * geA
	angleRad := opts.GradientAngle * math.Pi / 180.0
	dxGrad := math.Cos(angleRad) * float64(totalW)
	dyGrad := math.Sin(angleRad) * float64(totalH)
	x1 := float64(totalW)/2.0 - dxGrad/2.0
	y1 := float64(totalH)/2.0 - dyGrad/2.0
	lenSq := dxGrad*dxGrad + dyGrad*dyGrad
	if lenSq <= 0 {
		lenSq = 1
	}

	cx := float64(pad) + float64(cropW)/2.0
	cy := float64(pad) + float64(cropH)/2.0
	hx := float64(cropW) / 2.0
	hy := float64(cropH) / 2.0

	// Fast interior bounding box where rounded-rect coverage is strictly 1.0.
	innerX0 := pad + int(math.Ceil(r)) + 1
	innerX1 := pad + cropW - int(math.Ceil(r)) - 1
	innerY0 := pad + int(math.Ceil(r)) + 1
	innerY1 := pad + cropH - int(math.Ceil(r)) - 1

	parallelRows(totalH, func(y0, y1Row int) {
		for y := y0; y < y1Row; y++ {
			py := float64(y) + 0.5
			inY := y >= pad && y < pad+cropH
			srcY := sb.Min.Y + (y - pad)
			dstRow := y * dst.Stride

			for x := 0; x < totalW; x++ {
				// Fast path: strictly inside the rounded rect with an opaque source pixel.
				if inY && x >= innerX0 && x < innerX1 && y >= innerY0 && y < innerY1 {
					srcX := sb.Min.X + (x - pad)
					var sr, sg, sbVal, sa uint8
					if srcIsNRGBA {
						si := (srcY-sb.Min.Y)*srcNRGBA.Stride + (srcX-sb.Min.X)*4
						sr = srcNRGBA.Pix[si]
						sg = srcNRGBA.Pix[si+1]
						sbVal = srcNRGBA.Pix[si+2]
						sa = srcNRGBA.Pix[si+3]
					} else {
						c := color.NRGBAModel.Convert(src.At(srcX, srcY)).(color.NRGBA)
						sr, sg, sbVal, sa = c.R, c.G, c.B, c.A
					}
					if sa == 255 {
						di := dstRow + x*4
						dst.Pix[di] = sr
						dst.Pix[di+1] = sg
						dst.Pix[di+2] = sbVal
						dst.Pix[di+3] = 255
						continue
					}
				}

				// Background pixel (premultiplied float64, matching Canvas2D gradient interpolation).
				var bgR, bgG, bgB, bgA float64
				if isGrad {
					t := ((float64(x)+0.5-x1)*dxGrad + (py-y1)*dyGrad) / lenSq
					if t < 0 {
						t = 0
					} else if t > 1 {
						t = 1
					}
					invT := 1 - t
					bgA = gsA*invT + geA*t
					bgR = gsR*invT + geR*t
					bgG = gsG*invT + geG*t
					bgB = gsB*invT + geB*t
				} else {
					bgA = float64(opts.SolidColor.A) / 255.0
					bgR = float64(opts.SolidColor.R) / 255.0 * bgA
					bgG = float64(opts.SolidColor.G) / 255.0 * bgA
					bgB = float64(opts.SolidColor.B) / 255.0 * bgA
				}

				outR, outG, outB, outA := bgR, bgG, bgB, bgA

				// Source-over shadow (black at shadow * shadow.opacity).
				if shadow != nil {
					shA := float64(shadow.at(x, y)) * shadow.opacity
					if shA > 0 {
						inv := 1.0 - shA
						outR *= inv
						outG *= inv
						outB *= inv
						outA = shA + outA*inv
					}
				}

				// Source-over rounded-rect clipped foreground pixel.
				if inY && x >= pad && x < pad+cropW {
					cov := roundedRectCoverage(float64(x)+0.5, py, cx, cy, hx, hy, r)
					if cov > 0 {
						srcX := sb.Min.X + (x - pad)
						var sr, sg, sbVal, sa uint8
						if srcIsNRGBA {
							si := (srcY-sb.Min.Y)*srcNRGBA.Stride + (srcX-sb.Min.X)*4
							sr = srcNRGBA.Pix[si]
							sg = srcNRGBA.Pix[si+1]
							sbVal = srcNRGBA.Pix[si+2]
							sa = srcNRGBA.Pix[si+3]
						} else {
							c := color.NRGBAModel.Convert(src.At(srcX, srcY)).(color.NRGBA)
							sr, sg, sbVal, sa = c.R, c.G, c.B, c.A
						}
						fgA := (float64(sa) / 255.0) * cov
						if fgA > 0 {
							inv := 1.0 - fgA
							outR = (float64(sr)/255.0)*fgA + outR*inv
							outG = (float64(sg)/255.0)*fgA + outG*inv
							outB = (float64(sbVal)/255.0)*fgA + outB*inv
							outA = fgA + outA*inv
						}
					}
				}

				di := dstRow + x*4
				if outA > 0 {
					dst.Pix[di] = uint8(math.Round(math.Min(1, outR/outA) * 255.0))
					dst.Pix[di+1] = uint8(math.Round(math.Min(1, outG/outA) * 255.0))
					dst.Pix[di+2] = uint8(math.Round(math.Min(1, outB/outA) * 255.0))
					dst.Pix[di+3] = uint8(math.Round(math.Min(1, outA) * 255.0))
				}
			}
		}
	})

	return dst
}
