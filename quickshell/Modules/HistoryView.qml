pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

DDialog {
    id: root

    signal closeRequested
    signal toastRequested(string message, string icon)

    embedded: false
    title: I18n.tr("History")
    maximumWidth: 880
    maximumHeight: root.height > 0 ? Math.min(680, root.height - Style.spacingXL * 2) : 680
    surfaceColor: Style.surfaceContainer
    surfaceRadius: Style.cornerRadiusXL
    onRejected: root.closeRequested()

    property bool _lastOpened: false

    readonly property real effectiveHeight: root.height > 0 ? Math.min(root.maximumHeight, Math.max(0, root.height - root.padding * 2)) : root.maximumHeight
    readonly property real galleryHeight: Math.max(0, root.effectiveHeight - root.bodyTop - root.padding - root.focusPadding * 2)

    Component.onCompleted: {
        if (!_lastOpened) {
            _lastOpened = opened;
            HistoryService.refresh();
        }
    }
    onOpenedChanged: {
        if (opened && !_lastOpened)
            HistoryService.refresh();
        _lastOpened = opened;
    }

    function isPdf(path) {
        return /\.pdf$/i.test(path || "");
    }

    function formatHoverMeta(item) {
        const parts = [];
        if (item && item.width > 0 && item.height > 0)
            parts.push(item.width + "×" + item.height);
        const ms = item ? item.createdAt : 0;
        if (ms && ms > 0)
            parts.push(Qt.formatDateTime(new Date(ms), "MMM d, hh:mm"));
        if (parts.length > 0)
            return parts.join(" · ");
        return (item && item.path ? item.path : "").split("/").pop();
    }

    function pinItem(path) {
        Backend.call("pin.open", { "path": path }, res => {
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
            variant: "text"
            danger: true
            iconName: "delete_sweep"
            text: I18n.tr("Clear All")
            enabled: HistoryService.items.length > 0
            onClicked: HistoryService.clear()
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

        GridView {
            id: historyGrid
            visible: HistoryService.items.length > 0
            anchors.fill: parent
            clip: true
            model: root.active ? HistoryService.items : []

            readonly property int cols: width >= 620 ? 3 : 2
            readonly property real gap: Style.spacingM
            readonly property real cellTileW: Math.max(0, (width - gap * (cols - 1)) / cols)
            readonly property real tileH: Math.round(Math.max(140, cellTileW) * 10 / 16)

            cellWidth: cols > 0 ? width / cols : 0
            cellHeight: tileH + gap
            boundsBehavior: Flickable.StopAtBounds

            delegate: Item {
                id: cell
                required property var modelData
                required property int index

                readonly property bool isPdfFile: root.isPdf(modelData.path)
                readonly property bool hovered: tileHover.containsMouse || actionPill.containsPointer
                readonly property int colIdx: index % historyGrid.cols

                width: historyGrid.cellWidth
                height: historyGrid.cellHeight

                StyledRect {
                    x: Math.max(0, cell.colIdx * (historyGrid.cellWidth - width) / Math.max(1, historyGrid.cols - 1))
                    width: historyGrid.cellTileW
                    height: historyGrid.tileH
                    radius: Style.cornerRadiusL
                    color: Style.surfaceContainerHighest
                    border.width: cell.hovered ? 2 : Style.outlineWidth
                    border.color: cell.hovered ? Style.primary : Style.outlineVariant
                    clip: true

                    Behavior on border.color {
                        enabled: !Style.reduceMotion
                        ColorAnimation { duration: Style.expressiveDurations.expressiveFastEffects }
                    }

                    Image {
                        id: thumbImg
                        anchors.fill: parent
                        visible: !cell.isPdfFile
                        source: (root.active && !cell.isPdfFile) ? FilesService.toFileUri(cell.modelData.path) : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: false
                        sourceSize.width: Math.max(256, Math.round(parent.width * 1.5))
                        sourceSize.height: Math.max(160, Math.round(parent.height * 1.5))
                    }

                    Column {
                        anchors.centerIn: parent
                        width: parent.width - Style.spacingM * 2
                        visible: cell.isPdfFile || thumbImg.status !== Image.Ready
                        spacing: Style.spacingXS

                        DIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            name: cell.isPdfFile ? "picture_as_pdf" : (thumbImg.status === Image.Error ? "broken_image" : "image")
                            size: Style.iconSizeLarge
                            color: Style.onSurfaceVariant
                        }

                        StyledText {
                            visible: cell.isPdfFile
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideMiddle
                            text: (cell.modelData.path || "").split("/").pop()
                            font.pixelSize: Style.fontSizeXSmall
                            color: Style.onSurfaceVariant
                        }
                    }

                    MouseArea {
                        id: tileHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            CaptureService.openFile(cell.modelData.path);
                            root.closeRequested();
                        }
                    }

                    // Quick actions pill (hover only)
                    HistoryActionPill {
                        id: actionPill
                        visible: cell.hovered
                        showImageActions: !cell.isPdfFile
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: Style.spacingXS
                        onCopyClicked: CaptureService.copyImage(cell.modelData.path, res => {
                            if (res && !res.error)
                                root.toastRequested(I18n.tr("Copied to clipboard"), "check_circle");
                        })
                        onPinClicked: root.pinItem(cell.modelData.path)
                        onRemoveClicked: HistoryService.deleteItem(cell.modelData.id)
                    }

                    // Compact info strip (hover only)
                    Rectangle {
                        visible: cell.hovered
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: hoverMeta.implicitHeight + Style.spacingXS * 2
                        color: Style.withAlpha(Style.scrimColor, 0.68)

                        StyledText {
                            id: hoverMeta
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: Style.spacingS
                            anchors.rightMargin: Style.spacingS
                            elide: Text.ElideMiddle
                            text: root.formatHoverMeta(cell.modelData)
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
