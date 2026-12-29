pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.DCommon.FileBrowser
import qs.Services
import "Editor"
import "Editor/core/Constants.js" as Constants
import "Editor/core/Helpers.js" as Helpers
import "Settings"

FloatingWindow {
    id: window

    title: {
        if (!CaptureService.hasImage)
            return "dux-annotate";
        const name = CaptureService.imagePath.split("/").pop();
        if (name.indexOf(ConfigService.tempPrefixClipboard) === 0)
            return I18n.tr("Clipboard Image");
        return name;
    }
    implicitWidth: 1080
    implicitHeight: 720
    minimumSize: Qt.size(780, 480)
    color: Style.surface

    signal hideRequested

    onClosed: {
        if (ConfigService.pref("closeBehavior", "hide") === "quit")
            Backend.quit();
        else
            window.hideRequested();
    }

    function closeOrHide() {
        if (ConfigService.pref("closeBehavior", "hide") === "quit")
            Backend.quit();
        else
            window.hideRequested();
    }

    Loader {
        active: Style.blurLayersActive || ThemeService.backgroundBlurActive

        sourceComponent: WindowBlur {
            targetWindow: window
            blurWidth: window.width
            blurHeight: window.height
        }
    }

    property string toastMessage: ""
    property string toastIcon: "info"
    property string toastColor: ""
    property bool toastActive: false
    property string scanTitle: ""
    property string scanResultText: ""
    property bool scanDialogOpen: false
    property bool filePickerOpen: false
    property bool historyOpen: false
    property bool settingsOpen: false
    property bool framePopoverOpen: false
    property bool watermarkPopoverOpen: false
    property bool menuOpen: false
    property bool shortcutsOpen: false
    property bool ocrBusy: false
    property bool qrBusy: false
    readonly property bool hasBlockingModal: filePickerOpen || scanDialogOpen || shortcutsOpen || historyOpen || settingsOpen || menuOpen || framePopoverOpen || watermarkPopoverOpen

    // Keep dialog Loaders active through their close animation until onActiveChanged clears the flag.
    property bool historyKeepAlive: false
    property bool settingsKeepAlive: false
    property bool scanDialogKeepAlive: false
    property bool shortcutsKeepAlive: false

    onHistoryOpenChanged: {
        if (historyOpen)
            historyKeepAlive = true;
        else
            focusScope.forceActiveFocus();
    }
    onSettingsOpenChanged: {
        if (settingsOpen)
            settingsKeepAlive = true;
        else
            focusScope.forceActiveFocus();
    }
    onScanDialogOpenChanged: {
        if (scanDialogOpen)
            scanDialogKeepAlive = true;
        else
            focusScope.forceActiveFocus();
    }
    onShortcutsOpenChanged: {
        if (shortcutsOpen)
            shortcutsKeepAlive = true;
        else
            focusScope.forceActiveFocus();
    }
    onFilePickerOpenChanged: if (!filePickerOpen) focusScope.forceActiveFocus()
    onMenuOpenChanged: if (!menuOpen) focusScope.forceActiveFocus()
    onFramePopoverOpenChanged: if (!framePopoverOpen) focusScope.forceActiveFocus()
    onWatermarkPopoverOpenChanged: if (!watermarkPopoverOpen) focusScope.forceActiveFocus()

    function showToast(msg, icon, accentColor) {
        if (icon !== "error" && !ConfigService.pref("exportToast", true))
            return;
        toastMessage = msg;
        toastIcon = icon || "info";
        toastColor = accentColor || "";
        toastActive = true;
        toastTimer.restart();
    }

    function toggleFramePopover() {
        window.watermarkPopoverOpen = false;
        window.framePopoverOpen = !window.framePopoverOpen;
        if (window.framePopoverOpen && editorState.effectiveBackgroundMode === "none")
            editorState.effectiveBackgroundMode = "gradient";
    }

    function toggleWatermarkPopover() {
        window.framePopoverOpen = false;
        window.watermarkPopoverOpen = !window.watermarkPopoverOpen;
        if (window.watermarkPopoverOpen && !editorState.watermarkEnabled)
            editorState.watermarkEnabled = true;
    }

    function withCompositeFile(onReady, onError, ext, prefix) {
        if (!CaptureService.hasImage) {
            if (onError)
                onError();
            return;
        }
        editorCanvas.renderCompositeFile(srcPath => {
            if (!srcPath) {
                showToast(I18n.tr("Failed to render image"), "error");
                if (onError)
                    onError();
                return;
            }
            onReady(srcPath);
        }, ext, prefix);
    }

    function viewportCenterFocusPoint() {
        const board = editorState.boardContainerItem;
        if (!board)
            return Qt.point(0, 0);
        const pt = editorCanvas.mapToItem(board, editorCanvas.width / 2, editorCanvas.height / 2);
        return Qt.point(pt.x - board.width / 2, pt.y - board.height / 2);
    }

    function exportComposite(shouldClose, invokeAction, successMessage) {
        const notify = shouldClose && Boolean(ConfigService.pref("exportToast", true));
        const frame = editorCanvas.frameParams();
        // Export cropped BMP without frame so Canvas.save() returns fast; Go composites frame/shadow in parallel and encodes once.
        withCompositeFile(srcPath => {
            if (shouldClose)
                window.visible = false;
            invokeAction(srcPath, notify, frame, res => {
                // CaptureService.exportFailed already displays error toasts.
                if (res && res.error) {
                    if (shouldClose)
                        window.visible = true;
                    return;
                }
                if (shouldClose)
                    window.closeOrHide();
                else
                    showToast(successMessage(res), "check_circle");
            });
        }, null, ".bmp");
    }

    function copyComposite() {
        exportComposite(
            Boolean(ConfigService.config.closeOnCopy),
            (srcPath, notify, frame, cb) => CaptureService.copyImage(srcPath, cb, notify, frame),
            () => I18n.tr("Copied to clipboard")
        );
    }

    function saveComposite() {
        exportComposite(
            Boolean(ConfigService.config.closeOnSave),
            (srcPath, notify, frame, cb) => CaptureService.saveImage(srcPath, "", ConfigService.config.defaultFormat, cb, notify, frame),
            res => I18n.tr("Saved: ") + (res && res.path ? res.path : "")
        );
    }

    function pinComposite() {
        const frame = editorCanvas.frameParams();
        // Always export raw BMP with the pin prefix; PinWindow renders frames on GPU and Go composites lazily on copy/save/DnD.
        withCompositeFile(srcPath => {
            const params = { "path": srcPath, "restoreEditor": true };
            if (frame)
                params.frame = frame;
            Backend.call("pin.open", params, res => {
                if (res && res.error) {
                    showToast(res.error, "error");
                    return;
                }
                window.visible = false;
            });
        }, null, ".bmp", ConfigService.tempPrefixPin);
    }

    function runScan(busyKey, startMsg, runBackend, onResult) {
        if (!CaptureService.hasImage || window[busyKey])
            return;
        window[busyKey] = true;
        showToast(startMsg);
        withCompositeFile(srcPath => {
            editorState.finishRegionScanRestore();
            runBackend(srcPath, res => {
                window[busyKey] = false;
                if (res && res.error) {
                    showToast(res.error, "error");
                    return;
                }
                onResult(res);
            });
        }, () => {
            editorState.finishRegionScanRestore();
            window[busyKey] = false;
        });
    }

    function executeOCR() {
        runScan(
            "ocrBusy",
            I18n.tr("Running OCR..."),
            (srcPath, cb) => CaptureService.runOCR(srcPath, ConfigService.config.ocrLang, cb),
            res => {
                if (!res || !res.text) {
                    showToast(I18n.tr("No text detected"), "info");
                    return;
                }
                toastTimer.stop();
                toastActive = false;
                scanTitle = I18n.tr("OCR Result");
                scanResultText = res.text;
                if (ConfigService.pref("autoCopyOcr", false))
                    CaptureService.copyText(res.text, null);
                scanDialogOpen = true;
            }
        );
    }

    function executeQR() {
        runScan(
            "qrBusy",
            I18n.tr("Scanning QR..."),
            (srcPath, cb) => CaptureService.scanQR(srcPath, cb),
            res => {
                const codes = (res && res.codes) ? res.codes : [];
                if (codes.length === 0) {
                    showToast(I18n.tr("No QR codes detected"), "info");
                    return;
                }
                toastTimer.stop();
                toastActive = false;
                scanTitle = I18n.tr("QR Scan Result");
                scanResultText = codes.join("\n");
                scanDialogOpen = true;
            }
        );
    }

    function runOCR() {
        if (!CaptureService.hasImage || window.ocrBusy)
            return;
        editorState.startRegionScan("ocr");
    }

    function runQR() {
        if (!CaptureService.hasImage || window.qrBusy)
            return;
        editorState.startRegionScan("qr");
    }

    Timer {
        id: toastTimer
        interval: 2600
        onTriggered: window.toastActive = false
    }

    EditorState {
        id: editorState
        modalFocusScope: focusScope
        onToastRequested: (msg, color) => window.showToast(msg, color ? "colorize" : "info", color)
        onRegionScanRequested: mode => {
            if (mode === "ocr")
                window.executeOCR();
            else if (mode === "qr")
                window.executeQR();
        }
    }

    Connections {
        target: CaptureService
        function onImageOpened(path, w, h) {
            editorState.resetForImage(w, h);
            focusScope.forceActiveFocus();
        }
        function onExportFailed(message) {
            window.showToast(message, "error");
        }
    }

    Component.onCompleted: {
        // Apply editor defaults when MainWindow is lazily created after CaptureService.imageOpened (e.g. start-hidden or reopen).
        if (CaptureService.hasImage)
            editorState.resetForImage(CaptureService.imageWidth, CaptureService.imageHeight);
    }

    FloatingWindowControls {
        id: windowControls
        targetWindow: window
    }

    FocusScope {
        id: focusScope
        readonly property bool isFloatingWindowSurface: true
        anchors.fill: parent
        focus: true

        readonly property var colorSlotShortcutMap: ({
            [Qt.Key_1]: 0, [Qt.Key_2]: 1, [Qt.Key_3]: 2, [Qt.Key_4]: 3,
            [Qt.Key_Q]: 4, [Qt.Key_W]: 5, [Qt.Key_E]: 6, [Qt.Key_R]: 7
        })

        readonly property var toolShortcutMap: ({
            [Qt.Key_1]: "pen",
            [Qt.Key_2]: "line",
            [Qt.Key_3]: "arrow",
            [Qt.Key_4]: "rect",
            [Qt.Key_Q]: "ellipse",
            [Qt.Key_W]: "text",
            [Qt.Key_E]: "pixelate",
            [Qt.Key_R]: "redact",
            [Qt.Key_A]: "stamp",
            [Qt.Key_S]: "highlighter",
            [Qt.Key_D]: "spotlight",
            [Qt.Key_Z]: "callout",
            [Qt.Key_T]: "eraser",
            [Qt.Key_V]: "select",
            [Qt.Key_F]: "colorpicker"
        })

        readonly property var nudgeDirectionMap: ({
            [Qt.Key_Left]: [-1, 0],
            [Qt.Key_Right]: [1, 0],
            [Qt.Key_Up]: [0, -1],
            [Qt.Key_Down]: [0, 1]
        })

        function handleTypingKey(event) {
            if (event.key === Qt.Key_Escape) {
                editorState.cancelTypingText();
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier)) {
                    editorState.currentTypingText += "\n";
                    editorState.typingCursorIndex = editorState.currentTypingText.length;
                } else {
                    editorState.commitTypingText();
                }
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Backspace) {
                if (editorState.currentTypingText.length > 0) {
                    editorState.currentTypingText = editorState.currentTypingText.slice(0, -1);
                    editorState.typingCursorIndex = editorState.currentTypingText.length;
                }
                event.accepted = true;
                return;
            }
            if ((event.modifiers & Qt.ControlModifier) && editorState.effectiveTool === "text") {
                if (event.key === Qt.Key_B) { editorState.toggleTextStyle("textBold"); event.accepted = true; return; }
                if (event.key === Qt.Key_I) { editorState.toggleTextStyle("textItalic"); event.accepted = true; return; }
                if (event.key === Qt.Key_U) { editorState.toggleTextStyle("textUnderline"); event.accepted = true; return; }
            }
            if (event.text && event.text.length > 0 && !(event.modifiers & Qt.ControlModifier)) {
                editorState.currentTypingText += event.text;
                editorState.typingCursorIndex = editorState.currentTypingText.length;
                event.accepted = true;
            }
        }

        function handleEscapeAction() {
            const modalFlags = ["filePickerOpen", "scanDialogOpen", "shortcutsOpen", "menuOpen", "historyOpen", "settingsOpen", "framePopoverOpen", "watermarkPopoverOpen"];
            for (let i = 0; i < modalFlags.length; i++) {
                if (window[modalFlags[i]]) {
                    window[modalFlags[i]] = false;
                    return;
                }
            }
            if (editorState.scanMode !== "") {
                editorState.cancelRegionScan();
                return;
            }
            if (editorState.isPanSpacePressed) {
                editorState.isPanSpacePressed = false;
                return;
            }
            if (editorState.cancelPastePreview())
                return;
            if (editorState.selectedStroke)
                editorState.deselectStrokeForEditing();
        }

        function handleCtrlShortcut(event, shift) {
            const slotIdx = colorSlotShortcutMap[event.key];
            if (slotIdx !== undefined && slotIdx < editorState.colorSlots.length) {
                editorState.selectColorSlot(slotIdx);
                event.accepted = true;
                return;
            }

            const ctrlActions = {
                [Qt.Key_Z]: () => shift ? editorState.performRedo() : editorState.performUndo(),
                [Qt.Key_Y]: () => editorState.performRedo(),
                [Qt.Key_C]: () => window.copyComposite(),
                [Qt.Key_S]: () => window.saveComposite(),
                [Qt.Key_O]: () => { window.filePickerOpen = true; },
                [Qt.Key_V]: () => CaptureService.openClipboard(),
                [Qt.Key_D]: () => editorState.duplicateSelectedStroke(),
                [Qt.Key_F]: () => window.pinComposite(),
                [Qt.Key_H]: () => { window.settingsOpen = false; window.historyOpen = !window.historyOpen; },
                [Qt.Key_X]: () => editorState.selectTool(editorState.currentTool === "crop" ? editorState.lastActiveTool : "crop"),
                [Qt.Key_B]: () => { if (editorState.effectiveTool === "text") editorState.toggleTextStyle("textBold"); },
                [Qt.Key_I]: () => { if (editorState.effectiveTool === "text") editorState.toggleTextStyle("textItalic"); },
                [Qt.Key_U]: () => { if (editorState.effectiveTool === "text") editorState.toggleTextStyle("textUnderline"); },
                [Qt.Key_0]: () => editorState.resetZoom(),
                [Qt.Key_Equal]: () => editorState.zoomToPoint(editorState.zoomScale * Constants.zoomStepFactor, window.viewportCenterFocusPoint()),
                [Qt.Key_Plus]: () => editorState.zoomToPoint(editorState.zoomScale * Constants.zoomStepFactor, window.viewportCenterFocusPoint()),
                [Qt.Key_Minus]: () => editorState.zoomToPoint(editorState.zoomScale / Constants.zoomStepFactor, window.viewportCenterFocusPoint()),
                [Qt.Key_Left]: () => editorState.rotateScreenshot("left"),
                [Qt.Key_Right]: () => editorState.rotateScreenshot("right")
            };
            const action = ctrlActions[event.key];
            if (action) {
                action();
                event.accepted = true;
            }
        }

        Keys.onPressed: event => {
            if (editorState.isTyping) {
                handleTypingKey(event);
                return;
            }

            const ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
            const shift = (event.modifiers & Qt.ShiftModifier) !== 0;

            if (window.hasBlockingModal && event.key !== Qt.Key_Escape && !(ctrl && event.key === Qt.Key_H && window.historyOpen) && !(!ctrl && !shift && event.key === Qt.Key_B && window.framePopoverOpen))
                return;

            if (ctrl) {
                handleCtrlShortcut(event, shift);
                return;
            }

            if (shift) {
                const shiftActions = {
                    [Qt.Key_H]: () => editorState.mirrorScreenshot("horizontal"),
                    [Qt.Key_V]: () => editorState.mirrorScreenshot("vertical")
                };
                if (shiftActions[event.key]) {
                    shiftActions[event.key]();
                    event.accepted = true;
                    return;
                }
            }

            const tool = toolShortcutMap[event.key];
            if (tool) {
                editorState.selectTool(tool);
                event.accepted = true;
                return;
            }

            const nudgeDir = nudgeDirectionMap[event.key];
            if (nudgeDir) {
                if (editorState.selectedStroke) {
                    const step = shift ? 10 : 1;
                    editorState.nudgeSelectedStroke(nudgeDir[0] * step, nudgeDir[1] * step);
                    event.accepted = true;
                }
                return;
            }

            const zoomIn = () => editorState.zoomToPoint(editorState.zoomScale * Constants.zoomStepFactor, window.viewportCenterFocusPoint());
            const cropApply = () => {
                if (editorState.currentTool !== "crop")
                    return false;
                editorState.applyCrop();
                return true;
            };
            const deleteStroke = () => editorState.deleteSelectedStroke();

            const actionMap = {
                [Qt.Key_Delete]: deleteStroke,
                [Qt.Key_Backspace]: deleteStroke,
                [Qt.Key_G]: () => {
                    if (event.isAutoRepeat)
                        return false;
                    editorState.enableMagnifier = true;
                    return true;
                },
                [Qt.Key_Alt]: () => {
                    if (event.isAutoRepeat || editorState.isTyping || editorState.currentStroke || editorState.pastePreviewActive
                        || editorState.currentTool === "crop" || editorState.strokes.length === 0)
                        return false;
                    editorState.altMoveActive = true;
                    return true;
                },
                [Qt.Key_Space]: () => {
                    if (event.isAutoRepeat || editorState.isTyping)
                        return false;
                    editorState.showAnnotations = false;
                    return true;
                },
                [Qt.Key_Escape]: () => handleEscapeAction(),
                [Qt.Key_B]: () => window.toggleFramePopover(),
                [Qt.Key_C]: () => editorState.copySelectedStrokeForPaste(),
                [Qt.Key_X]: () => { editorState.showAnnotations = !editorState.showAnnotations; },
                [Qt.Key_M]: () => {
                    editorState.watermarkEnabled = !editorState.watermarkEnabled;
                    editorState.requestAnnotationPaintAll();
                },
                [Qt.Key_0]: () => editorState.resetZoom(),
                [Qt.Key_Equal]: zoomIn,
                [Qt.Key_Plus]: zoomIn,
                [Qt.Key_Minus]: () => editorState.zoomToPoint(editorState.zoomScale / Constants.zoomStepFactor, window.viewportCenterFocusPoint()),
                [Qt.Key_BracketLeft]: () => editorState.updateActiveIntensity(editorState.activeIntensity - 2),
                [Qt.Key_BracketRight]: () => editorState.updateActiveIntensity(editorState.activeIntensity + 2),
                [Qt.Key_Return]: cropApply,
                [Qt.Key_Enter]: cropApply
            };

            const action = actionMap[event.key];
            if (action && action() !== false)
                event.accepted = true;
        }

        Keys.onReleased: event => {
            if (event.key === Qt.Key_G && !event.isAutoRepeat)
                editorState.enableMagnifier = false;
            else if (event.key === Qt.Key_Alt && !event.isAutoRepeat)
                editorState.altMoveActive = false;
            else if (event.key === Qt.Key_Space && !event.isAutoRepeat && !editorState.isTyping)
                editorState.showAnnotations = true;
        }

        Keys.onTabPressed: event => {
            if (!CaptureService.hasImage || editorState.isTyping || window.hasBlockingModal)
                return;
            editorState.selectTool(editorState.currentTool === "select" ? editorState.lastActiveTool : "select");
            event.accepted = true;
        }

        component HeaderButton: DIconButton {
            buttonSize: Style.buttonHeightXS
            iconSize: Style.iconSizeSmall
            width: Style.buttonHeightXS
            focusPolicy: Qt.NoFocus
            activeFocusOnTab: false
        }

        // Subtle surface separation between header and canvas (no hairline divider).
        Rectangle {
            anchors.fill: header
            color: Style.surfaceContainerLow
            z: header.z - 1
        }

        DWindowHeader {
            id: header
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            controls: windowControls
            title: window.title
            titleFontSize: Style.fontSizeMedium
            titleAlignment: Text.AlignHCenter
            horizontalPadding: Style.spacingL
            verticalPadding: Style.spacingS
            closeVisible: false
            onCloseRequested: window.closeOrHide()
            Component.onCompleted: {
                // Hide DWindowHeader's built-in maximize button (closeVisible handles close declaratively).
                for (let i = 0; i < header.children.length; i++) {
                    const c = header.children[i];
                    if (c && c.children) {
                        for (let j = 0; j < c.children.length; j++) {
                            const b = c.children[j];
                            if (b && b.objectName === "maximizeWindow")
                                b.visible = false;
                        }
                    }
                }
            }

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.spacingS

                HeaderButton {
                    anchors.verticalCenter: parent.verticalCenter
                    iconName: "push_pin"
                    enabled: CaptureService.hasImage
                    tooltipText: I18n.tr("Pin Floating Window (Ctrl+F)")
                    onClicked: window.pinComposite()
                }

                DButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.tr("Copy")
                    iconName: "content_copy"
                    iconSize: Style.iconSizeSmall
                    buttonHeight: Style.buttonHeightXS
                    variant: "tonal"
                    focusPolicy: Qt.NoFocus
                    activeFocusOnTab: false
                    enabled: CaptureService.hasImage
                    tooltipText: I18n.tr("Copy to Clipboard (Ctrl+C)")
                    onClicked: window.copyComposite()
                }

                DButton {
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.tr("Save")
                    iconName: "save"
                    iconSize: Style.iconSizeSmall
                    buttonHeight: Style.buttonHeightXS
                    variant: "filled"
                    focusPolicy: Qt.NoFocus
                    activeFocusOnTab: false
                    enabled: CaptureService.hasImage
                    tooltipText: I18n.tr("Save Image (Ctrl+S)")
                    onClicked: window.saveComposite()
                }
            }
        }

        // Left-side symmetrical header controls (Menu | [Undo Redo] | Zoom pill)
        Row {
            anchors.left: header.left
            anchors.leftMargin: Style.spacingL
            anchors.verticalCenter: header.verticalCenter
            spacing: Style.spacingS
            z: header.z + 1

            HeaderButton {
                anchors.verticalCenter: parent.verticalCenter
                iconName: "menu"
                checkable: true
                checked: window.menuOpen
                tooltipText: I18n.tr("Menu")
                onClicked: window.menuOpen = !window.menuOpen
            }

            StyledRect {
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: historyActionsRow.implicitWidth + Style.spacingXXS * 2
                implicitHeight: historyActionsRow.implicitHeight + Style.spacingXXS * 2
                radius: Style.cornerRadiusFull
                color: Style.surfaceContainerHigh

                Row {
                    id: historyActionsRow
                    anchors.centerIn: parent
                    spacing: Style.spacingXXS

                    HeaderButton {
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "undo"
                        tooltipText: I18n.tr("Undo (Ctrl+Z)")
                        enabled: CaptureService.hasImage && editorState.undoStack.length > 0
                        onClicked: editorState.performUndo()
                    }

                    HeaderButton {
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "redo"
                        tooltipText: I18n.tr("Redo (Ctrl+Shift+Z)")
                        enabled: CaptureService.hasImage && editorState.redoStack.length > 0
                        onClicked: editorState.performRedo()
                    }
                }
            }

            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: zoomButton.width
                height: zoomButton.height
                visible: CaptureService.hasImage

                DButton {
                    id: zoomButton
                    buttonHeight: Style.buttonHeightXS
                    variant: "tonal"
                    minimumWidth: zoomText.reservedWidth + Style.spacingM * 2
                    tooltipText: I18n.tr("Reset Zoom (Ctrl+0) · Scroll to Zoom")
                    onClicked: editorState.resetZoom()

                    NumericText {
                        id: zoomText
                        anchors.centerIn: parent
                        text: Math.round(editorState.zoomScale * 100) + "%"
                        reserveText: "999%"
                        font.pixelSize: Style.fontSizeSmall
                        font.weight: Style.fontWeightMedium
                        color: parent.contentColor
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    z: 10
                    acceptedButtons: Qt.NoButton
                    hoverEnabled: false
                    cursorShape: Qt.PointingHandCursor
                    onWheel: wheel => {
                        const steps = wheel.angleDelta.y !== 0
                            ? wheel.angleDelta.y / 120
                            : (wheel.pixelDelta.y / 40);
                        if (steps === 0)
                            return;
                        const factor = (wheel.modifiers & Qt.ShiftModifier) ? Constants.zoomFineStepFactor : Constants.zoomStepFactor;
                        editorState.zoomToPoint(editorState.zoomScale * Math.pow(factor, steps), window.viewportCenterFocusPoint());
                        wheel.accepted = true;
                    }
                }
            }
        }

        // Workspace
        Item {
            id: workspace
            anchors.top: header.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom

            // Empty state (two tonal surfaces with image-first recent gallery, zero divider lines)
            Item {
                id: emptyState
                anchors.fill: parent
                visible: !CaptureService.hasImage

                readonly property var recentItems: {
                    if (!ConfigService.pref("showRecentHistory", true))
                        return [];
                    const list = HistoryService.items || [];
                    const out = [];
                    for (let i = 0; i < list.length && out.length < 6; i++) {
                        const it = list[i];
                        if (it && it.path && !/\.pdf$/i.test(it.path))
                            out.push(it);
                    }
                    return out;
                }
                readonly property bool hasRecent: recentItems.length > 0
                readonly property bool isWide: hasRecent && workspace.width >= 900
                readonly property int galleryCols: isWide ? 3 : (workspace.width >= 560 ? 3 : 2)
                readonly property var imageFilePattern: /\.(png|jpe?g|webp|bmp|gif|tiff?)$/i

                function formatHoverLabel(item) {
                    const name = (item && item.path ? item.path : "").split("/").pop();
                    if (item && item.width > 0 && item.height > 0)
                        return item.width + "×" + item.height + " · " + name;
                    return name;
                }

                function pinPath(path) {
                    Backend.call("pin.open", { "path": path }, res => {
                        if (res && res.error)
                            window.showToast(res.error, "error");
                        else
                            window.showToast(I18n.tr("Pinned image"), "push_pin");
                    });
                }

                function firstDroppedImage(drop) {
                    if (!drop || !drop.urls)
                        return "";
                    for (let i = 0; i < drop.urls.length; i++) {
                        const p = FilesService.fromFileUri(drop.urls[i].toString());
                        if (p && imageFilePattern.test(p))
                            return p;
                    }
                    return "";
                }

                DFlickable {
                    id: emptyScroll
                    anchors.fill: parent
                    clip: true
                    contentWidth: width
                    contentHeight: Math.max(height, emptyLayout.implicitHeight + Style.spacingXL * 2)

                    Item {
                        width: emptyScroll.width
                        height: Math.max(emptyScroll.height, emptyLayout.implicitHeight + Style.spacingXL * 2)

                        GridLayout {
                            id: emptyLayout
                            anchors.centerIn: parent
                            width: emptyState.hasRecent
                                ? Math.min(workspace.width - Style.spacingXL * 2, emptyState.isWide ? 1120 : 760)
                                : Math.min(workspace.width - Style.spacingXL * 2, 400)
                            columns: emptyState.isWide ? 2 : 1
                            columnSpacing: Style.spacingL
                            rowSpacing: Style.spacingL

                            // Action card (tonal surface, intentionally minimal)
                            DCard {
                                Layout.preferredWidth: emptyState.isWide ? 276 : -1
                                Layout.fillWidth: !emptyState.isWide
                                Layout.fillHeight: emptyState.isWide
                                implicitHeight: heroCol.implicitHeight + Style.spacingXL * 2
                                radius: Style.cornerRadiusXL
                                color: emptyDrop.containsDrag ? Style.surfaceContainerHighest : Style.surfaceContainerHigh
                                border.width: emptyDrop.containsDrag ? 2 : 0
                                border.color: Style.primary

                                Behavior on border.color {
                                    enabled: !Style.reduceMotion
                                    ColorAnimation { duration: Style.expressiveDurations.expressiveFastEffects }
                                }

                                ColumnLayout {
                                    id: heroCol
                                    anchors.centerIn: parent
                                    width: parent.width - Style.spacingXL * 2
                                    spacing: Style.spacingL

                                    Column {
                                        Layout.fillWidth: true
                                        spacing: Style.spacingM

                                        Item {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 60
                                            height: 60

                                            DMaterialShape {
                                                anchors.fill: parent
                                                shape: "cookie12"
                                                color: Style.primaryContainer
                                                respectThemeShape: false
                                            }

                                            DIcon {
                                                anchors.centerIn: parent
                                                name: "screenshot_region"
                                                size: Style.iconSizeLarge
                                                color: Style.onPrimaryContainer
                                            }
                                        }

                                        StyledText {
                                            width: parent.width
                                            horizontalAlignment: Text.AlignHCenter
                                            text: I18n.tr("Ready to annotate")
                                            font.pixelSize: Style.fontSizeLarge
                                            font.weight: Style.fontWeightMedium
                                            color: Style.onSurface
                                        }
                                    }

                                    ColumnLayout {
                                        visible: emptyState.isWide || !emptyState.hasRecent
                                        Layout.fillWidth: true
                                        spacing: Style.spacingS

                                        DButton {
                                            Layout.fillWidth: true
                                            variant: "filled"
                                            iconName: "folder_open"
                                            text: I18n.tr("Open Image")
                                            tooltipText: I18n.tr("Open Image (Ctrl+O)")
                                            onClicked: window.filePickerOpen = true
                                        }

                                        DButton {
                                            Layout.fillWidth: true
                                            variant: "tonal"
                                            iconName: "content_paste"
                                            text: I18n.tr("From Clipboard")
                                            tooltipText: I18n.tr("Paste image from clipboard (Ctrl+V)")
                                            onClicked: CaptureService.openClipboard()
                                        }
                                    }

                                    Row {
                                        visible: !emptyState.isWide && emptyState.hasRecent
                                        Layout.alignment: Qt.AlignHCenter
                                        spacing: Style.spacingM

                                        DButton {
                                            variant: "filled"
                                            iconName: "folder_open"
                                            text: I18n.tr("Open Image")
                                            tooltipText: I18n.tr("Open Image (Ctrl+O)")
                                            onClicked: window.filePickerOpen = true
                                        }

                                        DButton {
                                            variant: "tonal"
                                            iconName: "content_paste"
                                            text: I18n.tr("From Clipboard")
                                            tooltipText: I18n.tr("Paste image from clipboard (Ctrl+V)")
                                            onClicked: CaptureService.openClipboard()
                                        }
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        text: I18n.tr("or drop an image here")
                                        font.pixelSize: Style.fontSizeXSmall
                                        color: Style.onSurfaceVariant
                                    }
                                }
                            }

                            // Recent gallery container (distinct darker tonal surface, image-first)
                            DCard {
                                visible: emptyState.hasRecent
                                Layout.fillWidth: true
                                implicitHeight: galleryCol.implicitHeight + Style.spacingL * 2
                                radius: Style.cornerRadiusXL
                                color: emptyDrop.containsDrag ? Style.surfaceContainerHigh : Style.surfaceContainerLow
                                border.width: emptyDrop.containsDrag ? 2 : 0
                                border.color: Style.primary

                                Behavior on border.color {
                                    enabled: !Style.reduceMotion
                                    ColorAnimation { duration: Style.expressiveDurations.expressiveFastEffects }
                                }

                                ColumnLayout {
                                    id: galleryCol
                                    anchors.fill: parent
                                    anchors.margins: Style.spacingL
                                    spacing: Style.spacingM

                                    Item {
                                        Layout.fillWidth: true
                                        implicitHeight: Math.max(recentLabel.implicitHeight, viewAllBtn.implicitHeight)

                                        StyledText {
                                            id: recentLabel
                                            anchors.left: parent.left
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: I18n.tr("Recent")
                                            font.pixelSize: Style.fontSizeMedium
                                            font.weight: Style.fontWeightMedium
                                            color: Style.onSurfaceVariant
                                        }

                                        DButton {
                                            id: viewAllBtn
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            variant: "text"
                                            buttonHeight: Style.buttonHeightXS
                                            text: I18n.tr("View all")
                                            tooltipText: I18n.tr("History (Ctrl+H)")
                                            onClicked: {
                                                window.settingsOpen = false;
                                                window.historyOpen = true;
                                            }
                                        }
                                    }

                                    Grid {
                                        id: recentGrid
                                        Layout.fillWidth: true
                                        columns: emptyState.galleryCols
                                        spacing: Style.spacingM

                                        readonly property real tileW: Math.max(120, Math.floor((width - spacing * (columns - 1)) / columns))
                                        readonly property real thumbH: Math.round(tileW * 10 / 16)

                                        Repeater {
                                            model: emptyState.visible ? emptyState.recentItems : []

                                            delegate: StyledRect {
                                                id: recentTile
                                                required property var modelData
                                                readonly property bool hovered: tileHover.containsMouse || actionCopyHover.containsMouse || actionPinHover.containsMouse || actionDelHover.containsMouse

                                                width: recentGrid.tileW
                                                height: recentGrid.thumbH
                                                radius: Style.cornerRadiusL
                                                color: Style.surfaceContainerHighest
                                                border.width: recentTile.hovered ? 2 : Style.outlineWidth
                                                border.color: recentTile.hovered ? Style.primary : Style.outlineVariant
                                                clip: true

                                                Behavior on border.color {
                                                    enabled: !Style.reduceMotion
                                                    ColorAnimation { duration: Style.expressiveDurations.expressiveFastEffects }
                                                }

                                                Image {
                                                    id: recentThumb
                                                    anchors.fill: parent
                                                    source: emptyState.visible ? FilesService.toFileUri(recentTile.modelData.path) : ""
                                                    fillMode: Image.PreserveAspectCrop
                                                    asynchronous: true
                                                    cache: false
                                                    sourceSize.width: Math.max(256, Math.round(recentGrid.tileW * 1.5))
                                                    sourceSize.height: Math.max(160, Math.round(recentGrid.thumbH * 1.5))
                                                }

                                                DIcon {
                                                    anchors.centerIn: parent
                                                    visible: recentThumb.status !== Image.Ready
                                                    name: recentThumb.status === Image.Error ? "broken_image" : "image"
                                                    size: Style.iconSizeMedium
                                                    color: Style.onSurfaceVariant
                                                }

                                                MouseArea {
                                                    id: tileHover
                                                    anchors.fill: parent
                                                    hoverEnabled: true
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: CaptureService.openFile(recentTile.modelData.path)
                                                }

                                                // Quick actions pill (hover only)
                                                Rectangle {
                                                    visible: recentTile.hovered
                                                    anchors.top: parent.top
                                                    anchors.right: parent.right
                                                    anchors.margins: Style.spacingXS
                                                    radius: Style.cornerRadiusFull
                                                    width: quickActionRow.implicitWidth + Style.spacingXS * 2
                                                    height: quickActionRow.implicitHeight + Style.spacingXXS * 2
                                                    color: Style.withAlpha(Style.scrimColor, 0.72)

                                                    Row {
                                                        id: quickActionRow
                                                        anchors.centerIn: parent
                                                        spacing: 2

                                                        Item {
                                                            width: 24
                                                            height: 24
                                                            DIcon {
                                                                anchors.centerIn: parent
                                                                name: "content_copy"
                                                                size: 14
                                                                color: "#FFFFFF"
                                                            }
                                                            MouseArea {
                                                                id: actionCopyHover
                                                                anchors.fill: parent
                                                                hoverEnabled: true
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: CaptureService.copyImage(recentTile.modelData.path, null, false)
                                                            }
                                                        }

                                                        Item {
                                                            width: 24
                                                            height: 24
                                                            DIcon {
                                                                anchors.centerIn: parent
                                                                name: "push_pin"
                                                                size: 14
                                                                color: "#FFFFFF"
                                                            }
                                                            MouseArea {
                                                                id: actionPinHover
                                                                anchors.fill: parent
                                                                hoverEnabled: true
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: emptyState.pinPath(recentTile.modelData.path)
                                                            }
                                                        }

                                                        Item {
                                                            width: 24
                                                            height: 24
                                                            DIcon {
                                                                anchors.centerIn: parent
                                                                name: "close"
                                                                size: 14
                                                                color: "#FFFFFF"
                                                            }
                                                            MouseArea {
                                                                id: actionDelHover
                                                                anchors.fill: parent
                                                                hoverEnabled: true
                                                                cursorShape: Qt.PointingHandCursor
                                                                onClicked: HistoryService.deleteItem(recentTile.modelData.id)
                                                            }
                                                        }
                                                    }
                                                }

                                                // Compact info strip (hover only, keeps thumbnails clean by default)
                                                Rectangle {
                                                    visible: recentTile.hovered
                                                    anchors.left: parent.left
                                                    anchors.right: parent.right
                                                    anchors.bottom: parent.bottom
                                                    height: recentHoverText.implicitHeight + Style.spacingXS * 2
                                                    color: Style.withAlpha(Style.scrimColor, 0.68)

                                                    StyledText {
                                                        id: recentHoverText
                                                        anchors.left: parent.left
                                                        anchors.right: parent.right
                                                        anchors.verticalCenter: parent.verticalCenter
                                                        anchors.leftMargin: Style.spacingS
                                                        anchors.rightMargin: Style.spacingS
                                                        elide: Text.ElideMiddle
                                                        text: emptyState.formatHoverLabel(recentTile.modelData)
                                                        font.pixelSize: Style.fontSizeXSmall
                                                        font.features: ({ "tnum": 1 })
                                                        color: "#FFFFFF"
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                DropArea {
                    id: emptyDrop
                    anchors.fill: parent
                    onEntered: drag => {
                        if (emptyState.firstDroppedImage(drag))
                            drag.acceptProposedAction();
                        else
                            drag.accepted = false;
                    }
                    onDropped: drop => {
                        const path = emptyState.firstDroppedImage(drop);
                        if (path) {
                            drop.acceptProposedAction();
                            CaptureService.openFile(path);
                        }
                    }
                }
            }

            // Editor Canvas
            EditorCanvas {
                id: editorCanvas
                visible: CaptureService.hasImage
                anchors.fill: parent
                topInset: Style.spacingL
                bottomInset: editorToolbar.visible ? (editorToolbar.implicitHeight + Style.spacingL * 2) : Style.spacingL
                horizontalInset: Style.spacingXL
                editorState: editorState
                focusTarget: focusScope
            }

            // Floating Material 3 Expressive Toolbar
            EditorToolbar {
                id: editorToolbar
                visible: CaptureService.hasImage
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Style.spacingL
                editorState: editorState
                frameOpen: window.framePopoverOpen
                ocrBusy: window.ocrBusy
                qrBusy: window.qrBusy
                onOcrRequested: window.runOCR()
                onQrRequested: window.runQR()
                onFrameToggled: window.toggleFramePopover()
                onWatermarkToggled: window.toggleWatermarkPopover()
            }

            MouseArea {
                visible: (window.framePopoverOpen || window.watermarkPopoverOpen) && CaptureService.hasImage
                anchors.fill: parent
                z: 54
                onClicked: {
                    window.framePopoverOpen = false;
                    window.watermarkPopoverOpen = false;
                }
            }

            Loader {
                active: window.framePopoverOpen && CaptureService.hasImage
                anchors.right: editorToolbar.right
                anchors.bottom: editorToolbar.top
                anchors.bottomMargin: Style.spacingS
                z: 55
                sourceComponent: BackgroundPopover {
                    editorState: editorState
                }
            }

            Loader {
                active: window.watermarkPopoverOpen && CaptureService.hasImage
                anchors.right: editorToolbar.right
                anchors.bottom: editorToolbar.top
                anchors.bottomMargin: Style.spacingS
                z: 55
                sourceComponent: WatermarkPopover {
                    editorState: editorState
                }
            }

            // Hamburger Menu Popover
            MouseArea {
                visible: window.menuOpen
                anchors.fill: parent
                z: 58
                onClicked: window.menuOpen = false
            }

            StyledRect {
                visible: window.menuOpen
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.margins: Style.spacingM
                width: 248
                height: menuCol.implicitHeight + Style.spacingS * 2
                radius: Style.cornerRadiusL
                color: Style.surfaceContainerHigh
                border.width: Style.outlineWidth
                border.color: Style.outlineMedium
                z: 59

                Column {
                    id: menuCol
                    anchors.fill: parent
                    anchors.margins: Style.spacingS
                    spacing: Style.groupedListGap

                    Repeater {
                        id: menuRepeater
                        model: [
                            { "id": "open", "icon": "folder_open", "label": I18n.tr("Open Image..."), "shortcut": "Ctrl+O", "enabled": true, "danger": false },
                            { "id": "clipboard", "icon": "content_paste", "label": I18n.tr("From Clipboard"), "shortcut": "Ctrl+V", "enabled": true, "danger": false },
                            { "id": "history", "icon": "history", "label": I18n.tr("History"), "shortcut": "", "enabled": true, "danger": false },
                            { "id": "shortcuts", "icon": "keyboard", "label": I18n.tr("Shortcuts"), "shortcut": "", "enabled": true, "danger": false },
                            { "id": "settings", "icon": "settings", "label": I18n.tr("Settings"), "shortcut": "", "enabled": true, "danger": false }
                        ]

                        delegate: DListItem {
                            id: menuItem
                            required property int index
                            required property var modelData
                            width: menuCol.width
                            implicitHeight: Style.buttonHeightS
                            enabled: modelData.enabled
                            firstInGroup: index === 0
                            lastInGroup: index === menuRepeater.count - 1

                            onClicked: {
                                window.menuOpen = false;
                                switch (modelData.id) {
                                case "open":
                                    window.filePickerOpen = true;
                                    break;
                                case "clipboard":
                                    CaptureService.openClipboard();
                                    break;
                                case "history":
                                    window.settingsOpen = false;
                                    window.historyOpen = true;
                                    break;
                                case "shortcuts":
                                    window.shortcutsOpen = true;
                                    break;
                                case "settings":
                                    window.historyOpen = false;
                                    window.settingsOpen = true;
                                    break;
                                }
                            }

                            RowLayout {
                                id: itemRow
                                anchors.fill: parent
                                anchors.leftMargin: Style.spacingM
                                anchors.rightMargin: Style.spacingM
                                spacing: Style.spacingM

                                DIcon {
                                    Layout.alignment: Qt.AlignVCenter
                                    name: menuItem.modelData.icon
                                    size: Style.iconSizeSmall
                                    color: menuItem.modelData.danger ? Style.error : (menuItem.enabled ? Style.onSurface : Style.onSurface_38)
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    text: menuItem.modelData.label
                                    font.pixelSize: Style.fontSizeMedium
                                    wrapMode: Text.NoWrap
                                    elide: Text.ElideRight
                                    color: menuItem.enabled ? Style.onSurface : Style.onSurface_38
                                }

                                DKeycap {
                                    Layout.alignment: Qt.AlignVCenter
                                    visible: menuItem.modelData.shortcut !== ""
                                    opacity: menuItem.enabled ? 1 : 0.45
                                    text: menuItem.modelData.shortcut
                                    reserveText: menuItem.modelData.shortcut
                                }
                            }
                        }
                    }
                }
            }

            Loader {
                anchors.fill: parent
                z: 60
                active: window.historyOpen || window.historyKeepAlive
                sourceComponent: HistoryView {
                    anchors.fill: parent
                    opened: window.historyOpen
                    onActiveChanged: if (!active && !window.historyOpen) window.historyKeepAlive = false
                    onCloseRequested: window.historyOpen = false
                }
            }

            Loader {
                id: settingsModalLoader
                active: window.settingsOpen || window.settingsKeepAlive
                sourceComponent: SettingsModal {
                    onCloseRequested: {
                        window.settingsOpen = false;
                        window.settingsKeepAlive = false;
                    }
                    Component.onCompleted: if (window.settingsOpen) show()
                    Connections {
                        target: window
                        function onSettingsOpenChanged() {
                            if (window.settingsOpen)
                                show();
                            else if (visible)
                                hide();
                        }
                    }
                }
            }

            // Toast Pill
            StyledRect {
                id: toastPill
                visible: opacity > 0
                opacity: window.toastActive && window.toastMessage !== "" ? 1 : 0
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                anchors.topMargin: Style.spacingM
                z: 50
                readonly property bool hasCustomColor: window.toastColor !== ""
                readonly property color bgColor: hasCustomColor ? window.toastColor : Style.inverseSurface
                readonly property color fgColor: {
                    if (!hasCustomColor)
                        return Style.inverseOnSurface;
                    // Rec. 601 perceived luminance picks readable foreground on custom color-picker hex toasts.
                    return Helpers.getLuminance(bgColor) > Constants.luminanceLightThreshold ? ThemeService.contrastDark : ThemeService.contrastLight;
                }
                implicitWidth: toastRow.implicitWidth + Style.spacingL * 2
                implicitHeight: Style.buttonHeightXS
                radius: height / 2
                color: bgColor
                border.width: Style.outlineWidth
                border.color: Style.withAlpha(fgColor, hasCustomColor ? 0.25 : 0.14)

                transform: Translate {
                    y: window.toastActive ? 0 : -Style.spacingM

                    Behavior on y {
                        enabled: !Style.reduceMotion
                        DAnim {
                            duration: Style.expressiveDurations.expressiveFastSpatial
                            easing.bezierCurve: Style.expressiveCurves.expressiveFastSpatial
                        }
                    }
                }

                Behavior on opacity {
                    enabled: !Style.reduceMotion
                    DAnim {
                        duration: Style.expressiveDurations.expressiveFastEffects
                        easing.bezierCurve: Style.expressiveCurves.expressiveFastEffects
                    }
                }

                Row {
                    id: toastRow
                    anchors.centerIn: parent
                    spacing: Style.spacingS

                    DIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: window.toastIcon
                        size: Style.iconSizeSmall
                        color: window.toastIcon === "error" ? Style.errorContainer : toastPill.fgColor
                    }

                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: window.toastMessage
                        font.pixelSize: Style.fontSizeSmall
                        font.weight: Style.fontWeightMedium
                        color: toastPill.fgColor
                    }
                }
            }

            // OCR / QR Result Dialog
            Loader {
                anchors.fill: parent
                z: 60
                active: window.scanDialogOpen || window.scanDialogKeepAlive
                sourceComponent: DDialog {
                    id: scanDialog
                    anchors.fill: parent
                    embedded: false
                    opened: window.scanDialogOpen
                    onActiveChanged: if (!active && !window.scanDialogOpen) window.scanDialogKeepAlive = false
                    title: window.scanTitle
                    onRejected: window.scanDialogOpen = false
                    onAccepted: {
                        CaptureService.copyText(window.scanResultText, null);
                        window.scanDialogOpen = false;
                        window.showToast(I18n.tr("Text copied to clipboard"), "check_circle");
                    }

                    DCard {
                        width: parent.width
                        implicitHeight: 180
                        pad: Style.spacingM
                        radius: Style.cornerRadiusM
                        color: Style.surfaceContainerLowest

                        DFlickable {
                            anchors.fill: parent
                            contentHeight: Math.max(parent.height, scanTextEdit.contentHeight)
                            clip: true

                            TextEdit {
                                id: scanTextEdit
                                width: parent.width
                                height: Math.max(parent.height, contentHeight)
                                text: window.scanResultText
                                wrapMode: TextEdit.Wrap
                                selectByMouse: true
                                font.family: Style.fontFamily
                                font.pixelSize: Style.fontSizeMedium
                                color: Style.onSurface
                                selectionColor: Style.primaryContainer
                                selectedTextColor: Style.onPrimaryContainer
                                onTextChanged: {
                                    if (window.scanResultText !== text)
                                        window.scanResultText = text;
                                }
                            }
                        }
                    }

                    readonly property string detectedUrl: {
                        const m = (window.scanResultText || "").match(/https?:\/\/[^\s"'<>]+/i);
                        return m ? m[0] : "";
                    }

                    actions: [
                        DButton {
                            variant: "text"
                            text: I18n.tr("Close")
                            onClicked: window.scanDialogOpen = false
                        },
                        DButton {
                            visible: scanDialog.detectedUrl !== ""
                            variant: "tonal"
                            iconName: "open_in_new"
                            text: I18n.tr("Open")
                            tooltipText: scanDialog.detectedUrl
                            onClicked: {
                                Qt.openUrlExternally(scanDialog.detectedUrl);
                                window.scanDialogOpen = false;
                            }
                        },
                        DButton {
                            variant: "filled"
                            iconName: "content_copy"
                            text: I18n.tr("Copy Text")
                            onClicked: scanDialog.accepted()
                        }
                    ]
                }
            }

            // Keyboard Shortcuts Popup
            Loader {
                anchors.fill: parent
                z: 61
                active: window.shortcutsOpen || window.shortcutsKeepAlive
                sourceComponent: DDialog {
                    id: shortcutsDialog
                    anchors.fill: parent
                    embedded: false
                    opened: window.shortcutsOpen
                    onActiveChanged: if (!active && !window.shortcutsOpen) window.shortcutsKeepAlive = false
                    maximumWidth: 880
                    title: I18n.tr("Keyboard Shortcuts")
                    onRejected: window.shortcutsOpen = false
                    onAccepted: window.shortcutsOpen = false

                    Column {
                        id: shortcutsCol
                        width: parent.width
                        spacing: Style.spacingM
                        readonly property bool twoCol: width >= 620

                        Repeater {
                            model: [
                                {
                                    "section": I18n.tr("Tools & Overlays"),
                                    "items": [
                                        { "label": I18n.tr("Pen / Line / Arrow / Rect"), "keys": ["1", "2", "3", "4"] },
                                        { "label": I18n.tr("Ellipse / Text / Pixelate / Redact"), "keys": ["Q", "W", "E", "R"] },
                                        { "label": I18n.tr("Step Stamp / Highlighter / Spotlight / Callout"), "keys": ["A", "S", "D", "Z"] },
                                        { "label": I18n.tr("Color Picker (Copy Hex)"), "keys": ["F"] },
                                        { "label": I18n.tr("Color Slots 1–8"), "keys": ["Ctrl", "1 2 3 4 Q W E R"] },
                                        { "label": I18n.tr("Tool Size / Intensity (Shift+Scroll: ±1)"), "keys": ["[", "]"] },
                                        { "label": I18n.tr("Select Tool"), "keys": ["V", "Tab"] },
                                        { "label": I18n.tr("Magnifier Loupe (hold)"), "keys": ["G"] },
                                        { "label": I18n.tr("Backdrop Frame"), "keys": ["B"] },
                                        { "label": I18n.tr("Watermark Overlay"), "keys": ["M"] },
                                        { "label": I18n.tr("Toggle Annotations"), "keys": ["X"] }
                                    ]
                                },
                                {
                                    "section": I18n.tr("Editing & Text"),
                                    "items": [
                                        { "label": I18n.tr("Bold / Italic / Underline"), "keys": ["Ctrl", "B / I / U"] },
                                        { "label": I18n.tr("Undo / Redo"), "keys": ["Ctrl", "Z / Y"] },
                                        { "label": I18n.tr("Duplicate Selection"), "keys": ["Ctrl", "D"] },
                                        { "label": I18n.tr("Copy / Paste Annotation"), "keys": ["C"] },
                                        { "label": I18n.tr("Nudge Selection (Shift: 10px)"), "keys": ["Arrow"] },
                                        { "label": I18n.tr("Delete Stroke"), "keys": ["Del / Middle-click"] }
                                    ]
                                },
                                {
                                    "section": I18n.tr("Canvas & Export"),
                                    "items": [
                                        { "label": I18n.tr("Pan Canvas"), "keys": ["Ctrl + Drag"] },
                                        { "label": I18n.tr("Move Selected Stroke (hold)"), "keys": ["Alt"] },
                                        { "label": I18n.tr("Peek Original (hold)"), "keys": ["Space"] },
                                        { "label": I18n.tr("Zoom In / Out"), "keys": ["Ctrl + Scroll", "+ / -"] },
                                        { "label": I18n.tr("Reset Zoom"), "keys": ["0", "Ctrl+0"] },
                                        { "label": I18n.tr("Crop Mode (Shift: 1:1)"), "keys": ["Ctrl", "X"] },
                                        { "label": I18n.tr("Rotate 90° Left / Right"), "keys": ["Ctrl", "← / →"] },
                                        { "label": I18n.tr("Flip Horizontal / Vertical"), "keys": ["Shift", "H / V"] },
                                        { "label": I18n.tr("Copy Image"), "keys": ["Ctrl", "C"] },
                                        { "label": I18n.tr("Save Image"), "keys": ["Ctrl", "S"] },
                                        { "label": I18n.tr("Pin to Screen"), "keys": ["Ctrl", "F"] },
                                        { "label": I18n.tr("Open File / Clipboard"), "keys": ["Ctrl", "O / V"] },
                                        { "label": I18n.tr("History Drawer"), "keys": ["Ctrl", "H"] }
                                    ]
                                }
                            ]

                            delegate: Column {
                                id: secCol
                                required property var modelData
                                width: shortcutsCol.width
                                spacing: Style.spacingXS

                                StyledText {
                                    text: secCol.modelData.section
                                    font.pixelSize: Style.fontSizeSmall
                                    font.weight: Style.fontWeightMedium
                                    color: Style.primary
                                }

                                GridLayout {
                                    width: secCol.width
                                    columns: shortcutsCol.twoCol ? 2 : 1
                                    columnSpacing: Style.spacingXL
                                    rowSpacing: Style.spacingXS

                                    Repeater {
                                        model: secCol.modelData.items
                                        delegate: RowLayout {
                                            id: scRow
                                            required property var modelData
                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 0
                                            Layout.alignment: Qt.AlignTop
                                            spacing: Style.spacingS

                                            StyledText {
                                                Layout.fillWidth: true
                                                text: scRow.modelData.label
                                                font.pixelSize: Style.fontSizeSmall
                                                color: Style.onSurface
                                                elide: Text.ElideRight
                                            }

                                            Row {
                                                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                                                spacing: Style.spacingXXS
                                                Repeater {
                                                    model: scRow.modelData.keys
                                                    delegate: DKeycap {
                                                        required property string modelData
                                                        text: modelData
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    actions: [
                        DButton {
                            variant: "tonal"
                            text: I18n.tr("Close")
                            onClicked: window.shortcutsOpen = false
                        }
                    ]
                }
            }
        }
    }

    Loader {
        anchors.fill: parent
        z: 70
        active: window.filePickerOpen
        sourceComponent: Rectangle {
            anchors.fill: parent
            color: Style.withAlpha(Style.backdropColor, Style.scrimAlpha)

            MouseArea {
                anchors.fill: parent
                onClicked: window.filePickerOpen = false
            }

            DCard {
                anchors.centerIn: parent
                width: Math.min(parent.width - Style.spacingXL * 2, 920)
                height: Math.min(parent.height - Style.spacingXL * 2, 580)
                pad: 0
                radius: Style.cornerRadiusXL
                color: Style.surfaceContainerHigh
                border.width: Style.layerOutlineWidth
                border.color: Style.outlineMedium

                FilePicker {
                    anchors.fill: parent
                    title: I18n.tr("Open Image")
                    filters: ["*.png", "*.jpg", "*.jpeg", "*.webp"]
                    onAccepted: paths => {
                        window.filePickerOpen = false;
                        if (paths && paths.length > 0)
                            CaptureService.openFile(paths[0]);
                    }
                    onRejected: window.filePickerOpen = false
                }
            }
        }
    }
}
