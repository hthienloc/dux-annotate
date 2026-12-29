.pragma library

// Selection and threshold constants
const selectionThresholdBase = 12;
const ocrSelectionPadding = 8;
const stampSelectThresholdOffset = 6;
const rectSelectionPadding = 5;
const calloutSelectionPadding = 5;

// Tool multipliers and scales
const highlighterScale = 4.0;
const stampRadiusMultiplier = 5.0;
const stampTextFontSizeMultiplier = 1.2;
const stampTextOffsetMultiplier = 0.1;
const textPaddingMultiplierX = 0.3;
const textPaddingMultiplierY = 0.15;

// Tool metadata: display (icon, label, shortLabel, shortcut) and intensity ranges
const ToolMetadata = {
    select: {
        icon: "arrow_selector_tool",
        label: "Select",
        shortcut: "V",
        min: 1,
        max: 16,
        step: 1,
        unit: "px",
        defaultValue: 8,
        sliderLabel: "Thickness"
    },
    pen: {
        icon: "edit",
        label: "Pen",
        shortcut: "1",
        min: 1,
        max: 16,
        step: 1,
        unit: "px",
        defaultValue: 8,
        sliderLabel: "Thickness",
        previewType: "thickness"
    },
    line: {
        icon: "pen_size_2",
        label: "Line",
        shortcut: "2",
        min: 1,
        max: 16,
        step: 1,
        unit: "px",
        defaultValue: 8,
        sliderLabel: "Thickness",
        previewType: "thickness"
    },
    arrow: {
        icon: "north_east",
        label: "Arrow",
        shortcut: "3",
        min: 1,
        max: 16,
        step: 1,
        unit: "px",
        defaultValue: 8,
        sliderLabel: "Thickness",
        previewType: "thickness"
    },
    rect: {
        icon: "rectangle",
        label: "Rectangle",
        shortcut: "4",
        min: 1,
        max: 16,
        step: 1,
        unit: "px",
        defaultValue: 8,
        sliderLabel: "Thickness",
        previewType: "thickness"
    },
    ellipse: {
        icon: "circle",
        label: "Ellipse",
        shortcut: "Q",
        min: 1,
        max: 16,
        step: 1,
        unit: "px",
        defaultValue: 8,
        sliderLabel: "Thickness",
        previewType: "thickness"
    },
    highlighter: {
        icon: "ink_highlighter",
        label: "Highlighter",
        shortcut: "S",
        min: 1,
        max: 16,
        step: 1,
        unit: "px",
        defaultValue: 8,
        sliderLabel: "Thickness",
        previewType: "thickness",
        previewMultiplier: 4
    },
    redact: {
        icon: "ad_off",
        label: "Redact",
        shortcut: "R",
        min: 4,
        max: 16,
        step: 1,
        unit: "px",
        defaultValue: 8,
        sliderLabel: "Intensity",
        previewType: "thickness"
    },
    stamp: {
        icon: "counter_1",
        label: "Step",
        shortcut: "A",
        min: 1,
        max: 8,
        step: 1,
        unit: "px",
        defaultValue: 8,
        sliderLabel: "Stamp Size",
        previewType: "thickness",
        previewMultiplier: 10
    },
    text: {
        icon: "title",
        label: "Text",
        shortcut: "W",
        min: 12,
        max: 96,
        step: 2,
        unit: "px",
        defaultValue: 36,
        sliderLabel: "Font Size",
        previewType: "none"
    },
    pixelate: {
        icon: "blur_on",
        label: "Pixelate",
        shortcut: "E",
        min: 4,
        max: 16,
        step: 2,
        unit: "px",
        defaultValue: 16,
        sliderLabel: "Intensity",
        previewType: "none",
        previewMultiplier: 3,
        previewClampMin: 6,
        previewClampMax: 480
    },
    spotlight: {
        icon: "highlight",
        label: "Spotlight",
        shortcut: "D",
        min: 10,
        max: 100,
        step: 5,
        unit: "%",
        defaultValue: 50,
        sliderLabel: "Dimming",
        previewType: "none"
    },
    callout: {
        icon: "zoom_in",
        label: "Callout",
        shortcut: "Z",
        min: 100,
        max: 400,
        step: 10,
        unit: "%",
        defaultValue: 150,
        sliderLabel: "Zoom",
        previewType: "none",
        borderWidthMin: 1,
        borderWidthMax: 10
    },
    eraser: {
        icon: "auto_fix_normal",
        label: "Eraser",
        shortcut: "T",
        min: 1,
        max: 40,
        step: 1,
        unit: "px",
        defaultValue: 8,
        sliderLabel: "Thickness",
        previewType: "thickness"
    },
    crop: {
        icon: "crop",
        label: "Crop",
        shortcut: "Ctrl+X",
        min: 1,
        max: 40,
        step: 1,
        unit: "px",
        defaultValue: 8,
        sliderLabel: "Thickness"
    },
    colorpicker: {
        icon: "colorize",
        label: "Color Picker",
        shortLabel: "Picker",
        shortcut: "F",
        min: 1,
        max: 40,
        step: 1,
        unit: "px",
        defaultValue: 8,
        sliderLabel: "Thickness"
    }
};

