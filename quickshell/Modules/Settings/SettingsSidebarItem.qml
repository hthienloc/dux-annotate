pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets

Rectangle {
    id: root

    property string iconName: ""
    property string title: ""
    // Kept for interface parity with dux-shell SettingsSidebarItem.
    property string hint: ""
    property string accent: ""
    property bool active: false
    property bool highlighted: false
    property bool isFirstInGroup: true
    property bool isLastInGroup: true
    property int matchCount: -1
    property bool dimmed: false

    signal clicked

    activeFocusOnTab: enabled
    Accessible.role: Accessible.Button
    Accessible.name: title
    Accessible.description: matchCount > 0 ? I18n.tr("%1, %2 matches").arg(title).arg(matchCount) : title
    Accessible.onPressAction: clicked()

    Keys.onPressed: event => {
        switch (event.key) {
        case Qt.Key_Space:
        case Qt.Key_Return:
        case Qt.Key_Enter:
            root.clicked();
            event.accepted = true;
            break;
        }
    }

    width: parent ? parent.width : 0
    height: 44
    radius: Style.cornerRadiusL
    opacity: dimmed ? 0.45 : 1.0
    color: {
        if (active)
            return Style.secondaryContainer;
        if (highlighted)
            return Style.surfaceContainerHigh;
        return "transparent";
    }

    Behavior on color {
        enabled: !Style.reduceMotion
        ColorAnimation {
            duration: Style.shortDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Style.expressiveCurves.expressiveEffects
        }
    }

    Behavior on opacity {
        enabled: !Style.reduceMotion
        NumberAnimation {
            duration: Style.shortDuration
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Style.surfaceText
        opacity: hoverArea.pressed ? Style.stateLayerPressed : (hoverArea.containsMouse ? Style.stateLayerHover : 0)

        Behavior on opacity {
            enabled: !Style.reduceMotion
            NumberAnimation {
                duration: Style.shortDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Style.expressiveCurves.expressiveEffects
            }
        }
    }

    DRipple {
        id: ripple
        rippleColor: Style.surfaceText
        cornerRadius: root.radius
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: Style.focusRingWidth / 2
        radius: Math.max(0, root.radius - Style.focusRingWidth / 2)
        color: "transparent"
        border.width: Style.focusRingWidth
        border.color: Style.focusRingColor
        visible: root.activeFocus
    }

    DIcon {
        id: navIcon
        anchors.left: parent.left
        anchors.leftMargin: Style.spacingM
        anchors.verticalCenter: parent.verticalCenter
        name: root.iconName
        size: Style.iconSizeMedium
        color: root.active ? Style.onSecondaryContainer : Style.onSurfaceVariant
    }

    StyledRect {
        id: countBadge
        visible: root.matchCount > 0
        anchors.right: parent.right
        anchors.rightMargin: Style.spacingM
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: Math.max(22, badgeText.implicitWidth + Style.spacingS)
        implicitHeight: 20
        radius: Style.cornerRadiusFull
        color: Style.primaryContainer

        StyledText {
            id: badgeText
            anchors.centerIn: parent
            text: String(root.matchCount)
            font.pixelSize: Style.fontSizeXSmall
            font.weight: Style.fontWeightMedium
            color: Style.onPrimaryContainer
        }
    }

    StyledText {
        anchors.left: navIcon.right
        anchors.leftMargin: Style.spacingM
        anchors.right: countBadge.visible ? countBadge.left : parent.right
        anchors.rightMargin: countBadge.visible ? Style.spacingS : Style.spacingM
        anchors.verticalCenter: parent.verticalCenter
        text: root.title
        font.pixelSize: Style.fontSizeMedium
        font.weight: root.active ? Style.fontWeightBold : Style.fontWeightMedium
        color: root.active ? Style.onSecondaryContainer : Style.onSurface
        elide: Text.ElideRight
    }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: mouse => ripple.trigger(mouse.x, mouse.y)
        onClicked: root.clicked()
    }
}
