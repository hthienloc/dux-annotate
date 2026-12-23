pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.DCommon.Common
import qs.DCommon.Widgets

SettingsRow {
    id: root

    property string text: ""
    property string noteIconName: "info"
    property color tint: Style.primary
    property color tintBackground: Style.withAlpha(Style.primary, 0.08)

    title: ""
    description: ""
    paddingV: Style.spacingS

    body: Rectangle {
        width: parent.width
        implicitHeight: noteRow.implicitHeight + Style.spacingM * 2
        radius: Style.cornerRadiusM
        color: root.tintBackground

        RowLayout {
            id: noteRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Style.spacingM
            anchors.rightMargin: Style.spacingM
            spacing: Style.spacingS

            DIcon {
                Layout.alignment: Qt.AlignVCenter
                name: root.noteIconName
                size: Style.iconSizeSmall
                color: root.tint
            }

            StyledText {
                Layout.fillWidth: true
                text: root.text
                font.pixelSize: Style.fontSizeSmall
                color: Style.onSurface
                wrapMode: Text.WordWrap
            }
        }
    }
}
