pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

DDialog {
    id: root

    signal closeRequested

    embedded: false
    title: I18n.tr("History")
    supportingText: I18n.tr("Recently saved and opened images")
    maximumWidth: 540
    maximumHeight: 520
    surfaceColor: Style.surfaceContainerHigh
    surfaceRadius: Style.cornerRadiusXL
    onRejected: root.closeRequested()

    property bool _lastOpened: false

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

    function formatTimestamp(ms) {
        if (!ms || ms <= 0)
            return "";
        return Qt.formatDateTime(new Date(ms), "MMM d, hh:mm");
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
        height: 360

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

        DListView {
            visible: HistoryService.items.length > 0
            anchors.fill: parent
            clip: true
            spacing: Style.groupedListGap
            model: HistoryService.items

            delegate: DListItem {
                id: itemCard
                required property var modelData
                required property int index

                width: ListView.view ? ListView.view.width : 0
                implicitHeight: Style.listItemTwoLineHeight + Style.spacingXS
                firstInGroup: index === 0
                lastInGroup: ListView.view ? index === ListView.view.count - 1 : false
                onClicked: {
                    CaptureService.openFile(itemCard.modelData.path);
                    root.closeRequested();
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Style.spacingM
                    anchors.rightMargin: Style.spacingS
                    spacing: Style.spacingM

                    StyledRect {
                        Layout.alignment: Qt.AlignVCenter
                        width: 44
                        height: 44
                        radius: Style.cornerRadiusM
                        color: Style.surfaceContainerHighest
                        clip: true
                        border.width: Style.outlineWidth
                        border.color: Style.outlineMedium

                        Image {
                            id: thumbImg
                            anchors.fill: parent
                            source: FilesService.toFileUri(itemCard.modelData.path)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            sourceSize.width: 96
                            sourceSize.height: 96
                        }

                        DIcon {
                            anchors.centerIn: parent
                            visible: thumbImg.status !== Image.Ready
                            name: "image"
                            size: Style.iconSizeSmall
                            color: Style.onSurfaceVariant
                        }
                    }

                    Column {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: Style.spacingXXS

                        StyledText {
                            width: parent.width
                            elide: Text.ElideMiddle
                            text: (itemCard.modelData.path || "").split("/").pop()
                            font.pixelSize: Style.fontSizeMedium
                            font.weight: Style.fontWeightMedium
                            color: itemCard.contentColor
                        }

                        StyledText {
                            width: parent.width
                            elide: Text.ElideRight
                            text: {
                                const parts = [];
                                if (itemCard.modelData.width > 0)
                                    parts.push(itemCard.modelData.width + "×" + itemCard.modelData.height);
                                const ts = root.formatTimestamp(itemCard.modelData.createdAt);
                                if (ts)
                                    parts.push(ts);
                                return parts.join(" · ");
                            }
                            font.pixelSize: Style.fontSizeSmall
                            font.features: ({ "tnum": 1 })
                            color: itemCard.supportingContentColor
                        }
                    }

                    Row {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: Style.spacingXXS

                        DIconButton {
                            buttonSize: Style.buttonHeightXS
                            iconSize: Style.iconSizeSmall
                            width: Style.buttonHeightXS
                            iconName: "content_copy"
                            tooltipText: I18n.tr("Copy Image")
                            onClicked: CaptureService.copyImage(itemCard.modelData.path, null)
                        }

                        DIconButton {
                            buttonSize: Style.buttonHeightXS
                            iconSize: Style.iconSizeSmall
                            width: Style.buttonHeightXS
                            iconName: "edit"
                            tooltipText: I18n.tr("Open in Editor")
                            onClicked: {
                                CaptureService.openFile(itemCard.modelData.path);
                                root.closeRequested();
                            }
                        }

                        DIconButton {
                            buttonSize: Style.buttonHeightXS
                            iconSize: Style.iconSizeSmall
                            width: Style.buttonHeightXS
                            iconName: "delete"
                            tooltipText: I18n.tr("Remove")
                            onClicked: HistoryService.deleteItem(itemCard.modelData.id)
                        }
                    }
                }
            }
        }
    }
}
