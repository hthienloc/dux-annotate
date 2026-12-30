pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets

SettingsRow {
    id: root

    property string labelText: ""
    property string supportingText: ""
    property string actionIconName: ""
    property string actionTooltip: ""
    property alias placeholderText: field.placeholderText
    property alias alwaysFloatLabel: field.alwaysFloatLabel
    property alias text: field.text

    signal editingFinished(string value)
    signal accepted(string value)
    signal actionClicked()

    title: ""
    description: ""
    resetInHeader: false
    searchText: labelText + " " + supportingText + " " + keywords

    body: Item {
        width: parent.width
        implicitHeight: field.implicitHeight

        DTextField {
            id: field
            width: parent.width
            outlined: true
            labelText: root.labelText
            supportingText: root.supportingText
            rightAccessoryWidth: accessoryRow.visible ? accessoryRow.implicitWidth + Style.spacingXS : 0
            enabled: root.enabled && !root.planned
            Accessible.name: root.labelText || root.placeholderText
            Accessible.description: root.supportingText
            onEditingFinished: root.editingFinished(text)
            onAccepted: root.accepted(text)
        }

        // Action and reset buttons sit inside DTextField's right accessory area.
        Row {
            id: accessoryRow
            visible: root.modified || root.actionIconName !== ""
            anchors.right: field.right
            anchors.rightMargin: Style.spacingXS
            y: field.containerTop + (field.containerHeight - height) / 2
            spacing: Style.spacingXXS

            DActionButton {
                id: resetBtn
                visible: root.modified
                focusPolicy: Qt.TabFocus
                buttonSize: field.accessorySize
                iconName: root.resetIconName
                iconSize: Style.iconSizeSmall
                iconColor: root.supportingContentColor
                tooltipText: root.resetText
                enabled: root.enabled && !root.planned
                Accessible.name: root.resetText
                onClicked: root.resetRequested()
            }

            DActionButton {
                id: actionBtn
                visible: root.actionIconName !== ""
                focusPolicy: Qt.TabFocus
                buttonSize: field.accessorySize
                iconName: root.actionIconName
                iconSize: Style.iconSizeSmall
                iconColor: root.supportingContentColor
                tooltipText: root.actionTooltip
                enabled: root.enabled && !root.planned
                Accessible.name: root.actionTooltip || root.labelText
                onClicked: root.actionClicked()
            }
        }
    }
}
