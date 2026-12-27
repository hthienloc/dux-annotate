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

    MouseArea {
        anchors.fill: parent
        z: -2
        visible: root.editorState.isPanSpacePressed
        acceptedButtons: Qt.LeftButton
        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        property point lastPt: Qt.point(0, 0)
        onPressed: mouse => {
            if (root.focusTarget)
                root.focusTarget.forceActiveFocus();
            lastPt = Qt.point(mouse.x, mouse.y);
        }
        onPositionChanged: mouse => {
            if (!(mouse.buttons & Qt.LeftButton))
                return;
            root.editorState.updatePanOffset(
                root.editorState._targetPanX + (mouse.x - lastPt.x),
                root.editorState._targetPanY + (mouse.y - lastPt.y)
            );
            lastPt = Qt.point(mouse.x, mouse.y);
        }
    }

    readonly property bool isCropping: root.editorState.currentTool === "crop"
    readonly property var _uncroppedDims: CropMath.getUncroppedDimensions(root.editorState.screenshotWidth, root.editorState.screenshotHeight, root.editorState.rotationAngle)
    readonly property bool isRotated90: root._uncroppedDims.isRotated90
    readonly property int uncroppedW: Math.max(1, root._uncroppedDims.width)
    readonly property int uncroppedH: Math.max(1, root._uncroppedDims.height)
    readonly property int cropW: root.isCropping ? root.uncroppedW : Math.max(1, Math.round(root.editorState.cropRect.width > 0 ? root.editorState.cropRect.width : root.uncroppedW))
    readonly property int cropH: root.isCropping ? root.uncroppedH : Math.max(1, Math.round(root.editorState.cropRect.height > 0 ? root.editorState.cropRect.height : root.uncroppedH))
    readonly property real viewCropX: root.isCropping ? 0 : root.editorState.cropRect.x
    readonly property real viewCropY: root.isCropping ? 0 : root.editorState.cropRect.y
    // Scale frame padding (2%/step) and corner radius (1%/step) on a 0..10 scale relative to the shorter image side.
    readonly property real _frameRefSide: Math.max(1, Math.min(root.cropW, root.cropH))
    readonly property real effectiveRadius: root.editorState.effectiveBackgroundMode !== "none"
        ? Math.round(Math.min(root._frameRefSide * (root.editorState.backgroundRadius * 0.01), root._frameRefSide * 0.25))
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
    property bool _exportReady: false
    property var _pendingExports: []
    property bool _radialLoaded: false
    property bool _toolOptionsLoaded: false

    function hasImageDependentStroke() {
        const arr = root.editorState.strokes;
        for (let i = 0; i < arr.length; i++) {
            const t = arr[i] && arr[i].tool;
            if (t === "pixelate" || t === "callout")
                return true;
        }
        const cur = root.editorState.currentStroke;
        if (cur && (cur.tool === "pixelate" || cur.tool === "callout"))
            return true;
        const copied = root.editorState.pastePreviewActive ? root.editorState.copiedStroke : null;
        return Boolean(copied && (copied.tool === "pixelate" || copied.tool === "callout"));
    }

    function _needsDrawingCanvasPaint() {
        const es = root.editorState;
        if (es.watermarkEnabled)
            return true;
        if (!es.showAnnotations)
            return false;
        if (es.strokes.length > 0)
            return true;
        if (es.currentStroke && !Helpers.isOverlaySafe(es.currentStroke))
            return true;
        return Boolean(es.pastePreviewActive && es.copiedStroke && !Helpers.isOverlaySafe(es.copiedStroke));
    }

    function buildRenderConfig(targetCanvas) {
        const hasCrop = !root.isCropping && root.editorState.hasSelection;
        return {
            "roundRect": Boolean(ConfigService.pref("roundRect", true)),
            "roundHighlighter": Boolean(root.editorState.roundHighlighter),
            "sourceImageUrl": root.imageUrl,
            "sourceWidth": root.editorState.screenshotWidth,
            "sourceHeight": root.editorState.screenshotHeight,
            "bgImageItem": sourceImage,
            "canvas": targetCanvas,
            "canvasWidth": root.cropW,
            "canvasHeight": root.cropH,
            "canvasMinX": hasCrop ? root.editorState.cropRect.x : 0,
            "canvasMinY": hasCrop ? root.editorState.cropRect.y : 0,
            "stampFontFamily": root.editorState.textFontFamily,
            "stampOuterRing": Boolean(root.editorState.stampOuterRing),
            "bgRotation": root.editorState.rotationAngle,
            "bgFlipH": root.editorState.flipH,
            "bgFlipV": root.editorState.flipV,
            "hasActiveCropSelection": hasCrop,
            "cropRect": root.editorState.cropRect
        };
    }

    function buildSpotlightConfig() {
        const hasCrop = !root.isCropping && root.editorState.hasSelection;
        return {
            "screenshotWidth": root.cropW,
            "screenshotHeight": root.cropH,
            "spotlightIntensity": root.editorState.spotlightIntensity,
            "hasActiveCropSelection": hasCrop,
            "cropRect": root.editorState.cropRect,
            "effectiveBackgroundMode": root.editorState.effectiveBackgroundMode,
            "backgroundCornerRadius": root.effectiveRadius,
            "roundRect": true,
            "cornerRadius": Style.cornerRadius
        };
    }

    function drawBackgroundFill(ctx, w, h) {
        if (root.editorState.effectiveBackgroundMode === "solid") {
            ctx.fillStyle = root.editorState.backgroundSolidColor.toString();
            ctx.fillRect(0, 0, w, h);
        } else if (root.editorState.effectiveBackgroundMode === "gradient") {
            const angleRad = (root.editorState.backgroundGradientAngle * Math.PI) / 180;
            const x1 = w / 2 - Math.cos(angleRad) * w / 2;
            const y1 = h / 2 - Math.sin(angleRad) * h / 2;
            const x2 = w / 2 + Math.cos(angleRad) * w / 2;
            const y2 = h / 2 + Math.sin(angleRad) * h / 2;
            const grad = ctx.createLinearGradient(x1, y1, x2, y2);
            grad.addColorStop(0, root.editorState.backgroundGradientStart.toString());
            grad.addColorStop(1, root.editorState.backgroundGradientEnd.toString());
            ctx.fillStyle = grad;
            ctx.fillRect(0, 0, w, h);
        }
    }

    function drawFrameShadow(ctx, x, y, w, h, r, scale) {
        const strength = root.editorState.backgroundShadow;
        if (strength <= 0)
            return;
        ctx.save();
        const shadow = Helpers.getFrameShadowParams(strength, w, h, scale);
        ctx.shadowColor = Qt.rgba(0, 0, 0, shadow.opacity);
        ctx.shadowBlur = shadow.blur;
        ctx.shadowOffsetX = 0;
        ctx.shadowOffsetY = shadow.offsetY;
        ctx.fillStyle = Qt.rgba(0, 0, 0, 1);
        DrawingRenderer.fillRoundedRect(ctx, x, y, w, h, r);
        ctx.restore();
    }

    function drawWatermarkOverlay(ctx) {
        if (!root.editorState.watermarkEnabled)
            return;
        DrawingRenderer.drawWatermark(ctx, {
            "enabled": true,
            "type": "text",
            "opacity": Math.max(0.05, Math.min(1.0, (root.editorState.watermarkOpacity || 25) / 100.0)),
            "position": root.editorState.watermarkPosition || "bottom_right",
            "text": root.editorState.watermarkText || "{date}",
            "textScale": Math.max(0.01, Math.min(0.12, (root.editorState.watermarkScale || 4) / 100.0)),
            "imageScale": 0.05,
            "canvasWidth": root.cropW,
            "canvasHeight": root.cropH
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

    onUseLiveSpotlightOverlayChanged: drawingCanvas.requestPaint()

    function drawAnnotations(ctx, renderConfig, skipEditing) {
        if (!root.editorState.showAnnotations)
            return;

        const strokes = root.editorState.strokes;
        const cur = root.editorState.currentStroke;
        const bakeCur = cur && (!skipEditing || !Helpers.isOverlaySafe(cur));
        const pastePreview = (skipEditing && root.editorState.pastePreviewActive)
            ? root.editorState.getPastePreviewStroke()
            : null;
        const bakePaste = pastePreview && !Helpers.isOverlaySafe(pastePreview);
        const skipDragged = skipEditing && drawMouseArea.isDraggingSelectedStroke && Helpers.isOverlaySafe(root.editorState.selectedStroke);

        for (let i = 0; i < strokes.length; i++) {
            if (strokes[i].tool === "pixelate")
                DrawingRenderer.drawStroke(ctx, strokes[i], Helpers, Qt, Style, renderConfig);
        }
        if (bakeCur && cur.tool === "pixelate")
            DrawingRenderer.drawStroke(ctx, cur, Helpers, Qt, Style, renderConfig);
        if (bakePaste && pastePreview.tool === "pixelate")
            DrawingRenderer.drawStroke(ctx, pastePreview, Helpers, Qt, Style, renderConfig);

        const spotlights = [];
        for (let i = 0; i < strokes.length; i++) {
            if (strokes[i].tool === "spotlight")
                spotlights.push(strokes[i]);
        }
        if (bakeCur && cur.tool === "spotlight")
            spotlights.push(cur);
        if (bakePaste && pastePreview.tool === "spotlight")
            spotlights.push(pastePreview);
        if (spotlights.length > 0 && !(skipEditing && root.useLiveSpotlightOverlay))
            DrawingRenderer.drawSpotlightOverlay(ctx, spotlights, root.buildSpotlightConfig());

        for (let i = 0; i < strokes.length; i++) {
            const stroke = strokes[i];
            if (stroke.tool === "pixelate" || stroke.tool === "spotlight")
                continue;
            if (skipEditing && root.editorState.isTyping && stroke === root.editorState.editingStroke)
                continue;
            if (skipDragged && stroke === root.editorState.selectedStroke)
                continue;
            DrawingRenderer.drawStroke(ctx, stroke, Helpers, Qt, Style, renderConfig);
        }
        if (bakeCur && cur.tool !== "pixelate" && cur.tool !== "spotlight")
            DrawingRenderer.drawStroke(ctx, cur, Helpers, Qt, Style, renderConfig);
        if (bakePaste && pastePreview.tool !== "pixelate" && pastePreview.tool !== "spotlight")
            DrawingRenderer.drawStroke(ctx, pastePreview, Helpers, Qt, Style, renderConfig);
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

    function _startExport(savePath, callback, includeFrame) {
        if (!root.imageUrl) {
            if (callback)
                callback("");
            return;
        }
        const job = {
            "savePath": savePath,
            "callback": callback,
            "includeFrame": includeFrame !== false
        };
        if (exportLoader.item) {
            exportLoader.item.enqueueExport(job.savePath, job.callback, job.includeFrame);
            return;
        }
        _pendingExports.push(job);
        _exportReady = true;
    }

    function renderCompositeFile(callback, ext, includeFrame) {
        const suffix = ext || ".png";
        _exportCounter += 1;
        _startExport("/tmp/dux-annotate-export-" + Date.now() + "-" + _exportCounter + suffix, callback, includeFrame);
    }

    function renderCompositeDataUrl(callback, includeFrame) {
        _startExport("", callback, includeFrame);
    }

    Connections {
        target: root.editorState
        function onPaintRequested() {
            if (drawingCanvas._hasContent || root._needsDrawingCanvasPaint())
                drawingCanvas.requestPaint();
            if (overlayCanvas._hasContent || (root.editorState.showAnnotations && Helpers.isOverlaySafe(root.editorState.currentStroke)))
                overlayCanvas.requestPaint();
        }
        function onImageReset() {
            drawMouseArea.hoveredStrokeIdx = -1;
            if (handlesCanvas._hasContent)
                handlesCanvas.requestPaint();
        }
        function onWatermarkEnabledChanged() {
            if (!root.editorState._resetting)
                drawingCanvas.requestPaint();
        }
        function onWatermarkTextChanged() {
            if (!root.editorState._resetting && root.editorState.watermarkEnabled)
                drawingCanvas.requestPaint();
        }
        function onCurrentToolChanged() {
            if (!root.editorState._resetting && (handlesCanvas._hasContent || root.editorState.currentTool === "select"))
                handlesCanvas.requestPaint();
        }
        function onShowAnnotationsChanged() {
            if (!root.editorState._resetting && !root.editorState.showAnnotations)
                handlesCanvas.requestPaint();
        }
        function onZoomScaleChanged() {
            if (root.editorState.currentTool === "select"
                && (root.editorState.selectedStroke || root.editorState.pastePreviewActive || drawMouseArea.hoveredStrokeIdx >= 0)) {
                handlesCanvas.requestPaint();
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
            visible: root.cropW > 0 && root.cropH > 0 && !root.editorState.isPanSpacePressed && root.editorState.zoomScale <= 1.05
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
                readonly property var shadowParams: Helpers.getFrameShadowParams(root.editorState.backgroundShadow, canvasViewport.width, canvasViewport.height, 1.0)
                anchors.fill: canvasViewport
                visible: root.editorState.effectiveBackgroundMode !== "none" && root.editorState.backgroundShadow > 0
                radius: root.fitInnerRadius
                blur: shadowParams.blur
                spread: 0
                offset.x: 0
                offset.y: shadowParams.offsetY
                color: Qt.rgba(0, 0, 0, shadowParams.opacity)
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
                    cache: true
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
                            if (CaptureService.imageWidth <= 0 && implicitWidth > 0) {
                                if (root.editorState.strokes.length === 0) {
                                    root.editorState.resetForImage(implicitWidth, implicitHeight);
                                    return;
                                }
                                root.editorState.screenshotWidth = implicitWidth;
                                root.editorState.screenshotHeight = implicitHeight;
                                if (!root.editorState.hasSelection)
                                    root.editorState.cropRect = Qt.rect(0, 0, implicitWidth, implicitHeight);
                            }
                            if (root.hasImageDependentStroke()) {
                                drawingCanvas.requestPaint();
                                if (root.editorState.currentStroke && root.editorState.currentStroke.tool === "callout")
                                    overlayCanvas.requestPaint();
                            }
                        }
                    }
                }

                Canvas {
                    id: drawingCanvas
                    property bool _hasContent: false
                    x: 0
                    y: 0
                    width: Math.max(1, Math.round(root.cropW * root.canvasScale))
                    height: Math.max(1, Math.round(root.cropH * root.canvasScale))
                    renderTarget: Canvas.FramebufferObject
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
                        const hasBaked = root._needsDrawingCanvasPaint();
                        _hasContent = hasBaked;
                        if (hasBaked) {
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
                        }
                        if (root.editorState.showAnnotations && root.editorState.currentTool === "select"
                            && (handlesCanvas._hasContent || root.editorState.selectedStroke || root.editorState.pastePreviewActive || drawMouseArea.hoveredStrokeIdx >= 0)
                            && !(root.editorState.currentStroke && root.editorState.currentStroke.tool === "spotlight"))
                            handlesCanvas.requestPaint();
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

                // Live overlay layer: draws active non-pixelate/spotlight stroke, dragged stroke,
                // paste preview, hover outline, and selection handles without repainting baked strokes.
                Canvas {
                    id: overlayCanvas
                    property bool _hasContent: false
                    x: 0
                    y: 0
                    z: 2
                    width: Math.max(1, Math.round(root.cropW * root.canvasScale))
                    height: Math.max(1, Math.round(root.cropH * root.canvasScale))
                    renderTarget: Canvas.FramebufferObject
                    renderStrategy: Canvas.Immediate

                    onPaint: {
                        const ctx = getContext("2d");
                        if (!ctx)
                            return;
                        ctx.reset();
                        const cur = root.editorState.currentStroke;
                        const active = root.editorState.showAnnotations && Helpers.isOverlaySafe(cur);
                        _hasContent = active;
                        if (!active)
                            return;

                        ctx.save();
                        ctx.scale(root.canvasScale, root.canvasScale);
                        ctx.translate(-root.viewCropX, -root.viewCropY);

                        const renderConfig = root.buildRenderConfig(overlayCanvas);
                        DrawingRenderer.drawStroke(ctx, cur, Helpers, Qt, Style, renderConfig);

                        ctx.restore();
                    }
                }
            }
        }

        // Unclipped overlay for crop and selection handles so handles outside the image stay visible.
        Canvas {
            id: handlesCanvas
            property bool _hasContent: false
            readonly property real pad: 48
            x: root.vpX - pad * root.editorState.zoomScale
            y: root.vpY - pad * root.editorState.zoomScale
            width: Math.max(1, Math.round((root.cropW + (pad * 2) / root.canvasScale) * root.canvasScale))
            height: Math.max(1, Math.round((root.cropH + (pad * 2) / root.canvasScale) * root.canvasScale))
            z: 20
            renderTarget: Canvas.FramebufferObject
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
                ctx.translate(pad, pad);

                let drew = false;
                if (root.editorState.showAnnotations && root.editorState.currentTool === "select") {
                    ctx.scale(root.canvasScale, root.canvasScale);
                    ctx.translate(-root.viewCropX, -root.viewCropY);

                    const sel = root.editorState.selectedStroke;
                    const pastePreview = root.editorState.pastePreviewActive ? root.editorState.getPastePreviewStroke() : null;
                    const liveStroke = Helpers.isOverlaySafe(pastePreview)
                        ? pastePreview
                        : (drawMouseArea.isDraggingSelectedStroke && Helpers.isOverlaySafe(sel) ? sel : null);
                    if (liveStroke) {
                        ctx.save();
                        ctx.beginPath();
                        if (root.effectiveRadius > 0)
                            ctx.roundedRect(root.viewCropX, root.viewCropY, root.cropW, root.cropH, root.effectiveRadius, root.effectiveRadius);
                        else
                            ctx.rect(root.viewCropX, root.viewCropY, root.cropW, root.cropH);
                        ctx.clip();
                        const renderConfig = root.buildRenderConfig(handlesCanvas);
                        DrawingRenderer.drawStroke(ctx, liveStroke, Helpers, Qt, Style, renderConfig);
                        ctx.restore();
                        drew = true;
                    }
                    if (drawMouseArea.hoveredStrokeIdx >= 0 && drawMouseArea.hoveredStrokeIdx < root.editorState.strokes.length) {
                        const hovered = root.editorState.strokes[drawMouseArea.hoveredStrokeIdx];
                        if (hovered && hovered !== sel) {
                            DrawingRenderer.drawHoverOutline(ctx, hovered, Style, Helpers, root.displayScale);
                            drew = true;
                        }
                    }
                    const handleStroke = pastePreview || sel;
                    if (handleStroke) {
                        DrawingRenderer.drawSelectionHandles(ctx, handleStroke, Style, Qt, Helpers, root.displayScale);
                        drew = true;
                    }
                }
                _hasContent = drew;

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

        // M3 Expressive Canvas Color Picker Card (F or Hold G) — lazily instantiated while active.
        Loader {
            anchors.fill: parent
            active: (root.editorState.enableMagnifier || root.editorState.currentTool === "colorpicker") && drawMouseArea.containsMouse
            z: 30
            sourceComponent: Item {
                StyledRect {
                    id: magnifierItem
                    readonly property color sampled: root.editorState.hoveredColor
                    readonly property bool isLightSample: Helpers.getLuminance(sampled) > 0.55
                    readonly property color swatchTextColor: isLightSample ? ThemeService.contrastDark : ThemeService.contrastLight
                    readonly property string hexStr: Helpers.formatHexColor(sampled).toUpperCase()
                    readonly property string rgbStr: Math.round(sampled.r * 255) + ", " + Math.round(sampled.g * 255) + ", " + Math.round(sampled.b * 255)
                    readonly property real loupeZoom: 6.0

                    width: 140
                    implicitHeight: inspectorCol.implicitHeight
                    radius: Style.cornerRadiusL
                    color: Style.surfaceContainerHigh
                    border.width: Style.outlineWidth
                    border.color: Style.outlineMedium
                    clip: true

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
                                live: true
                                smooth: false
                                hideSource: false
                                sourceItem: canvasViewport
                                sourceRect: {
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
                && root.editorState.currentTool !== "pan"
            readonly property bool showRing: alwaysShowCursor || (root.editorState.showSizePreview && root.editorState.showSizeRing && supportsRing)
            readonly property real previewPx: {
                if (!showRing)
                    return 0;
                const base = root.editorState.scaledWidth(root.editorState.activeIntensity, toolName);
                const mult = (toolMeta && toolMeta.previewMultiplier) ? toolMeta.previewMultiplier : 1;
                let px = base * mult;
                if (isPixelate && toolMeta)
                    px = Math.max(toolMeta.previewClampMin || 6, Math.min(toolMeta.previewClampMax || 160, px));
                return Math.max(4, px * root.displayScale);
            }

            visible: showRing
            z: 34
            width: previewPx
            height: previewPx
            x: root.vpX + (alwaysShowCursor ? root.editorState.cursorX * root.displayScale : root.editorState.previewX) - width / 2
            y: root.vpY + (alwaysShowCursor ? root.editorState.cursorY * root.displayScale : root.editorState.previewY) - height / 2
            radius: isPixelate ? 2 : (isSquareHighlighter ? 0 : width / 2)
            color: toolName === "eraser" || isPixelate
                ? Style.withAlpha(Style.primary, 0.16)
                : Style.withAlpha(root.editorState.currentColor, 0.25)
            border.width: 1.5
            border.color: (toolName === "eraser" || isPixelate) ? Style.primary : root.editorState.currentColor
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
    }

    // Lazy wrappers keep RadialMenu and ToolOptionsPopover out of initial scene graph creation.
    Item {
        id: radialMenu
        visible: false
        readonly property bool visibleState: Boolean(radialMenuLoader.item && radialMenuLoader.item.visibleState)
        function open(mx, my) {
            root._radialLoaded = true;
            if (radialMenuLoader.item)
                radialMenuLoader.item.open(mx, my);
        }
        function close() {
            if (radialMenuLoader.item)
                radialMenuLoader.item.close();
        }
        function updateHoverPosition(mx, my) {
            if (radialMenuLoader.item)
                radialMenuLoader.item.updateHoverPosition(mx, my);
        }
        function confirmAndClose(fromRelease) {
            if (radialMenuLoader.item)
                radialMenuLoader.item.confirmAndClose(fromRelease);
        }
    }

    Loader {
        id: radialMenuLoader
        anchors.fill: parent
        z: 1000
        active: root._radialLoaded
        sourceComponent: Item {
            readonly property bool visibleState: innerRadialMenu.visibleState
            function open(mx, my) { innerRadialMenu.open(mx, my); }
            function close() { innerRadialMenu.close(); }
            function updateHoverPosition(mx, my) { innerRadialMenu.updateHoverPosition(mx, my); }
            function confirmAndClose(fromRelease) { innerRadialMenu.confirmAndClose(fromRelease); }

            RadialMenu {
                id: innerRadialMenu
                editorState: root.editorState
            }
        }
    }

    Item {
        id: toolOptionsPopover
        visible: false
        readonly property var supportedTools: [
            "pen", "highlighter", "line", "arrow", "rect", "ellipse",
            "text", "stamp", "pixelate", "redact", "spotlight", "callout"
        ]
        function openFor(tool, mx, my) {
            if (supportedTools.indexOf(tool) < 0)
                return false;
            root._toolOptionsLoaded = true;
            return Boolean(toolOptionsLoader.item && toolOptionsLoader.item.openFor(tool, mx, my));
        }
    }

    Loader {
        id: toolOptionsLoader
        anchors.fill: parent
        z: 2000
        active: root._toolOptionsLoaded
        sourceComponent: ToolOptionsPopover {
            editorState: root.editorState
        }
    }

    // Offscreen export canvases — lazily created on first copy/save/OCR/QR/pin.
    Loader {
        id: exportLoader
        active: root._exportReady
        visible: true
        opacity: 0
        x: -10000
        y: -10000
        onStatusChanged: {
            if (status === Loader.Error) {
                console.warn("[export] failed to instantiate export canvases");
                const pending = root._pendingExports.slice();
                root._pendingExports = [];
                root._exportReady = false;
                for (let i = 0; i < pending.length; i++) {
                    if (pending[i].callback)
                        pending[i].callback("");
                }
            }
        }
        onLoaded: {
            const pending = root._pendingExports.slice();
            root._pendingExports = [];
            for (let i = 0; i < pending.length; i++) {
                const job = pending[i];
                item.enqueueExport(job.savePath, job.callback, job.includeFrame);
            }
        }
        sourceComponent: Item {
            function enqueueExport(savePath, callback, includeFrame) {
                exportCanvas.enqueueExport(savePath, callback, includeFrame);
            }

            Canvas {
                id: frameCacheCanvas
                renderTarget: Canvas.Image
                renderStrategy: Canvas.Immediate
                property string cacheKey: ""
                property real cacheDpr: 1.0

                function currentKey(dpr) {
                    return [
                        root.totalW, root.totalH, root.pad, root.cropW, root.cropH, root.effectiveRadius,
                        root.editorState.effectiveBackgroundMode,
                        root.editorState.backgroundSolidColor.toString(),
                        root.editorState.backgroundGradientStart.toString(),
                        root.editorState.backgroundGradientEnd.toString(),
                        root.editorState.backgroundGradientAngle,
                        root.editorState.backgroundShadow,
                        dpr
                    ].join("|");
                }

                function ensureRendered(dpr) {
                    const key = currentKey(dpr);
                    if (cacheKey === key && width > 0 && height > 0)
                        return;
                    cacheDpr = dpr;
                    width = Math.max(1, root.totalW / dpr);
                    height = Math.max(1, root.totalH / dpr);
                    const ctx = getContext("2d");
                    if (!ctx)
                        return;
                    ctx.reset();
                    ctx.save();
                    ctx.scale(1.0 / dpr, 1.0 / dpr);
                    root.drawBackgroundFill(ctx, root.totalW, root.totalH);
                    root.drawFrameShadow(ctx, root.pad, root.pad, root.cropW, root.cropH, root.effectiveRadius, 1.0);
                    ctx.restore();
                    cacheKey = key;
                }
            }

            Canvas {
                id: exportCanvas
                renderTarget: Canvas.Image
                renderStrategy: Canvas.Immediate
                property var pendingCallback: null
                property string pendingSavePath: ""
                property bool pendingIncludeFrame: true
                property var exportQueue: []
                property real exportDpr: 1.0

                function enqueueExport(savePath, callback, includeFrame) {
                    exportQueue.push({
                        "savePath": savePath,
                        "callback": callback,
                        "includeFrame": includeFrame !== false
                    });
                    if (!pendingCallback)
                        _drainNext();
                }

                function _drainNext() {
                    if (!available || pendingCallback || exportQueue.length === 0)
                        return;
                    const job = exportQueue.shift();
                    pendingCallback = job.callback;
                    pendingSavePath = job.savePath;
                    pendingIncludeFrame = job.includeFrame;
                    // Match QQuickCanvasItem's backing store to exact pixel output:
                    // Qt multiplies Canvas layout size by the window's effective devicePixelRatio.
                    // Dividing width/height by exportDpr and scaling ctx by 1/exportDpr yields an exact 1:1 pixel output.
                    exportDpr = Math.max(1.0, (root.Window.window && root.Window.window.devicePixelRatio > 0)
                        ? root.Window.window.devicePixelRatio
                        : (Screen.devicePixelRatio || 1.0));
                    const useFrame = pendingIncludeFrame && root.editorState.effectiveBackgroundMode !== "none";
                    const outW = useFrame ? root.totalW : root.cropW;
                    const outH = useFrame ? root.totalH : root.cropH;
                    width = Math.max(1, outW / exportDpr);
                    height = Math.max(1, outH / exportDpr);
                    if (isImageLoaded(root.imageUrl))
                        requestPaint();
                    else
                        loadImage(root.imageUrl);
                }

                function _finishExport(cb, result) {
                    if (cb)
                        cb(result);
                    // Defer next drain out of onPaint so Canvas.requestPaint() is not coalesced/dropped.
                    Qt.callLater(_drainNext);
                }

                onAvailableChanged: {
                    if (available && !pendingCallback)
                        _drainNext();
                }

                onImageLoaded: {
                    if (!pendingCallback)
                        return;
                    if (isImageLoaded(root.imageUrl)) {
                        requestPaint();
                    } else {
                        const cb = pendingCallback;
                        pendingCallback = null;
                        pendingSavePath = "";
                        _finishExport(cb, "");
                    }
                }

                onPaint: {
                    // Ignore automatic paints triggered by Canvas becoming available or resizing before loadImage finishes.
                    if (!pendingCallback || !isImageLoaded(root.imageUrl))
                        return;
                    const cb = pendingCallback;
                    const savePath = pendingSavePath;
                    const includeFrame = pendingIncludeFrame;
                    pendingCallback = null;
                    pendingSavePath = "";

                    const ctx = getContext("2d");
                    if (!ctx) {
                        console.warn("[export] failed to get 2d context");
                        _finishExport(cb, "");
                        return;
                    }
                    let result = "";
                    try {
                        ctx.reset();
                        ctx.save();
                        ctx.scale(1.0 / exportDpr, 1.0 / exportDpr);

                        const useFrame = includeFrame && root.editorState.effectiveBackgroundMode !== "none";
                        const innerR = useFrame ? root.effectiveRadius : 0;
                        if (useFrame) {
                            frameCacheCanvas.ensureRendered(exportDpr);
                            ctx.drawImage(frameCacheCanvas, 0, 0, root.totalW, root.totalH);
                            ctx.translate(root.pad, root.pad);
                        }

                        if (innerR > 0) {
                            ctx.beginPath();
                            ctx.roundedRect(0, 0, root.cropW, root.cropH, innerR, innerR);
                            ctx.clip();
                        }

                        ctx.save();
                        ctx.translate(-root.viewCropX, -root.viewCropY);
                        if (isImageLoaded(root.imageUrl)) {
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
                        }

                        const renderConfig = root.buildRenderConfig(exportCanvas);
                        root.drawAnnotations(ctx, renderConfig, false);
                        ctx.restore();

                        root.drawWatermarkOverlay(ctx);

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
    }
}
