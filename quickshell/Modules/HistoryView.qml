pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

DDialog {
    id: root

    signal closeRequested

    embedded: false
    title: I18n.tr("History")
    maximumWidth: 880
    maximumHeight: Math.max(420, Math.min(680, root.height > 0 ? root.height - Style.spacingXL * 2 : 680))
    surfaceColor: Style.surfaceContainer
    surfaceRadius: Style.cornerRadiusXL
    onRejected: root.closeRequested()

    property bool _lastOpened: false

    readonly property real galleryHeight: Math.max(260, root.maximumHeight - root.bodyTop - root.padding - root.focusPadding * 2)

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
            if (res?.error)
                console.warn("pin.open failed:", res.error);
            else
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
            readonly property real tileW: Math.max(140, Math.floor((width - gap * (cols - 1)) / cols))
            readonly property real tileH: Math.round(tileW * 10 / 16)

            cellWidth: width / cols
            cellHeight: tileH + gap
            boundsBehavior: Flickable.StopAtBounds

            delegate: Item {
                id: cell
                required property var modelData
                required property int index

                readonly property bool isPdfFile: root.isPdf(modelData.path)
                readonly property bool hovered: tileHover.containsMouse || copyHover.containsMouse || pinHover.containsMouse || delHover.containsMouse
                readonly property int colIdx: index % historyGrid.cols

                width: historyGrid.cellWidth
                height: historyGrid.cellHeight

                StyledRect {
                    x: cell.colIdx * (historyGrid.cellWidth - width) / Math.max(1, historyGrid.cols - 1)
                    width: historyGrid.width / historyGrid.cols - historyGrid.gap * (historyGrid.cols - 1) / historyGrid.cols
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
                    Rectangle {
                        visible: cell.hovered
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.margins: Style.spacingXS
                        radius: Style.cornerRadiusFull
                        width: actionRow.implicitWidth + Style.spacingXS * 2
                        height: actionRow.implicitHeight + Style.spacingXXS * 2
                        color: Style.withAlpha(Style.scrimColor, 0.72)

                        Row {
                            id: actionRow
                            anchors.centerIn: parent
                            spacing: 2

                            Item {
                                visible: !cell.isPdfFile
                                width: 24
                                height: 24
                                DIcon {
                                    anchors.centerIn: parent
                                    name: "content_copy"
                                    size: 14
                                    color: "#FFFFFF"
                                }
                                MouseArea {
                                    id: copyHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: CaptureService.copyImage(cell.modelData.path, null)
                                }
                            }

                            Item {
                                visible: !cell.isPdfFile
                                width: 24
                                height: 24
                                DIcon {
                                    anchors.centerIn: parent
                                    name: "push_pin"
                                    size: 14
                                    color: "#FFFFFF"
                                }
                                MouseArea {
                                    id: pinHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.pinItem(cell.modelData.path)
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
                                    id: delHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: HistoryService.deleteItem(cell.modelData.id)
                                }
                            }
                        }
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
