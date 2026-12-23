pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets

SettingsRow {
    id: root

    property string currentValue: ""
    property real dropdownWidth: 180
    property alias options: dropdown.options
    property alias optionValues: dropdown.optionValues

    signal valueChanged(string value)

    onCurrentValueChanged: dropdown.currentValue = currentValue

    DDropdown {
        id: dropdown
        width: Math.min(root.dropdownWidth, Math.max(120, root.width - root.paddingH * 2))
        enabled: root.enabled && !root.planned
        Accessible.name: root.title
        Accessible.description: root.description
        Component.onCompleted: currentValue = root.currentValue
        onValueChanged: value => root.valueChanged(value)
    }
}
