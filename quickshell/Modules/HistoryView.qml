pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services
import "HistoryGridMath.js" as HistoryGridMath

DDialog {
    id: root

    signal closeRequested
    signal toastRequested(string message, string icon)
    signal userScrolled

    embedded: true
    title: I18n.tr("History")
    surfaceColor: Style.surfaceContainer
    surfaceRadius: Style.cornerRadiusXL
    onRejected: root.closeRequested()

    property bool _lastOpened: false
    property bool _confirmClear: false
    property bool contentActive: true

    readonly property real galleryHeight: Math.max(0, root.height - root.bodyTop - root.padding - root.focusPadding * 2)
    readonly property real gridContentY: historyGrid.contentY
    readonly property real gridHeaderOffset: root.bodyTop

    function resetScroll() {
        historyGrid.contentY = 0;
    }

    Component.onCompleted: {
        if (!_lastOpened) {
            _lastOpened = opened;
            HistoryService.refresh();
        }
    }
    onOpenedChanged: {
        if (opened && !_lastOpened)
            HistoryService.refresh();
        if (!opened) {
            _confirmClear = false;
            clearResetTimer.stop();
        }
        _lastOpened = opened;
    }

    Timer {
        id: clearResetTimer
        interval: 3000
        onTriggered: root._confirmClear = false
    }

    function pinItem(path) {
        Backend.call("pin.open", { "path": path }, res => {
            if (!root)
                return;
            if (res?.error) {
                root.toastRequested(res.error, "error");
                return;
            }
            root.closeRequested();
        });
    }

    headerActions: [
        DButton {
            buttonHeight: Style.buttonHeightXS
            variant: root._confirmClear ? "tonal" : "text"
            danger: true
            iconName: root._confirmClear ? "warning" : "delete_sweep"
            text: root._confirmClear ? I18n.tr("Confirm Clear") : I18n.tr("Clear All")
            enabled: HistoryService.items.length > 0
            onClicked: {
                if (!root._confirmClear) {
                    root._confirmClear = true;
                    clearResetTimer.restart();
                    return;
                }
                clearResetTimer.stop();
                root._confirmClear = false;
                HistoryService.clear();
            }
        }
    ]

    Item {
        width: parent.width
        height: root.galleryHeight

        Column {
            visible: HistoryService.items.length === 0
            anchors.centerIn: parent
            spacing: Style.spacingM

            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 64
                height: 64

                DMaterialShape {
                    anchors.fill: parent
                    shape: "cookie8"
                    color: Style.primaryContainer
                    respectThemeShape: false
                }

                DIcon {
                    anchors.centerIn: parent
                    name: "history"
                    size: Style.iconSizeLarge
                    color: Style.onPrimaryContainer
                }
            }

            Column {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Style.spacingXXS

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: I18n.tr("No images in history yet")
                    font.pixelSize: Style.fontSizeMedium
                    font.weight: Style.fontWeightMedium
                    color: Style.onSurface
                }

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: I18n.tr("Saved and opened images will appear here.")
                    font.pixelSize: Style.fontSizeSmall
                    color: Style.onSurfaceVariant
                }
            }
        }

        DGridView {
            id: historyGrid
            visible: HistoryService.items.length > 0
            anchors.fill: parent
            clip: true
            currentIndex: -1
            reuseItems: true
            model: root.contentActive ? HistoryService.items : []
            onContentYChanged: {
                if (root.opened && contentY > 1)
                    root.userScrolled();
            }

            readonly property var gridMetrics: HistoryGridMath.metrics(width, Style.spacingM)
            readonly property int cols: gridMetrics.cols
            readonly property real gap: gridMetrics.gap
            readonly property real cellTileW: gridMetrics.cellTileW
            readonly property real tileH: gridMetrics.tileH

            cellWidth: gridMetrics.cellW
            cellHeight: tileH + gap

            delegate: Item {
                id: cell
                required property var modelData
                required property int index

                readonly property int colIdx: index % historyGrid.cols

                width: historyGrid.cellWidth
                height: historyGrid.cellHeight

                HistoryThumbTile {
                    x: HistoryGridMath.tileInnerX(historyGrid.gridMetrics, cell.colIdx)
                    width: historyGrid.cellTileW
                    height: historyGrid.tileH
                    item: cell.modelData
                    sourceActive: root.contentActive
                    onOpenRequested: {
                        CaptureService.openFile(cell.modelData.path);
                        root.closeRequested();
                    }
                    onCopyRequested: CaptureService.copyImage(cell.modelData.path, res => {
                        if (root && res && !res.error)
                            root.toastRequested(I18n.tr("Copied to clipboard"), "check_circle");
                    })
                    onPinRequested: root.pinItem(cell.modelData.path)
                    onRemoveRequested: HistoryService.deleteItem(cell.modelData.id)
                }
            }
        }
    }
}
