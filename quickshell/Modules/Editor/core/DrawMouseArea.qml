import QtQuick
import qs.DCommon.Common
import qs.Services
import "Helpers.js" as Helpers
import "Constants.js" as Constants
import "CropMath.js" as CropMath

MouseArea {
    id: drawMouseArea
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton | Qt.BackButton | Qt.ForwardButton | Qt.XButton1 | Qt.XButton2

    required property var window
    required property var drawingCanvas
    property var overlayCanvas: null
    property var handlesCanvas: null
    property var editorCanvas: null
    property real hitPad: 0
    required property var radialMenu
    required property var toolOptions

    property bool isDraggingSelectedStroke: false
    property bool isDraggingStampLeader: false
    property bool isAltGpuMove: false
    property var _altTargetStroke: null
    readonly property bool _altMoveActive: Boolean(window && window.altMoveActive)

    function resolveAltMoveTarget(absPt) {
        // Priority: active selection in select mode -> topmost stroke under cursor -> most recent stroke.
        if (window.currentTool === "select" && window.selectedStroke)
            return window.selectedStroke;
        const hitIdx = window.findStrokeAt(absPt.x, absPt.y);
        if (hitIdx >= 0 && hitIdx < window.strokes.length)
            return window.strokes[hitIdx];
        return window.strokes.length > 0 ? window.strokes[window.strokes.length - 1] : null;
    }

    function finishAltMove(commitStroke) {
        const wasDragging = isDraggingSelectedStroke;
        const wasGpuMove = isGpuTranslatingMove;
        const wasAltGpu = isAltGpuMove;
        const didMove = !_selectUndoPending;
        const releasedTarget = _altTargetStroke;
        _altTargetStroke = null;
        isDraggingSelectedStroke = false;
        resetDragTranslation();
        window.activeHandle = "none";
        window.originalPoints = [];
        _selectUndoPending = false;
        if (commitStroke && wasAltGpu && didMove && releasedTarget)
            window.replaceStroke(releasedTarget);
        if (wasDragging) {
            if (wasAltGpu || !wasGpuMove)
                drawingCanvas.requestPaint();
            if (wasAltGpu || wasGpuMove)
                requestHandles();
        }
    }

    on_AltMoveActiveChanged: {
        if (_altMoveActive && window) {
            const absPt = getAbsolutePoint(mouseX, mouseY);
            const target = resolveAltMoveTarget(absPt);
            if (!target)
                return;
            _altTargetStroke = target;
            if (window.currentTool === "select" && window.selectedStroke !== target) {
                window.selectedStroke = target;
                requestHandles();
            }
            window.activeHandle = "move";
            window.pressCoords = absPt;
            window.originalPoints = window.copyStrokePoints(target.points);
            _selectUndoPending = true;
            if (window.currentTool !== "select" && Helpers.isOverlaySafe(target) && target.tool !== "callout" && handlesCanvas) {
                isAltGpuMove = true;
                isDraggingSelectedStroke = true;
                isGpuTranslatingMove = true;
                drawingCanvas.requestPaint();
                requestHandles();
            }
        } else if (!_altMoveActive && window && (_altTargetStroke || isDraggingSelectedStroke || window.activeHandle === "move")) {
            finishAltMove(true);
        }
    }
    property string hoveredHandle: "none"
    property int hoveredStrokeIdx: -1
    onHoveredStrokeIdxChanged: {
        if (window && window.currentTool === "select")
            requestOverlayOnlyPaint();
    }

    function requestOverlay() {
        if (editorCanvas && editorCanvas.requestOverlayPaint)
            editorCanvas.requestOverlayPaint();
        else if (overlayCanvas)
            overlayCanvas.requestPaint();
    }

    function requestHandles() {
        if (editorCanvas && editorCanvas.requestHandlesPaint)
            editorCanvas.requestHandlesPaint();
        else if (handlesCanvas)
            handlesCanvas.requestPaint();
    }

    function requestOverlayOnlyPaint() {
        if (handlesCanvas)
            requestHandles();
        else if (overlayCanvas)
            requestOverlay();
        else if (drawingCanvas)
            drawingCanvas.requestPaint();
    }

    property real dragOffsetX: 0
    property real dragOffsetY: 0
    property bool isGpuTranslatingMove: false

    function resetDragTranslation() {
        dragOffsetX = 0;
        dragOffsetY = 0;
        isGpuTranslatingMove = false;
        isAltGpuMove = false;
    }

    function strokeCanvasPad(stroke) {
        if (!stroke)
            return 0;
        const t = stroke.tool;
        if (t === "rect" || t === "ellipse" || t === "stamp" || t === "text" || t === "pixelate" || t === "redact" || t === "spotlight" || t === "image")
            return 0;
        return Helpers.getStrokeVisualWidth(stroke) * 0.5;
    }

    function strokeCanvasBounds(stroke) {
        if (!editorCanvas)
            return null;
        const pad = strokeCanvasPad(stroke);
        const padX = Math.min(pad, editorCanvas.cropW * 0.5);
        const padY = Math.min(pad, editorCanvas.cropH * 0.5);
        const x0 = editorCanvas.viewCropX;
        const y0 = editorCanvas.viewCropY;
        return {
            minX: x0 + padX,
            minY: y0 + padY,
            maxX: x0 + editorCanvas.cropW - padX,
            maxY: y0 + editorCanvas.cropH - padY
        };
    }

    function clampPointToCanvas(pt, stroke) {
        const bounds = strokeCanvasBounds(stroke);
        if (!bounds)
            return pt;
        return Qt.point(
            Math.max(bounds.minX, Math.min(bounds.maxX, pt.x)),
            Math.max(bounds.minY, Math.min(bounds.maxY, pt.y))
        );
    }

    function clampPointToBounds(pt, origPt, bounds) {
        if (!bounds)
            return pt;
        const loX = Math.min(bounds.minX, origPt.x);
        const hiX = Math.max(bounds.maxX, origPt.x);
        const loY = Math.min(bounds.minY, origPt.y);
        const hiY = Math.max(bounds.maxY, origPt.y);
        return Qt.point(
            Math.max(loX, Math.min(hiX, pt.x)),
            Math.max(loY, Math.min(hiY, pt.y))
        );
    }

    function clampMoveDelta(stroke, origPoints, dx, dy) {
        if (!stroke || !origPoints || origPoints.length === 0 || !editorCanvas)
            return { dx: dx, dy: dy };
        const tmp = Object.assign({}, stroke, { points: origPoints });
        const b = Helpers.getStrokeBBox(tmp, window ? window.measureTextBounds : null);
        const pad = strokeCanvasPad(stroke);
        const minX = editorCanvas.viewCropX;
        const minY = editorCanvas.viewCropY;
        const maxX = minX + editorCanvas.cropW;
        const maxY = minY + editorCanvas.cropH;
        const clampAxis = (lo, hi, boundLo, boundHi, delta) => {
            // Preserve current position when already outside bounds so drag does not snap violently on delta=0.
            const effLo = Math.min(boundLo, lo);
            const effHi = Math.max(boundHi, hi);
            return (hi - lo) <= (effHi - effLo)
                ? Math.max(effLo - lo, Math.min(effHi - hi, delta))
                : Math.max(effHi - hi, Math.min(effLo - lo, delta));
        };
        return {
            dx: clampAxis(b.minX - pad, b.maxX + pad, minX, maxX, dx),
            dy: clampAxis(b.minY - pad, b.maxY + pad, minY, maxY, dy)
        };
    }

    function requestLivePaint(stroke) {
        if (stroke && stroke.tool === "spotlight" && editorCanvas) {
            editorCanvas._liveSpotlightRev += 1;
            if (editorCanvas.useLiveSpotlightOverlay) {
                if ((isDraggingSelectedStroke || window.pastePreviewActive) && handlesCanvas)
                    requestHandles();
                return;
            }
        }
        if ((isDraggingSelectedStroke || window.pastePreviewActive || (window.currentTool === "select" && stroke === window.selectedStroke)) && handlesCanvas) {
            requestHandles();
            if (Helpers.isOverlaySafe(stroke))
                return;
        }
        if (overlayCanvas && (Helpers.isOverlaySafe(stroke) || overlayCanvas._hasContent))
            requestOverlay();
        if ((!Helpers.isOverlaySafe(stroke) || !overlayCanvas) && drawingCanvas)
            drawingCanvas.requestPaint();
    }
    property string shiftLockAxis: "none"
    property point rotationCenter: Qt.point(0, 0)
    property real rotationStartAngle: 0
    property point cropMoveStart: Qt.point(0, 0)
    property rect cropMoveOrigin: Qt.rect(0, 0, 0, 0)
    property rect cropResizeOrigin: Qt.rect(0, 0, 0, 0)
    property point cropResizeOffset: Qt.point(0, 0)

    property real penSmoothX: 0
    property real penSmoothY: 0
    property bool panStartedInPress: false
    property bool _selectUndoPending: false

    // Add pan offset because boardContainer is already shifted by panX/panY.
    function getBoardFocusPoint(x, y) {
        if (!window.boardContainerItem)
            return null;
        const containerPt = drawMouseArea.mapToItem(window.boardContainerItem, x, y);
        return Qt.point(
            containerPt.x - window.boardContainerItem.width / 2 + window.panX,
            containerPt.y - window.boardContainerItem.height / 2 + window.panY
        );
    }

    function getAbsolutePoint(mx, my) {
        const rx = (mx - hitPad) / window.editScale;
        const ry = (my - hitPad) / window.editScale;
        if (window.hasActiveCropSelection) {
            return Qt.point(rx + window.cropRect.x, ry + window.cropRect.y);
        }
        return Qt.point(rx, ry);
    }

    function updateSelectHover(mx, my) {
        if (window.pastePreviewActive) {
            hoveredStrokeIdx = -1;
            hoveredHandle = "none";
            return;
        }

        if (window.currentTool !== "select") {
            hoveredStrokeIdx = -1;
            hoveredHandle = "none";
            return;
        }

        const absPt = getAbsolutePoint(mx, my);
        hoveredHandle = window.selectedStroke ? window.getSelectedStrokeHandleAt(absPt.x, absPt.y) : "none";
        hoveredStrokeIdx = hoveredHandle !== "none" ? window.strokes.indexOf(window.selectedStroke) : window.findStrokeAt(absPt.x, absPt.y);
    }

    function updateCalloutDestinationDrag(stroke, pt) {
        if (stroke.tool !== "callout" || stroke.points.length !== 4) {
            window.calloutDestDragging = false;
            return;
        }

        const dstBounds = Helpers.getRectBounds(stroke.points[2], stroke.points[3]);
        window.calloutDestDragging = pt.x >= dstBounds.x1 && pt.x <= dstBounds.x2 && pt.y >= dstBounds.y1 && pt.y <= dstBounds.y2;
    }

    function resizeRectEndpoints(p0, p1, handle, dx, dy, keepSquare, targetRatio, bounds) {
        return Helpers.resizeRectEndpoints(p0, p1, handle, dx, dy, keepSquare, targetRatio, Qt, bounds);
    }

    function snapPointToAngle(point, fixed) {
        return Helpers.snapPointToAngle(point, fixed, Qt);
    }

    function updateCurrentStrokeEndpoint(point) {
        const points = window.currentStroke.points;
        if (points.length > 1) {
            points[points.length - 1] = point;
        } else {
            points.push(point);
        }
    }

    function removeStrokeAt(index) {
        if (index < 0 || index >= window.strokes.length)
            return;
        window.pushUndoSnapshot();
        const list = [...window.strokes];
        const removed = list.splice(index, 1)[0];
        window.strokes = list;
        if (window.selectedStroke === removed)
            window.deselectStrokeForEditing();
        if (removed && removed.tool === "stamp")
            window.reindexStamps();
        drawingCanvas.requestPaint();
    }

    function beginPanAt(mx, my) {
        panStartedInPress = true;
        const panRef = window.boardContainerItem ? window.boardContainerItem.parent : null;
        window.lastPanMouse = panRef ? drawMouseArea.mapToItem(panRef, mx, my) : Qt.point(mx, my);
    }

    function isFullCropRect() {
        return CropMath.isFullCropRect(window.cropRect, window.screenshotWidth, window.screenshotHeight);
    }

    function handleCropMove(origX, origY, keepSquare) {
        const ox = Helpers.clamp(origX, 0, window.screenshotWidth);
        const oy = Helpers.clamp(origY, 0, window.screenshotHeight);
        hoveredHandle = window.getHoveredHandle(ox, oy);
        if (window.activeHandle === "new") {
            const ar = keepSquare ? 1.0 : (window.parseCropAspectRatio ? window.parseCropAspectRatio() : 0);
            const r = CropMath.computeDragCropRect(window.selectStart, ox, oy, ar, window.screenshotWidth, window.screenshotHeight);
            window.cropRect = Qt.rect(r.x, r.y, r.width, r.height);
            window.hasSelection = r.width > 0 && r.height > 0;
            return;
        }

        if (window.activeHandle === "move") {
            const dx = ox - cropMoveStart.x;
            const dy = oy - cropMoveStart.y;
            const newX = Math.max(0, Math.min(cropMoveOrigin.x + dx, window.screenshotWidth - cropMoveOrigin.width));
            const newY = Math.max(0, Math.min(cropMoveOrigin.y + dy, window.screenshotHeight - cropMoveOrigin.height));
            window.cropRect = Qt.rect(newX, newY, cropMoveOrigin.width, cropMoveOrigin.height);
            return;
        }

        if (["tl", "tr", "bl", "br", "tc", "bc", "lc", "rc"].indexOf(window.activeHandle) !== -1)
            window.cropRect = window.resizeCropFromCorner(window.activeHandle, ox, oy, cropResizeOrigin, cropResizeOffset, keepSquare);
    }

    function shiftStrokePoints(stroke, dx, dy) {
        if (!stroke || window.originalPoints.length === 0)
            return;
        const newPoints = [];
        for (let i = 0; i < window.originalPoints.length; i++)
            newPoints.push(Qt.point(window.originalPoints[i].x + dx, window.originalPoints[i].y + dy));
        stroke.points = newPoints;
        if (stroke.tool === "redact")
            stroke.cachedCleanColor = undefined;
    }

    function moveSelectedStroke(dx, dy, moveCalloutDestination) {
        if (!window.selectedStroke || window.originalPoints.length === 0)
            return;
        if (moveCalloutDestination && window.selectedStroke.tool === "callout" && window.calloutDestDragging && window.originalPoints.length === 4) {
            const newPoints = [];
            for (let i = 0; i < window.originalPoints.length; i++) {
                newPoints.push(Qt.point(window.originalPoints[i].x, window.originalPoints[i].y));
            }
            const bounds = strokeCanvasBounds(window.selectedStroke);
            const clampedDst = Helpers.clampCalloutDestRect(
                { x: window.originalPoints[2].x + dx, y: window.originalPoints[2].y + dy },
                { x: window.originalPoints[3].x + dx, y: window.originalPoints[3].y + dy },
                bounds
            );
            newPoints[2] = Qt.point(clampedDst.start.x, clampedDst.start.y);
            newPoints[3] = Qt.point(clampedDst.end.x, clampedDst.end.y);
            window.selectedStroke.points = newPoints;
            return;
        }
        shiftStrokePoints(window.selectedStroke, dx, dy);
    }

    function resolveShiftLockedDelta(mouse, dx, dy) {
        if (mouse.modifiers & Qt.ShiftModifier) {
            if (shiftLockAxis === "none") {
                const threshold = 4;
                if (Math.abs(dx) > threshold || Math.abs(dy) > threshold)
                    shiftLockAxis = Math.abs(dx) > Math.abs(dy) ? "horizontal" : "vertical";
            }
            if (shiftLockAxis === "horizontal")
                return { dx: dx, dy: 0 };
            if (shiftLockAxis === "vertical")
                return { dx: 0, dy: dy };
        } else {
            shiftLockAxis = "none";
        }
        return { dx: dx, dy: dy };
    }

    function applyShiftLockedMove(mouse, absPt) {
        const d = resolveShiftLockedDelta(mouse, absPt.x - window.pressCoords.x, absPt.y - window.pressCoords.y);
        moveSelectedStroke(d.dx, d.dy, true);
    }

    function getSelectedImageAspectRatio() {
        const s = window.selectedStroke;
        if (!s || s.tool !== "image")
            return 0;
        if (s.originalAspectRatio && s.originalAspectRatio > 0)
            return s.originalAspectRatio;
        if (s.imageObj && s.imageObj.implicitHeight > 0)
            return s.imageObj.implicitWidth / s.imageObj.implicitHeight;
        if (s.aspectRatio && s.aspectRatio > 0)
            return s.aspectRatio;
        return 0;
    }

    function resizeSelectedStroke(mouse, absPt) {
        const dx = absPt.x - window.pressCoords.x;
        const dy = absPt.y - window.pressCoords.y;
        const orig = window.originalPoints;
        const tool = window.selectedStroke.tool;
        const shiftHeld = !!(mouse.modifiers & Qt.ShiftModifier);

        if (window.activeHandle === "rotate" && tool === "text") {
            const currentAngle = Math.atan2(absPt.y - rotationCenter.y, absPt.x - rotationCenter.x);
            let angle = currentAngle - rotationStartAngle;
            if (shiftHeld)
                angle = Math.round(angle / (Math.PI / 12)) * (Math.PI / 12);
            window.selectedStroke.rotation = window.originalRotation + angle * 180 / Math.PI;
            return;
        }

        const bounds = strokeCanvasBounds(window.selectedStroke);

        if (tool === "rect" || tool === "ellipse" || tool === "redact" || tool === "pixelate" || tool === "spotlight" || tool === "image") {
            const resized = resizeRectEndpoints(orig[0], orig[orig.length - 1], window.activeHandle, dx, dy, shiftHeld, getSelectedImageAspectRatio(), bounds);
            const newPoints = [...window.selectedStroke.points];
            newPoints[0] = resized.start;
            newPoints[newPoints.length - 1] = resized.end;
            window.selectedStroke.points = newPoints;
            if (tool === "redact")
                window.selectedStroke.cachedCleanColor = undefined;
            return;
        }

        if (tool === "line" || tool === "arrow" || tool === "highlighter" || (tool === "text" && window.selectedStroke.isSpeechBubble)) {
            const newPoints = [...window.selectedStroke.points];
            const isStart = window.activeHandle === "start";
            const isEnd = window.activeHandle === "end";
            if (isStart || isEnd) {
                const targetIdx = isStart ? 0 : orig.length - 1;
                const fixedIdx = isStart ? orig.length - 1 : 0;
                let newPt = Qt.point(orig[targetIdx].x + dx, orig[targetIdx].y + dy);
                if (shiftHeld)
                    newPt = snapPointToAngle(newPt, orig[fixedIdx]);
                newPoints[targetIdx] = clampPointToBounds(newPt, orig[targetIdx], bounds);
            }
            window.selectedStroke.points = newPoints;
            return;
        }

        if (tool === "callout" && window.activeHandle && window.activeHandle.indexOf("src_") === 0 && orig.length === 4) {
            const resized = resizeRectEndpoints(orig[0], orig[1], window.activeHandle.slice(4), dx, dy, shiftHeld, undefined, bounds);
            const newPoints = [...window.selectedStroke.points];
            newPoints[0] = resized.start;
            newPoints[1] = resized.end;
            const dstEnd = Helpers.computeCalloutDestEnd(resized.start, resized.end, newPoints[2], window.selectedStroke.width / 100.0);
            const clampedDst = Helpers.clampCalloutDestRect(newPoints[2], dstEnd, bounds);
            newPoints[2] = Qt.point(clampedDst.start.x, clampedDst.start.y);
            newPoints[3] = Qt.point(clampedDst.end.x, clampedDst.end.y);
            window.selectedStroke.points = newPoints;
            return;
        }

        if (tool === "stamp") {
            const newPoints = [...window.selectedStroke.points];
            const hasLeader = window.selectedStroke.hasLeaderLine && window.selectedStroke.points.length >= 2;
            if (window.activeHandle === "anchor" && hasLeader) {
                let newPt = Qt.point(orig[0].x + dx, orig[0].y + dy);
                if (shiftHeld)
                    newPt = snapPointToAngle(newPt, orig[1]);
                newPoints[0] = clampPointToBounds(newPt, orig[0], bounds);
            } else if (window.activeHandle === "stamp") {
                const idx = hasLeader ? 1 : 0;
                let newPt = Qt.point(orig[idx].x + dx, orig[idx].y + dy);
                if (idx === 1 && shiftHeld)
                    newPt = snapPointToAngle(newPt, orig[0]);
                newPoints[idx] = clampPointToBounds(newPt, orig[idx], bounds);
            } else if (window.activeHandle === "stampBody") {
                const clamped = clampMoveDelta(window.selectedStroke, orig, dx, dy);
                for (let i = 0; i < orig.length; i++) {
                    newPoints[i] = Qt.point(orig[i].x + clamped.dx, orig[i].y + clamped.dy);
                }
            }
            window.selectedStroke.points = newPoints;
        }
    }

    function handleSelectMove(mouse, absPt) {
        if (!window.selectedStroke) {
            hoveredStrokeIdx = window.findStrokeAt(absPt.x, absPt.y);
            hoveredHandle = "none";
            return;
        }

        const isDragging = window.originalPoints.length > 0 && (!!(mouse.buttons & Qt.LeftButton) || Boolean(window.altMoveActive));
        if (!isDragging)
            hoveredHandle = window.getSelectedStrokeHandleAt(absPt.x, absPt.y);

        if (isDragging) {
            if (_selectUndoPending) {
                window.pushUndoSnapshot();
                _selectUndoPending = false;
            }
            const dx = absPt.x - window.pressCoords.x;
            const dy = absPt.y - window.pressCoords.y;
            const canGpuMove = Helpers.isOverlaySafe(window.selectedStroke)
                && window.selectedStroke.tool !== "callout"
                && (window.activeHandle === "move" || (window.activeHandle === "none" && !window.calloutDestDragging));
            let movedDx = dx;
            let movedDy = dy;
            if (window.activeHandle === "move" || (window.activeHandle === "none" && !window.calloutDestDragging)) {
                const delta = window.activeHandle === "none" ? resolveShiftLockedDelta(mouse, dx, dy) : { dx: dx, dy: dy };
                const clamped = clampMoveDelta(window.selectedStroke, window.originalPoints, delta.dx, delta.dy);
                movedDx = clamped.dx;
                movedDy = clamped.dy;
                moveSelectedStroke(movedDx, movedDy, false);
            } else if (window.activeHandle === "none") {
                applyShiftLockedMove(mouse, absPt);
            } else {
                resizeSelectedStroke(mouse, absPt);
            }

            const canDragLive = Helpers.isOverlaySafe(window.selectedStroke)
                || (window.selectedStroke && window.selectedStroke.tool === "spotlight");
            if (canGpuMove) {
                dragOffsetX = movedDx;
                dragOffsetY = movedDy;
                if (!isDraggingSelectedStroke) {
                    isDraggingSelectedStroke = true;
                    isGpuTranslatingMove = true;
                }
                return;
            }
            if (isGpuTranslatingMove)
                resetDragTranslation();
            if (!isDraggingSelectedStroke && canDragLive)
                isDraggingSelectedStroke = true;
            requestLivePaint(window.selectedStroke);
            return;
        } else {
            hoveredStrokeIdx = hoveredHandle !== "none" ? window.strokes.indexOf(window.selectedStroke) : window.findStrokeAt(absPt.x, absPt.y);
        }
    }

    function handleDrawingMove(mouse, absPt) {
        if (!window.currentStroke)
            return;

        const tool = window.currentTool;
        const shiftHeld = !!(mouse.modifiers & Qt.ShiftModifier);
        const clampedPt = clampPointToCanvas(absPt, window.currentStroke);

        if (tool === "pen") {
            if (shiftHeld) {
                if (window.currentStroke.points.length > 1)
                    window.currentStroke.points = [window.currentStroke.points[0], clampedPt];
                else
                    window.currentStroke.points.push(clampedPt);
            } else {
                const prevPt = window.currentStroke.points[window.currentStroke.points.length - 1];
                const alpha = Math.min(1, Math.max(0, window.penSmoothingAlpha));
                penSmoothX = alpha * clampedPt.x + (1 - alpha) * penSmoothX;
                penSmoothY = alpha * clampedPt.y + (1 - alpha) * penSmoothY;
                if (prevPt && Math.hypot(penSmoothX - prevPt.x, penSmoothY - prevPt.y) < 2.5)
                    return;
                window.currentStroke.points.push(Qt.point(penSmoothX, penSmoothY));
                if (Helpers.smoothStrokeTailInPlace)
                    Helpers.smoothStrokeTailInPlace(window.currentStroke.points, 12, 2, Qt);
            }
            requestLivePaint(window.currentStroke);
            return;
        }

        if (tool === "stamp") {
            const p0 = window.currentStroke.points[0];
            if (p0) {
                const dist = Helpers.distance(p0, clampedPt);
                if (dist > Constants.textBubbleDragThreshold / window.editScale) {
                    window.currentStroke.hasLeaderLine = true;
                    isDraggingStampLeader = true;
                    const finalPt = shiftHeld ? clampPointToCanvas(snapPointToAngle(clampedPt, p0), window.currentStroke) : clampedPt;
                    if (window.currentStroke.points.length > 1)
                        window.currentStroke.points[1] = finalPt;
                    else
                        window.currentStroke.points.push(finalPt);
                } else {
                    window.currentStroke.hasLeaderLine = false;
                    isDraggingStampLeader = false;
                    if (window.currentStroke.points.length > 1)
                        window.currentStroke.points = [p0];
                }
            }
            requestLivePaint(window.currentStroke);
            return;
        }

        let finalPt = clampedPt;
        const p0 = window.currentStroke.points[0];
        if (shiftHeld && p0) {
            if (tool === "line" || tool === "arrow" || tool === "highlighter")
                finalPt = snapPointToAngle(clampedPt, p0);
            else if (tool === "redact" || tool === "ellipse" || tool === "rect" || tool === "pixelate" || tool === "spotlight" || tool === "callout")
                finalPt = Helpers.constrainSquarePoint(p0, clampedPt, Qt);
            finalPt = clampPointToCanvas(finalPt, window.currentStroke);
        }

        updateCurrentStrokeEndpoint(finalPt);

        if (tool === "text" && p0) {
            const dist = Helpers.distance(p0, finalPt);
            window.currentStroke.isSpeechBubble = dist > Constants.textBubbleDragThreshold / window.editScale;
        }

        requestLivePaint(window.currentStroke);
    }

    /**
     * Returns the wheel-step multiplier for a tool's intensity setting.
     * @param {string} tool - Active tool name.
     * @returns {number} Intensity multiplier.
     */
    function getIntensityMultiplier(tool) {
        const meta = Constants.getToolMeta(tool);
        return meta.step !== undefined ? meta.step : 1;
    }

    function tryHandlePanMove(mouse) {
        const isDraggingStroke = !!window.currentStroke || (window.activeHandle !== "none") || (window.originalPoints && window.originalPoints.length > 0);
        const hasPanAnchor = window.lastPanMouse.x !== 0 || window.lastPanMouse.y !== 0;
        const isModPanning = Boolean(mouse.modifiers & Qt.ControlModifier)
            && !isDraggingStroke && hasPanAnchor;

        if (pressed && (mouse.buttons & Qt.LeftButton) && isModPanning) {
            const panRef = window.boardContainerItem ? window.boardContainerItem.parent : null;
            const currentPt = panRef ? drawMouseArea.mapToItem(panRef, mouse.x, mouse.y) : Qt.point(mouse.x, mouse.y);
            const dx = currentPt.x - window.lastPanMouse.x;
            const dy = currentPt.y - window.lastPanMouse.y;
            window.updatePanOffset(window.panX + dx, window.panY + dy);
            window.lastPanMouse = currentPt;
            return true;
        }
        return panStartedInPress;
    }

    function resolveHandleCursor(handle) {
        if (!handle || handle === "none" || handle === "new")
            return null;
        if (handle === "stamp") {
            if (window.selectedStroke && window.selectedStroke.tool === "stamp" && window.selectedStroke.hasLeaderLine)
                return Qt.SizeAllCursor;
            return pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor;
        }
        if (handle === "stampBody")
            return pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor;

        const sep = handle.lastIndexOf("_");
        const key = sep !== -1 ? handle.slice(sep + 1) : handle;
        switch (key) {
        case "tl":
        case "br":
            return Qt.SizeFDiagCursor;
        case "tr":
        case "bl":
            return Qt.SizeBDiagCursor;
        case "tc":
        case "bc":
            return Qt.SplitVCursor;
        case "lc":
        case "rc":
            return Qt.SplitHCursor;
        case "rotate":
        case "move":
        case "start":
        case "end":
        case "anchor":
            return Qt.SizeAllCursor;
        default:
            return null;
        }
    }

    function resolveCursorShape() {
        if (window.lastPanMouse.x !== 0 || window.lastPanMouse.y !== 0)
            return Qt.ClosedHandCursor;
        if (window.isPanSpacePressed)
            return Qt.OpenHandCursor;
        if (window.altMoveActive && _altTargetStroke)
            return Qt.SizeAllCursor;

        const activeOrHovered = (window.activeHandle !== "none" && window.activeHandle !== "new") ? window.activeHandle : hoveredHandle;
        if (window.currentTool === "crop" && activeOrHovered === "none" && window.hasSelection && !isFullCropRect()
                && Helpers.isInsideCropRect(window.cursorX, window.cursorY, window.hasSelection, window.cropRect)) {
            return pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor;
        }

        if (window.pastePreviewActive)
            return Qt.ClosedHandCursor;

        const handleCursor = resolveHandleCursor(activeOrHovered);
        if (handleCursor !== null)
            return handleCursor;

        if (window.currentTool === "select")
            return pressed && window.selectedStroke ? Qt.ClosedHandCursor : (hoveredStrokeIdx !== -1 ? Qt.OpenHandCursor : Qt.ArrowCursor);

        return Qt.CrossCursor;
    }

    function tryBeginPanPress(mouse) {
        if (mouse.button !== Qt.LeftButton)
            return false;
        if (mouse.modifiers & Qt.ControlModifier) {
            if (window.currentTool !== "select") {
                beginPanAt(mouse.x, mouse.y);
                return true;
            }
            const absPt = getAbsolutePoint(mouse.x, mouse.y);
            const handle = window.selectedStroke ? window.getSelectedStrokeHandleAt(absPt.x, absPt.y) : "none";
            const hitStrokeIdx = window.findStrokeAt(absPt.x, absPt.y);
            if (handle === "none" && hitStrokeIdx === -1) {
                beginPanAt(mouse.x, mouse.y);
                return true;
            }
        }
        return false;
    }

    function handleSelectPress(mouse, absPt) {
        if (window.selectedStroke) {
            if (mouse.modifiers & Qt.AltModifier) {
                window.activeHandle = "move";
                window.pressCoords = absPt;
                window.originalPoints = window.copyStrokePoints(window.selectedStroke.points);
                _selectUndoPending = true;
                return;
            }

            const sh = window.getSelectedStrokeHandleAt(absPt.x, absPt.y);
            if (sh !== "none") {
                window.activeHandle = sh;
                window.pressCoords = absPt;
                window.originalPoints = window.copyStrokePoints(window.selectedStroke.points);
                window.originalRotation = Number(window.selectedStroke.rotation) || 0;
                _selectUndoPending = true;
                if (sh === "rotate") {
                    const bounds = window.measureTextBounds(window.selectedStroke);
                    const frame = Helpers.getTextTransformFrame(window.selectedStroke, bounds);
                    rotationCenter = Qt.point(frame.center.x, frame.center.y);
                    rotationStartAngle = Math.atan2(absPt.y - frame.center.y, absPt.x - frame.center.x);
                }
                return;
            }

            if (mouse.modifiers & Qt.ControlModifier) {
                window.activeHandle = "move";
                window.pressCoords = absPt;
                window.originalPoints = window.copyStrokePoints(window.selectedStroke.points);
                _selectUndoPending = true;
                return;
            }
        }

        const strokeIdx = window.findStrokeAt(absPt.x, absPt.y);
        if (strokeIdx === -1) {
            if (window.selectedStroke)
                window.deselectStrokeForEditing();
            hoveredHandle = "none";
            return;
        }

        const stroke = window.strokes[strokeIdx];
        if (stroke.tool === "pixelate" && stroke.randomSeed === undefined)
            stroke.randomSeed = Math.floor(Math.random() * Constants.pixelateRandomSeedMax);

        window.selectStrokeForEditing(stroke, false);
        updateCalloutDestinationDrag(stroke, absPt);
        window.pressCoords = absPt;
        _selectUndoPending = true;
        if (mouse.modifiers & Qt.ControlModifier)
            window.activeHandle = "move";
    }

    function handleColorPickerPress(mouse) {
        if (mouse.button !== Qt.LeftButton)
            return;
        const pickedColor = window.sampleCanvasColor(mouse.x - hitPad, mouse.y - hitPad);
        const hexStr = Helpers.formatHexColor(pickedColor).toUpperCase();
        // "copy" mode copies the picked hex to clipboard without overwriting the active color slot.
        if (window.colorPickerMode === "copy") {
            CaptureService.copyText(hexStr, res => {
                if (res && !res.error)
                    window.toastRequested(I18n.tr("Color %1 copied").arg(hexStr), hexStr);
                else
                    window.toastRequested(I18n.tr("Failed to copy color"), "");
            });
        } else {
            window.updateColorSlot(window.activeColorSlotIndex, pickedColor);
        }
        window.currentTool = window.lastActiveTool;
    }

    function handleCropPress(mouse) {
        const ox = (mouse.x - hitPad) / window.editScale;
        const oy = (mouse.y - hitPad) / window.editScale;
        const handle = window.getHoveredHandle(ox, oy);
        if (handle !== "none") {
            window.activeHandle = handle;
            cropResizeOrigin = window.cropRect;
            const anchor = CropMath.getCropHandleAnchor(handle, window.cropRect);
            cropResizeOffset = Qt.point(ox - anchor.x, oy - anchor.y);
            return;
        }

        if (window.hasSelection && !isFullCropRect() && Helpers.isInsideCropRect(ox, oy, window.hasSelection, window.cropRect)) {
            window.activeHandle = "move";
            cropMoveStart = Qt.point(ox, oy);
            cropMoveOrigin = window.cropRect;
            return;
        }

        window.activeHandle = "new";
        window.selectStart = Qt.point(Helpers.clamp(ox, 0, window.screenshotWidth), Helpers.clamp(oy, 0, window.screenshotHeight));
        window.cropRect = Qt.rect(window.selectStart.x, window.selectStart.y, 0, 0);
        window.hasSelection = false;
    }

    function beginDrawStroke(absPt) {
        const tool = window.currentTool;
        if (tool === "text") {
            const stroke = {
                tool: "text",
                color: window.currentColor.toString(),
                width: window.scaledWidth ? window.scaledWidth(window.textFontSize, "text") : window.textFontSize,
                points: [],
                isSpeechBubble: false,
                text: "",
                isBold: window.textBold,
                isItalic: window.textItalic,
                isUnderline: window.textUnderline,
                hasBackground: window.textBackground,
                cornerRadius: window.textCornerRadius,
                fontFamily: window.textFontFamily,
                rotation: 0
            };
            const startPt = clampPointToCanvas(absPt, stroke);
            stroke.points = [startPt];
            window.pressCoords = startPt;
            window.currentStroke = stroke;
            return;
        }

        if (tool === "stamp") {
            const stroke = {
                id: window.stampIdCounter++,
                tool: "stamp",
                color: window.currentColor.toString(),
                width: window.scaledWidth ? window.scaledWidth(window.strokeWidth, "stamp") : window.strokeWidth,
                points: [],
                counter: window.stampCounter,
                format: window.stampCounterFormat,
                hasLeaderLine: false
            };
            const startPt = clampPointToCanvas(absPt, stroke);
            stroke.points = [startPt];
            window.pressCoords = startPt;
            window.currentStroke = stroke;
            requestLivePaint(window.currentStroke);
            return;
        }

        const stroke = {
            tool: tool,
            color: window.currentColor.toString(),
            width: window.scaledWidth ? window.scaledWidth(window.activeIntensity, tool) : window.activeIntensity,
            points: [],
            calloutShape: tool === "callout" ? window.calloutShape : "rect",
            borderWidth: tool === "callout" ? window.calloutBorderWidth : undefined,
            randomize: tool === "pixelate",
            randomSeed: tool === "pixelate" ? Math.floor(Math.random() * Constants.pixelateRandomSeedMax) : 0
        };
        const startPt = clampPointToCanvas(absPt, stroke);
        stroke.points = [startPt];
        if (tool === "pen") {
            penSmoothX = startPt.x;
            penSmoothY = startPt.y;
        }
        window.currentStroke = stroke;
        requestLivePaint(window.currentStroke);
    }

    function finalizeCropSelection() {
        const resizeHandles = ["new", "move", "tl", "tr", "bl", "br", "tc", "bc", "lc", "rc"];
        if (resizeHandles.indexOf(window.activeHandle) >= 0) {
            if (Math.min(window.cropRect.width, window.cropRect.height) <= 3) {
                window.hasSelection = false;
                window.cropRect = Qt.rect(0, 0, 0, 0);
                window.activeHandle = "none";
                return;
            }
            window.cropRect = window.clampCropRect(window.cropRect.x, window.cropRect.y, window.cropRect.width, window.cropRect.height);
            if (Math.min(window.cropRect.width, window.cropRect.height) >= CropMath.MIN_CROP_SIZE) {
                window.hasSelection = true;
            } else {
                window.hasSelection = false;
                window.cropRect = Qt.rect(0, 0, 0, 0);
            }
        }
        window.activeHandle = "none";
        if (window.scanMode !== "" && window.hasSelection && Math.min(window.cropRect.width, window.cropRect.height) >= CropMath.MIN_CROP_SIZE) {
            window.applyCrop();
            return;
        }
    }

    function finalizeDrawStroke() {
        if (!window.currentStroke)
            return;
        if (window.currentStroke.tool === "text") {
            window.beginNewTextStroke(window.currentStroke);
            return;
        }
        window.finalizeCurrentStroke();
        penSmoothX = 0;
        penSmoothY = 0;
    }

    onPositionChanged: mouse => {
        if (radialMenu && radialMenu.visibleState) {
            const mapped = drawMouseArea.mapToItem(radialMenu.parent, mouse.x, mouse.y);
            radialMenu.updateHoverPosition(mapped.x, mapped.y);
            return;
        }
        if (tryHandlePanMove(mouse))
            return;

        const origX = (mouse.x - hitPad) / window.editScale;
        const origY = (mouse.y - hitPad) / window.editScale;
        window.updateCursor(origX, origY);

        if (window.pastePreviewActive) {
            hoveredStrokeIdx = -1;
            hoveredHandle = "none";
            requestLivePaint(window.copiedStroke);
            return;
        }

        const absPt = getAbsolutePoint(mouse.x, mouse.y);
        if (window.altMoveActive && _altTargetStroke && window.currentTool !== "select") {
            if (_selectUndoPending) {
                window.pushUndoSnapshot();
                _selectUndoPending = false;
            }
            const dx = absPt.x - window.pressCoords.x;
            const dy = absPt.y - window.pressCoords.y;
            const clamped = clampMoveDelta(_altTargetStroke, window.originalPoints, dx, dy);
            shiftStrokePoints(_altTargetStroke, clamped.dx, clamped.dy);
            if (isAltGpuMove) {
                dragOffsetX = clamped.dx;
                dragOffsetY = clamped.dy;
                return;
            }
            window.replaceStroke(_altTargetStroke);
            if (_altTargetStroke.tool === "spotlight" && editorCanvas) {
                editorCanvas._liveSpotlightRev += 1;
                if (!editorCanvas.useLiveSpotlightOverlay)
                    drawingCanvas.requestPaint();
            } else {
                drawingCanvas.requestPaint();
            }
            return;
        }
        if (window.currentTool === "select")
            handleSelectMove(mouse, absPt);
        else if (window.currentTool === "crop")
            handleCropMove(origX, origY, !!(mouse.modifiers & Qt.ShiftModifier));
        else
            handleDrawingMove(mouse, absPt);
    }

    cursorShape: resolveCursorShape()

    onPressed: mouse => {
        window.showSizePreview = false;
        window.showSizeRing = false;
        shiftLockAxis = "none";
        isDraggingStampLeader = false;
        if (window.modalFocusScope)
            window.modalFocusScope.forceActiveFocus();

        panStartedInPress = false;
        if (tryBeginPanPress(mouse))
            return;

        if (window.isTyping) {
            window.commitTypingText();
            return;
        }
        if (mouse.button === Qt.BackButton || mouse.button === Qt.XButton1) {
            window.performUndo();
            return;
        }
        if (mouse.button === Qt.ForwardButton || mouse.button === Qt.XButton2) {
            window.performRedo();
            return;
        }
        if (mouse.button === Qt.RightButton) {
            if (!radialMenu)
                return;
            const mapped = drawMouseArea.mapToItem(radialMenu.parent, mouse.x, mouse.y);
            if (mouse.modifiers & Qt.ShiftModifier) {
                radialMenu.close();
                if (toolOptions && toolOptions.openFor(window.currentTool, mapped.x, mapped.y))
                    return;
            }
            radialMenu.open(mapped.x, mapped.y);
            return;
        }

        const absPt = getAbsolutePoint(mouse.x, mouse.y);
        if (mouse.button === Qt.LeftButton && window.pastePreviewActive) {
            window.performPasteAction();
            return;
        }
        if (mouse.button === Qt.MiddleButton) {
            if (window.cancelPastePreview())
                return;
            removeStrokeAt(window.findStrokeAt(absPt.x, absPt.y));
            return;
        }

        if (window.currentTool === "select")
            handleSelectPress(mouse, absPt);
        else if (window.currentTool === "colorpicker")
            handleColorPickerPress(mouse);
        else if (window.currentTool === "crop")
            handleCropPress(mouse);
        else
            beginDrawStroke(absPt);
    }

    onDoubleClicked: mouse => {
        if (mouse.button !== Qt.LeftButton)
            return;
        if (mouse.modifiers & Qt.ControlModifier) {
            window.toggleDoubleClickZoom(getBoardFocusPoint(mouse.x, mouse.y));
            return;
        }
        if (window.currentTool !== "select" && window.currentTool !== "text")
            return;
        const absPt = getAbsolutePoint(mouse.x, mouse.y);
        const strokeIdx = window.findStrokeAt(absPt.x, absPt.y);
        if (strokeIdx === -1) {
            window.toggleDoubleClickZoom(getBoardFocusPoint(mouse.x, mouse.y));
            return;
        }
        const stroke = window.strokes[strokeIdx];
        if (stroke.tool !== "text" || !stroke.points || stroke.points.length === 0)
            return;

        window.beginEditingTextStroke(stroke);
    }

    onReleased: mouse => {
        shiftLockAxis = "none";
        isDraggingStampLeader = false;
        if (radialMenu && radialMenu.visibleState) {
            radialMenu.confirmAndClose(true);
            return;
        }
        if (panStartedInPress || window.lastPanMouse.x !== 0 || window.lastPanMouse.y !== 0) {
            panStartedInPress = false;
            window.lastPanMouse = Qt.point(0, 0);
            return;
        }
        if (mouse.button === Qt.LeftButton && window.pastePreviewActive) {
            window.performPasteAction();
            return;
        }
        if (window.currentTool === "select") {
            const wasDragging = isDraggingSelectedStroke;
            const wasGpuMove = isGpuTranslatingMove;
            _altTargetStroke = null;
            isDraggingSelectedStroke = false;
            resetDragTranslation();
            _selectUndoPending = false;
            window.activeHandle = "none";
            window.calloutDestDragging = false;
            window.originalPoints = [];
            window.originalRotation = 0;
            if (wasDragging) {
                if (wasGpuMove)
                    requestHandles();
                else if (!Helpers.isOverlaySafe(window.selectedStroke))
                    drawingCanvas.requestPaint();
            }
            return;
        }
        if (window.currentTool === "crop") {
            finalizeCropSelection();
            return;
        }
        finalizeDrawStroke();
    }

    onCanceled: {
        shiftLockAxis = "none";
        panStartedInPress = false;
        isDraggingStampLeader = false;
        window.lastPanMouse = Qt.point(0, 0);
        finishAltMove(true);
    }

    onWheel: wheel => {
        if (wheel.modifiers & Qt.ControlModifier) {
            const steps = wheel.angleDelta.y / 120.0;
            if (steps !== 0) {
                window.zoomToPoint(window.zoomScale * Math.pow(Constants.zoomStepFactor, steps), getBoardFocusPoint(wheel.x, wheel.y));
            }
            wheel.accepted = true;
            return;
        }

        // Qt swaps Alt+vertical wheel into angleDelta.x; fall back to x so Alt-move scrolling keeps its direction.
        const rawDelta = wheel.angleDelta.y !== 0 ? wheel.angleDelta.y : wheel.angleDelta.x;
        if (rawDelta === 0) {
            wheel.accepted = true;
            return;
        }
        const step = rawDelta > 0 ? 1 : -1;
        const fineStep = Boolean(wheel.modifiers & Qt.ShiftModifier);

        if (window.currentTool === "select" && window.selectedStroke && window.selectedStroke.tool === "callout") {
            const calloutMeta = Constants.getToolMeta("callout");
            const currentZoom = window.selectedStroke.width;
            const delta = fineStep ? step : step * calloutMeta.step;
            const nextZoom = Helpers.clamp(currentZoom + delta, calloutMeta.min, calloutMeta.max);
            window.selectedStroke.width = nextZoom;
            window.calloutZoom = nextZoom / 100.0;

            if (window.selectedStroke.points.length === 4) {
                const zoom = nextZoom / 100.0;
                const bounds = strokeCanvasBounds(window.selectedStroke);
                const newPoints = [...window.selectedStroke.points];
                const dstEnd = Helpers.computeCalloutDestEnd(newPoints[0], newPoints[1], newPoints[2], zoom);
                const clampedDst = Helpers.clampCalloutDestRect(newPoints[2], dstEnd, bounds);
                newPoints[2] = Qt.point(clampedDst.start.x, clampedDst.start.y);
                newPoints[3] = Qt.point(clampedDst.end.x, clampedDst.end.y);
                window.selectedStroke.points = newPoints;

                if (window.originalPoints.length === 4) {
                    const origDstEnd = Helpers.computeCalloutDestEnd(newPoints[0], newPoints[1], window.originalPoints[2], zoom);
                    const clampedOrigDst = Helpers.clampCalloutDestRect(window.originalPoints[2], origDstEnd, bounds);
                    window.originalPoints[2] = Qt.point(clampedOrigDst.start.x, clampedOrigDst.start.y);
                    window.originalPoints[3] = Qt.point(clampedOrigDst.end.x, clampedOrigDst.end.y);
                }
            }

            window.replaceStroke(window.selectedStroke);
            requestOverlayOnlyPaint();
            window.previewX = wheel.x - hitPad;
            window.previewY = wheel.y - hitPad;
            window.showSizePreview = true;
            window.showSizeRing = false;
            wheel.accepted = true;
            return;
        }

        const tool = window.effectiveTool;
        if (!Constants.toolSupportsIntensity(tool)) {
            wheel.accepted = true;
            return;
        }
        const multiplier = fineStep ? 1 : getIntensityMultiplier(tool);

        window.updateActiveIntensity(window.activeIntensity + (step * multiplier));

        const hasSelection = Boolean(window.selectedStroke);
        const isBusy = Boolean(window.currentStroke) || drawMouseArea.pressed || Boolean(window.pastePreviewActive) || isDraggingSelectedStroke;
        window.previewX = wheel.x - hitPad;
        window.previewY = wheel.y - hitPad;
        window.showSizePreview = tool !== "crop" && tool !== "colorpicker" && tool !== "pan";
        window.showSizeRing = !isBusy && !hasSelection && window.currentTool !== "select" && tool !== "select" && tool !== "crop" && tool !== "colorpicker" && tool !== "pan";
        wheel.accepted = true;
    }

    Connections {
        target: window
        function onCurrentToolChanged() {
            if (_altTargetStroke || isAltGpuMove || isGpuTranslatingMove)
                finishAltMove(true);
            penSmoothX = 0;
            penSmoothY = 0;
            isDraggingStampLeader = false;
            updateSelectHover(window.cursorX * window.editScale, window.cursorY * window.editScale);
        }
    }
}
