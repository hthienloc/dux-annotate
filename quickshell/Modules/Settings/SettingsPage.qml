pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets

DFlickable {
    id: root

    property string title: ""
    property string subtitle: ""
    property string searchQuery: ""
    property bool showHeader: true
    default property alias contentData: innerColumn.data

    readonly property real pagePaddingV: Style.spacingL

    contentWidth: width
    contentHeight: wrapper.implicitHeight + pagePaddingV * 2
    clip: true

    Item {
        id: wrapper
        width: Math.min(root.width - Style.spacingXL * 2, 920)
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.pagePaddingV
        implicitHeight: pageHeader.implicitHeight + (pageHeader.visible ? Style.spacingL : 0) + innerColumn.implicitHeight

        Column {
            id: pageHeader
            visible: root.showHeader && (root.title !== "" || root.subtitle !== "")
            width: Math.max(0, parent.width - Style.windowButtonSize - Style.spacingM)
            spacing: Style.spacingXXS

            StyledText {
                width: parent.width
                visible: root.title !== ""
                text: root.title
                font.pixelSize: Style.fontSizeXLarge
                font.weight: Style.fontWeightMedium
                color: Style.onSurface
                elide: Text.ElideRight
            }

            StyledText {
                width: parent.width
                visible: root.subtitle !== ""
                text: root.subtitle
                font.pixelSize: Style.fontSizeSmall
                color: Style.onSurfaceVariant
                wrapMode: Text.WordWrap
            }
        }

        Column {
            id: innerColumn
            y: pageHeader.visible ? pageHeader.implicitHeight + Style.spacingL : 0
            width: parent.width
            spacing: Style.groupedListGap
        }
    }
}
