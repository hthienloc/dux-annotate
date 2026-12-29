pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services
import "../Editor/core/Constants.js" as Constants
import "../Editor/core/Helpers.js" as Helpers

Item {
    id: root

    property var presets: []
    property int activeIndex: 0
    property real menuOpacity: 1

    readonly property real outerRadius: 110
    readonly property real innerRadius: 40
    readonly property real midRadius: (innerRadius + outerRadius) / 2
    readonly property real itemRadius: 22
    readonly property real centerRadius: 34
    readonly property var activePreset: presets[activeIndex] ?? null

    function resolveColor(raw) {
        if (!raw || raw === "primary")
            return Style.primary;
        return raw;
    }

    function toolIcon(toolId) {
        if (!toolId || toolId === "none")
            return "block";
        const meta = Constants.ToolMetadata[toolId];
        return meta ? meta.icon : "help";
    }

    implicitWidth: 240
    implicitHeight: 240
    width: implicitWidth
    height: implicitHeight
    opacity: menuOpacity

    onActiveIndexChanged: sectors.requestPaint()
    onPresetsChanged: sectors.requestPaint()

    Connections {
        target: ThemeService
        function onPrimaryChanged() { sectors.requestPaint(); }
        function onIsLightModeChanged() { sectors.requestPaint(); }
    }

    Canvas {
        id: sectors
        anchors.fill: parent
        antialiasing: true

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            const centerX = width / 2;
            const centerY = height / 2;
            const numSectors = Constants.defaultRadialTools.length;
            const sectorAngle = 2 * Math.PI / numSectors;

            for (let i = 0; i < numSectors; i++) {
                const startAngle = i * sectorAngle - Math.PI / 2 - sectorAngle / 2;
                const endAngle = startAngle + sectorAngle;
                const isActive = root.activeIndex === i;

                ctx.beginPath();
                ctx.arc(centerX, centerY, root.outerRadius, startAngle, endAngle);
                ctx.arc(centerX, centerY, root.innerRadius, endAngle, startAngle, true);
                ctx.closePath();
                ctx.fillStyle = isActive ? Style.primary : Style.withAlpha(Style.surfaceContainerHigh, 0.9);
                ctx.fill();
                ctx.strokeStyle = isActive ? Style.primary : Style.withAlpha(Style.outline, 0.18);
                ctx.lineWidth = isActive ? 2 : 1;
                ctx.stroke();
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: "transparent"
        border.color: Style.withAlpha(Style.outline, 0.25)
        border.width: 1.5
    }

    Repeater {
        model: root.presets

        delegate: Item {
            id: slot
            required property var modelData
            required property int index
            readonly property real rad: ((index * 360 / Constants.defaultRadialTools.length) - 90) * Math.PI / 180
            readonly property bool active: root.activeIndex === index

            width: root.itemRadius * 2
            height: width
            x: root.width / 2 + root.midRadius * Math.cos(rad) - root.itemRadius
            y: root.height / 2 + root.midRadius * Math.sin(rad) - root.itemRadius

            DIcon {
                anchors.centerIn: parent
                name: root.toolIcon(slot.modelData.tool)
                size: Style.iconSizeMedium
                color: {
                    if (slot.active)
                        return Style.onPrimary;
                    if (slot.modelData.tool === "none")
                        return Style.withAlpha(Style.onSurfaceVariant, 0.35);
                    return root.resolveColor(slot.modelData.color);
                }
            }
        }
    }

    Rectangle {
        width: root.centerRadius * 2
        height: width
        radius: root.centerRadius
        anchors.centerIn: parent
        color: Style.surfaceContainerHighest
        border.color: Style.withAlpha(Style.outline, 0.35)
        border.width: 1

        Column {
            anchors.centerIn: parent
            spacing: 1

            DIcon {
                readonly property bool hasTool: root.activePreset && root.activePreset.tool !== "none"
                name: hasTool ? root.toolIcon(root.activePreset.tool) : "block"
                size: Style.iconSizeMedium
                color: hasTool ? root.resolveColor(root.activePreset.color) : Style.onSurfaceVariant
                anchors.horizontalCenter: parent.horizontalCenter
            }

            StyledText {
                text: I18n.tr("Preset %1").arg(root.activeIndex + 1)
                font.pixelSize: Style.fontSizeXSmall
                font.weight: Font.Bold
                color: Style.onSurfaceVariant
                anchors.horizontalCenter: parent.horizontalCenter
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        function select(mouse) {
            const idx = Helpers.sectorIndexAt(mouse.x - width / 2, mouse.y - height / 2, Constants.defaultRadialTools.length, root.innerRadius, root.outerRadius);
            if (idx >= 0)
                root.activeIndex = idx;
        }

        onPositionChanged: mouse => select(mouse)
        onClicked: mouse => select(mouse)
    }
}
