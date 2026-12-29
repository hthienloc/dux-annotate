pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets

// Shared hover/focus action pill for recent and history thumbnail tiles.
Rectangle {
    id: root

    property bool showImageActions: true
    readonly property bool containsPointer: pillHover.hovered || copyBtn.hovered || pinBtn.hovered || removeBtn.hovered
    readonly property bool hasFocus: copyBtn.visualFocus || pinBtn.visualFocus || removeBtn.visualFocus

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
        spacing: Style.spacingXXS

        DActionButton {
            id: copyBtn
            visible: root.showImageActions
            buttonSize: Style.buttonHeightXS - Style.spacingXS
            iconSize: Style.iconSizeSmall
            iconName: "content_copy"
            iconColor: Style.contrastLight
            stateColor: Style.contrastLight
            tooltipText: I18n.tr("Copy Image")
            onClicked: root.copyClicked()
        }

        DActionButton {
            id: pinBtn
            visible: root.showImageActions
            buttonSize: Style.buttonHeightXS - Style.spacingXS
            iconSize: Style.iconSizeSmall
            iconName: "push_pin"
            iconColor: Style.contrastLight
            stateColor: Style.contrastLight
            tooltipText: I18n.tr("Pin Floating Window")
            onClicked: root.pinClicked()
        }

        DActionButton {
            id: removeBtn
            buttonSize: Style.buttonHeightXS - Style.spacingXS
            iconSize: Style.iconSizeSmall
            iconName: "close"
            iconColor: (removeBtn.hovered || removeBtn.visualFocus) ? Style.onErrorContainer : Style.contrastLight
            backgroundColor: (removeBtn.hovered || removeBtn.visualFocus) ? Style.errorContainer : "transparent"
            stateColor: Style.error
            tooltipText: I18n.tr("Remove")
            onClicked: root.removeClicked()
        }
    }
}
