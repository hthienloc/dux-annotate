pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common

Item {
    id: overlay

    required property rect cropRect
    required property real displayScale
    property bool active: false
    property bool isScanMode: false

    readonly property real rx: cropRect.x * displayScale
    readonly property real ry: cropRect.y * displayScale
    readonly property real rw: Math.max(0, cropRect.width * displayScale)
    readonly property real rh: Math.max(0, cropRect.height * displayScale)
    readonly property color accentColor: isScanMode ? (Style.success || Style.primary) : Style.primary
    readonly property color scrimColor: isScanMode
        ? Style.withAlpha(accentColor, 0.15)
        : Style.withAlpha(Style.contrastDark, 0.4)
    readonly property real minSide: Math.min(rw, rh)
    readonly property real arm: Math.max(10, Math.min(24, minSide * 0.25))
    readonly property real sw: 3
    readonly property bool hasRect: rw > 0 && rh > 0
    readonly property bool showGrid: !isScanMode && rw > 36 && rh > 36
    readonly property bool showEdgePills: !isScanMode && rw > 56 && rh > 56
    readonly property bool showBadge: !isScanMode && cropRect.width >= 1 && cropRect.height >= 1

    visible: active && (isScanMode || hasRect)

    // Full-area tint when scan mode is active before a region is dragged
    Rectangle {
        visible: overlay.isScanMode && !overlay.hasRect
        anchors.fill: parent
        color: overlay.scrimColor
    }

    // 4 outer scrim rectangles
    Rectangle { visible: overlay.hasRect; x: 0; y: 0; width: Math.max(0, overlay.rx); height: overlay.height; color: overlay.scrimColor }
    Rectangle { visible: overlay.hasRect; x: overlay.rx + overlay.rw; y: 0; width: Math.max(0, overlay.width - (overlay.rx + overlay.rw)); height: overlay.height; color: overlay.scrimColor }
    Rectangle { visible: overlay.hasRect; x: overlay.rx; y: 0; width: overlay.rw; height: Math.max(0, overlay.ry); color: overlay.scrimColor }
    Rectangle { visible: overlay.hasRect; x: overlay.rx; y: overlay.ry + overlay.rh; width: overlay.rw; height: Math.max(0, overlay.height - (overlay.ry + overlay.rh)); color: overlay.scrimColor }

    // Rule-of-thirds grid
    Item {
        visible: overlay.showGrid
        x: overlay.rx
        y: overlay.ry
        width: overlay.rw
        height: overlay.rh

        Repeater {
            model: 2
            Rectangle {
                required property int index
                x: overlay.rw * (index + 1) / 3 - 0.5
                y: 0
                width: 1
                height: overlay.rh
                color: Qt.rgba(1, 1, 1, 0.36)
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -0.5
                    z: -1
                    color: Qt.rgba(0, 0, 0, 0.14)
                }
            }
        }

        Repeater {
            model: 2
            Rectangle {
                required property int index
                x: 0
                y: overlay.rh * (index + 1) / 3 - 0.5
                width: overlay.rw
                height: 1
                color: Qt.rgba(1, 1, 1, 0.36)
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -0.5
                    z: -1
                    color: Qt.rgba(0, 0, 0, 0.14)
                }
            }
        }
    }

    // Crisp border with subtle white halo (crop mode)
    Rectangle {
        visible: overlay.hasRect && !overlay.isScanMode
        x: overlay.rx - 1
        y: overlay.ry - 1
        width: overlay.rw + 2
        height: overlay.rh + 2
        color: "transparent"
        border.width: 2.5
        border.color: Qt.rgba(1, 1, 1, 0.45)
    }
    Rectangle {
        visible: overlay.hasRect
        x: overlay.rx
        y: overlay.ry
        width: overlay.rw
        height: overlay.rh
        color: "transparent"
        border.width: overlay.isScanMode ? 2 : 1.5
        border.color: overlay.accentColor
    }

    // 4 Corner L-brackets
    component CornerArm: Rectangle {
        property real ax: 0
        property real ay: 0
        property real aw: 0
        property real ah: 0
        visible: overlay.hasRect && !overlay.isScanMode
        x: ax
        y: ay
        width: aw
        height: ah
        radius: Math.min(aw, ah) / 2
        color: overlay.accentColor
        border.width: 0.75
        border.color: "#ffffff"
    }

    // Top-left
    CornerArm { ax: overlay.rx - 1.5; ay: overlay.ry - 1.5; aw: overlay.sw; ah: overlay.arm }
    CornerArm { ax: overlay.rx - 1.5; ay: overlay.ry - 1.5; aw: overlay.arm; ah: overlay.sw }
    // Top-right
    CornerArm { ax: overlay.rx + overlay.rw - 1.5; ay: overlay.ry - 1.5; aw: overlay.sw; ah: overlay.arm }
    CornerArm { ax: overlay.rx + overlay.rw - overlay.arm + 1.5; ay: overlay.ry - 1.5; aw: overlay.arm; ah: overlay.sw }
    // Bottom-left
    CornerArm { ax: overlay.rx - 1.5; ay: overlay.ry + overlay.rh - overlay.arm + 1.5; aw: overlay.sw; ah: overlay.arm }
    CornerArm { ax: overlay.rx - 1.5; ay: overlay.ry + overlay.rh - 1.5; aw: overlay.arm; ah: overlay.sw }
    // Bottom-right
    CornerArm { ax: overlay.rx + overlay.rw - 1.5; ay: overlay.ry + overlay.rh - overlay.arm + 1.5; aw: overlay.sw; ah: overlay.arm }
    CornerArm { ax: overlay.rx + overlay.rw - overlay.arm + 1.5; ay: overlay.ry + overlay.rh - 1.5; aw: overlay.arm; ah: overlay.sw }

    // 4 Edge pill bars
    component EdgePill: Rectangle {
        radius: Math.min(width, height) / 2
        color: "#ffffff"
        border.width: 1.5
        border.color: overlay.accentColor
    }

    EdgePill { visible: overlay.showEdgePills; x: overlay.rx + overlay.rw / 2 - 12; y: overlay.ry - 3; width: 24; height: 6 }
    EdgePill { visible: overlay.showEdgePills; x: overlay.rx + overlay.rw / 2 - 12; y: overlay.ry + overlay.rh - 3; width: 24; height: 6 }
    EdgePill { visible: overlay.showEdgePills; x: overlay.rx - 3; y: overlay.ry + overlay.rh / 2 - 12; width: 6; height: 24 }
    EdgePill { visible: overlay.showEdgePills; x: overlay.rx + overlay.rw - 3; y: overlay.ry + overlay.rh / 2 - 12; width: 6; height: 24 }

    // Live dimension badge
    Rectangle {
        visible: overlay.showBadge
        x: Math.max(4, Math.min(overlay.width - width - 4, overlay.rx + (overlay.rw - width) / 2))
        y: (overlay.ry + overlay.rh + height + 12 <= overlay.height)
            ? (overlay.ry + overlay.rh + 8)
            : Math.max(4, overlay.ry + overlay.rh - height - 8)
        width: badgeText.implicitWidth + 16
        height: badgeText.implicitHeight + 6
        radius: height / 2
        color: Qt.rgba(0, 0, 0, 0.72)

        Text {
            id: badgeText
            anchors.centerIn: parent
            text: Math.round(overlay.cropRect.width) + " × " + Math.round(overlay.cropRect.height) + " px"
            color: "#ffffff"
            font.pixelSize: 12
            font.weight: Font.DemiBold
        }
    }
}
