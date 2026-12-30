pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services
import "../Editor/core/Constants.js" as Constants
import "../Editor/core/Helpers.js" as Helpers

PanelWindow {
    id: pinWindow

    property string imageSource: ""
    property var frameParams: null
    readonly property bool hasFrame: Boolean(frameParams && frameParams.mode && frameParams.mode !== "none")
    readonly property real framePad: hasFrame ? Math.max(0, Number(frameParams.pad) || 0) : 0
    readonly property real frameRadius: hasFrame ? Math.max(0, Number(frameParams.radius) || 0) : 0
    readonly property real frameShadow: hasFrame ? Math.max(0, Number(frameParams.shadow) || 0) : 0
    readonly property real frameTotalW: img.implicitWidth + framePad * 2
    readonly property real frameTotalH: img.implicitHeight + framePad * 2
    readonly property real contentAspectRatio: (img.implicitWidth > 0 && img.implicitHeight > 0)
        ? (frameTotalW / Math.max(1, frameTotalH))
        : (Math.max(1, targetWidth - 2 * borderSize) / Math.max(1, targetHeight - 2 * borderSize))
    readonly property real frameScale: (hasFrame && frameTotalW > 0)
        ? (Math.max(1, container.width - borderSize * 2) / frameTotalW)
        : 1.0
    readonly property bool showFrame: hasFrame && !isMinimized
    readonly property bool frameActive: showFrame && imageLoaded
    readonly property real effectiveFrameRadius: frameRadius * frameScale
    readonly property real innerCornerRadius: Math.max(0, container.radius - borderSize)
    property real imageOpacity: ConfigService.pref("pinOpacity", 100) / 100.0
    property bool alwaysOnTop: ConfigService.pref("pinAlwaysOnTop", true)
    property var getOpenPins: null
    property bool isMinimized: false
    property bool isScaling: false
    property bool imageLoaded: false
    property bool dndArmed: false
    property bool isExternalDragging: false
    property point pressPos: Qt.point(0, 0)
    property string portalKey: ""
    property string portalPath: ""
    property bool portalReady: false
    property bool portalActive: false
    property bool _portalDelayedPending: false
    property bool _destroyed: false
    property bool _awaitingWindowMap: false
    property bool _sourceReady: false
    property int dndGeneration: 0

    readonly property int dragThreshold: 6
    readonly property int dragPreviewMaxSize: 256
    readonly property string fileUri: {
        if (!imageSource)
            return "";
        if (imageSource.startsWith("file://") || imageSource.startsWith("/"))
            return FilesService.toFileUri(imageSource);
        return "";
    }
    readonly property string localFilePath: FilesService.fromFileUri(imageSource)

    function edgeChevronIcon(edge) {
        if (edge === "left")
            return "chevron_right";
        if (edge === "right")
            return "chevron_left";
        if (edge === "top")
            return "keyboard_arrow_down";
        return "keyboard_arrow_up";
    }

    property real targetWidth: 400
    property real targetHeight: 300
    property real xPos: 24
    property real yPos: 24
    property real insetTop: 0
    property real insetBottom: 0
    property real insetLeft: 0
    property real insetRight: 0
    property bool _hasUserMoved: false
    property string dockedEdge: "" // "" | "left" | "right" | "top" | "bottom"
    property real preDockX: 24
    property real preDockY: 24
    property bool _minShiftRight: false
    property bool _minShiftBottom: false

    readonly property int minimizedSize: 48
    readonly property int edgePushOffThreshold: 48
    readonly property int edgePillLong: 88
    readonly property int edgePillShort: 28
    readonly property int resizeMin: 140
    readonly property int resizeMinHeight: 80
    readonly property int resizeMax: 1200
    readonly property int screenW: pinWindow.screen ? pinWindow.screen.width : Constants.fallbackCanvasWidth
    readonly property int screenH: pinWindow.screen ? pinWindow.screen.height : Constants.fallbackCanvasHeight
    readonly property bool isEdgeDocked: isMinimized && dockedEdge !== ""
    // Live progressive feedback (0..1) as the dragged window pushes past a screen edge toward collapse.
    readonly property real edgePressure: {
        if (!dragArea.drag.active || isMinimized || dndArmed || isExternalDragging)
            return 0;
        const sw = pinWindow.screenW;
        const sh = pinWindow.screenH;
        const overshoot = Math.max(
            0,
            -xPos,
            (xPos + targetWidth) - sw,
            -yPos,
            (yPos + targetHeight) - sh
        );
        return Math.min(1, overshoot / Math.max(1, edgePushOffThreshold));
    }
    readonly property string approachingEdge: {
        if (edgePressure <= 0)
            return "";
        const sw = pinWindow.screenW;
        const sh = pinWindow.screenH;
        const dLeft = -xPos;
        const dRight = (xPos + targetWidth) - sw;
        const dTop = -yPos;
        const dBottom = (yPos + targetHeight) - sh;
        const best = Math.max(dLeft, dRight, dTop, dBottom);
        if (best === dLeft) return "left";
        if (best === dRight) return "right";
        if (best === dTop) return "top";
        return "bottom";
    }
    readonly property real edgeScale: {
        if (edgePressure <= 0 || isMinimized || isEdgeDocked || targetWidth <= 0 || targetHeight <= 0)
            return 1.0;
        const sw = pinWindow.screenW;
        const sh = pinWindow.screenH;
        const visW = Math.min(targetWidth, sw - Math.max(0, xPos), xPos + targetWidth);
        const visH = Math.min(targetHeight, sh - Math.max(0, yPos), yPos + targetHeight);
        return Math.max(0.25, Math.min(1.0, visW / targetWidth, visH / targetHeight));
    }
    readonly property int effectiveWidth: {
        if (edgePressure <= 0 || isMinimized || isEdgeDocked)
            return Math.round(targetWidth);
        const b = borderSize;
        const baseW = Math.max(1, targetWidth - 2 * b);
        return Math.max(1, Math.round(baseW * edgeScale)) + 2 * b;
    }
    readonly property int effectiveHeight: {
        if (edgePressure <= 0 || isMinimized || isEdgeDocked)
            return Math.round(targetHeight);
        const b = borderSize;
        const baseW = Math.max(1, targetWidth - 2 * b);
        const ratio = pinWindow.contentAspectRatio;
        const effContentW = Math.max(1, Math.round(baseW * edgeScale));
        return Math.max(1, Math.round(effContentW / ratio)) + 2 * b;
    }
    readonly property int borderSize: isMinimized ? 0 : Math.max(0, Number(ConfigService.pref("pinBorderWidth", 2)))
    readonly property color configuredBorderColor: {
        const key = String(ConfigService.pref("pinBorderColor", "outlineVariant"));
        if (key === "primary")
            return Style.primary;
        if (key === "surfaceContainerHighest")
            return Style.surfaceContainerHighest;
        if (key === "transparent")
            return "transparent";
        return Style.outlineVariant;
    }

    signal closeRequested
    signal editRequested

    color: (!imageLoaded || ConfigService.pref("pinTransparentBg", true) || edgePressure > 0) ? "transparent" : Style.surface
    visible: true
    WlrLayershell.namespace: "dux-annotate-pin"
    WlrLayershell.layer: alwaysOnTop ? WlrLayer.Top : WlrLayer.Bottom
    // Overlay without reserving screen space or stealing keyboard focus from the active window.
    WlrLayershell.exclusiveZone: -1
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        left: true
        top: true
    }

    margins {
        left: {
            if (isMinimized || isEdgeDocked)
                return Math.round(xPos);
            const sw = pinWindow.screenW;
            return Math.max(0, Math.min(Math.max(0, sw - Math.round(targetWidth)), Math.round(xPos)));
        }
        top: {
            if (isMinimized || isEdgeDocked)
                return Math.round(yPos);
            const sh = pinWindow.screenH;
            return Math.max(0, Math.min(Math.max(0, sh - Math.round(targetHeight)), Math.round(yPos)));
        }
    }

    implicitWidth: isEdgeDocked ? ((dockedEdge === "left" || dockedEdge === "right") ? edgePillShort : edgePillLong) : (isMinimized ? minimizedSize : Math.round(targetWidth))
    implicitHeight: isEdgeDocked ? ((dockedEdge === "left" || dockedEdge === "right") ? edgePillLong : edgePillShort) : (isMinimized ? minimizedSize : Math.round(targetHeight))

    Behavior on targetWidth {
        enabled: pinWindow.isScaling && !Style.reduceMotion
        NumberAnimation {
            duration: Style.expressiveDurations.expressiveFastEffects
            easing.type: Easing.OutCubic
        }
    }

    Behavior on targetHeight {
        enabled: pinWindow.isScaling && !Style.reduceMotion
        NumberAnimation {
            duration: Style.expressiveDurations.expressiveFastEffects
            easing.type: Easing.OutCubic
        }
    }

    Behavior on xPos {
        enabled: pinWindow.isScaling && !Style.reduceMotion
        NumberAnimation {
            duration: Style.expressiveDurations.expressiveFastEffects
            easing.type: Easing.OutCubic
        }
    }

    Behavior on yPos {
        enabled: pinWindow.isScaling && !Style.reduceMotion
        NumberAnimation {
            duration: Style.expressiveDurations.expressiveFastEffects
            easing.type: Easing.OutCubic
        }
    }

    function updateSize() {
        if (img.implicitWidth <= 0 || img.implicitHeight <= 0)
            return;
        const maxInitial = Math.max(resizeMin, Number(ConfigService.pref("pinInitialWidth", 400)));
        const maxH = Math.max(0, Math.round(Number(ConfigService.pref("pinMaxHeight", 0))));
        const ratio = pinWindow.contentAspectRatio;
        let w = Math.min(pinWindow.frameTotalW, maxInitial);
        let h = w / ratio;
        const heightCap = maxH > 0 ? Math.min(maxInitial, maxH) : maxInitial;
        if (h > heightCap) {
            h = heightCap;
            w = h * ratio;
        }
        w = Math.max(resizeMin, Math.round(w));
        h = Math.max(resizeMinHeight, Math.round(w / ratio));
        targetWidth = w + borderSize * 2;
        targetHeight = h + borderSize * 2;
        updateInitialPosition();
    }

    function updateInitialPosition() {
        const sw = pinWindow.screenW;
        const sh = pinWindow.screenH;
        const workX = pinWindow.insetLeft;
        const workY = pinWindow.insetTop;
        const workW = Math.max(1, sw - pinWindow.insetLeft - pinWindow.insetRight);
        const workH = Math.max(1, sh - pinWindow.insetTop - pinWindow.insetBottom);
        const pos = ConfigService.pref("pinSpawnPosition", "top-right");
        const margin = Math.max(0, Number(ConfigService.pref("pinEdgeSpacing", 8)));
        const isLeft = pos === "top-left" || pos === "left" || pos === "bottom-left";
        const isTop = pos === "top-left" || pos === "top" || pos === "top-right";
        const isCenterX = pos === "top" || pos === "center" || pos === "bottom";
        const isCenterY = pos === "left" || pos === "center" || pos === "right";
        const minX = workX + Math.min(margin, Math.max(0, workW - targetWidth));
        const maxX = Math.max(minX, workX + workW - targetWidth - margin);
        const minY = workY + Math.min(margin, Math.max(0, workH - targetHeight));
        const maxY = Math.max(minY, workY + workH - targetHeight - margin);
        let newX = isLeft ? (workX + margin) : (isCenterX ? (workX + Math.round((workW - targetWidth) / 2)) : (workX + workW - targetWidth - margin));
        let newY = isTop ? (workY + margin) : (isCenterY ? (workY + Math.round((workH - targetHeight) / 2)) : (workY + workH - targetHeight - margin));
        const anchorX = newX;
        const anchorY = newY;

        if (ConfigService.pref("pinAutoTile", true) && !_hasUserMoved && getOpenPins) {
            const peers = getOpenPins() || [];
            const stackUp = pos.indexOf("bottom") >= 0;
            const shiftLeft = pos.indexOf("right") >= 0;
            const maxAttempts = 50;
            let placed = false;

            for (let attempt = 0; attempt < maxAttempts; attempt++) {
                let hit = null;
                for (let i = 0; i < peers.length; i++) {
                    const other = peers[i];
                    if (!other || other === pinWindow || !other.imageLoaded || other.isMinimized)
                        continue;
                    const ox = other.xPos;
                    const oy = other.yPos;
                    const ow = other.targetWidth;
                    const oh = other.targetHeight;
                    const overlaps = !(
                        newX + targetWidth + margin <= ox
                        || newX >= ox + ow + margin
                        || newY + targetHeight + margin <= oy
                        || newY >= oy + oh + margin
                    );
                    if (overlaps) {
                        hit = other;
                        break;
                    }
                }
                if (!hit) {
                    placed = true;
                    break;
                }

                if (stackUp) {
                    newY = hit.yPos - targetHeight - margin;
                    if (newY < minY) {
                        newY = anchorY;
                        newX = shiftLeft ? (hit.xPos - targetWidth - margin) : (hit.xPos + hit.targetWidth + margin);
                    }
                } else {
                    newY = hit.yPos + hit.targetHeight + margin;
                    if (newY > maxY) {
                        newY = anchorY;
                        newX = shiftLeft ? (hit.xPos - targetWidth - margin) : (hit.xPos + hit.targetWidth + margin);
                    }
                }

                if (newX < minX || newX > maxX)
                    break;
            }

            // Fall back to a light diagonal cascade when no free column remains on screen.
            if (!placed) {
                const count = peers.filter(p => p && p !== pinWindow && p.imageLoaded && !p.isMinimized).length;
                const step = (count % 8) * 28;
                newX = isLeft ? (anchorX + step) : (isCenterX ? (anchorX + (pos === "center" ? step : 0)) : (anchorX - step));
                newY = isTop ? (anchorY + step) : (isCenterY ? (anchorY + (pos === "center" ? step : 0)) : (anchorY - step));
            }
        }

        xPos = Math.max(minX, Math.min(maxX, Math.round(newX)));
        yPos = Math.max(minY, Math.min(maxY, Math.round(newY)));
    }

    onVisibleChanged: {
        if (!visible || _sourceReady)
            return;
        if (width > 0)
            _sourceReady = true;
        else
            _awaitingWindowMap = true;
    }

    onWidthChanged: {
        if (!_sourceReady && _awaitingWindowMap && visible && width > 0) {
            _awaitingWindowMap = false;
            _sourceReady = true;
        }
    }

    Component.onCompleted: {
        if (visible && !_sourceReady) {
            if (width > 0)
                _sourceReady = true;
            else
                _awaitingWindowMap = true;
        }
        Backend.call("pin.insets", null, res => {
            if (!pinWindow || pinWindow._destroyed || !res || res.error)
                return;
            pinWindow.insetTop = Number(res.top) || 0;
            pinWindow.insetBottom = Number(res.bottom) || 0;
            pinWindow.insetLeft = Number(res.left) || 0;
            pinWindow.insetRight = Number(res.right) || 0;
            if (!pinWindow._hasUserMoved && !pinWindow.isMinimized)
                pinWindow.updateInitialPosition();
        });
    }

    function edgeAtPosition(px, py) {
        const sw = pinWindow.screenW;
        const sh = pinWindow.screenH;
        const t = edgePushOffThreshold;
        if (px < -t)
            return "left";
        if (px + targetWidth > sw + t)
            return "right";
        if (py < -t)
            return "top";
        if (py + targetHeight > sh + t)
            return "bottom";
        return "";
    }

    function dockToEdge(edge) {
        const sw = pinWindow.screenW;
        const sh = pinWindow.screenH;
        const cx = xPos + targetWidth / 2;
        const cy = yPos + targetHeight / 2;
        const margin = Math.max(0, Number(ConfigService.pref("pinEdgeSpacing", 8)));

        preDockX = Math.max(margin, Math.min(Math.max(margin, sw - targetWidth - margin), Math.round(xPos)));
        preDockY = Math.max(margin, Math.min(Math.max(margin, sh - targetHeight - margin), Math.round(yPos)));
        dockedEdge = edge;
        isMinimized = true;

        if (edge === "left") {
            xPos = 0;
            yPos = Math.max(margin, Math.min(sh - edgePillLong - margin, Math.round(cy - edgePillLong / 2)));
        } else if (edge === "right") {
            xPos = sw - edgePillShort;
            yPos = Math.max(margin, Math.min(sh - edgePillLong - margin, Math.round(cy - edgePillLong / 2)));
        } else if (edge === "top") {
            xPos = Math.max(margin, Math.min(sw - edgePillLong - margin, Math.round(cx - edgePillLong / 2)));
            yPos = 0;
        } else {
            xPos = Math.max(margin, Math.min(sw - edgePillLong - margin, Math.round(cx - edgePillLong / 2)));
            yPos = sh - edgePillShort;
        }
        dragTarget.x = xPos;
        dragTarget.y = yPos;
    }

    function checkEdgeDockOnRelease() {
        if (isMinimized || isExternalDragging)
            return;
        const edge = edgeAtPosition(xPos, yPos);
        if (edge) {
            dockToEdge(edge);
            return;
        }
        const sw = pinWindow.screenW;
        const sh = pinWindow.screenH;
        const clampedX = Math.max(0, Math.min(Math.max(0, sw - Math.round(targetWidth)), Math.round(xPos)));
        const clampedY = Math.max(0, Math.min(Math.max(0, sh - Math.round(targetHeight)), Math.round(yPos)));
        xPos = clampedX;
        yPos = clampedY;
        dragTarget.x = clampedX;
        dragTarget.y = clampedY;
    }

    function setMinimized(min) {
        if (isMinimized === min)
            return;
        if (dockedEdge !== "") {
            if (!min)
                expandFromEdgeDock();
            return;
        }
        const sw = pinWindow.screenW;
        const sh = pinWindow.screenH;
        const dx = Math.max(0, Math.round(targetWidth) - minimizedSize);
        const dy = Math.max(0, Math.round(targetHeight) - minimizedSize);
        if (min) {
            _minShiftRight = (xPos + targetWidth / 2) > (sw / 2);
            _minShiftBottom = (yPos + targetHeight / 2) > (sh / 2);
            xPos = Math.round(xPos + (_minShiftRight ? dx : 0));
            yPos = Math.round(yPos + (_minShiftBottom ? dy : 0));
            isMinimized = true;
        } else {
            const nextX = xPos - (_minShiftRight ? dx : 0);
            const nextY = yPos - (_minShiftBottom ? dy : 0);
            xPos = Math.max(0, Math.min(Math.max(0, sw - Math.round(targetWidth)), Math.round(nextX)));
            yPos = Math.max(0, Math.min(Math.max(0, sh - Math.round(targetHeight)), Math.round(nextY)));
            isMinimized = false;
        }
        dragTarget.x = xPos;
        dragTarget.y = yPos;
    }

    function expandFromEdgeDock() {
        dockedEdge = "";
        isMinimized = false;
        xPos = preDockX;
        yPos = preDockY;
    }

    function closeAnimated() {
        if (opacityToClose.running)
            return;
        holdDndTimer.stop();
        scaleTimer.stop();
        stopPortalTransfer(false);
        opacityToClose.start();
    }

    // Registers the file with the Wayland portal for cross-sandbox DnD; dndGeneration drops stale replies.
    function startPortalTransfer() {
        const gen = ++dndGeneration;
        portalKey = "";
        portalPath = "";
        portalReady = false;
        if (!localFilePath) {
            portalReady = true;
            return;
        }
        portalActive = true;
        _portalDelayedPending = false;
        const transferParams = { path: localFilePath };
        if (hasFrame)
            transferParams.frame = frameParams;
        Backend.call("export.startPortalTransfer", transferParams, res => {
            if (!pinWindow || pinWindow._destroyed || gen !== pinWindow.dndGeneration)
                return;
            pinWindow.portalKey = (res && !res.error && res.key) ? res.key : "";
            pinWindow.portalPath = (res && !res.error && res.path) ? res.path : "";
            pinWindow.portalReady = true;
        });
    }

    function stopPortalTransfer(delayed) {
        if (!delayed) {
            ++dndGeneration;
            portalKey = "";
            portalPath = "";
            portalReady = false;
        }
        if (!portalActive && !_portalDelayedPending && !delayed)
            return;
        portalActive = false;
        _portalDelayedPending = Boolean(delayed);
        Backend.call("export.stopPortalTransfer", { delayed: Boolean(delayed) }, null);
    }

    Component.onDestruction: {
        _destroyed = true;
        holdDndTimer.stop();
        scaleTimer.stop();
        if (portalActive || _portalDelayedPending)
            stopPortalTransfer(false);
    }

    function resetDragState(stopPortalDelayed) {
        pinWindow.isExternalDragging = false;
        pinWindow.dndArmed = false;
        dndDummy.x = 0;
        dndDummy.y = 0;
        if (stopPortalDelayed !== null)
            pinWindow.stopPortalTransfer(stopPortalDelayed);
    }

    Timer {
        id: scaleTimer
        interval: 180
        repeat: false
        onTriggered: pinWindow.isScaling = false
    }

    Timer {
        id: holdDndTimer
        interval: 350
        repeat: false
        onTriggered: {
            if ((dragArea.pressedButtons & Qt.LeftButton) && !dragArea.drag.active && !pinWindow.isMinimized && pinWindow.fileUri)
                pinWindow.dndArmed = true;
        }
    }

    Timer {
        id: autoMinimizeTimer
        interval: Math.max(500, Number(ConfigService.pref("pinMinimizeDelay", 3000)))
        repeat: false
        // Use HoverHandlers so hovering the floating controls pill does not trigger auto-minimize.
        running: ConfigService.pref("pinAutoMinimize", false) && pinWindow.imageLoaded && !pinWindow.isMinimized && !windowHover.hovered && !controlsHover.hovered && !pinWindow.dndArmed && !pinWindow.isExternalDragging
        onTriggered: pinWindow.setMinimized(true)
    }

    Item {
        id: dragTarget

        onXChanged: {
            if (!dragArea.drag.active || pinWindow.isEdgeDocked)
                return;
            pinWindow.xPos = Math.round(x);
            if (!pinWindow.isMinimized && !pinWindow.dndArmed && !pinWindow.isExternalDragging) {
                const edge = pinWindow.edgeAtPosition(pinWindow.xPos, pinWindow.yPos);
                if (edge)
                    pinWindow.dockToEdge(edge);
            }
        }
        onYChanged: {
            if (!dragArea.drag.active || pinWindow.isEdgeDocked)
                return;
            pinWindow.yPos = Math.round(y);
            if (!pinWindow.isMinimized && !pinWindow.dndArmed && !pinWindow.isExternalDragging) {
                const edge = pinWindow.edgeAtPosition(pinWindow.xPos, pinWindow.yPos);
                if (edge)
                    pinWindow.dockToEdge(edge);
            }
        }
    }

    HoverHandler {
        id: windowHover
    }

    MouseArea {
        id: dragArea
        anchors.fill: parent
        z: 0
        enabled: pinWindow.imageLoaded
        hoverEnabled: true
        preventStealing: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        cursorShape: (pinWindow.dndArmed || pinWindow.isExternalDragging)
            ? Qt.DragCopyCursor
            : ((dragArea.pressed && (dragArea.pressedButtons & Qt.LeftButton)) ? Qt.ClosedHandCursor : (pinWindow.isMinimized ? Qt.PointingHandCursor : Qt.SizeAllCursor))

        drag.target: (pinWindow.dndArmed || pinWindow.isExternalDragging) ? dndDummy : dragTarget
        drag.axis: Drag.XAndYAxis
        drag.threshold: pinWindow.dragThreshold

        onEntered: {
            if (pinWindow.isMinimized && !dragArea.pressed && !dragArea.drag.active) {
                if (pinWindow.isEdgeDocked)
                    pinWindow.expandFromEdgeDock();
                else
                    pinWindow.setMinimized(false);
            }
        }

        onClicked: mouse => {
            if (mouse.button === Qt.LeftButton && pinWindow.isEdgeDocked)
                pinWindow.expandFromEdgeDock();
        }

        onPressed: mouse => {
            if (mouse.button === Qt.LeftButton) {
                pinWindow.pressPos = Qt.point(mouse.x, mouse.y);
                pinWindow.dndArmed = false;
                dragTarget.x = pinWindow.xPos;
                dragTarget.y = pinWindow.yPos;
                if (!pinWindow.isMinimized && pinWindow.fileUri) {
                    pinWindow.startPortalTransfer();
                    holdDndTimer.restart();
                }
            } else if (mouse.button === Qt.RightButton) {
                holdDndTimer.stop();
                pinWindow.setMinimized(!pinWindow.isMinimized);
            } else if (mouse.button === Qt.MiddleButton) {
                holdDndTimer.stop();
                pinWindow.closeAnimated();
            }
        }

        onPositionChanged: mouse => {
            if (!(mouse.buttons & Qt.LeftButton))
                return;
            const dist = Math.hypot(mouse.x - pinWindow.pressPos.x, mouse.y - pinWindow.pressPos.y);
            if (!pinWindow.dndArmed && !pinWindow.isExternalDragging && holdDndTimer.running && dist > pinWindow.dragThreshold)
                holdDndTimer.stop();
        }

        onReleased: mouse => {
            if (mouse.button === Qt.LeftButton) {
                const wasExternalDragging = pinWindow.isExternalDragging;
                const wasDraggingMove = dragArea.drag.active && !wasExternalDragging && !pinWindow.dndArmed;
                holdDndTimer.stop();
                pinWindow.resetDragState(wasExternalDragging ? null : false);
                if (wasDraggingMove) {
                    pinWindow._hasUserMoved = true;
                    pinWindow.checkEdgeDockOnRelease();
                }
            }
        }

        onCanceled: {
            const wasExternalDragging = pinWindow.isExternalDragging;
            holdDndTimer.stop();
            pinWindow.resetDragState(wasExternalDragging ? null : false);
            if (!wasExternalDragging && !pinWindow.isMinimized)
                pinWindow.checkEdgeDockOnRelease();
        }

        onDoubleClicked: mouse => {
            if (mouse.button === Qt.LeftButton && !pinWindow.isMinimized)
                pinWindow.editRequested();
        }

        onWheel: wheel => {
            if (pinWindow.isMinimized || img.implicitWidth <= 0 || img.implicitHeight <= 0)
                return;

            if (wheel.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) {
                const delta = wheel.angleDelta.y > 0 ? 0.08 : -0.08;
                pinWindow.imageOpacity = Math.max(0.2, Math.min(1.0, pinWindow.imageOpacity + delta));
                return;
            }

            pinWindow.isScaling = true;
            scaleTimer.restart();

            const scaleFactor = Math.pow(1.1, wheel.angleDelta.y / 120.0);
            const oldW = pinWindow.targetWidth;
            const oldH = pinWindow.targetHeight;
            const b = pinWindow.borderSize;
            const ratio = pinWindow.contentAspectRatio;
            let newW = Math.round(Math.max(pinWindow.resizeMin, Math.min(pinWindow.resizeMax, oldW * scaleFactor)));
            let contentW = Math.max(1, newW - 2 * b);
            let newH = Math.round((contentW / ratio) + 2 * b);
            if (newH > pinWindow.resizeMax) {
                newH = pinWindow.resizeMax;
                newW = Math.round(Math.max(pinWindow.resizeMin, ((newH - 2 * b) * ratio) + 2 * b));
            } else if (newH < pinWindow.resizeMinHeight) {
                newH = pinWindow.resizeMinHeight;
                newW = Math.round(Math.max(pinWindow.resizeMin, Math.min(pinWindow.resizeMax, ((newH - 2 * b) * ratio) + 2 * b)));
            }

            // Keep the pin anchored toward the nearest screen edge when scaling on the right/bottom half.
            const sw = pinWindow.screenW;
            const sh = pinWindow.screenH;
            if (pinWindow.xPos + oldW / 2 > sw / 2)
                pinWindow.xPos -= (newW - oldW);
            if (pinWindow.yPos + oldH / 2 > sh / 2)
                pinWindow.yPos -= (newH - oldH);

            pinWindow.targetWidth = newW;
            pinWindow.targetHeight = newH;
        }
    }

    StyledRect {
        id: container
        z: 1
        // Keep PanelWindow surface fixed and shrink container proportionally inside it to avoid async Wayland resize jitter.
        x: {
            if (pinWindow.isMinimized || pinWindow.isEdgeDocked || pinWindow.edgePressure <= 0)
                return 0;
            const sw = pinWindow.screenW;
            if (pinWindow.xPos < 0)
                return 0;
            if (pinWindow.xPos + pinWindow.targetWidth > sw)
                return Math.max(0, parent.width - width);
            return Math.round((parent.width - width) / 2);
        }
        y: {
            if (pinWindow.isMinimized || pinWindow.isEdgeDocked || pinWindow.edgePressure <= 0)
                return 0;
            const sh = pinWindow.screenH;
            if (pinWindow.yPos < 0)
                return 0;
            if (pinWindow.yPos + pinWindow.targetHeight > sh)
                return Math.max(0, parent.height - height);
            return Math.round((parent.height - height) / 2);
        }
        width: (pinWindow.isMinimized || pinWindow.isEdgeDocked || pinWindow.edgePressure <= 0) ? parent.width : pinWindow.effectiveWidth
        height: (pinWindow.isMinimized || pinWindow.isEdgeDocked || pinWindow.edgePressure <= 0) ? parent.height : pinWindow.effectiveHeight
        radius: pinWindow.isMinimized ? pinWindow.minimizedSize / 2 : Style.cornerRadiusL
        color: pinWindow.isMinimized ? Style.primary : Style.surfaceContainer
        border.width: pinWindow.isMinimized ? 0 : ((pinWindow.dndArmed || pinWindow.isExternalDragging) ? 2 : pinWindow.borderSize)
        border.color: (pinWindow.dndArmed || pinWindow.isExternalDragging || windowHover.hovered || pinWindow.edgePressure > 0.05) ? Style.primary : pinWindow.configuredBorderColor
        clip: true
        antialiasing: true
        opacity: pinWindow.imageLoaded ? (pinWindow.isMinimized ? 0.72 : (1.0 - pinWindow.edgePressure * 0.25)) : 0

        Behavior on radius {
            enabled: !Style.reduceMotion
            NumberAnimation {
                duration: Style.expressiveDurations.expressiveEffects
                easing.type: Easing.OutCubic
            }
        }

        Behavior on opacity {
            enabled: !Style.reduceMotion
            NumberAnimation {
                duration: Style.expressiveDurations.expressiveFastEffects
                easing.type: Easing.OutCubic
            }
        }

        SequentialAnimation {
            id: opacityToClose
            NumberAnimation {
                target: container
                property: "opacity"
                to: 0
                duration: Style.reduceMotion ? 0 : Style.expressiveDurations.expressiveFastEffects
                easing.type: Easing.OutCubic
            }
            ScriptAction {
                script: pinWindow.closeRequested()
            }
        }

        Rectangle {
            anchors.fill: parent
            anchors.margins: pinWindow.borderSize
            visible: pinWindow.frameActive && pinWindow.frameParams.mode === "solid"
            radius: pinWindow.innerCornerRadius
            color: pinWindow.hasFrame ? (pinWindow.frameParams.solidColor || Constants.defaultFrameSolidColor) : "transparent"
        }

        Shape {
            id: pinFrameGradient
            anchors.fill: parent
            anchors.margins: pinWindow.borderSize
            visible: pinWindow.frameActive && pinWindow.frameParams.mode === "gradient"
            readonly property real angleRad: (pinWindow.hasFrame ? (Number(pinWindow.frameParams.gradientAngle) || 0) : 0) * Math.PI / 180
            layer.enabled: visible && pinWindow.innerCornerRadius > 0
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: pinFrameGradMask
            }

            ShapePath {
                strokeWidth: -1
                strokeColor: "transparent"
                fillGradient: LinearGradient {
                    x1: pinFrameGradient.width / 2 - Math.cos(pinFrameGradient.angleRad) * pinFrameGradient.width / 2
                    y1: pinFrameGradient.height / 2 - Math.sin(pinFrameGradient.angleRad) * pinFrameGradient.height / 2
                    x2: pinFrameGradient.width / 2 + Math.cos(pinFrameGradient.angleRad) * pinFrameGradient.width / 2
                    y2: pinFrameGradient.height / 2 + Math.sin(pinFrameGradient.angleRad) * pinFrameGradient.height / 2
                    GradientStop { position: 0; color: pinWindow.hasFrame ? (pinWindow.frameParams.gradientStart || Constants.defaultFrameGradientStart) : "transparent" }
                    GradientStop { position: 1; color: pinWindow.hasFrame ? (pinWindow.frameParams.gradientEnd || Constants.defaultFrameGradientEnd) : "transparent" }
                }
                startX: 0
                startY: 0
                PathLine { x: pinFrameGradient.width; y: 0 }
                PathLine { x: pinFrameGradient.width; y: pinFrameGradient.height }
                PathLine { x: 0; y: pinFrameGradient.height }
                PathLine { x: 0; y: 0 }
            }
        }

        Rectangle {
            id: pinFrameGradMask
            anchors.fill: pinFrameGradient
            radius: pinWindow.innerCornerRadius
            visible: false
            antialiasing: true
            layer.enabled: pinFrameGradient.visible && pinWindow.innerCornerRadius > 0
        }

        RectangularShadow {
            readonly property bool active: pinWindow.frameActive && pinWindow.frameShadow > 0
            readonly property var shadowParams: active ? Helpers.getFrameShadowParams(pinWindow.frameShadow, img.width, img.height, 1.0) : null
            anchors.fill: img
            visible: active
            radius: pinWindow.effectiveFrameRadius
            blur: shadowParams ? shadowParams.blur : 0
            spread: 0
            offset.x: 0
            offset.y: shadowParams ? shadowParams.offsetY : 0
            color: shadowParams ? Qt.rgba(0, 0, 0, shadowParams.opacity) : "transparent"
        }

        Image {
            id: img
            anchors.fill: parent
            anchors.margins: pinWindow.borderSize + (pinWindow.showFrame ? Math.round(pinWindow.framePad * pinWindow.frameScale) : 0)
            source: pinWindow._sourceReady ? pinWindow.imageSource : ""
            asynchronous: true
            fillMode: Image.PreserveAspectFit
            smooth: true
            mipmap: true
            antialiasing: true
            opacity: (!pinWindow.isMinimized && pinWindow.imageLoaded) ? pinWindow.imageOpacity : 0
            visible: opacity > 0

            layer.enabled: !pinWindow.isMinimized && imgMask.radius > 0
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: imgMask
            }

            onStatusChanged: {
                if (status === Image.Ready) {
                    if (pinWindow.imageLoaded)
                        return;
                    pinWindow.updateSize();
                    pinWindow.imageLoaded = true;
                } else if (status === Image.Error) {
                    pinWindow.closeRequested();
                }
            }
        }

        Rectangle {
            id: imgMask
            anchors.fill: img
            radius: pinWindow.showFrame
                ? pinWindow.effectiveFrameRadius
                : pinWindow.innerCornerRadius
            visible: false
            antialiasing: true
            layer.enabled: !pinWindow.isMinimized && radius > 0
        }

        // Progressive collapse indicator shown while pushing past a screen edge.
        Rectangle {
            anchors.fill: parent
            radius: container.radius
            color: Style.primary
            opacity: pinWindow.edgePressure * 0.32
            visible: pinWindow.edgePressure > 0.02
            z: 5
        }

        StyledRect {
            anchors.centerIn: parent
            width: 44
            height: 44
            radius: Style.cornerRadiusFull
            color: Style.primary
            opacity: Math.min(1, pinWindow.edgePressure * 1.15)
            scale: 0.65 + pinWindow.edgePressure * 0.35
            visible: pinWindow.edgePressure > 0.05
            z: 6

            DIcon {
                anchors.centerIn: parent
                name: pinWindow.edgeChevronIcon(pinWindow.approachingEdge)
                size: Style.iconSize
                color: Style.onPrimary
            }
        }

        DIcon {
            anchors.centerIn: parent
            name: pinWindow.isEdgeDocked ? pinWindow.edgeChevronIcon(pinWindow.dockedEdge) : "push_pin"
            size: pinWindow.isEdgeDocked ? 20 : 22
            color: Style.onPrimary
            visible: pinWindow.isMinimized
        }

        Item {
            id: dndDummy
            x: 0
            y: 0
            width: parent.width
            height: parent.height
            Drag.active: pinWindow.dndArmed && dragArea.drag.active && pinWindow.portalReady
            Drag.dragType: Drag.Automatic
            Drag.supportedActions: Qt.CopyAction
            Drag.keys: pinWindow.portalKey ? ["text/uri-list", "application/vnd.portal.filetransfer"] : ["text/uri-list"]
            Drag.mimeData: {
                const uri = pinWindow.portalPath ? FilesService.toFileUri(pinWindow.portalPath) : pinWindow.fileUri;
                if (!uri)
                    return ({});
                const data = {
                    "text/uri-list": uri + "\r\n",
                    "x-special/gnome-copied-files": "copy\n" + uri + "\n"
                };
                if (pinWindow.portalKey)
                    data["application/vnd.portal.filetransfer"] = pinWindow.portalKey;
                return data;
            }
            Drag.imageSource: (pinWindow.dndArmed || pinWindow.isExternalDragging) ? pinWindow.imageSource : ""
            Drag.imageSourceSize: Qt.size(
                Math.min(pinWindow.dragPreviewMaxSize, Math.max(64, Math.round(pinWindow.targetWidth))),
                Math.min(pinWindow.dragPreviewMaxSize, Math.max(64, Math.round(pinWindow.targetHeight)))
            )
            Drag.hotSpot: Qt.point(
                Math.max(0, Math.min(pinWindow.dragPreviewMaxSize / 2, pinWindow.pressPos.x)),
                Math.max(0, Math.min(pinWindow.dragPreviewMaxSize / 2, pinWindow.pressPos.y))
            )
            Drag.onDragStarted: pinWindow.isExternalDragging = true
            Drag.onDragFinished: pinWindow.resetDragState(true)
        }

        // Armed / active external drag-and-drop indicator matching edgePressure style.
        Rectangle {
            anchors.fill: parent
            radius: container.radius
            color: Style.withAlpha(Style.primary, 0.14)
            visible: !pinWindow.isMinimized && (pinWindow.dndArmed || pinWindow.isExternalDragging)
            z: 4
        }

        StyledRect {
            id: dndBadge
            visible: !pinWindow.isMinimized && (pinWindow.dndArmed || pinWindow.isExternalDragging)
            anchors.centerIn: parent
            implicitWidth: dndBadgeIcon.width + dndBadgeRow.spacing + dndBadgeText.implicitWidth + Style.spacingM * 2
            width: Math.min(implicitWidth, Math.max(40, parent.width - Style.spacingS * 2))
            implicitHeight: dndBadgeRow.implicitHeight + Style.spacingS
            radius: Style.cornerRadiusFull
            color: Style.primary
            opacity: 0.96
            z: 5

            Row {
                id: dndBadgeRow
                anchors.centerIn: parent
                spacing: Style.spacingXS

                DIcon {
                    id: dndBadgeIcon
                    name: "drag_indicator"
                    size: Style.iconSizeSmall
                    color: Style.onPrimary
                    anchors.verticalCenter: parent.verticalCenter
                }

                StyledText {
                    id: dndBadgeText
                    width: Math.min(implicitWidth, Math.max(0, dndBadge.width - Style.spacingM * 2 - dndBadgeIcon.width - dndBadgeRow.spacing))
                    text: pinWindow.isExternalDragging ? I18n.tr("Dragging…") : I18n.tr("Drag to drop")
                    elide: Text.ElideRight
                    font.pixelSize: Style.fontSizeSmall
                    font.weight: Style.fontWeightMedium
                    color: Style.onPrimary
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }

        StyledRect {
            id: floatingControls
            readonly property bool suppressed: dragArea.drag.active
                || pinWindow.dndArmed
                || pinWindow.isExternalDragging
                || Boolean(dragArea.pressedButtons & Qt.LeftButton)
            readonly property bool revealed: !pinWindow.isMinimized && !suppressed && (windowHover.hovered || controlsHover.hovered || pinCornerHover.hovered)
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.topMargin: Style.spacingS
            implicitWidth: controlsRow.implicitWidth + Style.spacingM
            implicitHeight: 36
            radius: Style.cornerRadiusFull
            color: Style.surfaceContainerHigh
            border.width: 1
            border.color: Style.outlineVariant
            opacity: revealed ? 0.96 : 0
            visible: !suppressed && opacity > 0
            enabled: !suppressed

            Behavior on opacity {
                enabled: !Style.reduceMotion && !floatingControls.suppressed
                NumberAnimation {
                    duration: Style.expressiveDurations.expressiveFastEffects
                    easing.type: Easing.OutCubic
                }
            }

            HoverHandler {
                id: controlsHover
            }

            Row {
                id: controlsRow
                anchors.centerIn: parent
                spacing: Style.spacingXS

                DIconButton {
                    iconName: "content_copy"
                    buttonSize: Style.buttonHeightXXS
                    iconSize: Style.iconSizeSmall
                    variant: "tonal"
                    tooltipText: I18n.tr("Copy")
                    onClicked: CaptureService.copyImage(pinWindow.localFilePath || pinWindow.imageSource, null, Boolean(ConfigService.pref("exportToast", true)), pinWindow.frameParams)
                }

                DIconButton {
                    iconName: "save"
                    buttonSize: Style.buttonHeightXXS
                    iconSize: Style.iconSizeSmall
                    variant: "filled"
                    tooltipText: I18n.tr("Save")
                    onClicked: CaptureService.saveImage(pinWindow.localFilePath || pinWindow.imageSource, "", ConfigService.config.defaultFormat, null, Boolean(ConfigService.pref("exportToast", true)), pinWindow.frameParams)
                }
            }
        }

        StyledRect {
            id: pinCornerControl
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: Style.spacingS
            anchors.rightMargin: Style.spacingS
            implicitWidth: 36
            implicitHeight: 36
            radius: Style.cornerRadiusFull
            color: Style.surfaceContainerHigh
            border.width: 1
            border.color: Style.outlineVariant
            opacity: floatingControls.revealed ? 0.96 : 0
            visible: !floatingControls.suppressed && opacity > 0
            enabled: !floatingControls.suppressed

            Behavior on opacity {
                enabled: !Style.reduceMotion && !floatingControls.suppressed
                NumberAnimation {
                    duration: Style.expressiveDurations.expressiveFastEffects
                    easing.type: Easing.OutCubic
                }
            }

            HoverHandler {
                id: pinCornerHover
            }

            DIconButton {
                anchors.centerIn: parent
                iconName: "push_pin"
                buttonSize: Style.buttonHeightXXS
                iconSize: Style.iconSizeSmall
                checkable: true
                checked: pinWindow.alwaysOnTop
                tooltipText: pinWindow.alwaysOnTop ? I18n.tr("Always on top") : I18n.tr("Normal layer")
                onClicked: pinWindow.alwaysOnTop = !pinWindow.alwaysOnTop
            }
        }
    }
}
