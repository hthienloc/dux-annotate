pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets

DFlickable {
    id: root

    property string title: ""
    property string subtitle: ""
    property string searchQuery: ""
    default property alias contentData: innerColumn.data

    readonly property real pagePaddingV: Style.spacingXL + Style.spacingS

    contentWidth: width
    contentHeight: wrapper.implicitHeight + pagePaddingV * 2
    clip: true

    Item {
        id: wrapper
        width: Math.min(root.width - Style.spacingXL * 2, 920)
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.pagePaddingV
        implicitHeight: innerColumn.implicitHeight

        Column {
            id: innerColumn
            width: parent.width
            spacing: Style.groupedListGap
        }
    }
}