const ToolbarToolOrder = [
    "select", "pen", "line", "arrow", "rect", "ellipse",
    "text", "pixelate", "redact", "stamp", "highlighter",
    "spotlight", "callout", "crop"
];

function getToolMeta(tool) {
    return ToolMetadata[tool] || ToolMetadata.pen;
}

function toolSupportsColor(tool) {
    return tool !== "pixelate" && tool !== "spotlight" && tool !== "eraser" && tool !== "select" && tool !== "crop";
}

// EditorState intensity property mapping (ranges unified with ToolMetadata)
const EditorIntensityConfig = {
    text:      { prop: "textFontSize",       scale: 1 },
    pixelate:  { prop: "pixelateIntensity",  scale: 1 },
    redact:    { prop: "pixelateIntensity",  scale: 1 },
    spotlight: { prop: "spotlightIntensity", scale: 1 },
    callout:   { prop: "calloutZoom",        scale: 100 },
    _default:  { prop: "strokeWidth",        scale: 1 }
};

function getIntensityConfig(tool) {
    const cfg = EditorIntensityConfig[tool] || EditorIntensityConfig._default;
    const meta = getToolMeta(tool);
    return { prop: cfg.prop, min: meta.min, max: meta.max, scale: cfg.scale };
}

function clampIntensity(tool, val) {
    const cfg = getIntensityConfig(tool);
    return Math.max(cfg.min, Math.min(cfg.max, Math.round(val)));
}

// Default radial menu preset tools
const defaultRadialTools = ["pen", "arrow", "rect", "highlighter", "ellipse", "stamp", "redact", "pixelate"];
const defaultRadialColors = ["primary", "primary", "primary", "primary", "primary", "primary", "#000000", "#ffffff"];

// Selection resize handles
const selectionHandleSize = 12;

// Text speech bubble configuration
const textBubblePaddingMultiplierX = 0.5;
const textBubblePaddingMultiplierY = 0.3;
const textBubbleDefaultRadius = 8;
const textBubbleMinRadius = 8;
const textBubbleDragThreshold = 10;

// Text rendering constants
const textLineHeightMultiplier = 1.35;  // line-height relative to font size

// Callout auto-placement & defaults
const calloutAutoPlacementMargin = 50;  // px gap from source rect when auto-placing callout dest
const calloutDefaultBorderWidth = 2;
const calloutDefaultLinkLines = 2;      // 2 = linked pair, 1/false = single line

// Selection & UI geometry
const rotationKnobOffset = 24;
const luminanceLightThreshold = 0.55;
const pixelateRandomSeedMax = 2147483647;

// Zoom bounds & wheel factors
const zoomMin = 0.25;
const zoomMax = 6.0;
const zoomStepFactor = 1.15;
const zoomFineStepFactor = 1.05;

// Watermark limits
const watermarkMinOpacity = 5;
const watermarkMaxOpacity = 100;
const watermarkMinScale = 1;
const watermarkMaxScale = 10;
const watermarkMinTextScale = 0.01;
const watermarkMaxTextScale = 0.12;

// Frame and shadow parity constants (keep in sync with core/internal/backend/constants.go).
const defaultFrameSolidColor = "#1e1e2e";
const defaultFrameGradientStart = "#667eea";
const defaultFrameGradientEnd = "#764ba2";
const defaultFrameGradientAngle = 45;
const maxFrameRadiusRatio = 0.25;
const shadowMaxOpacity = 0.65;
const shadowOpacitySlope = 0.55;
const shadowMaxBlur = 48.0;
const shadowBlurRatio = 0.15;
const shadowMaxOffset = 20.0;
const shadowOffsetRatio = 0.06;

const fallbackCanvasWidth = 1920;       // used when canvasWidth is not passed in render config
const fallbackCanvasHeight = 1080;      // used when canvasHeight is not passed in render config
