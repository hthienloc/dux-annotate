pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets

// Shared hover-action pill for recent/history thumbnail tiles using standard DActionButton feedback.
Rectangle {
    id: root

    property bool showImageActions: true
    readonly property bool containsPointer: pillHover.hovered || copyBtn.hovered || pinBtn.hovered || removeBtn.hovered

    signal copyClicked
    signal pinClicked
    signal removeClicked

    radius: Style.cornerRadiusFull
    implicitWidth: actionRow.implicitWidth + Style.spacingXXS * 2
    implicitHeight: actionRow.implicitHeight + Style.spacingXXS * 2
    width: implicitWidth
    height: implicitHeight
    color: Style.withAlpha(Style.scrimColor, 0.72)

    HoverHandler {
        id: pillHover
    }

    Row {
        id: actionRow
        anchors.centerIn: parent
        spacing: 2

        DActionButton {
            id: copyBtn
            visible: root.showImageActions
            buttonSize: 26
            width: 26
            iconSize: 15
            iconName: "content_copy"
            iconColor: "#FFFFFF"
            stateColor: "#FFFFFF"
            tooltipText: I18n.tr("Copy Image")
            onClicked: root.copyClicked()
        }

        DActionButton {
            id: pinBtn
            visible: root.showImageActions
            buttonSize: 26
            width: 26
            iconSize: 15
            iconName: "push_pin"
            iconColor: "#FFFFFF"
            stateColor: "#FFFFFF"
            tooltipText: I18n.tr("Pin Floating Window")
            onClicked: root.pinClicked()
        }

        DActionButton {
            id: removeBtn
            buttonSize: 26
            width: 26
            iconSize: 15
            iconName: "close"
            iconColor: removeBtn.hovered ? Style.error : "#FFFFFF"
            backgroundColor: removeBtn.hovered ? Style.withAlpha(Style.errorContainer, 0.72) : "transparent"
            stateColor: Style.error
            tooltipText: I18n.tr("Remove")
            onClicked: root.removeClicked()
        }
    }
}
