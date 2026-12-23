pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

SettingsRow {
    id: root

    property bool checked: false
    property bool toggling: false

    signal toggled(bool checked)

    clickable: true
    Accessible.role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: checked
    Accessible.onToggleAction: root.clicked(true)
    onClicked: {
        if (!enabled || planned || toggling)
            return;
        toggled(!checked);
    }

    DToggle {
        anchors.verticalCenter: parent.verticalCenter
        hideText: true
        text: root.title
        description: root.description
        activeFocusOnTab: false
        Accessible.ignored: true
        checked: root.checked
        enabled: root.enabled && !root.planned
        toggling: root.toggling
        checkedIcon: ThemeService.toggleCheckedIcon
        uncheckedIcon: ThemeService.toggleUncheckedIcon
        onToggled: value => root.toggled(value)
    }
}
