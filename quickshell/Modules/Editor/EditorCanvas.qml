pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import QtQuick.Window
import Quickshell
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services
import "core"
import "core/Constants.js" as Constants
import "core/CropMath.js" as CropMath
import "core/DrawingRenderer.js" as DrawingRenderer
import "core/Helpers.js" as Helpers

Item {
    id: root

    required property var editorState
    required property Item focusTarget

    clip: true

    property real topInset: Style.spacingL
    property real bottomInset: Style.spacingL
    property real horizontalInset: Style.spacingXL

    // Clicking empty workspace outside the image/handles area unselects or commits inline text.
    MouseArea {
        anchors.fill: parent
        z: -3
        acceptedButtons: Qt.LeftButton
        onPressed: {
            if (root.focusTarget)
                root.focusTarget.forceActiveFocus();
            if (root.editorState.isTyping)
                root.editorState.commitTypingText();
            else if (root.editorState.selectedStroke)
                root.editorState.deselectStrokeForEditing();
        }
    }

    readonly property bool isCropping: root.editorState.currentTool === "crop"
    readonly property var _uncroppedDims: CropMath.getUncroppedDimensions(root.editorState.screenshotWidth, root.editorState.screenshotHeight, root.editorState.rotationAngle)
    readonly property int uncroppedW: Math.max(1, root._uncroppedDims.width)
    readonly property int uncroppedH: Math.max(1, root._uncroppedDims.height)
    readonly property int cropW: root.isCropping ? root.uncroppedW : Math.max(1, Math.round(root.editorState.cropRect.width > 0 ? root.editorState.cropRect.width : root.uncroppedW))
    readonly property int cropH: root.isCropping ? root.uncroppedH : Math.max(1, Math.round(root.editorState.cropRect.height > 0 ? root.editorState.cropRect.height : root.uncroppedH))
    readonly property real viewCropX: root.isCropping ? 0 : root.editorState.cropRect.x
    readonly property real viewCropY: root.isCropping ? 0 : root.editorState.cropRect.y
    // Scale frame padding (2%/step) and corner radius (1%/step) on a 0..10 scale relative to the shorter image side.
    readonly property real _frameRefSide: Math.max(1, Math.min(root.cropW, root.cropH))
    readonly property real effectiveRadius: root.editorState.effectiveBackgroundMode !== "none"
        ? Math.round(Math.min(root._frameRefSide * (root.editorState.backgroundRadius * 0.01), root._frameRefSide * Constants.maxFrameRadiusRatio))
        : 0
    readonly property real pad: root.editorState.effectiveBackgroundMode !== "none"
        ? Math.round(root._frameRefSide * (root.editorState.backgroundPadding * 0.02))
        : 0
    readonly property real fitInnerRadius: root.effectiveRadius * root.fitScale
    readonly property real totalW: root.cropW + root.pad * 2
    readonly property real totalH: root.cropH + root.pad * 2
    readonly property real vpX: root.pad * root.displayScale
    readonly property real vpY: root.pad * root.displayScale
    readonly property real vpW: root.cropW * root.displayScale
    readonly property real vpH: root.cropH * root.displayScale
    readonly property real availableWidth: Math.max(1, root.width - root.horizontalInset * 2)
    readonly property real availableHeight: Math.max(1, root.height - root.topInset - root.bottomInset)

    readonly property real fitScale: {
        if (root.availableWidth <= 40 || root.availableHeight <= 40 || root.totalW <= 0 || root.totalH <= 0)
            return 1.0;
        const sx = root.availableWidth / root.totalW;
        const sy = root.availableHeight / root.totalH;
        return Math.min(1.0, Math.min(sx, sy));
    }

    readonly property real displayScale: root.fitScale * root.editorState.zoomScale
    // Match fitScale (independent of zoomScale) so both drawing (small buffer) and zooming (GPU Scale) stay instant.
    readonly property real canvasScale: Math.max(0.1, root.fitScale)
    readonly property string imageUrl: CaptureService.imagePath ? FilesService.toFileUri(CaptureService.imagePath) : ""
    property int _exportCounter: 0

    function hasImageDependentStroke() {
        const arr = root.editorState.strokes;
        for (let i = 0; i < arr.length; i++) {
            const t = arr[i] && arr[i].tool;
            if (t === "pixelate" || t === "callout")
                return true;
        }
        const cur = root.editorState.currentStroke;
        if (cur && cur.tool === "pixelate")
            return true;
        const copied = root.editorState.pastePreviewActive ? root.editorState.copiedStroke : null;
        return Boolean(copied && (copied.tool === "pixelate" || copied.tool === "callout"));
    }

    function buildRenderConfig(targetCanvas, cropOverride) {
        const useOverride = Boolean(cropOverride && cropOverride.width > 0 && cropOverride.height > 0);
        const hasCrop = useOverride || (!root.isCropping && root.editorState.hasSelection);
        const effCrop = useOverride ? cropOverride : root.editorState.cropRect;
        return {
            "roundRect": Boolean(ConfigService.pref("roundRect", true)),
            "roundHighlighter": Boolean(root.editorState.roundHighlighter),
            "sourceImageUrl": root.imageUrl,
            "sourceWidth": root.editorState.screenshotWidth,
            "sourceHeight": root.editorState.screenshotHeight,
            "bgImageItem": sourceImage,
            "canvas": targetCanvas,
            "canvasWidth": useOverride ? Math.max(1, Math.round(effCrop.width)) : root.cropW,
            "canvasHeight": useOverride ? Math.max(1, Math.round(effCrop.height)) : root.cropH,
            "canvasMinX": hasCrop ? effCrop.x : 0,
            "canvasMinY": hasCrop ? effCrop.y : 0,
            "stampFontFamily": root.editorState.textFontFamily,
            "stampOuterRing": Boolean(root.editorState.stampOuterRing),
            "bgRotation": root.editorState.rotationAngle,
            "bgFlipH": root.editorState.flipH,
            "bgFlipV": root.editorState.flipV,
            "hasActiveCropSelection": hasCrop,
            "cropRect": effCrop,
            "censorStrokes": root.editorState.strokes.filter(s => s && (s.tool === "pixelate" || s.tool === "redact"))
        };
    }

    function buildSpotlightConfig(cropOverride) {
        const useOverride = Boolean(cropOverride && cropOverride.width > 0 && cropOverride.height > 0);
        const hasCrop = useOverride || (!root.isCropping && root.editorState.hasSelection);
        const effCrop = useOverride ? cropOverride : root.editorState.cropRect;
        return {
            "screenshotWidth": useOverride ? Math.max(1, Math.round(effCrop.width)) : root.cropW,
            "screenshotHeight": useOverride ? Math.max(1, Math.round(effCrop.height)) : root.cropH,
            "spotlightIntensity": root.editorState.spotlightIntensity,
            "hasActiveCropSelection": hasCrop,
            "cropRect": effCrop,
            "effectiveBackgroundMode": root.editorState.effectiveBackgroundMode,
            "backgroundCornerRadius": root.effectiveRadius,
            "roundRect": true,
            "cornerRadius": Style.cornerRadius
        };
    }

    function drawWatermarkOverlay(ctx, cropOverride) {
        if (!root.editorState.watermarkEnabled)
            return;
        const useOverride = Boolean(cropOverride && cropOverride.width > 0 && cropOverride.height > 0);
        DrawingRenderer.drawWatermark(ctx, {
            "enabled": true,
            "opacity": Math.max(Constants.watermarkMinOpacity / 100.0, Math.min(Constants.watermarkMaxOpacity / 100.0, (root.editorState.watermarkOpacity || ConfigService.prefDefaults.watermarkOpacity) / 100.0)),
            "position": root.editorState.watermarkPosition || ConfigService.prefDefaults.watermarkPosition,
            "text": root.editorState.watermarkText || ConfigService.prefDefaults.watermarkText,
            "textScale": Math.max(Constants.watermarkMinTextScale, Math.min(Constants.watermarkMaxTextScale, (root.editorState.watermarkScale || ConfigService.prefDefaults.watermarkScale) / 100.0)),
            "canvasWidth": useOverride ? Math.max(1, Math.round(cropOverride.width)) : root.cropW,
            "canvasHeight": useOverride ? Math.max(1, Math.round(cropOverride.height)) : root.cropH
        }, {
            "formatWatermarkText": function(pattern) {
                return Helpers.formatWatermarkText(pattern, Quickshell);
            }
        });
    }

    property int _liveSpotlightRev: 0

    readonly property var _activePastePreview: (root.editorState.pastePreviewActive && root.editorState.copiedStroke && root.editorState.copiedStroke.tool === "spotlight")
        ? root.editorState.getPastePreviewStroke()
        : null

    readonly property var activeSpotlightStroke: {
        if (root.editorState.currentStroke && root.editorState.currentStroke.tool === "spotlight")
            return root.editorState.currentStroke;
        if (root._activePastePreview)
            return root._activePastePreview;
        if (drawMouseArea.isDraggingSelectedStroke && root.editorState.selectedStroke && root.editorState.selectedStroke.tool === "spotlight")
            return root.editorState.selectedStroke;
        return null;
    }

    readonly property bool useLiveSpotlightOverlay: {
        const _rev = root._liveSpotlightRev;
        if (_rev < 0 || !activeSpotlightStroke || !activeSpotlightStroke.points || activeSpotlightStroke.points.length < 2)
            return false;
        return true;
    }

    // Rebuilds only when spotlight count/identity changes; delegates react to _liveSpotlightRev in place.
    readonly property var liveSpotlights: {
        const out = [];
        const list = root.editorState.strokes;
        for (let i = 0; i < list.length; i++) {
            const s = list[i];
            if (s && s.tool === "spotlight")
                out.push(s);
        }
        const cur = root.editorState.currentStroke;
        if (cur && cur.tool === "spotlight")
            out.push(cur);
        if (root.editorState.pastePreviewActive && root.editorState.copiedStroke && root.editorState.copiedStroke.tool === "spotlight")
            out.push("__pastePreview__");
        return out;
    }

    function buildLiveSpotlightSvgPath(w, h) {
        if (w <= 0 || h <= 0)
            return "";
        const list = root.liveSpotlights;
        const rects = [];
        for (let i = 0; i < list.length; i++) {
            const raw = list[i] === "__pastePreview__" ? root._activePastePreview : list[i];
            if (!raw || !raw.points || raw.points.length < 2)
                continue;
            const p0 = raw.points[0];
            const p1 = raw.points[raw.points.length - 1];
            const rx = (Math.min(p0.x, p1.x) - root.viewCropX) * root.fitScale;
            const ry = (Math.min(p0.y, p1.y) - root.viewCropY) * root.fitScale;
            const rw = Math.abs(p1.x - p0.x) * root.fitScale;
            const rh = Math.abs(p1.y - p0.y) * root.fitScale;
            if (rw > 0 && rh > 0)
                rects.push({ x: rx, y: ry, w: rw, h: rh });
        }
        return Helpers.buildSpotlightSvgPath(rects, w, h, Style.cornerRadius * root.fitScale);
    }

    onUseLiveSpotlightOverlayChanged: {
        drawingCanvas.requestPaint();
        root.requestOverlayPaint();
    }

    function _collectAnnotationLayers(skipEditing) {
        const strokes = root.editorState.strokes;
        const cur = root.editorState.currentStroke;
        const bakeCur = cur && (!skipEditing || !Helpers.isOverlaySafe(cur));
        const pastePreview = (skipEditing && root.editorState.pastePreviewActive)
            ? root.editorState.getPastePreviewStroke()
            : null;
        const bakePaste = pastePreview && !Helpers.isOverlaySafe(pastePreview);
        const useAltGpu = drawMouseArea.isAltGpuMove && Helpers.isOverlaySafe(drawMouseArea._altTargetStroke);
        const skipDragged = skipEditing && (
            useAltGpu
            || (root.editorState.currentTool === "select" && !root.editorState.pastePreviewActive && Helpers.isOverlaySafe(root.editorState.selectedStroke))
        );
        const skippedStroke = useAltGpu
            ? drawMouseArea._altTargetStroke
            : root.editorState.selectedStroke;

        const pixelates = [];
        const redacts = [];
        const spotlights = [];
        const rest = [];
        for (let i = 0; i < strokes.length; i++) {
            const stroke = strokes[i];
            if (stroke.tool === "pixelate") {
                pixelates.push(stroke);
            } else if (stroke.tool === "spotlight") {
                spotlights.push(stroke);
            } else if (stroke.tool === "redact") {
                if (skipDragged && stroke === skippedStroke)
                    continue;
                redacts.push(stroke);
            } else {
                if (skipEditing && root.editorState.isTyping && stroke === root.editorState.editingStroke)
                    continue;
                if (skipDragged && stroke === skippedStroke)
                    continue;
                rest.push(stroke);
            }
        }
        if (bakeCur) {
            if (cur.tool === "pixelate")
                pixelates.push(cur);
            else if (cur.tool === "spotlight")
                spotlights.push(cur);
            else if (cur.tool === "redact")
                redacts.push(cur);
            else
                rest.push(cur);
        }
        if (bakePaste) {
            if (pastePreview.tool === "pixelate")
                pixelates.push(pastePreview);
            else if (pastePreview.tool === "spotlight")
                spotlights.push(pastePreview);
            else if (pastePreview.tool === "redact")
                redacts.push(pastePreview);
            else
                rest.push(pastePreview);
        }
        return { pixelates: pixelates, redacts: redacts, spotlights: spotlights, rest: rest };
    }

    function drawAnnotations(ctx, renderConfig, skipEditing, cropOverride, forceCensors) {
        if (!root.editorState.showAnnotations && !forceCensors)
            return;

        const layers = _collectAnnotationLayers(skipEditing);
        for (let i = 0; i < layers.pixelates.length; i++)
            DrawingRenderer.drawStroke(ctx, layers.pixelates[i], Helpers, Qt, Style, renderConfig);
        for (let i = 0; i < layers.redacts.length; i++)
            DrawingRenderer.drawStroke(ctx, layers.redacts[i], Helpers, Qt, Style, renderConfig);

        const deferForLiveSpotlight = skipEditing && root.useLiveSpotlightOverlay;
        if (layers.spotlights.length > 0 && !deferForLiveSpotlight)
            DrawingRenderer.drawSpotlightOverlay(ctx, layers.spotlights, root.buildSpotlightConfig(cropOverride));

        // During live spotlight preview, overlayCanvas (z: 2) draws rest strokes above liveSpotlightOverlay (z: 1).
        if (!deferForLiveSpotlight) {
            for (let i = 0; i < layers.rest.length; i++)
                DrawingRenderer.drawStroke(ctx, layers.rest[i], Helpers, Qt, Style, renderConfig);
        }
    }

    function frameParams() {
        if (root.editorState.effectiveBackgroundMode === "none")
            return null;
        return {
            "mode": root.editorState.effectiveBackgroundMode,
            "pad": root.pad,
            "radius": root.effectiveRadius,
            "solidColor": root.editorState.backgroundSolidColor.toString(),
            "gradientStart": root.editorState.backgroundGradientStart.toString(),
            "gradientEnd": root.editorState.backgroundGradientEnd.toString(),
            "gradientAngle": root.editorState.backgroundGradientAngle,
            "shadow": root.editorState.backgroundShadow
        };
    }

    function renderCompositeFile(callback, ext, prefix, cropOverride) {
        if (!root.imageUrl) {
            if (callback)
                callback("");
            return;
        }
        const suffix = ext || ".png";
        const filePrefix = prefix || ConfigService.tempPrefixExport;
        _exportCounter += 1;
        exportCanvas.enqueueExport(ConfigService.tempDir + "/" + filePrefix + Date.now() + "-" + _exportCounter + suffix, callback, cropOverride || null);
    }

    readonly property int overlayBucketPx: 128
    readonly property real _overlayBasePad: 16
    readonly property real _overlayStrokePadMin: 24
    readonly property real _overlayStrokePadScale: 4
    readonly property real _overlayLogicalPad: 8
    readonly property real _hoverLogicalPad: 12

    function _canvasLogicalSize() {
        return {
            w: Math.max(1, Math.round(root.cropW * root.canvasScale)),
            h: Math.max(1, Math.round(root.cropH * root.canvasScale))
        };
    }

    function _strokeCanvasBox(stroke, extraLogicalPad) {
        if (!stroke || !stroke.points || stroke.points.length === 0)
            return null;
        const s = root.canvasScale;
        const fullW = root.cropW * s;
        const fullH = root.cropH * s;
        if (stroke.tool === "callout" && stroke.points.length !== 4)
            return { x1: -extraLogicalPad, y1: -extraLogicalPad, x2: fullW + extraLogicalPad, y2: fullH + extraLogicalPad };
        const b = Helpers.getStrokeBBox(stroke, root.editorState.measureTextBounds);
        const visualW = Helpers.getStrokeVisualWidth(stroke);
        const tightPad = stroke.tool === "rect" || stroke.tool === "ellipse" || stroke.tool === "redact"
            || stroke.tool === "image" || stroke.tool === "pixelate" || stroke.tool === "spotlight"
            || stroke.tool === "text" || stroke.tool === "callout";
        const imgPad = tightPad
            ? (visualW * 0.5 + root._overlayBasePad)
            : Math.max(root._overlayStrokePadMin, visualW * root._overlayStrokePadScale);
        return {
            x1: (b.minX - imgPad - root.viewCropX) * s - extraLogicalPad,
            y1: (b.minY - imgPad - root.viewCropY) * s - extraLogicalPad,
            x2: (b.maxX + imgPad - root.viewCropX) * s + extraLogicalPad,
            y2: (b.maxY + imgPad - root.viewCropY) * s + extraLogicalPad
        };
    }

    function _unionBox(a, b) {
        if (!a) return b;
        if (!b) return a;
        return {
            x1: Math.min(a.x1, b.x1),
            y1: Math.min(a.y1, b.y1),
            x2: Math.max(a.x2, b.x2),
            y2: Math.max(a.y2, b.y2)
        };
    }

    function _applyCanvasBox(target, box, minX, minY, maxW, maxH) {
        let qx = minX;
        let qy = minY;
        let qw = 1;
        let qh = 1;
        if (box) {
            const bucket = root.overlayBucketPx;
            const maxX = minX + maxW;
            const maxY = minY + maxH;
            qx = Math.max(minX, Math.floor((box.x1 - minX) / bucket) * bucket + minX);
            qy = Math.max(minY, Math.floor((box.y1 - minY) / bucket) * bucket + minY);
            const qx2 = Math.min(maxX, Math.ceil((box.x2 - minX) / bucket) * bucket + minX);
            const qy2 = Math.min(maxY, Math.ceil((box.y2 - minY) / bucket) * bucket + minY);
            qw = Math.max(1, Math.round(qx2 - qx));
            qh = Math.max(1, Math.round(qy2 - qy));
        }
        if (target._boxX !== qx) target._boxX = qx;
        if (target._boxY !== qy) target._boxY = qy;
        if (target.width !== qw) target.width = qw;
        if (target.height !== qh) target.height = qh;
    }

    function _resolveHandlesState() {
        const altGpu = drawMouseArea.isAltGpuMove;
        const inSelectMode = root.editorState.currentTool === "select";
        const active = root.editorState.showAnnotations && (inSelectMode || altGpu);
        if (!active)
            return { active: false, inSelectMode: false, sel: null, liveStroke: null, hovered: null, handleStroke: null };
        const sel = altGpu
            ? drawMouseArea._altTargetStroke
            : (inSelectMode ? root.editorState.selectedStroke : null);
        const pastePreview = (inSelectMode && !altGpu && root.editorState.pastePreviewActive)
            ? root.editorState.getPastePreviewStroke()
            : null;
        const candidate = Helpers.isOverlaySafe(pastePreview)
            ? pastePreview
            : (Helpers.isOverlaySafe(sel) ? sel : null);
        const liveStroke = (candidate && !(root.editorState.isTyping && candidate === root.editorState.editingStroke))
            ? candidate
            : null;
        let hovered = null;
        if (inSelectMode && !drawMouseArea.isDraggingSelectedStroke && drawMouseArea.hoveredStrokeIdx >= 0 && drawMouseArea.hoveredStrokeIdx < root.editorState.strokes.length) {
            const h = root.editorState.strokes[drawMouseArea.hoveredStrokeIdx];
            if (h && h !== sel)
                hovered = h;
        }
        const handleStroke = inSelectMode ? (pastePreview || sel) : null;
        return {
            active: true,
            inSelectMode: inSelectMode,
            sel: sel,
            liveStroke: liveStroke,
            hovered: hovered,
            handleStroke: handleStroke
        };
    }

    function requestOverlayPaint() {
        const sz = _canvasLogicalSize();
        if (root.editorState.showAnnotations && root.useLiveSpotlightOverlay) {
            _applyCanvasBox(overlayCanvas, { x1: 0, y1: 0, x2: sz.w, y2: sz.h }, 0, 0, sz.w, sz.h);
            overlayCanvas.requestPaint();
            return;
        }
        const cur = root.editorState.currentStroke;
        const active = root.editorState.showAnnotations && Helpers.isOverlaySafe(cur);
        const box = active ? _strokeCanvasBox(cur, root._overlayLogicalPad) : null;
        _applyCanvasBox(overlayCanvas, box, 0, 0, sz.w, sz.h);
        overlayCanvas.requestPaint();
    }

    function requestHandlesPaint() {
        const pad = handlesCanvas.pad;
        const sz = _canvasLogicalSize();
        const hs = _resolveHandlesState();
        let box = null;
        if (hs.active) {
            const primary = hs.inSelectMode ? (hs.handleStroke || hs.liveStroke) : hs.liveStroke;
            if (primary)
                box = _unionBox(box, _strokeCanvasBox(primary, hs.inSelectMode ? pad : root._overlayLogicalPad));
            if (hs.hovered)
                box = _unionBox(box, _strokeCanvasBox(hs.hovered, root._hoverLogicalPad));
            if (box && drawMouseArea.isGpuTranslatingMove) {
                const ox = drawMouseArea.dragOffsetX * root.canvasScale;
                const oy = drawMouseArea.dragOffsetY * root.canvasScale;
                box = { x1: box.x1 - ox, y1: box.y1 - oy, x2: box.x2 - ox, y2: box.y2 - oy };
            }
        }
        _applyCanvasBox(handlesCanvas, box, -pad, -pad, sz.w + pad * 2, sz.h + pad * 2);
        handlesCanvas.requestPaint();
    }

    onCanvasScaleChanged: {
        if (overlayCanvas._hasContent)
            root.requestOverlayPaint();
        if (root._resolveHandlesState().active)
            root.requestHandlesPaint();
    }

    onEffectiveRadiusChanged: {
        if (root._resolveHandlesState().active)
            root.requestHandlesPaint();
    }

    function _canPaintHandles() {
        return root.editorState.showAnnotations
            && (root.editorState.currentTool === "select" || drawMouseArea.isAltGpuMove)
            && !(root.editorState.currentStroke && root.editorState.currentStroke.tool === "spotlight");
    }

    onImageUrlChanged: {
        if (!exportCanvas.pendingCallback)
            exportCanvas._syncLoadedImage(root.imageUrl);
    }

    Connections {
        target: root.editorState
        function onPaintRequested() {
            drawingCanvas.requestPaint();
            if (overlayCanvas._hasContent || (root.editorState.showAnnotations && Helpers.isOverlaySafe(root.editorState.currentStroke)))
                root.requestOverlayPaint();
            if (root._canPaintHandles())
                root.requestHandlesPaint();
        }
        function onHandlesPaintRequested() {
            if (root._canPaintHandles())
                root.requestHandlesPaint();
        }
        function onImageReset() {
            drawMouseArea.hoveredStrokeIdx = -1;
            root.requestHandlesPaint();
        }
        function onWatermarkEnabledChanged() { drawingCanvas.requestPaint(); }
        function onWatermarkTextChanged() {
            if (root.editorState.watermarkEnabled)
                drawingCanvas.requestPaint();
        }
        function onCurrentToolChanged() { root.requestHandlesPaint(); }
        function onShowAnnotationsChanged() {
            if (!root.editorState.showAnnotations)
                root.requestHandlesPaint();
        }
        function onZoomScaleChanged() {
            if (root.editorState.currentTool === "select"
                && (root.editorState.selectedStroke || root.editorState.pastePreviewActive || drawMouseArea.hoveredStrokeIdx >= 0)) {
                root.requestHandlesPaint();
            }
        }
    }

    Binding {
        target: root.editorState
        property: "editScale"
        value: root.displayScale
    }

    Item {
        id: boardContainer

        x: (root.width - root.totalW * root.displayScale) / 2 + root.editorState.panX
        y: root.topInset + (root.availableHeight - root.totalH * root.displayScale) / 2 + root.editorState.panY
        width: root.totalW * root.displayScale
        height: root.totalH * root.displayScale

        Component.onCompleted: root.editorState.boardContainerItem = boardContainer
        Component.onDestruction: {
            if (root.editorState && root.editorState.boardContainerItem === boardContainer)
                root.editorState.boardContainerItem = null;
        }

        // Elevated shadow frame so screenshots never blend into Style.surface
        ElevationShadow {
            anchors.fill: parent
            z: -1
            visible: root.cropW > 0 && root.cropH > 0 && root.editorState.zoomScale <= 1.05
            level: Style.elevationLevel3
            targetColor: root.editorState.effectiveBackgroundMode !== "none" ? Style.surfaceContainer : Style.surfaceContainerLow
            targetRadius: 0
        }

        // Crisp 1px outline when no background padding frame is active
        Rectangle {
            anchors.fill: parent
            z: 5
            color: "transparent"
            visible: ConfigService.pref("showCanvasBorder", true) && root.editorState.effectiveBackgroundMode === "none" && root.cropW > 0 && root.cropH > 0
            border.width: Style.outlineWidth
            border.color: Style.outlineMedium
        }

        // Fixed fitScale layer GPU-scaled by zoomScale so background frame, RectangularShadow,
        // viewportMask (MSAA 4x), and canvasViewport (MultiEffect) never reallocate FBOs while zooming.
        Item {
            id: frameZoomLayer
            x: 0
            y: 0
            width: Math.max(1, Math.round(root.totalW * root.fitScale))
            height: Math.max(1, Math.round(root.totalH * root.fitScale))
            transformOrigin: Item.TopLeft
            transform: Scale {
                xScale: root.editorState.zoomScale
                yScale: root.editorState.zoomScale
            }

            // GPU background frame fill (zero Canvas FBO overhead)
            Rectangle {
                anchors.fill: parent
                visible: root.editorState.effectiveBackgroundMode === "solid"
                color: root.editorState.backgroundSolidColor
            }

            Shape {
                id: frameGradientShape
                anchors.fill: parent
                visible: root.editorState.effectiveBackgroundMode === "gradient"
                readonly property real angleRad: (root.editorState.backgroundGradientAngle * Math.PI) / 180

                ShapePath {
                    strokeWidth: -1
                    strokeColor: "transparent"
                    fillGradient: LinearGradient {
                        x1: frameGradientShape.width / 2 - Math.cos(frameGradientShape.angleRad) * frameGradientShape.width / 2
                        y1: frameGradientShape.height / 2 - Math.sin(frameGradientShape.angleRad) * frameGradientShape.height / 2
                        x2: frameGradientShape.width / 2 + Math.cos(frameGradientShape.angleRad) * frameGradientShape.width / 2
                        y2: frameGradientShape.height / 2 + Math.sin(frameGradientShape.angleRad) * frameGradientShape.height / 2
                        GradientStop { position: 0; color: root.editorState.backgroundGradientStart }
                        GradientStop { position: 1; color: root.editorState.backgroundGradientEnd }
                    }
                    startX: 0
                    startY: 0
                    PathLine { x: frameGradientShape.width; y: 0 }
                    PathLine { x: frameGradientShape.width; y: frameGradientShape.height }
                    PathLine { x: 0; y: frameGradientShape.height }
                    PathLine { x: 0; y: 0 }
                }
            }

            // GPU SDF RectangularShadow (Qt 6.9+) for zero-lag live shadow preview
            RectangularShadow {
                readonly property bool active: root.editorState.effectiveBackgroundMode !== "none" && root.editorState.backgroundShadow > 0
                readonly property var shadowParams: active ? Helpers.getFrameShadowParams(root.editorState.backgroundShadow, canvasViewport.width, canvasViewport.height, 1.0) : null
                anchors.fill: canvasViewport
                visible: active
                radius: root.fitInnerRadius
                blur: shadowParams ? shadowParams.blur : 0
                spread: 0
                offset.x: 0
                offset.y: shadowParams ? shadowParams.offsetY : 0
                color: shadowParams ? Qt.rgba(0, 0, 0, shadowParams.opacity) : "transparent"
            }

            Rectangle {
                id: viewportMask
                anchors.fill: canvasViewport
                radius: root.fitInnerRadius
                antialiasing: true
                visible: false
                layer.enabled: root.fitInnerRadius > 0
                layer.smooth: true
                layer.samples: 4
            }

            // Image + Annotation surface
            Item {
                id: canvasViewport
                x: root.pad * root.fitScale
                y: root.pad * root.fitScale
                width: root.cropW * root.fitScale
                height: root.cropH * root.fitScale
                clip: true
                layer.enabled: root.fitInnerRadius > 0
                layer.smooth: true
                layer.effect: MultiEffect {
                    maskEnabled: true
                    maskSource: viewportMask
                    // Matches dux-shell's antialiased rounded mask threshold so frame corners stay crisp.
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }

                Image {
                    id: sourceImage
                    width: root.editorState.screenshotWidth
                    height: root.editorState.screenshotHeight
                    x: (root.uncroppedW / 2 - root.viewCropX) * root.fitScale - width / 2
                    y: (root.uncroppedH / 2 - root.viewCropY) * root.fitScale - height / 2
                    source: root.imageUrl
                    asynchronous: true
                    cache: false
                    smooth: true
                    mipmap: false
                    fillMode: Image.PreserveAspectFit
                    transform: [
                        Scale {
                            origin.x: sourceImage.width / 2
                            origin.y: sourceImage.height / 2
                            xScale: (root.editorState.flipH ? -1 : 1) * root.fitScale
                            yScale: (root.editorState.flipV ? -1 : 1) * root.fitScale
                        },
                        Rotation {
                            origin.x: sourceImage.width / 2
                            origin.y: sourceImage.height / 2
                            angle: root.editorState.rotationAngle
                        }
                    ]
                    onStatusChanged: {
                        if (status === Image.Ready) {
                            let needDrawingRepaint = root.hasImageDependentStroke();
                            if (CaptureService.imageWidth <= 0 && implicitWidth > 0) {
                                root.editorState.screenshotWidth = implicitWidth;
                                root.editorState.screenshotHeight = implicitHeight;
                                if (!root.editorState.hasSelection)
                                    root.editorState.cropRect = Qt.rect(0, 0, implicitWidth, implicitHeight);
                                needDrawingRepaint = true;
                            }
                            if (needDrawingRepaint)
                                drawingCanvas.requestPaint();
                            if (root.editorState.currentStroke && root.editorState.currentStroke.tool === "callout")
                                root.requestOverlayPaint();
                        }
                    }
                }

                Canvas {
                    id: drawingCanvas
                    x: 0
                    y: 0
                    width: Math.max(1, Math.round(root.cropW * root.canvasScale))
                    height: Math.max(1, Math.round(root.cropH * root.canvasScale))
                    renderTarget: Canvas.Image
                    renderStrategy: Canvas.Immediate

                    Component.onCompleted: root.editorState.activeCanvas = drawingCanvas
                    Component.onDestruction: {
                        if (root.editorState && root.editorState.activeCanvas === drawingCanvas)
                            root.editorState.activeCanvas = null;
                    }

                    onPaint: {
                        const ctx = getContext("2d");
                        if (!ctx)
                            return;
                        ctx.reset();
                        ctx.save();
                        ctx.scale(root.canvasScale, root.canvasScale);
                        ctx.translate(-root.viewCropX, -root.viewCropY);

                        const renderConfig = root.buildRenderConfig(drawingCanvas);
                        root.drawAnnotations(ctx, renderConfig, true);

                        ctx.restore();

                        if (root.editorState.watermarkEnabled) {
                            ctx.save();
                            ctx.scale(root.canvasScale, root.canvasScale);
                            root.drawWatermarkOverlay(ctx);
                            ctx.restore();
                        }
                        if (root.editorState.currentTool === "colorpicker")
                            root.editorState.refreshHoveredColor();
                    }
                }

                // Native GPU Shape spotlight overlay: deterministic OddEvenFill cutout for 1..N overlapping spotlights.
                Shape {
                    id: liveSpotlightOverlay
                    anchors.fill: parent
                    z: 1
                    visible: root.useLiveSpotlightOverlay && root.editorState.showAnnotations && root.liveSpotlights.length > 0
                    opacity: Math.max(0, Math.min(1, root.editorState.spotlightIntensity / 100.0))

                    ShapePath {
                        fillRule: ShapePath.OddEvenFill
                        fillColor: "#000000"
                        strokeColor: "transparent"
                        strokeWidth: 0
                        PathSvg {
                            path: {
                                const _rev = root._liveSpotlightRev;
                                if (_rev < 0 || !liveSpotlightOverlay.visible)
                                    return "";
                                return root.buildLiveSpotlightSvgPath(liveSpotlightOverlay.width, liveSpotlightOverlay.height);
                            }
                        }
                    }
                }

                // Live overlay layer: draws the active non-pixelate/spotlight stroke while creating it
                // without repainting baked strokes (selection/hover/handles live on handlesCanvas).
                Canvas {
                    id: overlayCanvas
                    property bool _hasContent: false
                    property real _boxX: 0
                    property real _boxY: 0
                    x: _boxX
                    y: _boxY
                    z: 2
                    width: 1
                    height: 1
                    renderTarget: Canvas.Image
                    renderStrategy: Canvas.Immediate

                    onPaint: {
                        const ctx = getContext("2d");
                        if (!ctx)
                            return;
                        ctx.reset();
                        const showLiveSpotlightRest = root.editorState.showAnnotations && root.useLiveSpotlightOverlay;
                        const cur = root.editorState.currentStroke;
                        const active = showLiveSpotlightRest || (root.editorState.showAnnotations && Helpers.isOverlaySafe(cur));
                        _hasContent = active;
                        if (!active)
                            return;

                        ctx.save();
                        ctx.scale(root.canvasScale, root.canvasScale);
                        ctx.translate(-root.viewCropX - _boxX / root.canvasScale, -root.viewCropY - _boxY / root.canvasScale);

                        const renderConfig = root.buildRenderConfig(overlayCanvas);
                        if (showLiveSpotlightRest) {
                            const layers = root._collectAnnotationLayers(true);
                            for (let i = 0; i < layers.rest.length; i++)
                                DrawingRenderer.drawStroke(ctx, layers.rest[i], Helpers, Qt, Style, renderConfig);
                        } else {
                            DrawingRenderer.drawStroke(ctx, cur, Helpers, Qt, Style, renderConfig);
                        }

                        ctx.restore();
                    }
                }
            }
        }

        // Unclipped overlay for crop and selection handles so handles outside the image stay visible.
        Canvas {
            id: handlesCanvas
            readonly property real pad: 48
            property real _boxX: -pad
            property real _boxY: -pad
            x: root.vpX + (_boxX + drawMouseArea.dragOffsetX * root.canvasScale) * root.editorState.zoomScale
            y: root.vpY + (_boxY + drawMouseArea.dragOffsetY * root.canvasScale) * root.editorState.zoomScale
            width: 1
            height: 1
            z: 20
            renderTarget: Canvas.Image
            renderStrategy: Canvas.Immediate
            transform: Scale {
                xScale: root.editorState.zoomScale
                yScale: root.editorState.zoomScale
            }

            onPaint: {
                const ctx = getContext("2d");
                if (!ctx)
                    return;
                ctx.reset();
                ctx.save();

                const hs = root._resolveHandlesState();
                if (hs.active) {
                    ctx.scale(root.canvasScale, root.canvasScale);
                    ctx.translate(-root.viewCropX - _boxX / root.canvasScale, -root.viewCropY - _boxY / root.canvasScale);
                    if (drawMouseArea.isGpuTranslatingMove)
                        ctx.translate(-drawMouseArea.dragOffsetX, -drawMouseArea.dragOffsetY);

                    if (hs.liveStroke) {
                        ctx.save();
                        ctx.beginPath();
                        if (root.effectiveRadius > 0)
                            ctx.roundedRect(root.viewCropX, root.viewCropY, root.cropW, root.cropH, root.effectiveRadius, root.effectiveRadius);
                        else
                            ctx.rect(root.viewCropX, root.viewCropY, root.cropW, root.cropH);
                        ctx.clip();
                        const renderConfig = root.buildRenderConfig(handlesCanvas);
                        DrawingRenderer.drawStroke(ctx, hs.liveStroke, Helpers, Qt, Style, renderConfig);
                        ctx.restore();
                    }
                    if (hs.hovered)
                        DrawingRenderer.drawHoverOutline(ctx, hs.hovered, Style, Helpers, root.displayScale);
                    if (hs.handleStroke)
                        DrawingRenderer.drawSelectionHandles(ctx, hs.handleStroke, Style, Helpers, root.displayScale);
                }

                ctx.restore();
            }
        }

        // Native Scene Graph crop & OCR/QR scan overlay: zero Canvas repaints.
        CropOverlay {
            x: root.vpX
            y: root.vpY
            width: root.vpW
            height: root.vpH
            z: 20
            cropRect: root.editorState.cropRect
            displayScale: root.displayScale
            isScanMode: root.editorState.scanMode !== ""
            active: root.editorState.currentTool === "crop"
        }

        // Unclipped hit area matching handlesCanvas so handles outside the image remain interactive.
        DrawMouseArea {
            id: drawMouseArea
            hitPad: handlesCanvas.pad * root.editorState.zoomScale
            x: root.vpX - hitPad
            y: root.vpY - hitPad
            width: root.vpW + hitPad * 2
            height: root.vpH + hitPad * 2
            z: 21
            window: root.editorState
            drawingCanvas: drawingCanvas
            overlayCanvas: overlayCanvas
            handlesCanvas: handlesCanvas
            editorCanvas: root
            radialMenu: radialMenu
            toolOptions: toolOptionsPopover

            onPressed: {
                if (root.focusTarget)
                    root.focusTarget.forceActiveFocus();
            }
        }

        Item {
            x: root.vpX
            y: root.vpY
            width: root.vpW
            height: root.vpH
            z: 25

            InlineTextEditor {
                id: inlineEditor
                window: root.editorState
                drawingCanvas: drawingCanvas
            }
        }

        // M3 Expressive Canvas Color Picker Card (F or Hold G)
        StyledRect {
            id: magnifierItem
            readonly property bool activeInspect: (root.editorState.enableMagnifier || root.editorState.currentTool === "colorpicker") && drawMouseArea.containsMouse
            readonly property color sampled: root.editorState.hoveredColor
            readonly property bool isLightSample: Helpers.getLuminance(sampled) > Constants.luminanceLightThreshold
            readonly property color swatchTextColor: isLightSample ? ThemeService.contrastDark : ThemeService.contrastLight
            readonly property string hexStr: activeInspect ? Helpers.formatHexColor(sampled).toUpperCase() : ""
            readonly property string rgbStr: activeInspect ? (Math.round(sampled.r * 255) + ", " + Math.round(sampled.g * 255) + ", " + Math.round(sampled.b * 255)) : ""
            readonly property real loupeZoom: 6.0

            visible: activeInspect
            width: 140
            implicitHeight: inspectorCol.implicitHeight
            radius: Style.cornerRadiusL
            color: Style.surfaceContainerHigh
            border.width: Style.outlineWidth
            border.color: Style.outlineMedium
            clip: true
            z: 30

            readonly property real cursorPxX: root.vpX + root.editorState.cursorX * root.displayScale
            readonly property real cursorPxY: root.vpY + root.editorState.cursorY * root.displayScale
            x: (cursorPxX + Style.spacingL + width <= parent.width) ? (cursorPxX + Style.spacingL) : Math.max(0, cursorPxX - width - Style.spacingL)
            y: (cursorPxY - height - Style.spacingL >= 0) ? (cursorPxY - height - Style.spacingL) : Math.min(parent.height - height, cursorPxY + Style.spacingL)

            ElevationShadow {
                anchors.fill: parent
                z: -1
                level: Style.elevationLevel3
                targetColor: magnifierItem.color
                targetRadius: magnifierItem.radius
            }

            Column {
                id: inspectorCol
                width: parent.width

                // Full-width picked color header with auto-contrast HEX/RGB text.
                Rectangle {
                    width: parent.width
                    implicitHeight: colorLabelCol.implicitHeight + Style.spacingS * 2
                    color: magnifierItem.sampled

                    Column {
                        id: colorLabelCol
                        anchors.centerIn: parent
                        spacing: 1

                        NumericText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            isMonospace: true
                            reserveText: "#FFFFFF"
                            text: magnifierItem.hexStr
                            font.pixelSize: Style.fontSizeMedium
                            font.weight: Style.fontWeightBold
                            font.features: ({ "tnum": 1 })
                            color: magnifierItem.swatchTextColor
                        }

                        NumericText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            isMonospace: true
                            reserveText: "255, 255, 255"
                            text: magnifierItem.rgbStr
                            font.pixelSize: Style.fontSizeXSmall
                            font.features: ({ "tnum": 1 })
                            color: Style.withAlpha(magnifierItem.swatchTextColor, 0.8)
                        }
                    }
                }

                // Live GPU-magnified pixel preview around the cursor.
                Item {
                    id: zoomPreview
                    width: parent.width
                    height: 96
                    clip: true

                    ShaderEffectSource {
                        anchors.fill: parent
                        live: magnifierItem.activeInspect
                        smooth: false
                        hideSource: false
                        sourceItem: magnifierItem.activeInspect ? canvasViewport : null
                        sourceRect: {
                            if (!magnifierItem.activeInspect)
                                return Qt.rect(0, 0, 0, 0);
                            const effZoom = magnifierItem.loupeZoom * Math.max(0.01, root.editorState.zoomScale);
                            const srcW = zoomPreview.width / effZoom;
                            const srcH = zoomPreview.height / effZoom;
                            return Qt.rect(
                                root.editorState.cursorX * root.fitScale - srcW / 2,
                                root.editorState.cursorY * root.fitScale - srcH / 2,
                                srcW,
                                srcH
                            );
                        }
                    }

                    // Centered reticle marking the exact sampled pixel.
                    Rectangle {
                        anchors.centerIn: parent
                        width: Math.max(6, Math.round(magnifierItem.loupeZoom))
                        height: Math.max(6, Math.round(magnifierItem.loupeZoom))
                        color: "transparent"
                        border.width: 1
                        border.color: magnifierItem.isLightSample ? ThemeService.contrastDark : ThemeService.contrastLight
                    }
                }
            }
        }

        // Live Cursor Size Preview (circle for strokes/stamps, square block for pixelate)
        Rectangle {
            id: sizePreviewRing
            readonly property string toolName: root.editorState.effectiveTool
            readonly property var toolMeta: Constants.getToolMeta(toolName)
            readonly property bool isPixelate: toolName === "pixelate"
            readonly property bool isSquareHighlighter: toolName === "highlighter" && !root.editorState.roundHighlighter
            readonly property bool supportsRing: isPixelate || (toolMeta && toolMeta.previewType === "thickness")
            readonly property bool alwaysShowCursor: supportsRing
                && drawMouseArea.containsMouse
                && !root.editorState.currentStroke
                && !drawMouseArea.isDraggingStampLeader
                && !drawMouseArea.isDraggingSelectedStroke
                && !root.editorState.isTyping
                && !root.editorState.pastePreviewActive
                && root.editorState.scanMode === ""
                && root.editorState.currentTool !== "select"
                && root.editorState.currentTool !== "crop"
                && root.editorState.currentTool !== "colorpicker"
                && toolName !== "pan"
            readonly property bool showRing: alwaysShowCursor || (root.editorState.showSizePreview && root.editorState.showSizeRing && supportsRing)
            readonly property real previewPx: {
                if (!showRing)
                    return 0;
                const base = root.editorState.scaledWidth(root.editorState.activeIntensity, toolName);
                const mult = (toolMeta && toolMeta.previewMultiplier) ? toolMeta.previewMultiplier : 1;
                let px = base * mult;
                if (isPixelate && toolMeta)
                    px = Math.max(toolMeta.previewClampMin || 6, Math.min(toolMeta.previewClampMax, px));
                return Math.max(4, px * root.displayScale);
            }

            visible: showRing
            z: 34
            width: previewPx
            height: previewPx
            x: root.vpX + (alwaysShowCursor ? root.editorState.cursorX * root.displayScale : root.editorState.previewX) - width / 2
            y: root.vpY + (alwaysShowCursor ? root.editorState.cursorY * root.displayScale : root.editorState.previewY) - height / 2
            radius: isPixelate ? 2 : (isSquareHighlighter ? 0 : width / 2)
            color: isPixelate
                ? Style.withAlpha(Style.primary, 0.16)
                : Style.withAlpha(root.editorState.currentColor, 0.25)
            border.width: 1.5
            border.color: isPixelate ? Style.primary : root.editorState.currentColor
            antialiasing: true

            Rectangle {
                anchors.fill: parent
                anchors.margins: -1.5
                radius: parent.isPixelate ? 3 : (parent.isSquareHighlighter ? 0 : width / 2)
                color: "transparent"
                border.width: 1
                border.color: Style.withAlpha("#000000", 0.35)
                antialiasing: true
            }
        }

        // Live Cursor Text Size Placeholder ("Aa" following cursor in text tool)
        StyledText {
            id: textPreviewPlaceholder
            readonly property bool active: root.editorState.currentTool === "text"
                && drawMouseArea.containsMouse
                && !root.editorState.isTyping
                && !root.editorState.pastePreviewActive
                && root.editorState.scanMode === ""
            visible: active
            z: 34
            text: "Aa"
            x: root.vpX + root.editorState.cursorX * root.displayScale
            y: root.vpY + root.editorState.cursorY * root.displayScale
            font.family: root.editorState.textFontFamily
            font.pixelSize: Math.max(8, Math.round(root.editorState.scaledWidth(root.editorState.textFontSize, "text")))
            transformOrigin: Item.TopLeft
            transform: Scale {
                xScale: root.displayScale
                yScale: root.displayScale
            }
            font.bold: Boolean(root.editorState.textBold)
            font.italic: Boolean(root.editorState.textItalic)
            font.underline: Boolean(root.editorState.textUnderline)
            color: root.editorState.currentColor
            opacity: 0.55
        }

        // Scroll Size Preview Pill
        StyledRect {
            id: sizePreviewPill
            visible: root.editorState.showSizePreview
            z: 35
            x: Math.max(0, Math.min(parent.width - width, root.vpX + root.editorState.previewX + Math.max(16, sizePreviewRing.width / 2 + 8)))
            y: Math.max(0, Math.min(parent.height - height, root.vpY + root.editorState.previewY - height - Math.max(12, sizePreviewRing.height / 2 + 6)))
            implicitWidth: Math.max(implicitHeight, sizePreviewLabel.width + Style.spacingM * 2)
            implicitHeight: Math.max(Style.spacingL + Style.spacingXS, Math.ceil(sizePreviewLabel.implicitHeight) + Style.spacingXS * 2)
            radius: height / 2
            color: Style.inverseSurface
            border.width: Style.outlineWidth
            border.color: Style.withAlpha(Style.inverseOnSurface, 0.16)

            ElevationShadow {
                anchors.fill: parent
                z: -1
                level: Style.elevationLevel2
                targetColor: sizePreviewPill.color
                targetRadius: sizePreviewPill.radius
            }

            NumericText {
                id: sizePreviewLabel
                anchors.centerIn: parent
                text: Math.round(root.editorState.activeIntensity) + (Constants.getToolMeta(root.editorState.effectiveTool).unit || "px")
                font.pixelSize: Style.fontSizeSmall
                font.weight: Style.fontWeightMedium
                font.features: ({ "tnum": 1 })
                color: Style.inverseOnSurface
            }
        }

        // Annotations hidden status pill (click or press X to restore)
        StyledRect {
            id: annotationsHiddenPill
            visible: opacity > 0
            opacity: !root.editorState.showAnnotations ? 1 : 0
            z: 36
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: Style.spacingM
            implicitWidth: annotationsHiddenRow.implicitWidth + Style.spacingM * 2
            implicitHeight: Math.max(Style.spacingL + Style.spacingXS, annotationsHiddenRow.implicitHeight + Style.spacingXS * 2)
            radius: height / 2
            color: Style.inverseSurface
            border.width: Style.outlineWidth
            border.color: Style.withAlpha(Style.inverseOnSurface, 0.16)

            Behavior on opacity {
                enabled: !Style.reduceMotion
                DAnim {
                    duration: Style.expressiveDurations.expressiveFastEffects
                    easing.bezierCurve: Style.expressiveCurves.expressiveFastEffects
                }
            }

            ElevationShadow {
                anchors.fill: parent
                z: -1
                level: Style.elevationLevel2
                targetColor: annotationsHiddenPill.color
                targetRadius: annotationsHiddenPill.radius
            }

            Row {
                id: annotationsHiddenRow
                anchors.centerIn: parent
                spacing: Style.spacingXS

                DIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "visibility_off"
                    size: Style.iconSizeSmall
                    color: Style.inverseOnSurface
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.tr("Annotations hidden")
                    font.pixelSize: Style.fontSizeSmall
                    font.weight: Style.fontWeightMedium
                    color: Style.inverseOnSurface
                }

                StyledRect {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: Math.max(implicitHeight, hiddenKeyLabel.implicitWidth + Style.spacingXS * 2)
                    implicitHeight: Math.ceil(hiddenKeyLabel.implicitHeight) + Style.spacingXXS
                    radius: Style.cornerRadiusXS
                    color: Style.withAlpha(Style.inverseOnSurface, 0.16)

                    StyledText {
                        id: hiddenKeyLabel
                        anchors.centerIn: parent
                        text: "X"
                        font.pixelSize: Style.fontSizeXSmall
                        font.weight: Style.fontWeightMedium
                        color: Style.inverseOnSurface
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                enabled: !root.editorState.showAnnotations
                onClicked: {
                    root.editorState.showAnnotations = true;
                    if (root.focusTarget)
                        root.focusTarget.forceActiveFocus();
                }
            }
        }
    }

    RadialMenu {
        id: radialMenu
        editorState: root.editorState
    }

    ToolOptionsPopover {
        id: toolOptionsPopover
        editorState: root.editorState
    }

    // Offscreen export canvas (renders cropped composite; Go composites decorative frames in parallel)
    Canvas {
        id: exportCanvas
        visible: true
        opacity: 0
        x: -10000
        y: -10000
        renderTarget: Canvas.Image
        renderStrategy: Canvas.Immediate
        property var pendingCallback: null
        property string pendingSavePath: ""
        property var pendingCropOverride: null
        property string pendingUrl: ""
        property real pendingOpenedAt: -1
        property var exportQueue: []
        property real exportDpr: 1.0
        property string _loadedUrl: ""
        property real _loadedOpenedAt: -1

        function _syncLoadedImage(url, openedAt) {
            if (_loadedUrl && (_loadedUrl !== url || _loadedOpenedAt !== openedAt)) {
                unloadImage(_loadedUrl);
                _loadedUrl = "";
                _loadedOpenedAt = -1;
            }
        }

        function _cancelPending() {
            if (!pendingCallback)
                return;
            const cb = pendingCallback;
            pendingCallback = null;
            pendingSavePath = "";
            pendingCropOverride = null;
            pendingUrl = "";
            pendingOpenedAt = -1;
            _finishExport(cb, "");
        }

        function enqueueExport(savePath, callback, cropOverride) {
            exportQueue.push({
                "savePath": savePath,
                "callback": callback,
                "cropOverride": (cropOverride && cropOverride.width > 0 && cropOverride.height > 0)
                    ? Qt.rect(cropOverride.x, cropOverride.y, cropOverride.width, cropOverride.height)
                    : null,
                "url": root.imageUrl,
                "openedAt": CaptureService.openedAt
            });
            if (!pendingCallback)
                _drainNext();
        }

        function _drainNext() {
            if (!available || pendingCallback || exportQueue.length === 0)
                return;
            const job = exportQueue.shift();
            if (job.url !== root.imageUrl || job.openedAt !== CaptureService.openedAt) {
                _finishExport(job.callback, "");
                return;
            }
            pendingCallback = job.callback;
            pendingSavePath = job.savePath;
            pendingCropOverride = job.cropOverride;
            pendingUrl = job.url;
            pendingOpenedAt = job.openedAt;
            const useOverride = Boolean(pendingCropOverride && pendingCropOverride.width > 0 && pendingCropOverride.height > 0);
            const outW = useOverride ? Math.max(1, Math.round(pendingCropOverride.width)) : root.cropW;
            const outH = useOverride ? Math.max(1, Math.round(pendingCropOverride.height)) : root.cropH;
            // Match QQuickCanvasItem's backing store to exact pixel output:
            // Qt multiplies Canvas layout size by the window's effective devicePixelRatio.
            // Dividing width/height by exportDpr and scaling ctx by 1/exportDpr yields an exact 1:1 pixel output.
            exportDpr = Math.max(1.0, (root.Window.window && root.Window.window.devicePixelRatio > 0)
                ? root.Window.window.devicePixelRatio
                : (Screen.devicePixelRatio || 1.0));
            width = Math.max(1, outW / exportDpr);
            height = Math.max(1, outH / exportDpr);
            _syncLoadedImage(pendingUrl, pendingOpenedAt);
            if (isImageLoaded(pendingUrl)) {
                _loadedUrl = pendingUrl;
                _loadedOpenedAt = pendingOpenedAt;
                requestPaint();
            } else {
                loadImage(pendingUrl);
            }
        }

        function _finishExport(cb, result) {
            if (cb)
                cb(result);
            if (!pendingCallback && exportQueue.length === 0) {
                width = 1;
                height = 1;
                return;
            }
            // Defer next drain out of onPaint so Canvas.requestPaint() is not coalesced/dropped.
            Qt.callLater(_drainNext);
        }

        onAvailableChanged: {
            if (available && !pendingCallback)
                _drainNext();
        }

        Connections {
            target: CaptureService
            function onImageOpened() {
                if (exportCanvas.pendingCallback && (exportCanvas.pendingUrl !== root.imageUrl || exportCanvas.pendingOpenedAt !== CaptureService.openedAt))
                    exportCanvas._cancelPending();
            }
        }

        onImageLoaded: {
            if (!pendingCallback)
                return;
            if (pendingUrl !== root.imageUrl || pendingOpenedAt !== CaptureService.openedAt) {
                _cancelPending();
                return;
            }
            if (isImageLoaded(pendingUrl)) {
                _loadedUrl = pendingUrl;
                _loadedOpenedAt = pendingOpenedAt;
                requestPaint();
            } else {
                _cancelPending();
            }
        }

        onPaint: {
            // Ignore automatic paints triggered by Canvas becoming available or resizing before loadImage finishes.
            if (!pendingCallback)
                return;
            if (pendingUrl !== root.imageUrl || pendingOpenedAt !== CaptureService.openedAt) {
                _cancelPending();
                return;
            }
            if (!isImageLoaded(pendingUrl))
                return;
            const cb = pendingCallback;
            const savePath = pendingSavePath;
            const cropOverride = pendingCropOverride;
            pendingCallback = null;
            pendingSavePath = "";
            pendingCropOverride = null;
            pendingUrl = "";
            pendingOpenedAt = -1;

            const ctx = getContext("2d");
            if (!ctx) {
                console.warn("[export] failed to get 2d context");
                _finishExport(cb, "");
                return;
            }
            const useOverride = Boolean(cropOverride && cropOverride.width > 0 && cropOverride.height > 0);
            const originX = useOverride ? cropOverride.x : root.viewCropX;
            const originY = useOverride ? cropOverride.y : root.viewCropY;
            let result = "";
            try {
                ctx.reset();
                ctx.save();
                ctx.scale(1.0 / exportDpr, 1.0 / exportDpr);

                ctx.save();
                ctx.translate(-originX, -originY);
                const rawW = root.editorState.screenshotWidth;
                const rawH = root.editorState.screenshotHeight;
                ctx.save();
                ctx.translate(root.uncroppedW / 2, root.uncroppedH / 2);
                if (root.editorState.rotationAngle !== 0)
                    ctx.rotate(root.editorState.rotationAngle * Math.PI / 180);
                const sx = root.editorState.flipH ? -1 : 1;
                const sy = root.editorState.flipV ? -1 : 1;
                if (sx !== 1 || sy !== 1)
                    ctx.scale(sx, sy);
                ctx.drawImage(root.imageUrl, -rawW / 2, -rawH / 2, rawW, rawH);
                ctx.restore();

                const renderConfig = root.buildRenderConfig(exportCanvas, cropOverride);
                root.drawAnnotations(ctx, renderConfig, false, cropOverride, true);
                ctx.restore();

                root.drawWatermarkOverlay(ctx, cropOverride);

                ctx.restore();
                result = savePath ? (save(savePath) ? savePath : "") : toDataURL("image/png");
                if (savePath && !result)
                    console.warn("[export] canvas.save failed for", savePath);
            } catch (e) {
                console.warn("[export] onPaint error:", e);
                result = "";
            }
            _finishExport(cb, result);
        }
    }
}
