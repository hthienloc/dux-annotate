pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets

SettingsRow {
    id: root

    property alias model: buttonGroup.model
    property alias currentIndex: buttonGroup.currentIndex
    property alias size: buttonGroup.size
    property alias checkEnabled: buttonGroup.checkEnabled
    property var values: []
    property var value: undefined
    property var fallbackValue: undefined

    readonly property bool compact: width - buttonGroup.naturalWidth - paddingH * 2 - Style.spacingL < 200

    signal selectionChanged(int index, bool selected)
    signal valueSelected(var value)

    function indexOfValue(val) {
        const idx = values.indexOf(val);
        return idx >= 0 ? idx : Math.max(0, values.indexOf(fallbackValue));
    }

    Item {
        id: trailingHost
        width: root.compact ? 0 : buttonGroup.width
        height: root.compact ? 0 : buttonGroup.height
        visible: !root.compact
        anchors.verticalCenter: parent.verticalCenter
    }

    body: Item {
        id: bodyHost
        width: parent.width
        height: root.compact ? buttonGroup.height : 0
        visible: root.compact
    }

    DButtonGroup {
        id: buttonGroup
        parent: root.compact ? bodyHost : trailingHost
        x: root.compact ? parent.width - width : 0
        size: "small"
        selectionMode: "single"
        enabled: root.enabled && !root.planned
        currentIndex: root.values.length > 0 ? root.indexOfValue(root.value) : 0
        onSelectionChanged: (index, selected) => {
            root.selectionChanged(index, selected);
            if (selected && index < root.values.length)
                root.valueSelected(root.values[index]);
        }
    }
}
