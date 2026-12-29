package backend

import (
	"image"
	"image/color"
	"math"
	"testing"
)

func TestParseHexColor(t *testing.T) {
	cases := []struct {
		in   string
		want color.NRGBA
	}{
		{"#ff0000", color.NRGBA{R: 255, G: 0, B: 0, A: 255}},
		{"#0f0", color.NRGBA{R: 0, G: 255, B: 0, A: 255}},
		{"#800000ff", color.NRGBA{R: 0, G: 0, B: 255, A: 128}},
	}
	for _, tc := range cases {
		got := parseHexColor(tc.in, color.NRGBA{})
		if got != tc.want {
			t.Errorf("parseHexColor(%q) = %+v, want %+v", tc.in, got, tc.want)
		}
	}
}

func TestApplyFrameSolidAndShadow(t *testing.T) {
	src := image.NewNRGBA(image.Rect(0, 0, 120, 80))
	for y := 0; y < 80; y++ {
		for x := 0; x < 120; x++ {
			src.SetNRGBA(x, y, color.NRGBA{R: 255, G: 255, B: 255, A: 255})
		}
	}

	opts, err := parseFrameOptions(map[string]any{
		"mode":       "solid",
		"pad":        20,
		"radius":     12,
		"solidColor": "#204080",
		"shadow":     60,
	})
	if err != nil {
		t.Fatalf("parseFrameOptions error: %v", err)
	}
	out := applyFrame(src, opts)
	b := out.Bounds()
	if b.Dx() != 160 || b.Dy() != 120 {
		t.Fatalf("got %dx%d, want 160x120", b.Dx(), b.Dy())
	}

	// Far corner should show solid background color.
	corner := color.NRGBAModel.Convert(out.At(0, 0)).(color.NRGBA)
	if corner.R != 0x20 || corner.G != 0x40 || corner.B != 0x80 || corner.A != 255 {
		t.Errorf("corner = %+v, want #204080", corner)
	}

	// Center pixel should be the original opaque white image.
	center := color.NRGBAModel.Convert(out.At(80, 60)).(color.NRGBA)
	if center.R != 255 || center.G != 255 || center.B != 255 || center.A != 255 {
		t.Errorf("center = %+v, want white", center)
	}

	// Just below the image bottom edge should be darkened by the drop shadow.
	below := color.NRGBAModel.Convert(out.At(80, 102)).(color.NRGBA)
	if below.B >= corner.B {
		t.Errorf("expected shadow darkening below image: below=%+v corner=%+v", below, corner)
	}
}

func TestApplyFrameGradientNoShadow(t *testing.T) {
	src := image.NewNRGBA(image.Rect(0, 0, 40, 40))
	opts, err := parseFrameOptions(map[string]any{
		"mode":          "gradient",
		"pad":           10,
		"radius":        0,
		"gradientStart": "#000000",
		"gradientEnd":   "#ffffff",
		"gradientAngle": 0,
		"shadow":        0,
	})
	if err != nil {
		t.Fatalf("parseFrameOptions error: %v", err)
	}
	out := applyFrame(src, opts)
	left := color.NRGBAModel.Convert(out.At(0, 30)).(color.NRGBA)
	right := color.NRGBAModel.Convert(out.At(59, 30)).(color.NRGBA)
	if right.R <= left.R {
		t.Errorf("expected horizontal gradient left < right: left=%+v right=%+v", left, right)
	}
}

func TestParseFrameOptionsNonFinite(t *testing.T) {
	opts, err := parseFrameOptions(map[string]any{
		"mode":          "gradient",
		"pad":           math.NaN(),
		"radius":        math.Inf(1),
		"gradientAngle": math.Inf(-1),
		"shadow":        math.NaN(),
	})
	if err != nil {
		t.Fatalf("parseFrameOptions error: %v", err)
	}
	if opts.Pad != 0 || opts.Radius != 0 || opts.GradientAngle != 0 || opts.Shadow != 0 {
		t.Fatalf("expected non-finite params to clamp to 0, got %+v", opts)
	}
}

func TestComputeRoundedRectShadowDownsampled(t *testing.T) {
	// minSide=320: maxBlur=48, so shadow=20 -> fullSigma=4.8 (scale=2), shadow=60 -> fullSigma=14.4 (scale=4).
	for _, tc := range []struct {
		strength  float64
		wantScale int
	}{
		{20, 2},
		{60, 4},
	} {
		sb := computeRoundedRectShadow(400, 400, 40, 320, 320, 20, tc.strength)
		if sb == nil {
			t.Fatalf("strength=%v: nil shadowBuffer", tc.strength)
		}
		if sb.scale != tc.wantScale {
			t.Errorf("strength=%v: scale=%d, want %d", tc.strength, sb.scale, tc.wantScale)
		}
		// Out-of-bounds reads must return 0 and interior center must be 1.0.
		if got := sb.at(-5, -5); got != 0 {
			t.Errorf("strength=%v: oob at(-5,-5)=%v, want 0", tc.strength, got)
		}
		if got := sb.at(200, 200); got < 0.99 || got > 1.001 {
			t.Errorf("strength=%v: interior at(200,200)=%v, want ~1.0", tc.strength, got)
		}
		// Edge band should smoothly interpolate between 0 and 1.
		edge := sb.at(38, 200)
		if edge <= 0 || edge >= 1 {
			t.Errorf("strength=%v: edge at(38,200)=%v, want strictly in (0,1)", tc.strength, edge)
		}
	}
}
