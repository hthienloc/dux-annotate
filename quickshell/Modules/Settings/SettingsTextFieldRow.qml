pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets

SettingsRow {
    id: root

    property string labelText: ""
    property string supportingText: ""
    property alias placeholderText: field.placeholderText
    property alias text: field.text

    signal editingFinished(string value)
    signal accepted(string value)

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
            rightAccessoryWidth: resetBtn.visible ? resetBtn.width + Style.spacingXS : 0
            enabled: root.enabled && !root.planned
            Accessible.name: root.labelText || root.placeholderText
            Accessible.description: root.supportingText
            onEditingFinished: root.editingFinished(text)
            onAccepted: root.accepted(text)
        }

        // Matches dux-shell SettingsTextFieldRow: reset button sits inside DTextField's right accessory area.
        DIconButton {
            id: resetBtn
            visible: root.modified
            anchors.right: field.right
            anchors.rightMargin: Style.spacingXS
            y: field.containerTop + (field.containerHeight - height) / 2
            buttonSize: field.accessorySize
            iconName: root.resetIconName
            iconSize: Style.iconSizeSmall
            iconColor: root.supportingContentColor
            tooltipText: root.resetText
            enabled: root.enabled && !root.planned
            Accessible.name: root.resetText
            onClicked: root.resetRequested()
        }
    }
}
