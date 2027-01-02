pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.Services
import "core/Constants.js" as Constants
import "core/CropMath.js" as CropMath
import "core/DrawingRenderer.js" as DrawingRenderer
import "core/Helpers.js" as Helpers
import "core/PalettePresets.js" as PalettePresets

Item {
    id: state

    property var activeCanvas: null
    property var boardContainerItem: null
    property var modalFocusScope: null
    property var inlineTextEditorItem: null

    // Image & crop geometry
    property int screenshotWidth: CaptureService.imageWidth > 0 ? CaptureService.imageWidth : 800
    property int screenshotHeight: CaptureService.imageHeight > 0 ? CaptureService.imageHeight : 600
    property rect cropRect: Qt.rect(0, 0, screenshotWidth, screenshotHeight)
    property bool hasSelection: false
    readonly property bool hasActiveCropSelection: currentTool !== "crop" && hasSelection && cropRect.width > 0 && cropRect.height > 0
    property string cropAspectRatio: "free"
    property real editScale: 1.0
    property real rotationAngle: 0
    property bool flipH: false
    property bool flipV: false

    // Zoom & pan
    property real zoomScale: 1.0
    property real panX: 0
    property real panY: 0
    property point lastPanMouse: Qt.point(0, 0)
    property bool enableMagnifier: false
    property bool altMoveActive: false

    // Cursor & preview
    property real cursorX: 0
    property real cursorY: 0
    property real previewX: 0
    property real previewY: 0
    property bool showSizePreview: false
    property bool showSizeRing: false
    property color hoveredColor: "#000000"

    // Tools & styles
    property string currentTool: "arrow"
    property string lastActiveTool: "arrow"
    function _activeTargetStroke() {
        if (pastePreviewActive && copiedStroke)
            return copiedStroke;
        if (currentTool === "select" && selectedStroke)
            return selectedStroke;
        return null;
    }

    readonly property string effectiveTool: {
        const target = _activeTargetStroke();
        return target ? target.tool : currentTool;
    }

    property var colorSlots: PalettePresets.resolvePalette(
        ConfigService.pref("palettePreset", "adaptive"),
        ConfigService.pref("paletteVariant", "dark"),
        ConfigService.pref("catppuccinVariant", "mocha"),
        ConfigService.pref("customPaletteSlots", null),
        Style.primary.toString()
    )
    property int activeColorSlotIndex: 0
    property color currentColor: colorSlots[activeColorSlotIndex] || "#FF5252"
    property int _selectionColorRev: 0
    readonly property int displayColorSlotIndex: {
        void _selectionColorRev;
        const target = _activeTargetStroke();
        if (target && target.color)
            return Helpers.findColorSlotIndex(colorSlots, target.color);
        return activeColorSlotIndex;
    }

    property var toolIntensities: ({
        "pen": Constants.ToolMetadata.pen.defaultValue,
        "line": Constants.ToolMetadata.line.defaultValue,
        "arrow": Constants.ToolMetadata.arrow.defaultValue,
        "rect": Constants.ToolMetadata.rect.defaultValue,
        "ellipse": Constants.ToolMetadata.ellipse.defaultValue,
        "highlighter": Constants.ToolMetadata.highlighter.defaultValue,
        "stamp": Constants.ToolMetadata.stamp.defaultValue,
        "text": Constants.ToolMetadata.text.defaultValue,
        "pixelate": Constants.ToolMetadata.pixelate.defaultValue,
        "redact": Constants.ToolMetadata.redact.defaultValue,
        "callout": Constants.ToolMetadata.callout.defaultValue
    })

    property real strokeWidth: Constants.ToolMetadata.pen.defaultValue
    property real textFontSize: Constants.ToolMetadata.text.defaultValue
    property real pixelateIntensity: Constants.ToolMetadata.pixelate.defaultValue
    property real spotlightIntensity: Constants.ToolMetadata.spotlight.defaultValue
    property real calloutZoom: Constants.ToolMetadata.callout.defaultValue / 100.0
    property real penSmoothingAlpha: 0.45

    readonly property real resolutionScale: Math.max(0.5, Math.min(4.0, Math.max(screenshotWidth, screenshotHeight) / 1200.0))

    function scaledWidth(logicalVal, toolName) {
        if (toolName === "callout" || toolName === "spotlight")
            return logicalVal;
        return Math.max(1, Math.round(logicalVal * resolutionScale * 10) / 10);
    }

    readonly property real activeIntensity: {
        const t = effectiveTool;
        if (t === "spotlight")
            return Number(spotlightIntensity);
        if ((pastePreviewActive && copiedStroke) || (selectedStroke && currentTool === "select")) {
            const cfg = Constants.getIntensityConfig(t);
            return Number(state[cfg.prop]) * cfg.scale;
        }
        if (toolIntensities[t] !== undefined)
            return Number(toolIntensities[t]);
        const cfg = Constants.getIntensityConfig(t);
        return Number(state[cfg.prop]) * cfg.scale;
    }

    onEffectiveToolChanged: {
        if ((pastePreviewActive && copiedStroke) || (selectedStroke && currentTool === "select"))
            return;
        const t = effectiveTool;
        const remembered = toolIntensities[t];
        if (remembered !== undefined) {
            const cfg = Constants.getIntensityConfig(t);
            state[cfg.prop] = remembered / cfg.scale;
        }
    }

    property string textFontFamily: Style.fontFamily || "sans-serif"
    property bool textBold: false
    property bool textItalic: false
    property bool textUnderline: false
    property bool textBackground: false
    property real textCornerRadius: 6

    property bool showAnnotations: true
    property bool roundHighlighter: false
    property bool stampOuterRing: false
    property bool watermarkEnabled: false
    property string watermarkText: "{date}"
    property real watermarkOpacity: 25
    property string watermarkPosition: "bottom_right"
    property real watermarkScale: 4

    property int stampCounter: 1
    property string stampCounterFormat: ConfigService.pref("stampCounterFormat", "numeric")
    property int stampIdCounter: 1
    // "copy" copies picked hex to clipboard without changing activeColorSlotIndex; otherwise updates slot.
    property string colorPickerMode: "copy"

    // Callout state required by DrawMouseArea
    property bool calloutDestDragging: false
    property string calloutShape: "rect"
    property int calloutBorderWidth: Constants.calloutDefaultBorderWidth

    // Background framing (Gradia-style)
    property string effectiveBackgroundMode: "none" // "none" | "solid" | "gradient"
    property color backgroundSolidColor: Constants.defaultFrameSolidColor
    property color backgroundGradientStart: Constants.defaultFrameGradientStart
    property color backgroundGradientEnd: Constants.defaultFrameGradientEnd
    property real backgroundGradientAngle: Constants.defaultFrameGradientAngle
    property real backgroundPadding: 5
    property real backgroundRadius: 2
    property real backgroundShadow: 50

    // Strokes & undo/redo
    property var strokes: []
    property var undoStack: []
    property var redoStack: []
    property var currentStroke: null
    property var selectedStroke: null
    property var copiedStroke: null
    property bool pastePreviewActive: false
    property var editingStroke: null
    property var _editingStrokeBackup: null
    property string activeHandle: "none"
    property var originalPoints: []
    property real originalRotation: 0
    property point pressCoords: Qt.point(0, 0)
    property point selectStart: Qt.point(0, 0)

    // Inline typing
    property bool isTyping: false
    property string currentTypingText: ""
    property point typingCoords: Qt.point(0, 0)
    property int typingCursorIndex: 0

    signal paintRequested
    signal handlesPaintRequested
    signal toastRequested(string message, string color)
    signal regionScanRequested(string mode, rect scanRect)

    property bool _sampleInFlight: false
    property var _pendingSample: null
    property var _lastSampleCache: null

    Timer {
        id: sizePreviewTimer
        interval: 900
        onTriggered: {
            state.showSizePreview = false;
            state.showSizeRing = false;
        }
    }

    onEnableMagnifierChanged: {
        if (enableMagnifier)
            refreshHoveredColor();
    }

    onShowSizePreviewChanged: {
        if (showSizePreview)
            sizePreviewTimer.restart();
    }

    onShowAnnotationsChanged: requestAnnotationPaintAll()
    onStampCounterFormatChanged: reindexStamps()

    onCalloutShapeChanged: updateToolStrokeState("callout", s => {
        s.calloutShape = state.calloutShape;
    })

    onCurrentColorChanged: {
        const col = currentColor.toString();
        let changed = false;
        const target = _activeTargetStroke();
        if (target === copiedStroke && target) {
            target.color = col;
            changed = true;
        } else if (target) {
            if (!Helpers.colorsEqual(target.color, col)) {
                pushUndoSnapshot();
                target.color = col;
                changed = true;
            }
        }
        if (currentStroke) {
            currentStroke.color = col;
            changed = true;
        }
        // While typing, InlineTextEditor binds directly to currentColor and Canvas skips editingStroke.
        if (isTyping && editingStroke)
            editingStroke.color = col;
        if (changed)
            requestAnnotationPaintAll();
    }

    signal imageReset()

    onCurrentToolChanged: {
        if (currentStroke)
            finalizeCurrentStroke();
        if (currentTool === "select") {
            if (!selectedStroke && strokes.length > 0)
                selectStrokeForEditing(strokes[strokes.length - 1], false);
            // Re-anchor drag origin to current cursor so mid-drag switch to select moves smoothly with zero jump.
            pressCoords = getCursorAbsolutePoint();
            activeHandle = "none";
        } else if (selectedStroke) {
            deselectStrokeForEditing();
        }
        requestAnnotationPaintAll();
    }

    function updateCursor(origX, origY) {
        cursorX = origX;
        cursorY = origY;
        if (enableMagnifier || currentTool === "colorpicker")
            refreshHoveredColor();
    }

    function refreshHoveredColor() {
        hoveredColor = sampleCanvasColor(cursorX * editScale, cursorY * editScale);
    }

    function replaceStroke(stroke) {
        if (!stroke)
            return false;
        const idx = strokes.indexOf(stroke);
        if (idx < 0)
            return false;
        const next = strokes.slice();
        next[idx] = stroke;
        strokes = next;
        return true;
    }

    function updateToolStrokeState(tool, updater) {
        let changed = false;
        const target = _activeTargetStroke();
        if (target && target.tool === tool) {
            if (target === selectedStroke) {
                pushUndoSnapshot();
                updater(target);
                replaceStroke(target);
            } else {
                updater(target);
            }
            changed = true;
        }
        if (currentStroke && currentStroke.tool === tool) {
            updater(currentStroke);
            changed = true;
        }
        if (changed)
            requestAnnotationPaintAll();
    }

    function resetForImage(w, h) {
        const iw = w > 0 ? w : 800;
        const ih = h > 0 ? h : 600;
        screenshotWidth = iw;
        screenshotHeight = ih;
        cropRect = Qt.rect(0, 0, iw, ih);
        hasSelection = false;
        scanMode = "";
        _preScanCropRect = Qt.rect(0, 0, iw, ih);
        _preScanHasSelection = false;
        rotationAngle = 0;
        flipH = false;
        flipV = false;
        strokes = [];
        undoStack = [];
        redoStack = [];
        currentStroke = null;
        selectedStroke = null;
        copiedStroke = null;
        pastePreviewActive = false;
        editingStroke = null;
        _editingStrokeBackup = null;
        activeHandle = "none";
        isTyping = false;
        currentTypingText = "";
        stampCounter = 1;
        stampIdCounter = 1;
        _lastSampleCache = null;
        if (!ConfigService.pref("rememberToolColor")) {
            const defTool = ConfigService.pref("defaultTool");
            currentTool = defTool;
            lastActiveTool = defTool === "select" ? "pen" : defTool;
            strokeWidth = Number(ConfigService.pref("defaultStrokeWidth"));
            pixelateIntensity = Number(ConfigService.pref("defaultPixelateIntensity"));
            spotlightIntensity = Number(ConfigService.pref("defaultSpotlightIntensity"));
            calloutZoom = Number(ConfigService.pref("defaultCalloutZoom")) / 100.0;
            textFontSize = Number(ConfigService.pref("defaultTextFontSize"));
            textBold = Boolean(ConfigService.pref("defaultTextBold"));
            textItalic = Boolean(ConfigService.pref("defaultTextItalic"));
            textUnderline = Boolean(ConfigService.pref("defaultTextUnderline"));
            textBackground = Boolean(ConfigService.pref("defaultTextBackground"));
            roundHighlighter = Boolean(ConfigService.pref("roundHighlighter"));
            stampOuterRing = Boolean(ConfigService.pref("stampOuterRing"));
        }
        backgroundPadding = Number(ConfigService.pref("defaultBackdropPadding"));
        backgroundRadius = Number(ConfigService.pref("defaultBackdropRadius"));
        backgroundShadow = Number(ConfigService.pref("defaultBackdropShadow"));
        backgroundGradientAngle = Number(ConfigService.pref("defaultBackdropAngle"));
        if (ConfigService.pref("autoApplyBackdrop"))
            effectiveBackgroundMode = ConfigService.pref("defaultBackdropMode");
        else
            effectiveBackgroundMode = "none";
        const wm = ConfigService.pref("watermarkText");
        watermarkText = wm !== "" ? wm : ConfigService.prefDefaults.watermarkText;
        watermarkEnabled = Boolean(ConfigService.pref("watermarkEnabled"));
        watermarkOpacity = Number(ConfigService.pref("watermarkOpacity"));
        watermarkPosition = String(ConfigService.pref("watermarkPosition"));
        watermarkScale = Number(ConfigService.pref("watermarkScale"));
        resetZoom();
        imageReset();
        requestAnnotationPaintAll();
    }

    function requestAnnotationPaintAll() {
        paintRequested();
    }

    function focusModalAfterToolbarAction() {
        if (modalFocusScope)
            modalFocusScope.forceActiveFocus();
    }

    function selectTool(tool) {
        if (isTyping)
            commitTypingText();
        if (scanMode !== "") {
            scanMode = "";
            cropRect = _preScanCropRect;
            hasSelection = _preScanHasSelection;
        }
        if (tool !== "select")
            pastePreviewActive = false;
        let toolChanged = false;
        if (currentTool !== tool) {
            if (currentTool !== "select" && currentTool !== "colorpicker")
                lastActiveTool = currentTool;
            currentTool = tool;
            toolChanged = true;
        } else if (tool === "select" && !selectedStroke && strokes.length > 0) {
            selectStrokeForEditing(strokes[strokes.length - 1], false);
        }
        if (tool === "crop" && (!hasSelection || cropRect.width <= 0 || cropRect.height <= 0)) {
            if (screenshotWidth > 0 && screenshotHeight > 0) {
                cropRect = Qt.rect(0, 0, screenshotWidth, screenshotHeight);
                hasSelection = true;
            }
        }
        if (!toolChanged)
            requestAnnotationPaintAll();
        focusModalAfterToolbarAction();
    }

    function _makeUndoSnapshot() {
        return JSON.stringify({
            strokes: strokes,
            rotationAngle: rotationAngle,
            flipH: flipH,
            flipV: flipV,
            cropRect: { x: cropRect.x, y: cropRect.y, width: cropRect.width, height: cropRect.height },
            hasSelection: hasSelection
        });
    }

    function pushUndoSnapshot() {
        undoStack = undoStack.concat([_makeUndoSnapshot()]);
        if (undoStack.length > 100)
            undoStack = undoStack.slice(undoStack.length - 100);
        redoStack = [];
    }

    function _restoreSnapshot(fromStack, toStack) {
        if (fromStack.length === 0)
            return null;
        const pushed = toStack.concat([_makeUndoSnapshot()]);
        const parsed = JSON.parse(fromStack[fromStack.length - 1]);
        if (Array.isArray(parsed)) {
            strokes = parsed;
        } else {
            strokes = parsed.strokes || [];
            if (parsed.rotationAngle !== undefined)
                rotationAngle = parsed.rotationAngle;
            if (parsed.flipH !== undefined)
                flipH = Boolean(parsed.flipH);
            if (parsed.flipV !== undefined)
                flipV = Boolean(parsed.flipV);
            if (parsed.cropRect)
                cropRect = Qt.rect(parsed.cropRect.x, parsed.cropRect.y, parsed.cropRect.width, parsed.cropRect.height);
            if (parsed.hasSelection !== undefined)
                hasSelection = Boolean(parsed.hasSelection);
        }
        selectedStroke = null;
        originalPoints = [];
        _lastSampleCache = null;
        // Keep stamp sequence and stampCounter/stampIdCounter consistent after undo/redo.
        reindexStamps();
        requestAnnotationPaintAll();
        return { from: fromStack.slice(0, fromStack.length - 1), to: pushed };
    }

    function performUndo() {
        const res = _restoreSnapshot(undoStack, redoStack);
        if (!res)
            return;
        undoStack = res.from;
        redoStack = res.to;
    }

    function performRedo() {
        const res = _restoreSnapshot(redoStack, undoStack);
        if (!res)
            return;
        redoStack = res.from;
        undoStack = res.to;
    }

    function deleteSelectedStroke() {
        if (!selectedStroke)
            return;
        pushUndoSnapshot();
        const target = selectedStroke;
        const wasStamp = target.tool === "stamp";
        strokes = strokes.filter(s => s !== target);
        selectedStroke = null;
        originalPoints = [];
        if (wasStamp)
            reindexStamps();
        requestAnnotationPaintAll();
    }

    function duplicateSelectedStroke() {
        if (!selectedStroke)
            return;
        const copy = Helpers.cloneStroke(
            selectedStroke,
            currentColor.toString(),
            selectedStroke.points ? selectedStroke.points.map(p => Qt.point(p.x + 16, p.y + 16)) : []
        );
        pushUndoSnapshot();
        strokes = strokes.concat([copy]);
        if (copy.tool === "stamp")
            reindexStamps();
        selectStrokeForEditing(copy, false);
    }

    function reindexStamps() {
        const stamps = [];
        for (let i = 0; i < strokes.length; i++) {
            const stroke = strokes[i];
            if (stroke && stroke.tool === "stamp")
                stamps.push(stroke);
        }

        let modified = false;
        let nextId = Helpers.getNextStampId(strokes, stampIdCounter);
        const usedIds = {};
        for (let i = 0; i < stamps.length; i++) {
            const stroke = stamps[i];
            const id = Number(stroke.id);
            if (!isFinite(id) || usedIds[id]) {
                stroke.id = nextId++;
                modified = true;
            }
            usedIds[Number(stroke.id)] = true;
        }

        stamps.sort((a, b) => Number(a.id) - Number(b.id));

        for (let i = 0; i < stamps.length; i++) {
            const stroke = stamps[i];
            const count = i + 1;
            if (stroke.counter !== count) {
                stroke.counter = count;
                modified = true;
            }
            if (stroke.format !== stampCounterFormat) {
                stroke.format = stampCounterFormat;
                modified = true;
            }
        }

        const nextCounter = stamps.length + 1;
        if (stampCounter !== nextCounter)
            stampCounter = nextCounter;
        if (stampIdCounter !== nextId)
            stampIdCounter = nextId;
        if (modified)
            requestAnnotationPaintAll();
    }

    function rotateScreenshot(direction) {
        pushUndoSnapshot();
        const isLeft = (direction === "left");
        const dims = CropMath.getUncroppedDimensions(screenshotWidth, screenshotHeight, rotationAngle);
        const uncroppedW = dims.width;
        const uncroppedH = dims.height;

        const baseCrop = (cropRect.width > 0 && cropRect.height > 0)
            ? cropRect
            : Qt.rect(0, 0, uncroppedW, uncroppedH);
        const r = CropMath.rotateCropRect(baseCrop, isLeft, uncroppedW, uncroppedH);
        cropRect = Qt.rect(r.x, r.y, r.width, r.height);

        strokes = CropMath.transformStrokePoints(strokes, (p, q) => q.point(
            isLeft ? p.y : uncroppedH - p.y,
            isLeft ? uncroppedW - p.x : p.x
        ), Qt);
        rotationAngle = (rotationAngle + (isLeft ? 270 : 90)) % 360;
        _lastSampleCache = null;
        requestAnnotationPaintAll();
    }

    function mirrorScreenshot(direction) {
        pushUndoSnapshot();
        const isVertical = (direction === "vertical" || direction === "v");
        const dims = CropMath.getUncroppedDimensions(screenshotWidth, screenshotHeight, rotationAngle);
        const uncroppedW = dims.width;
        const uncroppedH = dims.height;

        const baseCrop = (cropRect.width > 0 && cropRect.height > 0)
            ? cropRect
            : Qt.rect(0, 0, uncroppedW, uncroppedH);
        const r = CropMath.mirrorCropRect(baseCrop, isVertical, uncroppedW, uncroppedH);
        cropRect = Qt.rect(r.x, r.y, r.width, r.height);

        strokes = CropMath.transformStrokePoints(strokes, (p, q) => q.point(
            isVertical ? p.x : uncroppedW - p.x,
            isVertical ? uncroppedH - p.y : p.y
        ), Qt);

        if (rotationAngle === 0 || rotationAngle === 180) {
            if (isVertical)
                flipV = !flipV;
            else
                flipH = !flipH;
        } else {
            if (isVertical)
                flipH = !flipH;
            else
                flipV = !flipV;
        }
        _lastSampleCache = null;
        requestAnnotationPaintAll();
    }

    function nudgeSelectedStroke(dx, dy) {
        if (!selectedStroke || !selectedStroke.points)
            return;
        const clamped = clampDeltaToCanvas(selectedStroke, dx, dy, null, null, true);
        if (clamped.dx === 0 && clamped.dy === 0)
            return;
        pushUndoSnapshot();
        selectedStroke.points = selectedStroke.points.map(p => Qt.point(p.x + clamped.dx, p.y + clamped.dy));
        if (selectedStroke.tool === "redact")
            selectedStroke.cachedCleanColor = undefined;
        requestAnnotationPaintAll();
    }

    function finalizeCurrentStroke() {
        if (!currentStroke)
            return;
        const t = currentStroke.tool;
        const pts = currentStroke.points || [];
        const isSingleClickTool = (t === "stamp" || t === "text");
        if (!isSingleClickTool && pts.length < 2) {
            currentStroke = null;
            requestAnnotationPaintAll();
            return;
        }
        // Pen strokes are smoothed live during drawing (min-distance + trailing-window Laplacian).
        // Finalize callout into 4 points [srcP0, srcP1, dstP0, dstP1] so hit-testing and dragging can select it;
        // stroke.width stores callout zoom in percent (100-400).
        if (t === "callout" && pts.length === 2 && Helpers.getCalloutPlacement) {
            const visX = hasSelection ? cropRect.x : 0;
            const visY = hasSelection ? cropRect.y : 0;
            const visW = hasSelection && cropRect.width > 0 ? cropRect.width : screenshotWidth;
            const visH = hasSelection && cropRect.height > 0 ? cropRect.height : screenshotHeight;
            const placement = Helpers.getCalloutPlacement(
                pts[0], pts[1], currentStroke.width / 100.0,
                visX, visY, visW, visH,
                Constants.calloutAutoPlacementMargin
            );
            currentStroke.points = [
                Qt.point(placement.sourceStart.x, placement.sourceStart.y),
                Qt.point(placement.sourceEnd.x, placement.sourceEnd.y),
                Qt.point(placement.destinationStart.x, placement.destinationStart.y),
                Qt.point(placement.destinationEnd.x, placement.destinationEnd.y)
            ];
        }
        pushUndoSnapshot();
        strokes = strokes.concat([currentStroke]);
        if (t === "stamp")
            stampCounter += 1;
        currentStroke = null;
        requestAnnotationPaintAll();
    }

    function findStrokeAt(x, y) {
        return Helpers.findStrokeAt(x, y, strokes, measureTextBounds);
    }

    function _requestSelectionPaint(prevSel, nextSel) {
        const affectsBaked = currentTool === "select" && !pastePreviewActive
            && (Helpers.isOverlaySafe(prevSel) || Helpers.isOverlaySafe(nextSel));
        if (affectsBaked)
            requestAnnotationPaintAll();
        else
            handlesPaintRequested();
    }

    function selectStrokeForEditing(stroke, pushUndo) {
        const prevSel = selectedStroke;
        const selectionChanged = prevSel !== stroke;
        if (pushUndo && stroke)
            pushUndoSnapshot();
        selectedStroke = stroke;
        originalPoints = copyStrokePoints(stroke ? stroke.points : null);
        originalRotation = stroke ? (Number(stroke.rotation) || 0) : 0;
        if (stroke && stroke.width > 0 && stroke.tool !== "spotlight") {
            const cfg = Constants.getIntensityConfig(stroke.tool);
            if (stroke.tool === "callout") {
                calloutZoom = Math.max(1.0, Math.min(4.0, stroke.width / 100.0));
                if (stroke.borderWidth !== undefined) {
                    const cMeta = Constants.getToolMeta("callout");
                    calloutBorderWidth = Math.max(cMeta.borderWidthMin || 1, Math.min(cMeta.borderWidthMax || 10, Math.round(stroke.borderWidth)));
                }
            } else {
                const logical = Math.max(1, Math.round(stroke.width / resolutionScale));
                state[cfg.prop] = Constants.clampIntensity(stroke.tool, logical);
            }
            if (stroke.tool === "text") {
                textBold = Boolean(stroke.isBold);
                textItalic = Boolean(stroke.isItalic);
                textUnderline = Boolean(stroke.isUnderline);
                textBackground = Boolean(stroke.hasBackground);
            }
        }
        if (selectionChanged || pushUndo)
            _requestSelectionPaint(prevSel, stroke);
    }

    function deselectStrokeForEditing() {
        const prevSel = selectedStroke;
        selectedStroke = null;
        activeHandle = "none";
        originalPoints = [];
        originalRotation = 0;
        calloutDestDragging = false;
        showSizePreview = false;
        showSizeRing = false;
        if (!prevSel)
            return;
        _requestSelectionPaint(prevSel, null);
    }

    function getHoveredHandle(x, y) {
        if (currentTool === "crop" && hasSelection)
            return CropMath.getCropHandleAt(x, y, cropRect, editScale);
        return getSelectedStrokeHandleAt(x, y);
    }

    function getSelectedStrokeHandleAt(x, y) {
        if (!selectedStroke)
            return "none";
        return Helpers.getStrokeHandleAt(x, y, selectedStroke, measureTextBounds, editScale);
    }

    function copyStrokePoints(pointsOrStroke) {
        const pts = Array.isArray(pointsOrStroke) ? pointsOrStroke : (pointsOrStroke && pointsOrStroke.points ? pointsOrStroke.points : null);
        return pts ? pts.map(p => Qt.point(p.x, p.y)) : [];
    }

    function getCursorAbsolutePoint() {
        return hasActiveCropSelection
            ? Qt.point(cursorX + cropRect.x, cursorY + cropRect.y)
            : Qt.point(cursorX, cursorY);
    }

    function getStampCount() {
        let count = 0;
        for (let i = 0; i < strokes.length; i++) {
            if (strokes[i] && strokes[i].tool === "stamp")
                count++;
        }
        return count;
    }

    function prepareStampCopyForPaste(stroke) {
        if (!stroke || stroke.tool !== "stamp")
            return;
        stroke.id = Helpers.getNextStampId(strokes, stampIdCounter);
        stroke.counter = getStampCount() + 1;
        stroke.format = stampCounterFormat;
    }

    // Boxed cache object so updating entry inside binding-called getPastePreviewStroke() never emits a notify signal.
    readonly property var _pastePreviewCache: ({ entry: null })

    function visibleCanvasBounds(stroke) {
        const visX = hasActiveCropSelection ? cropRect.x : 0;
        const visY = hasActiveCropSelection ? cropRect.y : 0;
        const visW = hasActiveCropSelection ? cropRect.width : screenshotWidth;
        const visH = hasActiveCropSelection ? cropRect.height : screenshotHeight;
        const t = stroke ? stroke.tool : "";
        const pad = (!stroke || t === "rect" || t === "ellipse" || t === "stamp" || t === "text" || t === "pixelate" || t === "redact" || t === "spotlight" || t === "image")
            ? 0
            : Helpers.getStrokeVisualWidth(stroke) * 0.5;
        const padX = Math.min(pad, visW * 0.5);
        const padY = Math.min(pad, visH * 0.5);
        return {
            visX: visX, visY: visY, visW: visW, visH: visH,
            minX: visX + padX, minY: visY + padY,
            maxX: visX + visW - padX, maxY: visY + visH - padY
        };
    }

    function clampDeltaToCanvas(stroke, dx, dy, bounds, bbox, preserveOutside) {
        const b = bounds || visibleCanvasBounds(stroke);
        const box = bbox || Helpers.getStrokeBBox(stroke, measureTextBounds);
        const clampAxis = (lo, hi, boundLo, boundHi, delta) => {
            const effLo = preserveOutside ? Math.min(boundLo, lo) : boundLo;
            const effHi = preserveOutside ? Math.max(boundHi, hi) : boundHi;
            return (hi - lo) <= (effHi - effLo)
                ? Math.max(effLo - lo, Math.min(effHi - hi, delta))
                : Math.max(effHi - hi, Math.min(effLo - lo, delta));
        };
        return {
            dx: (isFinite(box.minX) && isFinite(box.maxX)) ? clampAxis(box.minX, box.maxX, b.minX, b.maxX, dx) : dx,
            dy: (isFinite(box.minY) && isFinite(box.maxY)) ? clampAxis(box.minY, box.maxY, b.minY, b.maxY, dy) : dy
        };
    }

    function getPastePreviewStroke() {
        if (!copiedStroke) {
            _pastePreviewCache.entry = null;
            return null;
        }

        const absPt = getCursorAbsolutePoint();
        const colorStr = currentColor.toString();
        const stampKey = copiedStroke.tool === "stamp" ? (stampCounterFormat + ":" + getStampCount()) : "";
        const bounds = visibleCanvasBounds(copiedStroke);
        const c = _pastePreviewCache.entry;
        if (c && c.src === copiedStroke && c.x === absPt.x && c.y === absPt.y && c.color === colorStr && c.stampKey === stampKey
            && c.minX === bounds.minX && c.minY === bounds.minY && c.maxX === bounds.maxX && c.maxY === bounds.maxY)
            return c.stroke;

        const bbox = Helpers.getStrokeBBox(copiedStroke, measureTextBounds);
        const centerX = (bbox.minX + bbox.maxX) / 2;
        const centerY = (bbox.minY + bbox.maxY) / 2;

        const rawDx = absPt.x - (isFinite(centerX) ? centerX : 0);
        const rawDy = absPt.y - (isFinite(centerY) ? centerY : 0);
        const clamped = clampDeltaToCanvas(copiedStroke, rawDx, rawDy, bounds, bbox, false);
        const newPoints = (copiedStroke.points || []).map(p => Qt.point(p.x + clamped.dx, p.y + clamped.dy));

        const pasted = Helpers.cloneStroke(copiedStroke, colorStr, newPoints);
        prepareStampCopyForPaste(pasted);
        _pastePreviewCache.entry = {
            src: copiedStroke, x: absPt.x, y: absPt.y, color: colorStr, stampKey: stampKey,
            minX: bounds.minX, minY: bounds.minY, maxX: bounds.maxX, maxY: bounds.maxY,
            stroke: pasted
        };
        return pasted;
    }

    function beginPastePreview() {
        if (!copiedStroke)
            return;
        pastePreviewActive = true;
        if (currentTool !== "select") {
            if (currentTool !== "colorpicker")
                lastActiveTool = currentTool;
            currentTool = "select";
        } else {
            requestAnnotationPaintAll();
        }
    }

    function cancelPastePreview() {
        if (!pastePreviewActive)
            return false;
        pastePreviewActive = false;
        _pastePreviewCache.entry = null;
        requestAnnotationPaintAll();
        return true;
    }

    function performPasteAction() {
        const pasted = getPastePreviewStroke();
        if (!pasted)
            return;

        _pastePreviewCache.entry = null;
        pushUndoSnapshot();
        strokes = strokes.concat([pasted]);
        pastePreviewActive = false;

        if (pasted.tool === "stamp")
            reindexStamps();

        if (currentTool === "select") {
            selectStrokeForEditing(pasted, false);
            pressCoords = getCursorAbsolutePoint();
        } else {
            requestAnnotationPaintAll();
        }
    }

    function copySelectedStrokeForPaste() {
        if (pastePreviewActive) {
            performPasteAction();
            beginPastePreview();
            return true;
        }
        if (currentStroke && currentStroke.tool !== "text" && currentStroke.tool !== "callout")
            finalizeCurrentStroke();
        if (currentTool !== "select" && strokes.length > 0) {
            if (currentTool !== "colorpicker")
                lastActiveTool = currentTool;
            currentTool = "select";
        }
        if (selectedStroke) {
            copiedStroke = Helpers.cloneStroke(
                selectedStroke,
                currentColor.toString(),
                copyStrokePoints(selectedStroke)
            );
            prepareStampCopyForPaste(copiedStroke);
            beginPastePreview();
            return true;
        }
        if (copiedStroke) {
            beginPastePreview();
            return true;
        }
        return false;
    }

    function measureTextBounds(stroke) {
        if (!activeCanvas)
            return null;
        const ctx = activeCanvas.getContext("2d");
        return ctx ? DrawingRenderer.measureTextLayout(ctx, stroke, Style) : null;
    }

    function _openTextEditor(stroke) {
        editingStroke = stroke;
        _editingStrokeBackup = strokes.indexOf(stroke) >= 0 ? JSON.stringify(stroke) : null;
        // Speech bubbles store the tail tip at points[0] and the text origin at points[1].
        const ptIdx = (stroke.isSpeechBubble && stroke.points && stroke.points.length >= 2) ? 1 : 0;
        const pt = (stroke.points && stroke.points.length > ptIdx) ? stroke.points[ptIdx] : null;
        typingCoords = pt ? Qt.point(pt.x, pt.y) : Qt.point(0, 0);
        currentTypingText = stroke.text || "";
        typingCursorIndex = currentTypingText.length;
        isTyping = true;
        requestAnnotationPaintAll();
    }

    function beginNewTextStroke(stroke) {
        if (isTyping)
            commitTypingText();
        if (!stroke || stroke.tool !== "text")
            return;
        currentStroke = null;
        _openTextEditor(stroke);
    }

    function beginEditingTextStroke(stroke) {
        if (!stroke || stroke.tool !== "text")
            return;
        selectedStroke = null;
        textBold = Boolean(stroke.isBold);
        textItalic = Boolean(stroke.isItalic);
        textUnderline = Boolean(stroke.isUnderline);
        textBackground = Boolean(stroke.hasBackground);
        _openTextEditor(stroke);
    }

    function commitTypingText() {
        if (!isTyping)
            return;
        const trimmed = currentTypingText;
        if (editingStroke) {
            const idx = strokes.indexOf(editingStroke);
            if (trimmed.length > 0) {
                if (_editingStrokeBackup) {
                    const snap = JSON.parse(_editingStrokeBackup);
                    const cur = JSON.parse(JSON.stringify(editingStroke));
                    Object.assign(editingStroke, snap);
                    pushUndoSnapshot();
                    Object.assign(editingStroke, cur);
                } else {
                    pushUndoSnapshot();
                }
                editingStroke.text = trimmed;
                if (inlineTextEditorItem && inlineTextEditorItem.lineSpacingRatio > 0)
                    editingStroke.lineSpacingRatio = inlineTextEditorItem.lineSpacingRatio;
                if (idx < 0)
                    strokes = strokes.concat([editingStroke]);
            } else if (idx >= 0) {
                if (_editingStrokeBackup)
                    Object.assign(editingStroke, JSON.parse(_editingStrokeBackup));
                pushUndoSnapshot();
                strokes = strokes.filter(s => s !== editingStroke);
            }
        }
        isTyping = false;
        currentTypingText = "";
        editingStroke = null;
        _editingStrokeBackup = null;
        requestAnnotationPaintAll();
    }

    function cancelTypingText() {
        if (editingStroke && _editingStrokeBackup) {
            Object.assign(editingStroke, JSON.parse(_editingStrokeBackup));
        }
        isTyping = false;
        currentTypingText = "";
        editingStroke = null;
        _editingStrokeBackup = null;
        requestAnnotationPaintAll();
    }

    function clampCropRect(rx, ry, rw, rh) {
        const dims = CropMath.getUncroppedDimensions(screenshotWidth, screenshotHeight, rotationAngle);
        const r = CropMath.clampCropRect(rx, ry, rw, rh, dims.width, dims.height);
        return Qt.rect(r.x, r.y, r.width, r.height);
    }

    property string scanMode: "" // "" | "scan"
    property rect _preScanCropRect: Qt.rect(0, 0, 0, 0)
    property bool _preScanHasSelection: false
    property string _preScanTool: "pen"

    function startRegionScan(mode) {
        if (currentTool === "crop" && scanMode === mode) {
            cancelRegionScan();
            return;
        }
        if (scanMode === "") {
            _preScanCropRect = cropRect;
            _preScanHasSelection = hasSelection;
            _preScanTool = currentTool !== "crop" ? currentTool : (lastActiveTool || "pen");
        }
        scanMode = mode;
        const toolChanged = currentTool !== "crop";
        currentTool = "crop";
        hasSelection = false;
        cropRect = Qt.rect(0, 0, 0, 0);
        if (!toolChanged)
            requestAnnotationPaintAll();
        focusModalAfterToolbarAction();
    }

    function cancelRegionScan() {
        if (scanMode === "")
            return;
        const restoreTool = _preScanTool || "pen";
        const toolChanged = currentTool !== restoreTool;
        scanMode = "";
        cropRect = _preScanCropRect;
        hasSelection = _preScanHasSelection;
        currentTool = restoreTool;
        if (!toolChanged)
            requestAnnotationPaintAll();
        focusModalAfterToolbarAction();
    }

    function finishRegionScanRestore() {
        cropRect = _preScanCropRect;
        hasSelection = _preScanHasSelection;
        requestAnnotationPaintAll();
    }

    function applyCrop() {
        if (currentTool !== "crop" || !hasSelection || cropRect.width < CropMath.MIN_CROP_SIZE || cropRect.height < CropMath.MIN_CROP_SIZE)
            return;
        if (scanMode !== "") {
            const mode = scanMode;
            // Clone via Qt.rect() because a bare JS alias to a QML rect value type stays backed by cropRect in Qt6.
            const scanRect = Qt.rect(cropRect.x, cropRect.y, cropRect.width, cropRect.height);
            // Restore the viewport crop immediately before leaving crop mode so the visible canvas never flashes into the scan region.
            scanMode = "";
            cropRect = _preScanCropRect;
            hasSelection = _preScanHasSelection;
            currentTool = _preScanTool || "pen";
            requestAnnotationPaintAll();
            regionScanRequested(mode, scanRect);
            return;
        }
        selectTool(lastActiveTool || "pen");
    }

    function resetCrop() {
        cropRect = Qt.rect(0, 0, screenshotWidth, screenshotHeight);
        hasSelection = currentTool === "crop" && screenshotWidth > 0 && screenshotHeight > 0;
        cropAspectRatio = "free";
        if (currentTool !== "crop")
            requestAnnotationPaintAll();
    }

    function parseCropAspectRatio(ratio) {
        return CropMath.parseCropAspectRatio(ratio !== undefined ? ratio : cropAspectRatio);
    }

    function applyCropAspectRatio(ratio) {
        cropAspectRatio = ratio || "free";
        if (!hasSelection || cropRect.width <= 0 || cropRect.height <= 0) {
            if (screenshotWidth <= 0 || screenshotHeight <= 0)
                return;
            cropRect = Qt.rect(0, 0, screenshotWidth, screenshotHeight);
            hasSelection = true;
        }
        const next = CropMath.applyCropAspectRatio(cropRect, cropAspectRatio, screenshotWidth, screenshotHeight);
        if (next) {
            cropRect = Qt.rect(next.x, next.y, next.width, next.height);
            hasSelection = true;
        }
        if (currentTool !== "crop")
            requestAnnotationPaintAll();
    }

    function resizeCropFromCorner(handle, ox, oy, origin, offset, keepSquare) {
        const ar = keepSquare ? 1.0 : parseCropAspectRatio();
        const r = CropMath.resizeCrop(handle, ox, oy, origin, offset, ar, screenshotWidth, screenshotHeight);
        return Qt.rect(r.x, r.y, r.width, r.height);
    }

    function selectColorSlot(index) {
        if (index < 0 || index >= colorSlots.length)
            return;
        const col = colorSlots[index].toString();
        const target = _activeTargetStroke();
        if (target) {
            if (target === selectedStroke && !Helpers.colorsEqual(target.color, col))
                pushUndoSnapshot();
            target.color = col;
            _selectionColorRev += 1;
            requestAnnotationPaintAll();
            return;
        }
        activeColorSlotIndex = index;
        currentColor = colorSlots[index];
    }

    function updateColorSlot(index, col) {
        if (index < 0 || index >= colorSlots.length)
            return;
        const next = colorSlots.slice();
        next[index] = col.toString();
        colorSlots = next;
        activeColorSlotIndex = index;
        currentColor = col;
    }

    function toggleTextStyle(key) {
        const next = !Boolean(state[key]);
        state[key] = next;
        const strokeField = {
            "textBold": "isBold",
            "textItalic": "isItalic",
            "textUnderline": "isUnderline",
            "textBackground": "hasBackground"
        }[key];
        if (strokeField) {
            if (editingStroke && isTyping && editingStroke.tool === "text")
                editingStroke[strokeField] = next;
            const target = _activeTargetStroke();
            if (target && target.tool === "text") {
                if (target === selectedStroke)
                    pushUndoSnapshot();
                target[strokeField] = next;
            }
            if (currentStroke && currentStroke.tool === "text")
                currentStroke[strokeField] = next;
        }
        requestAnnotationPaintAll();
        if (isTyping && inlineTextEditorItem && typeof inlineTextEditorItem.forceTextFocus === "function")
            inlineTextEditorItem.forceTextFocus();
        else
            focusModalAfterToolbarAction();
    }

    function updateActiveIntensity(val) {
        const t = effectiveTool;
        const cfg = Constants.getIntensityConfig(t);
        let clamped = Constants.clampIntensity(t, val);
        state[cfg.prop] = clamped / cfg.scale;
        const target = _activeTargetStroke();
        // Spotlight dimming is a single global overlay across all regions, so keep it out of toolIntensities.
        if (!target && t !== "spotlight") {
            const nextMap = Object.assign({}, toolIntensities);
            nextMap[t] = clamped;
            toolIntensities = nextMap;
        }
        const strokeArg = (t === "callout" || cfg.scale === 1) ? clamped : (clamped / cfg.scale);

        let needsPaint = (t === "spotlight");
        if (target) {
            target.width = scaledWidth(strokeArg, t);
            if (t === "callout" && target.points && target.points.length === 4) {
                const bounds = visibleCanvasBounds(target);
                const dstEnd = Helpers.computeCalloutDestEnd(target.points[0], target.points[1], target.points[2], clamped / 100.0);
                const clampedDst = Helpers.clampCalloutDestRect(target.points[2], dstEnd, bounds);
                const pts = target.points.slice();
                pts[2] = Qt.point(clampedDst.start.x, clampedDst.start.y);
                pts[3] = Qt.point(clampedDst.end.x, clampedDst.end.y);
                target.points = pts;
            }
            needsPaint = true;
        }
        if (currentStroke) {
            currentStroke.width = scaledWidth(strokeArg, t);
            needsPaint = true;
        }
        if (editingStroke && isTyping && t === "text") {
            editingStroke.width = scaledWidth(strokeArg, t);
            needsPaint = true;
        }
        if (needsPaint)
            requestAnnotationPaintAll();
    }

    function readCanvasPixel(canvas, x, y) {
        if (!canvas || canvas.width <= 0 || canvas.height <= 0)
            return null;
        try {
            const ctx = canvas.getContext("2d");
            if (!ctx)
                return null;
            const cw = (canvas.canvasSize && canvas.canvasSize.width > 0) ? canvas.canvasSize.width : canvas.width;
            const ch = (canvas.canvasSize && canvas.canvasSize.height > 0) ? canvas.canvasSize.height : canvas.height;
            const invZoom = 1.0 / Math.max(0.01, zoomScale);
            const scaleX = cw / canvas.width;
            const scaleY = ch / canvas.height;
            const px = Math.max(0, Math.min(Math.floor(cw) - 1, Math.floor(x * invZoom * scaleX)));
            const py = Math.max(0, Math.min(Math.floor(ch) - 1, Math.floor(y * invZoom * scaleY)));
            const imgData = ctx.getImageData(px, py, 1, 1);
            if (!imgData || !imgData.data || imgData.data.length < 4 || imgData.data[3] === 0)
                return null;
            return {
                "r": imgData.data[0] / 255,
                "g": imgData.data[1] / 255,
                "b": imgData.data[2] / 255,
                "a": imgData.data[3] / 255
            };
        } catch (e) {
            return null;
        }
    }

    function _compositeSample(strokeRgba, bg) {
        if (strokeRgba) {
            const a = strokeRgba.a;
            return Qt.rgba(
                strokeRgba.r * a + bg.r * (1 - a),
                strokeRgba.g * a + bg.g * (1 - a),
                strokeRgba.b * a + bg.b * (1 - a),
                1.0
            );
        }
        return Qt.rgba(bg.r, bg.g, bg.b, 1.0);
    }

    function dispatchSamplePixel(req) {
        if (!req)
            return;
        if (_sampleInFlight) {
            _pendingSample = req;
            return;
        }
        _sampleInFlight = true;
        Backend.call("editor.samplePixel", {
            "x": req.sx,
            "y": req.sy,
            "rotation": rotationAngle,
            "flipH": flipH,
            "flipV": flipV
        }, res => {
            _sampleInFlight = false;
            if (res && !res.error && res.r !== undefined) {
                const bg = {
                    "r": Number(res.r) / 255,
                    "g": Number(res.g) / 255,
                    "b": Number(res.b) / 255
                };
                _lastSampleCache = {
                    "sx": req.sx,
                    "sy": req.sy,
                    "rotation": rotationAngle,
                    "flipH": flipH,
                    "flipV": flipV,
                    "bg": bg
                };
                hoveredColor = _compositeSample(req.strokeRgba, bg);
            }
            if (_pendingSample) {
                const next = _pendingSample;
                _pendingSample = null;
                dispatchSamplePixel(next);
            }
        });
    }

    function sampleCanvasColor(x, y) {
        let strokeRgba = null;
        const hasPaintedPixels = showAnnotations && (strokes.length > 0 || currentStroke || watermarkEnabled || pastePreviewActive);
        if (hasPaintedPixels && activeCanvas && activeCanvas.width > 0 && activeCanvas.height > 0) {
            strokeRgba = readCanvasPixel(activeCanvas, x, y);
            if (strokeRgba && strokeRgba.a >= 0.999)
                return Qt.rgba(strokeRgba.r, strokeRgba.g, strokeRgba.b, 1.0);
        }

        if (CaptureService.imagePath) {
            const cropX = hasActiveCropSelection ? cropRect.x : 0;
            const cropY = hasActiveCropSelection ? cropRect.y : 0;
            const absX = (x / Math.max(0.01, editScale)) + cropX;
            const absY = (y / Math.max(0.01, editScale)) + cropY;
            const dims = CropMath.getUncroppedDimensions(screenshotWidth, screenshotHeight, rotationAngle);
            const maxW = Math.max(1, dims.width);
            const maxH = Math.max(1, dims.height);
            const sx = Math.max(0, Math.min(maxW - 1, Math.floor(absX)));
            const sy = Math.max(0, Math.min(maxH - 1, Math.floor(absY)));
            const c = _lastSampleCache;
            if (c && c.sx === sx && c.sy === sy && c.rotation === rotationAngle && c.flipH === flipH && c.flipV === flipV)
                return _compositeSample(strokeRgba, c.bg);
            dispatchSamplePixel({ "sx": sx, "sy": sy, "strokeRgba": strokeRgba });
        }

        if (strokeRgba)
            return Qt.rgba(strokeRgba.r, strokeRgba.g, strokeRgba.b, 1.0);

        return hoveredColor;
    }

    function zoomToPoint(targetZoom, focusPt) {
        const nextZoom = Math.max(Constants.zoomMin, Math.min(Constants.zoomMax, targetZoom));
        const ratio = nextZoom / zoomScale;
        const cx = focusPt ? focusPt.x : 0;
        const cy = focusPt ? focusPt.y : 0;
        panX = cx - (cx - panX) * ratio;
        panY = cy - (cy - panY) * ratio;
        zoomScale = nextZoom;
    }

    function updatePanOffset(targetX, targetY) {
        panX = targetX;
        panY = targetY;
    }

    function resetZoom() {
        zoomScale = 1.0;
        panX = 0;
        panY = 0;
    }

    function toggleDoubleClickZoom(focusPt) {
        if (Math.abs(zoomScale - 1.0) > 0.05)
            resetZoom();
        else
            zoomToPoint(2.0, focusPt);
    }
}
