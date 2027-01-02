pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.DCommon.FileBrowser
import qs.Services
import "Editor"
import "Editor/core/Constants.js" as Constants
import "Editor/core/Helpers.js" as Helpers
import "HistoryGridMath.js" as HistoryGridMath
import "Settings"
import "Settings/ShortcutsData.js" as ShortcutsData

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
    property string scanResultKind: ""
    property bool scanDialogOpen: false
    property rect lastScanCropRect: Qt.rect(0, 0, 0, 0)
    property bool lastScanHasSelection: false
    property bool filePickerOpen: false
    property bool historyOpen: false
    property bool settingsOpen: false
    property bool framePopoverOpen: false
    property bool watermarkPopoverOpen: false
    property bool transformPopoverOpen: false
    property bool menuOpen: false
    property bool shortcutsOpen: false
    property bool scanBusy: false
    readonly property bool hasBlockingModal: filePickerOpen || scanDialogOpen || shortcutsOpen || historyOpen || settingsOpen || menuOpen || framePopoverOpen || watermarkPopoverOpen || transformPopoverOpen

    // Keep dialog Loaders active through their close animation until onActiveChanged clears the flag.
    property bool historyKeepAlive: false
    property bool settingsKeepAlive: false
    property bool historyMorphActive: false
    property bool historyMorphMode: false
    property bool _suppressHistoryMorph: false
    property rect historyMorphSrc: Qt.rect(0, 0, 0, 0)
    property rect historyMorphDst: Qt.rect(0, 0, 0, 0)
    property var historyMorphTiles: []
    property bool scanDialogKeepAlive: false
    property bool shortcutsKeepAlive: false

    function lerpColor(a, b, t) {
        const k = Math.max(0, Math.min(1, t));
        return Qt.rgba(
            a.r + (b.r - a.r) * k,
            a.g + (b.g - a.g) * k,
            a.b + (b.b - a.b) * k,
            a.a + (b.a - a.a) * k
        );
    }

    function computeHistoryDstRect(hostW, hostH) {
        const pad = Style.spacingL;
        const maxH = Math.min(680, hostH - Style.spacingXL * 2);
        const dstW = Math.max(0, Math.min(880, hostW - pad * 2));
        const dstH = Math.max(0, Math.min(maxH, hostH - pad * 2));
        return Qt.rect((hostW - dstW) / 2, (hostH - dstH) / 2, dstW, dstH);
    }

    function snapshotHistoryMorphRects(opening) {
        if (!historyShell || historyShell.width <= 0 || historyShell.height <= 0)
            return false;
        const dst = computeHistoryDstRect(historyShell.width, historyShell.height);
        historyMorphDst = dst;

        if (!emptyState.visible || !recentCard.visible || recentCard.width <= 0 || recentCard.height <= 0) {
            historyMorphSrc = dst;
            historyMorphTiles = [];
            return false;
        }
        // When closing from a scrolled HistoryView, use the clean scale+fade fallback instead of an empty box morph.
        if (!opening && historyLoader.item && historyLoader.item.gridContentY > 4) {
            historyMorphSrc = dst;
            historyMorphTiles = [];
            return false;
        }
        const pt = recentCard.mapToItem(historyShell, 0, 0);
        historyMorphSrc = Qt.rect(pt.x, pt.y, recentCard.width, recentCard.height);

        const pad = Style.spacingL;
        const tiles = [];
        const bodyTopActual = historyLoader.item ? historyLoader.item.gridHeaderOffset : -1;
        const bodyTop = bodyTopActual > 0 ? bodyTopActual : (pad + Math.max(Style.windowButtonSize, Math.round(Style.fontSizeXLarge * 1.4)) + Style.windowChromeInset + Style.spacingM);
        const gridMetrics = HistoryGridMath.metrics(dst.width - pad * 2, Style.spacingM);
        const histItems = HistoryService.items || [];
        const count = Math.min(6, recentRepeater.count);
        for (let i = 0; i < count; i++) {
            const tile = recentRepeater.itemAt(i);
            if (!tile || !tile.item || !tile.item.path)
                continue;
            // HistoryService.items may include PDFs while recentItems filters to images only; abort tile morph on index mismatch.
            if (!histItems[i] || histItems[i].path !== tile.item.path) {
                historyMorphSrc = dst;
                historyMorphTiles = [];
                return false;
            }
            const sp = tile.mapToItem(historyShell, 0, 0);
            const off = HistoryGridMath.tileOffset(gridMetrics, i);
            tiles.push({
                "path": tile.item.path,
                "srcX": sp.x, "srcY": sp.y, "srcW": tile.width, "srcH": tile.height,
                "dstX": dst.x + pad + off.x, "dstY": dst.y + bodyTop + off.y,
                "dstW": gridMetrics.cellTileW, "dstH": gridMetrics.tileH,
                "decodeW": tile.decodeWidth,
                "decodeH": tile.decodeHeight
            });
        }
        historyMorphTiles = tiles;
        return true;
    }

    // Matches dux-shell's FluidGeometry.compactOpacity curve.
    function historyCompactOpacity(t) {
        return 1 - Math.max(0, Math.min(1, t / 0.34));
    }

    function historyExpandedOpacity(t, opening) {
        if (opening)
            return Math.max(0, Math.min(1, (t - 0.35) / 0.45));
        return Math.max(0, Math.min(1, (t - 0.72) / 0.28));
    }

    function finishHistoryMorph() {
        historyMorphActive = false;
        historyMorphTiles = [];
        if (!historyOpen) {
            if (historyLoader.item && typeof historyLoader.item.resetScroll === "function")
                historyLoader.item.resetScroll();
            historyKeepAlive = false;
        }
    }

    function startHistoryMorph(opening) {
        if (Style.reduceMotion) {
            historyMorphActive = false;
            historyMorphMode = false;
            historyMorphTiles = [];
            historyMorphSpring.snapTo(opening ? 1 : 0);
            if (!opening) {
                if (historyLoader.item && typeof historyLoader.item.resetScroll === "function")
                    historyLoader.item.resetScroll();
                historyKeepAlive = false;
            }
            return false;
        }
        if (!historyMorphActive) {
            historyMorphMode = snapshotHistoryMorphRects(opening);
            historyMorphSpring.snapTo(opening ? 0 : 1);
            historyMorphActive = true;
        } else if (!opening) {
            historyMorphMode = snapshotHistoryMorphRects(false);
        }
        historyMorphSpring.retarget(opening ? 1 : 0);
        return historyMorphMode;
    }

    // Driven by the same SpringMotion + defaultSpatial spring preset used by dux-shell.
    SpringMotion {
        id: historyMorphSpring
        // Use fastSpatial for the non-morph modal fallback so opening/closing from the editor feels as snappy as DDialog.
        readonly property var preset: ThemeService.springPreset(window.historyMorphMode ? "defaultSpatial" : "fastSpatial")
        enabled: true
        reducedMotion: Style.reduceMotion
        stiffness: preset.stiffness
        damping: preset.damping
        mass: preset.mass
        positionEpsilon: 0.002
        velocityEpsilon: positionEpsilon * damping / Math.max(0.001, 2 * mass)
        onRunningChanged: {
            if (!running && window.historyMorphActive)
                window.finishHistoryMorph();
        }
    }

    function dismissHistoryImmediately() {
        _suppressHistoryMorph = true;
        historyOpen = false;
        _suppressHistoryMorph = false;
        historyMorphActive = false;
        historyMorphMode = false;
        historyMorphTiles = [];
        historyMorphSpring.snapTo(0);
        if (historyLoader.item && typeof historyLoader.item.resetScroll === "function")
            historyLoader.item.resetScroll();
        historyKeepAlive = false;
    }

    onHistoryOpenChanged: {
        if (historyOpen) {
            historyKeepAlive = true;
            startHistoryMorph(true);
            if (historyLoader.item)
                historyLoader.item.forceActiveFocus();
        } else {
            if (!_suppressHistoryMorph)
                startHistoryMorph(false);
            focusScope.forceActiveFocus();
        }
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
    onTransformPopoverOpenChanged: if (!transformPopoverOpen) focusScope.forceActiveFocus()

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
        window.transformPopoverOpen = false;
        window.framePopoverOpen = !window.framePopoverOpen;
        if (window.framePopoverOpen && editorState.effectiveBackgroundMode === "none")
            editorState.effectiveBackgroundMode = "gradient";
    }

    function toggleWatermarkPopover() {
        window.framePopoverOpen = false;
        window.transformPopoverOpen = false;
        window.watermarkPopoverOpen = !window.watermarkPopoverOpen;
        if (window.watermarkPopoverOpen && !editorState.watermarkEnabled)
            editorState.watermarkEnabled = true;
    }

    function toggleTransformPopover() {
        window.framePopoverOpen = false;
        window.watermarkPopoverOpen = false;
        window.transformPopoverOpen = !window.transformPopoverOpen;
    }

    readonly property var editorCanvas: editorLoader.item ? editorLoader.item.canvas : null

    function withCompositeFile(onReady, onError, ext, prefix, cropOverride) {
        if (!CaptureService.hasImage || !editorCanvas) {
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
        }, ext, prefix, cropOverride);
    }

    function viewportCenterFocusPoint() {
        const board = editorState.boardContainerItem;
        if (!board || !editorCanvas)
            return Qt.point(0, 0);
        const pt = editorCanvas.mapToItem(board, editorCanvas.width / 2, editorCanvas.height / 2);
        return Qt.point(pt.x - board.width / 2, pt.y - board.height / 2);
    }

    function exportComposite(shouldClose, invokeAction, successMessage) {
        if (!editorCanvas)
            return;
        if (editorState.isTyping)
            editorState.commitTypingText();
        const notify = shouldClose && Boolean(ConfigService.pref("exportToast", true));
        const frame = editorCanvas.frameParams();
        const ext = CaptureService.hasAlpha ? ".png" : ".bmp";
        const deleteTemp = ext === ".png";
        // Export cropped BMP without frame for opaque images so Canvas.save() returns fast; use PNG when alpha may be present.
        withCompositeFile(srcPath => {
            if (shouldClose)
                window.visible = false;
            invokeAction(srcPath, notify, frame, deleteTemp, res => {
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
        }, null, ext);
    }

    function copyComposite() {
        exportComposite(
            Boolean(ConfigService.config.closeOnCopy),
            (srcPath, notify, frame, deleteTemp, cb) => CaptureService.copyImage(srcPath, cb, notify, frame, false, deleteTemp),
            () => I18n.tr("Copied to clipboard")
        );
    }

    function saveComposite() {
        exportComposite(
            Boolean(ConfigService.config.closeOnSave),
            (srcPath, notify, frame, deleteTemp, cb) => CaptureService.saveImage(srcPath, "", ConfigService.config.defaultFormat, cb, notify, frame, deleteTemp),
            res => I18n.tr("Saved: ") + (res && res.path ? res.path : "")
        );
    }

    function copyAndSaveComposite() {
        const shouldClose = Boolean(ConfigService.config.closeOnCopy || ConfigService.config.closeOnSave);
        exportComposite(
            shouldClose,
            (srcPath, notify, frame, deleteTemp, cb) => {
                CaptureService.copyImage(srcPath, copyRes => {
                    CaptureService.saveImage(srcPath, "", ConfigService.config.defaultFormat, saveRes => {
                        if (copyRes && copyRes.error)
                            cb(copyRes);
                        else
                            cb(saveRes);
                    }, notify, frame, deleteTemp);
                }, false, frame, true, false);
            },
            res => I18n.tr("Copied & saved: ") + (res && res.path ? res.path : "")
        );
    }

    function pinComposite() {
        if (!editorCanvas)
            return;
        if (editorState.isTyping)
            editorState.commitTypingText();
        const frame = editorCanvas.frameParams();
        const ext = CaptureService.hasAlpha ? ".png" : ".bmp";
        // Export raw BMP for opaque images and PNG when alpha may be present; PinWindow renders frames on GPU.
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
        }, null, ext, ConfigService.tempPrefixPin);
    }

    function runScan(startMsg, runBackend, onResult, cropRect) {
        if (!CaptureService.hasImage || window.scanBusy)
            return;
        window.scanBusy = true;
        showToast(startMsg);
        withCompositeFile(srcPath => {
            runBackend(srcPath, res => {
                window.scanBusy = false;
                if (res && res.error) {
                    showToast(res.error, "error");
                    return;
                }
                onResult(res);
            });
        }, () => {
            window.scanBusy = false;
        }, null, null, cropRect);
    }

    function showOcrResult(text) {
        if (!text) {
            showToast(I18n.tr("No text detected"), "info");
            return;
        }
        toastTimer.stop();
        toastActive = false;
        scanTitle = I18n.tr("OCR Result");
        scanResultKind = "ocr";
        scanResultText = text;
        if (ConfigService.pref("autoCopyOcr", false))
            CaptureService.copyText(text, null);
        scanDialogOpen = true;
    }

    function executeScan(scanRect) {
        const snapshot = (scanRect && scanRect.width > 0 && scanRect.height > 0)
            ? Qt.rect(scanRect.x, scanRect.y, scanRect.width, scanRect.height)
            : Qt.rect(0, 0, 0, 0);
        lastScanCropRect = snapshot;
        lastScanHasSelection = snapshot.width > 0 && snapshot.height > 0;
        runScan(
            I18n.tr("Scanning..."),
            (srcPath, cb) => CaptureService.scanRegion(srcPath, ConfigService.config.ocrLang, cb),
            res => {
                if (res && res.kind === "qr") {
                    const codes = res.codes || [];
                    toastTimer.stop();
                    toastActive = false;
                    scanTitle = I18n.tr("QR Scan Result");
                    scanResultKind = "qr";
                    scanResultText = codes.join("\n");
                    scanDialogOpen = true;
                    return;
                }
                showOcrResult(res ? res.text : "");
            },
            snapshot
        );
    }

    function executeOcrOnLastScan() {
        if (!CaptureService.hasImage || window.scanBusy || !lastScanHasSelection)
            return;
        runScan(
            I18n.tr("Running OCR..."),
            (srcPath, cb) => CaptureService.runOCR(srcPath, ConfigService.config.ocrLang, cb),
            res => showOcrResult(res ? res.text : ""),
            lastScanCropRect
        );
    }

    function runScanMode() {
        if (!CaptureService.hasImage || window.scanBusy)
            return;
        editorState.startRegionScan("scan");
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
        onRegionScanRequested: (mode, scanRect) => {
            if (mode === "scan")
                window.executeScan(scanRect);
        }
    }

    Connections {
        target: CaptureService
        function onImageOpened(path, w, h) {
            window.lastScanHasSelection = false;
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

    // Hide DWindowHeader's maximize button declaratively instead of walking internal children.
    QtObject {
        id: headerControls
        readonly property bool canMinimize: windowControls.canMinimize
        readonly property bool canMaximize: false
        readonly property var targetWindow: windowControls.targetWindow
        function tryMinimize() { windowControls.tryMinimize(); }
        function tryStartMove() { windowControls.tryStartMove(); }
        function tryToggleMaximize() {}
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
            [Qt.Key_5]: "colorpicker",
            [Qt.Key_Q]: "ellipse",
            [Qt.Key_W]: "text",
            [Qt.Key_E]: "pixelate",
            [Qt.Key_R]: "redact",
            [Qt.Key_A]: "stamp",
            [Qt.Key_S]: "highlighter",
            [Qt.Key_D]: "spotlight",
            [Qt.Key_Z]: "callout",
            [Qt.Key_V]: "select"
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
            if (window.settingsOpen && settingsModalLoader.item?.folderPickerOpen) {
                settingsModalLoader.item.closeFolderPicker();
                return;
            }
            const modalFlags = ["filePickerOpen", "scanDialogOpen", "shortcutsOpen", "menuOpen", "historyOpen", "settingsOpen", "framePopoverOpen", "watermarkPopoverOpen", "transformPopoverOpen"];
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
                [Qt.Key_F]: () => {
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
                    window.copyAndSaveComposite();
                    return true;
                },
                [Qt.Key_Escape]: () => handleEscapeAction(),
                [Qt.Key_B]: () => window.toggleFramePopover(),
                [Qt.Key_T]: () => window.runScanMode(),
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
            if (event.key === Qt.Key_F && !event.isAutoRepeat)
                editorState.enableMagnifier = false;
            else if (event.key === Qt.Key_Alt && !event.isAutoRepeat)
                editorState.altMoveActive = false;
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
            controls: headerControls
            title: window.title
            titleFontSize: Style.fontSizeMedium
            titleAlignment: Text.AlignHCenter
            horizontalPadding: Style.spacingL
            verticalPadding: Style.spacingS
            closeVisible: false
            onCloseRequested: window.closeOrHide()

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
            id: headerLeftControls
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

        // Overlay drag handle over the empty title region to show open-hand cursor without patching DWindowHeader.
        MouseArea {
            id: headerDragArea
            anchors.left: headerLeftControls.right
            anchors.right: header.right
            anchors.top: header.top
            anchors.bottom: header.bottom
            anchors.leftMargin: Style.spacingS
            anchors.rightMargin: header.buttonsReserve
            z: header.z + 1
            enabled: !header.compositorDecorated
            cursorShape: Qt.OpenHandCursor
            onPressed: headerControls.tryStartMove()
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
                enabled: !window.historyOpen

                readonly property var recentItems: {
                    if (!ConfigService.pref("showRecentHistory", true))
                        return [];
                    const list = HistoryService.items || [];
                    const out = [];
                    for (let i = 0; i < list.length && out.length < 6; i++) {
                        const it = list[i];
                        if (it && it.path && imageFilePattern.test(it.path))
                            out.push(it);
                    }
                    return out;
                }
                readonly property bool hasRecent: recentItems.length > 0
                readonly property bool isWide: hasRecent && workspace.width >= 900
                readonly property int galleryCols: isWide ? 3 : (workspace.width >= 560 ? 3 : 2)
                readonly property var imageFilePattern: /\.(png|jpe?g|webp|bmp|gif|tiff?|ppm)$/i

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
                                pad: Style.spacingXL
                                Layout.preferredWidth: emptyState.isWide ? 276 : -1
                                Layout.fillWidth: !emptyState.isWide
                                Layout.fillHeight: emptyState.isWide
                                implicitHeight: heroCol.implicitHeight + pad * 2
                                radius: Style.cornerRadiusXL
                                color: emptyDrop.containsDrag ? Style.surfaceContainerHighest : Style.surfaceContainerHigh
                                border.width: emptyDrop.containsDrag ? Style.outlineWidthFocused : 0
                                border.color: Style.primary

                                Behavior on border.color {
                                    enabled: !Style.reduceMotion
                                    ColorAnimation { duration: Style.expressiveDurations.expressiveFastEffects }
                                }

                                ColumnLayout {
                                    id: heroCol
                                    anchors.centerIn: parent
                                    width: parent.width
                                    spacing: Style.spacingL

                                    Column {
                                        Layout.fillWidth: true
                                        spacing: Style.spacingM

                                        Image {
                                            anchors.horizontalCenter: parent.horizontalCenter
                                            width: 64
                                            height: 64
                                            source: Qt.resolvedUrl("../assets/org.duxlabs.annotate.svg")
                                            sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
                                            fillMode: Image.PreserveAspectFit
                                            smooth: true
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

                            // Recent gallery container stays as a solid tonal surface while History is open or morphing.
                            DCard {
                                id: recentCard
                                readonly property bool morphingOut: window.historyOpen || (window.historyMorphActive && window.historyMorphMode)
                                pad: Style.spacingL
                                visible: emptyState.hasRecent
                                Layout.fillWidth: true
                                implicitHeight: galleryCol.implicitHeight + pad * 2
                                radius: Style.cornerRadiusXL
                                color: emptyDrop.containsDrag ? Style.surfaceContainerHigh : Style.surfaceContainerLow
                                border.width: emptyDrop.containsDrag ? Style.outlineWidthFocused : 0
                                border.color: Style.primary

                                Behavior on border.color {
                                    enabled: !Style.reduceMotion
                                    ColorAnimation { duration: Style.expressiveDurations.expressiveFastEffects }
                                }

                                ColumnLayout {
                                    id: galleryCol
                                    anchors.fill: parent
                                    spacing: Style.spacingM

                                    Item {
                                        Layout.fillWidth: true
                                        implicitHeight: Math.max(recentLabel.implicitHeight, viewAllBtn.implicitHeight)
                                        opacity: recentCard.morphingOut ? 0 : 1
                                        enabled: !window.historyOpen && !window.historyMorphActive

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
                                        enabled: !window.historyOpen && !window.historyMorphActive
                                        opacity: recentCard.morphingOut ? 0 : 1

                                        readonly property real tileW: Math.max(0, Math.floor((width - spacing * (columns - 1)) / columns))
                                        readonly property real thumbH: Math.round(tileW * 10 / 16)

                                        Repeater {
                                            id: recentRepeater
                                            model: emptyState.visible ? emptyState.recentItems : []

                                            delegate: HistoryThumbTile {
                                                required property var modelData

                                                width: recentGrid.tileW
                                                height: recentGrid.thumbH
                                                item: modelData
                                                sourceActive: emptyState.visible
                                                includeFilenameInHover: true
                                                onOpenRequested: CaptureService.openFile(modelData.path)
                                                onCopyRequested: CaptureService.copyImage(modelData.path, res => {
                                                    if (res && !res.error)
                                                        window.showToast(I18n.tr("Copied to clipboard"), "check_circle");
                                                }, false)
                                                onPinRequested: emptyState.pinPath(modelData.path)
                                                onRemoveRequested: HistoryService.deleteItem(modelData.id)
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
                    enabled: !window.hasBlockingModal
                    keys: ["text/uri-list"]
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

            // Lazily load the full editor layer only once an image is open.
            Loader {
                id: editorLoader
                active: CaptureService.hasImage
                asynchronous: false
                anchors.fill: parent
                sourceComponent: Item {
                    readonly property alias canvas: editorCanvas
                    anchors.fill: parent

                    EditorCanvas {
                        id: editorCanvas
                        anchors.fill: parent
                        topInset: Style.spacingL
                        bottomInset: editorToolbar.implicitHeight + Style.spacingL * 2
                        horizontalInset: Style.spacingXL
                        editorState: editorState
                        focusTarget: focusScope
                    }

                    // Floating Material 3 Expressive Toolbar
                    EditorToolbar {
                        id: editorToolbar
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Style.spacingL
                        editorState: editorState
                        frameOpen: window.framePopoverOpen
                        transformOpen: window.transformPopoverOpen
                        scanBusy: window.scanBusy
                        onScanRequested: window.runScanMode()
                        onFrameToggled: window.toggleFramePopover()
                        onWatermarkToggled: window.toggleWatermarkPopover()
                        onTransformToggled: window.toggleTransformPopover()
                    }

                    Connections {
                        target: editorState
                        function onCurrentToolChanged() {
                            if (editorState.currentTool !== "crop")
                                window.transformPopoverOpen = false;
                        }
                    }

                    MouseArea {
                        visible: window.framePopoverOpen || window.watermarkPopoverOpen || window.transformPopoverOpen
                        anchors.fill: parent
                        z: 54
                        hoverEnabled: true
                        onClicked: {
                            window.framePopoverOpen = false;
                            window.watermarkPopoverOpen = false;
                            window.transformPopoverOpen = false;
                        }
                    }

                    Loader {
                        id: transformPopoverLoader
                        active: window.transformPopoverOpen
                        x: Math.max(Style.spacingM, Math.min(parent.width - width - Style.spacingM, editorToolbar.x + editorToolbar.transformBtnCenterX - width / 2))
                        anchors.bottom: editorToolbar.top
                        anchors.bottomMargin: Style.spacingS
                        z: 55
                        sourceComponent: StyledRect {
                            implicitWidth: transformPopoverRow.implicitWidth + Style.spacingL * 2
                            implicitHeight: Style.buttonHeightS + Style.spacingXS * 2
                            radius: Style.fullRadius(implicitWidth, implicitHeight)
                            color: Style.surfaceContainerHigh
                            border.width: ConfigService.pref("showToolbarBorder", true) ? Style.outlineWidth : 0
                            border.color: Style.outlineVariant

                            Row {
                                id: transformPopoverRow
                                anchors.centerIn: parent
                                spacing: Style.spacingXS

                                DIconButton {
                                    anchors.verticalCenter: parent.verticalCenter
                                    buttonSize: Style.buttonHeightS
                                    iconSize: Style.iconSizeMedium
                                    iconName: "rotate_left"
                                    tooltipText: I18n.tr("Rotate Left") + (ConfigService.pref("showShortcutHints", true) ? " (Ctrl+←)" : "")
                                    onClicked: editorState.rotateScreenshot("left")
                                }

                                DIconButton {
                                    anchors.verticalCenter: parent.verticalCenter
                                    buttonSize: Style.buttonHeightS
                                    iconSize: Style.iconSizeMedium
                                    iconName: "rotate_right"
                                    tooltipText: I18n.tr("Rotate Right") + (ConfigService.pref("showShortcutHints", true) ? " (Ctrl+→)" : "")
                                    onClicked: editorState.rotateScreenshot("right")
                                }

                                DIconButton {
                                    anchors.verticalCenter: parent.verticalCenter
                                    buttonSize: Style.buttonHeightS
                                    iconSize: Style.iconSizeMedium
                                    iconName: "flip"
                                    tooltipText: I18n.tr("Flip Horizontal") + (ConfigService.pref("showShortcutHints", true) ? " (Shift+H)" : "")
                                    onClicked: editorState.mirrorScreenshot("horizontal")
                                }

                                DIconButton {
                                    id: flipVPopoverBtn
                                    anchors.verticalCenter: parent.verticalCenter
                                    buttonSize: Style.buttonHeightS
                                    iconSize: Style.iconSizeMedium
                                    iconName: ""
                                    tooltipText: I18n.tr("Flip Vertical") + (ConfigService.pref("showShortcutHints", true) ? " (Shift+V)" : "")
                                    onClicked: editorState.mirrorScreenshot("vertical")

                                    DIcon {
                                        anchors.centerIn: parent
                                        name: "flip"
                                        size: flipVPopoverBtn.iconSize
                                        color: flipVPopoverBtn.enabled ? flipVPopoverBtn.iconColor : Style.onSurface_38
                                        rotation: 90
                                    }
                                }
                            }
                        }
                    }

                    Loader {
                        active: window.framePopoverOpen
                        anchors.right: editorToolbar.right
                        anchors.bottom: editorToolbar.top
                        anchors.bottomMargin: Style.spacingS
                        z: 55
                        sourceComponent: BackgroundPopover {
                            editorState: editorState
                        }
                    }

                    Loader {
                        active: window.watermarkPopoverOpen
                        anchors.right: editorToolbar.right
                        anchors.bottom: editorToolbar.top
                        anchors.bottomMargin: Style.spacingS
                        z: 55
                        sourceComponent: WatermarkPopover {
                            editorState: editorState
                        }
                    }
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
                            { "id": "history", "icon": "history", "label": I18n.tr("History"), "shortcut": "Ctrl+H", "enabled": true, "danger": false },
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

            // Single backdrop scrim for HistoryView, continuously driven by the morph spring.
            Rectangle {
                id: historyScrim
                anchors.fill: parent
                z: 59
                color: Style.backdropColor
                opacity: Style.scrimAlpha * (window.historyMorphActive ? (historyShell.useMorph ? historyShell.t : historyShell.fallbackOpacity) : (window.historyOpen ? 1 : 0))
                visible: opacity > 0.001 || window.historyMorphActive

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: window.historyOpen
                    onClicked: window.historyOpen = false
                }
            }

            // Unified dual-face History surface (DDialog embedded: true) — zero competing entryScale/shadow/scrim.
            Item {
                id: historyShell
                anchors.fill: parent
                z: 60
                visible: window.historyOpen || window.historyKeepAlive || window.historyMorphActive

                // Floor at 0 so closing stops cleanly at src while open keeps the spring bounce (FluidGeometry.interpolate).
                readonly property real p: window.historyMorphActive ? Math.max(0, historyMorphSpring.value) : (window.historyOpen ? 1 : 0)
                readonly property real t: Math.max(0, Math.min(1, p))
                readonly property bool useMorph: window.historyMorphActive && window.historyMorphMode
                readonly property rect liveDst: window.computeHistoryDstRect(width, height)
                readonly property rect dst: window.historyMorphActive ? window.historyMorphDst : liveDst
                readonly property real shellX: useMorph ? (window.historyMorphSrc.x + (dst.x - window.historyMorphSrc.x) * p) : dst.x
                readonly property real shellY: useMorph ? (window.historyMorphSrc.y + (dst.y - window.historyMorphSrc.y) * p) : dst.y
                readonly property real shellW: useMorph ? Math.max(0, window.historyMorphSrc.width + (dst.width - window.historyMorphSrc.width) * p) : dst.width
                readonly property real shellH: useMorph ? Math.max(0, window.historyMorphSrc.height + (dst.height - window.historyMorphSrc.height) * p) : dst.height
                readonly property real fallbackScale: (!useMorph && window.historyMorphActive) ? (Style.popupEnterScale + (1 - Style.popupEnterScale) * t) : 1
                readonly property real fallbackOpacity: (!useMorph && window.historyMorphActive) ? Math.min(1, t * 2.5) : 1

                // Fixed-size shadow scaled on the GPU avoids re-allocating the shadow blur texture every frame.
                ElevationShadow {
                    visible: historyShell.dst.width > 0 && historyShell.dst.height > 0
                    x: historyShell.dst.x
                    y: historyShell.dst.y
                    width: historyShell.dst.width
                    height: historyShell.dst.height
                    opacity: historyShell.useMorph ? historyShell.t : historyShell.fallbackOpacity
                    level: Style.elevationLevel3
                    targetRadius: Style.cornerRadiusXL
                    targetColor: "transparent"
                    borderWidth: 0
                    shadowEnabled: Style.elevationEnabled
                    transform: [
                        Scale {
                            origin.x: historyShell.useMorph ? 0 : historyShell.dst.width / 2
                            origin.y: historyShell.useMorph ? 0 : historyShell.dst.height / 2
                            xScale: historyShell.useMorph ? (historyShell.dst.width > 0 ? historyShell.shellW / historyShell.dst.width : 1) : historyShell.fallbackScale
                            yScale: historyShell.useMorph ? (historyShell.dst.height > 0 ? historyShell.shellH / historyShell.dst.height : 1) : historyShell.fallbackScale
                        },
                        Translate {
                            x: historyShell.shellX - historyShell.dst.x
                            y: historyShell.shellY - historyShell.dst.y
                        }
                    ]
                }

                Rectangle {
                    id: morphSurface
                    x: historyShell.shellX
                    y: historyShell.shellY
                    width: historyShell.shellW
                    height: historyShell.shellH
                    radius: Style.cornerRadiusXL
                    opacity: historyShell.fallbackOpacity
                    color: historyShell.useMorph ? window.lerpColor(Style.surfaceContainerLow, Style.surfaceContainer, historyShell.t) : Style.surfaceContainer
                    // Keep border.width constant and multiply existing outlineMedium alpha (Style.withAlpha replaces alpha).
                    border.width: Style.layerOutlineWidth
                    border.color: Style.withAlpha(Style.outlineMedium, historyShell.useMorph ? Style.outlineMedium.a * Math.max(0, (historyShell.t - 0.12) / 0.88) : Style.outlineMedium.a)
                    clip: true
                    transform: Scale {
                        origin.x: morphSurface.width / 2
                        origin.y: morphSurface.height / 2
                        xScale: historyShell.fallbackScale
                        yScale: historyShell.fallbackScale
                    }

                    // Absorb clicks inside the dialog surface so they don't dismiss via historyScrim.
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                    }

                    // Compact Recent header rendered inside the morph surface so "Recent"/"View all" appear immediately on close.
                    Item {
                        visible: historyShell.useMorph
                        x: Style.spacingL
                        y: Style.spacingL
                        width: Math.max(0, parent.width - Style.spacingL * 2)
                        height: Style.buttonHeightXS
                        opacity: window.historyOpen ? window.historyCompactOpacity(historyShell.t) : (1 - Math.max(0, Math.min(1, (historyShell.t - 0.45) / 0.27)))

                        StyledText {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.tr("Recent")
                            font.pixelSize: Style.fontSizeMedium
                            font.weight: Style.fontWeightMedium
                            color: Style.onSurfaceVariant
                        }

                        StyledText {
                            anchors.right: parent.right
                            anchors.rightMargin: Style.spacingM
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.tr("View all")
                            font.pixelSize: Style.fontSizeMedium
                            font.weight: Style.fontWeightMedium
                            color: Style.primary
                        }
                    }

                    Loader {
                        id: historyLoader
                        x: (parent.width - width) / 2
                        y: 0
                        width: historyShell.dst.width
                        height: historyShell.dst.height
                        // Pre-load while on the empty screen so DGridView & gridHeaderOffset are warm at t=0.
                        active: emptyState.visible || window.historyOpen || window.historyKeepAlive
                        visible: window.historyOpen || window.historyKeepAlive
                        enabled: window.historyOpen
                        focus: window.historyOpen
                        // Async only for idle empty-screen preload; load immediately when explicitly opened inside the editor.
                        asynchronous: !window.historyOpen
                        onStatusChanged: {
                            if (status === Loader.Ready && window.historyOpen && item)
                                item.forceActiveFocus();
                        }
                        opacity: {
                            if (!window.historyMorphActive)
                                return window.historyOpen ? 1 : 0;
                            if (status !== Loader.Ready)
                                return 0;
                            if (!window.historyMorphMode)
                                return 1;
                            return window.historyExpandedOpacity(historyShell.t, window.historyOpen);
                        }
                        sourceComponent: HistoryView {
                            opened: window.historyOpen
                            contentActive: window.historyOpen || window.historyKeepAlive
                            onCloseRequested: window.historyOpen = false
                            onItemOpened: window.dismissHistoryImmediately()
                            onToastRequested: (msg, icon) => window.showToast(msg, icon)
                            onUserScrolled: {
                                if (window.historyMorphActive && window.historyOpen) {
                                    window.historyMorphTiles = [];
                                    historyMorphSpring.snapTo(1);
                                }
                            }
                        }
                    }

                    // Placed above historyLoader so closing instantly replaces stationary dst tiles with moving ghosts.
                    Repeater {
                        model: historyShell.useMorph ? window.historyMorphTiles : []

                        delegate: Item {
                            id: ghostTile
                            required property var modelData

                            readonly property real gp: historyShell.p
                            readonly property real curX: modelData.srcX + (modelData.dstX - modelData.srcX) * gp - historyShell.shellX
                            readonly property real curY: modelData.srcY + (modelData.dstY - modelData.srcY) * gp - historyShell.shellY
                            readonly property real curW: Math.max(0, modelData.srcW + (modelData.dstW - modelData.srcW) * gp)
                            readonly property real curH: Math.max(0, modelData.srcH + (modelData.dstH - modelData.srcH) * gp)

                            width: Math.max(1, modelData.dstW)
                            height: Math.max(1, modelData.dstH)
                            transform: [
                                Scale {
                                    origin.x: 0
                                    origin.y: 0
                                    xScale: ghostTile.curW / Math.max(1, ghostTile.modelData.dstW)
                                    yScale: ghostTile.curH / Math.max(1, ghostTile.modelData.dstH)
                                },
                                Translate {
                                    x: ghostTile.curX
                                    y: ghostTile.curY
                                }
                            ]

                            ClippingRectangle {
                                anchors.fill: parent
                                radius: Style.cornerRadiusL
                                color: Style.surfaceContainerHighest

                                Image {
                                    anchors.fill: parent
                                    source: FilesService.toFileUri(ghostTile.modelData.path)
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true
                                    cache: true
                                    retainWhileLoading: true
                                    sourceSize.width: ghostTile.modelData.decodeW
                                    sourceSize.height: ghostTile.modelData.decodeH
                                }
                            }

                            Rectangle {
                                anchors.fill: parent
                                radius: Style.cornerRadiusL
                                color: "transparent"
                                border.width: Style.outlineWidth
                                border.color: Style.outlineVariant
                            }
                        }
                    }
                }
            }

            Loader {
                id: settingsModalLoader
                anchors.fill: parent
                z: 62
                active: window.settingsOpen || window.settingsKeepAlive
                sourceComponent: SettingsModal {
                    opened: window.settingsOpen
                    onActiveChanged: if (!active && !window.settingsOpen) window.settingsKeepAlive = false
                    onCloseRequested: window.settingsOpen = false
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
                z: 1000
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
                radius: Style.cornerRadiusFull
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
                            visible: window.scanResultKind === "qr" && window.lastScanHasSelection
                            variant: "tonal"
                            iconName: "text_fields"
                            text: I18n.tr("Run OCR instead")
                            enabled: !window.scanBusy
                            onClicked: {
                                window.scanDialogOpen = false;
                                window.executeOcrOnLastScan();
                            }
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
                            model: ShortcutsData.sections(I18n)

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
                    filters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.ppm"]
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
