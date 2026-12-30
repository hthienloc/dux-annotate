pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services
import "core/Constants.js" as Constants
import "core/Helpers.js" as Helpers

Item {
    id: root

    z: 1000
    width: outerRadius * 2
    height: width
    visible: opacity > 0
    opacity: visibleState ? menuOpacity : 0
    scale: visibleState ? 1.0 : 0.84

    Behavior on opacity {
        enabled: !Style.reduceMotion
        DAnim {
            duration: Style.expressiveDurations.expressiveEffects
            easing.bezierCurve: Style.expressiveCurves.expressiveEffects
        }
    }

    Behavior on scale {
        enabled: !Style.reduceMotion
        DAnim {
            duration: Style.expressiveDurations.expressiveFastSpatial
            easing.bezierCurve: Style.expressiveCurves.expressiveFastSpatial
        }
    }

    property var editorState: null
    property var presets: defaultPresets
    property int selectedIndex: -1
    property bool visibleState: false
    property bool hasDragged: false

    // Hover trigger configuration
    property bool hoverTrigger: ConfigService.pref("radialHoverTrigger", true)
    property int hoverDelay: ConfigService.pref("radialHoverDelay", 220)
    property real menuOpacity: ConfigService.pref("radialOpacity", 100) / 100.0

    // Material 3 Expressive radial geometry
    readonly property real outerRadius: 136
    readonly property real innerRadius: 52
    readonly property real centerRadius: 44
    readonly property real midRadius: (innerRadius + outerRadius) / 2
    readonly property real itemRadius: 28

    readonly property var defaultPresets: {
        const saved = ConfigService.pref("radialPresets", null);
        const tools = Constants.defaultRadialTools || [];
        const colors = Constants.defaultRadialColors || [];
        const list = [];
        for (let i = 0; i < Constants.defaultRadialTools.length; i++) {
            const p = (Array.isArray(saved) && saved[i]) ? saved[i] : null;
            const rawColor = (p && p.color) ? p.color : (colors[i] || "primary");
            list.push({
                "tool": (p && p.tool) ? p.tool : (tools[i] || "pen"),
                "color": rawColor === "primary" ? Style.primary.toString() : rawColor,
                "thickness": (p && p.thickness !== undefined) ? p.thickness : undefined
            });
        }
        return list;
    }

    signal presetSelected(var preset)
    signal centerClicked

    function toolIcon(toolId) {
        const meta = Constants.ToolMetadata[toolId];
        return meta ? meta.icon : "help";
    }

    function toolLabel(toolId) {
        const meta = Constants.ToolMetadata[toolId];
        return meta ? I18n.tr(meta.shortLabel || meta.label) : "";
    }

    function applyPreset(preset) {
        if (!preset || preset.tool === "none")
            return;
        if (editorState) {
            if (preset.tool)
                editorState.selectTool(preset.tool);
            if (preset.color)
                editorState.currentColor = preset.color;
            if (preset.thickness !== undefined && typeof editorState.updateActiveIntensity === "function")
                editorState.updateActiveIntensity(Number(preset.thickness));
        }
        presetSelected(preset);
    }

    function applyCenter() {
        if (editorState)
            editorState.selectTool("select");
        centerClicked();
    }

    function open(x, y) {
        const pw = parent ? parent.width : 0;
        const ph = parent ? parent.height : 0;
        let nx = x - root.width / 2;
        let ny = y - root.height / 2;
        if (pw > root.width)
            nx = Math.max(Style.spacingS, Math.min(pw - root.width - Style.spacingS, nx));
        if (ph > root.height)
            ny = Math.max(Style.spacingS, Math.min(ph - root.height - Style.spacingS, ny));
        root.x = nx;
        root.y = ny;
        root.selectedIndex = -1;
        root.hasDragged = false;
        root.visibleState = true;
    }

    function close() {
        root.visibleState = false;
    }

    function updateHoverPosition(parentX, parentY) {
        if (!root.visibleState)
            return;
        const localX = parentX - root.x;
        const localY = parentY - root.y;
        const dx = localX - root.width / 2;
        const dy = localY - root.height / 2;
        if (dx * dx + dy * dy >= 144)
            root.hasDragged = true;
        if (dx * dx + dy * dy < root.innerRadius * root.innerRadius)
            root.selectedIndex = -2;
        else
            root.selectedIndex = Helpers.sectorIndexAt(dx, dy, (root.presets ? root.presets.length : 0) || Constants.defaultRadialTools.length, root.innerRadius);
    }

    function confirmAndClose(apply) {
        if (!root.visibleState)
            return;
        if (apply === false) {
            root.close();
            return;
        }
        if (!root.hasDragged) {
            // Single right-click tap: keep menu open on screen
            return;
        }
        if (root.selectedIndex === -2) {
            root.applyCenter();
        } else if (root.selectedIndex >= 0 && root.presets && root.selectedIndex < root.presets.length) {
            root.applyPreset(root.presets[root.selectedIndex]);
        }
        root.close();
    }

    onSelectedIndexChanged: {
        if (root.visibleState)
            radialCanvas.requestPaint();
        if (root.hoverTrigger) {
            hoverTimer.stop();
            if (root.selectedIndex >= 0 && root.presets && root.selectedIndex < root.presets.length)
                hoverTimer.start();
        }
    }

    onPresetsChanged: {
        if (root.visibleState)
            radialCanvas.requestPaint();
    }

    onVisibleStateChanged: {
        if (root.visibleState)
            radialCanvas.requestPaint();
        else
            hoverTimer.stop();
    }

    Timer {
        id: hoverTimer
        interval: root.hoverDelay
        repeat: false
        onTriggered: {
            if (root.selectedIndex >= 0 && root.presets && root.selectedIndex < root.presets.length) {
                root.applyPreset(root.presets[root.selectedIndex]);
                root.close();
            }
        }
    }

    // M3 Elevation behind radial ring
    ElevationShadow {
        anchors.fill: parent
        targetRadius: root.outerRadius
        targetColor: Style.surfaceContainerHigh
        level: Style.elevationLevel3
    }

    // Material 3 Expressive tonal ring
    Canvas {
        id: radialCanvas
        anchors.fill: parent
        antialiasing: true

        onPaint: {
            const ctx = getContext("2d");
            if (!ctx)
                return;
            ctx.clearRect(0, 0, width, height);

            const centerX = width / 2;
            const centerY = height / 2;
            const count = (root.presets ? root.presets.length : 0) || Constants.defaultRadialTools.length;
            const sectorAngle = (2 * Math.PI) / count;

            for (let i = 0; i < count; i++) {
                const startAngle = i * sectorAngle - Math.PI / 2 - sectorAngle / 2;
                const endAngle = startAngle + sectorAngle;
                const isSelected = root.selectedIndex === i;

                ctx.beginPath();
                ctx.arc(centerX, centerY, root.outerRadius, startAngle, endAngle);
                ctx.arc(centerX, centerY, root.innerRadius, endAngle, startAngle, true);
                ctx.closePath();

                ctx.fillStyle = isSelected ? Style.primaryContainer.toString() : Style.surfaceContainerHigh.toString();
                ctx.fill();

                ctx.strokeStyle = isSelected ? Style.primary.toString() : Style.outlineMedium.toString();
                ctx.lineWidth = isSelected ? Style.outlineWidthFocused : Style.outlineWidth;
                ctx.stroke();
            }
        }
    }

    // Outer & inner hairline rings for crisp M3 separation
    StyledRect {
        anchors.fill: parent
        radius: width / 2
        color: "transparent"
        border.color: Style.outlineMedium
        border.width: Style.outlineWidth
    }

    StyledRect {
        anchors.centerIn: parent
        width: root.innerRadius * 2
        height: width
        radius: root.innerRadius
        color: "transparent"
        border.color: Style.outlineMedium
        border.width: Style.outlineWidth
    }

    Repeater {
        model: root.presets

        delegate: Item {
            id: sectorItem
            required property int index
            required property var modelData

            readonly property int count: Math.max(1, root.presets ? root.presets.length : 1)
            readonly property real angle: (index * 360 / count) - 90
            readonly property real rad: angle * Math.PI / 180
            readonly property bool isSelected: root.selectedIndex === index

            width: root.itemRadius * 2
            height: width
            x: (root.width / 2) + root.midRadius * Math.cos(rad) - root.itemRadius
            y: (root.height / 2) + root.midRadius * Math.sin(rad) - root.itemRadius
            scale: isSelected ? 1.08 : 1.0

            Behavior on scale {
                enabled: !Style.reduceMotion
                DAnim {
                    duration: Style.expressiveDurations.expressiveFastSpatial
                    easing.bezierCurve: Style.expressiveCurves.expressiveFastSpatial
                }
            }

            DIcon {
                anchors.centerIn: parent
                name: sectorItem.modelData ? root.toolIcon(sectorItem.modelData.tool) : "help"
                size: Style.iconSizeLarge
                filled: sectorItem.isSelected
                color: {
                    if (sectorItem.modelData && sectorItem.modelData.tool === "none")
                        return Style.withAlpha(Style.onSurfaceVariant, 0.35);
                    return (sectorItem.modelData && sectorItem.modelData.color) ? sectorItem.modelData.color : Style.primary;
                }
            }
        }
    }

    // M3 Expressive Center Hub
    ElevationShadow {
        anchors.fill: centerHub
        targetRadius: root.centerRadius
        targetColor: Style.surfaceContainerHighest
        level: Style.elevationLevel2
    }

    Item {
        id: centerHub
        width: root.centerRadius * 2
        height: width
        anchors.centerIn: parent

        readonly property bool isCenterHovered: root.selectedIndex === -2
        readonly property bool hasActiveSector: root.selectedIndex >= 0 && root.presets && root.selectedIndex < root.presets.length
        readonly property var activePreset: hasActiveSector ? root.presets[root.selectedIndex] : null

        scale: isCenterHovered ? 1.06 : 1.0

        Behavior on scale {
            enabled: !Style.reduceMotion
            DAnim {
                duration: Style.expressiveDurations.expressiveFastSpatial
                easing.bezierCurve: Style.expressiveCurves.expressiveFastSpatial
            }
        }

        DMaterialShape {
            anchors.fill: parent
            shape: centerHub.isCenterHovered ? "cookie8" : "circle"
            color: centerHub.isCenterHovered ? Style.secondaryContainer : Style.surfaceContainerHighest
        }

        Column {
            anchors.centerIn: parent
            spacing: Style.spacingXXS

            DIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: {
                    if (centerHub.isCenterHovered)
                        return "arrow_selector_tool";
                    if (centerHub.activePreset)
                        return root.toolIcon(centerHub.activePreset.tool);
                    return "arrow_selector_tool";
                }
                size: Style.iconSize
                filled: centerHub.isCenterHovered || centerHub.hasActiveSector
                color: {
                    if (centerHub.isCenterHovered)
                        return Style.onSecondaryContainer;
                    if (centerHub.activePreset)
                        return Style.primary;
                    return Style.onSurfaceVariant;
                }
            }

            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: {
                    if (centerHub.isCenterHovered)
                        return I18n.tr("Select");
                    if (centerHub.activePreset)
                        return root.toolLabel(centerHub.activePreset.tool);
                    return I18n.tr("Select");
                }
                font.pixelSize: Style.fontSizeXSmall
                font.weight: Style.fontWeightMedium
                color: centerHub.isCenterHovered ? Style.onSecondaryContainer : (centerHub.hasActiveSector ? Style.onSurface : Style.onSurfaceVariant)
                visible: text !== ""
            }
        }
    }

    MouseArea {
        id: radialMouseArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        onPositionChanged: mouse => {
            root.updateHoverPosition(root.x + mouse.x, root.y + mouse.y);
        }

        onReleased: _mouse => {
            if (root.hasDragged)
                root.confirmAndClose(true);
        }

        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                root.close();
                return;
            }
            if (mouse.button === Qt.LeftButton) {
                const dx = mouse.x - width / 2;
                const dy = mouse.y - height / 2;
                const dist = Math.sqrt(dx * dx + dy * dy);
                if (dist < root.innerRadius) {
                    root.applyCenter();
                    root.close();
                } else if (root.selectedIndex >= 0 && root.presets && root.selectedIndex < root.presets.length) {
                    root.applyPreset(root.presets[root.selectedIndex]);
                    root.close();
                }
            }
        }
    }
}
