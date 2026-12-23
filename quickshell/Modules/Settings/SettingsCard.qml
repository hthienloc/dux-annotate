pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.Services

Column {
    id: root

    LayoutMirroring.enabled: I18n.isRtl
    LayoutMirroring.childrenInherit: true

    property string title: ""
    property bool leadsPage: false
    default property alias content: groupColumn.data

    readonly property bool continuousGroups: ThemeService.classicStyle
    readonly property real groupGap: continuousGroups ? 0 : Style.groupedListGap

    width: parent ? parent.width : 0
    spacing: 0

    function updateGroupEdges() {
        const rows = [];
        for (let i = 0; i < groupColumn.children.length; i++) {
            const c = groupColumn.children[i];
            if (c.isSettingsRow === true && c.visible)
                rows.push(c);
        }
        for (let i = 0; i < rows.length; i++) {
            rows[i].firstInGroup = (i === 0);
            rows[i].lastInGroup = (i === rows.length - 1);
            rows[i].dividerBefore = continuousGroups && i > 0;
        }
    }

    onContinuousGroupsChanged: updateGroupEdges()
    Component.onCompleted: Qt.callLater(updateGroupEdges)

    SettingsSectionLabel {
        visible: root.title !== ""
        text: root.title
        topGap: root.leadsPage ? 0 : Style.spacingL
    }

    Rectangle {
        width: parent.width
        implicitHeight: groupColumn.implicitHeight
        color: "transparent"
        border.width: root.continuousGroups ? Style.layerOutlineWidth : 0
        border.color: Style.outlineMedium
        radius: Style.groupedListOuterRadius

        Column {
            id: groupColumn
            width: parent.width
            spacing: root.groupGap
            // Called by SettingsRow when its visibility toggles dynamically.
            function updateEdges() {
                Qt.callLater(root.updateGroupEdges);
            }
            onChildrenChanged: updateEdges()
        }
    }
}
