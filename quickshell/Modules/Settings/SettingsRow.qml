pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Templates as T
import qs.DCommon.Common
import qs.DCommon.Settings as DS
import qs.DCommon.Widgets
import qs.Services

T.Control {
    id: root

    LayoutMirroring.enabled: I18n.isRtl
    LayoutMirroring.childrenInherit: true

    readonly property bool isSettingsRow: true
    readonly property bool continuousGroups: ThemeService.classicStyle
    readonly property real densityStepS: Style.densityLevel * Style.spacingXS

    property bool firstInGroup: true
    property bool lastInGroup: true
    property bool dividerBefore: continuousGroups && !firstInGroup

    property string title: ""
    property string description: ""
    property bool planned: false
    property bool clickable: false
    property bool modified: false
    property bool resetInHeader: true
    property string resetIconName: "restart_alt"
    property string resetText: I18n.tr("Reset to default")
    readonly property bool resetChipHovered: resetChipLoader.item?.hovered ?? false
    property string keywords: ""
    property string searchQuery: ""
    property string searchText: title + " " + description + " " + keywords

    property real paddingH: Style.spacingL + Style.spacingXS + densityStepS
    property real paddingV: Style.spacingM + Math.max(-Style.spacingXXS, densityStepS)
    property real bodyGap: Style.spacingM

    default property alias controlData: controlSlot.data
    property alias body: bodySlot.data

    readonly property color contentColor: enabled ? Style.onSurface : Style.onSurface_38
    readonly property color supportingContentColor: enabled ? Style.onSurfaceVariant : Style.onSurface_38
    readonly property color rowColor: Style.foregroundColor(Style.cardSurface, Style.isFloatingWindow(root))

    readonly property bool hasText: title !== "" || description !== ""
    readonly property bool hasBody: bodySlot.implicitHeight > 0
    readonly property string _needle: searchQuery.trim().toLowerCase()
    readonly property bool searchMatched: _needle !== "" && searchText.toLowerCase().includes(_needle)

    readonly property real topRadius: firstInGroup ? Style.groupedListOuterRadius : (continuousGroups ? 0 : Style.groupedListInnerRadius)
    readonly property real bottomRadius: lastInGroup ? Style.groupedListOuterRadius : (continuousGroups ? 0 : Style.groupedListInnerRadius)
    readonly property real minRowHeight: description !== "" ? Style.listItemTwoLineHeight : Style.listItemHeight
    readonly property real headerBand: hasBody ? (paddingV * 2 + headerLine.implicitHeight) : height

    signal clicked(bool keyboard)
    signal resetRequested()

    focusPolicy: (clickable && !planned) ? Qt.StrongFocus : Qt.NoFocus
    hoverEnabled: clickable && !planned
    Accessible.role: clickable ? Accessible.Button : Accessible.ListItem
    Accessible.name: title
    Accessible.description: description
    Accessible.onPressAction: {
        if (clickable && enabled && !planned)
            root.clicked(true);
    }

    Keys.onPressed: event => {
        if (!clickable || !enabled || planned)
            return;
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.clicked(true);
            event.accepted = true;
        }
    }

    onVisibleChanged: {
        if (parent && typeof parent.updateEdges === "function")
            parent.updateEdges();
    }

    width: parent ? parent.width : 0
    implicitHeight: {
        const contentH = contentColumn.implicitHeight + paddingV * 2;
        if (hasBody)
            return hasText ? Math.max(minRowHeight, contentH) : contentH;
        return Math.max(minRowHeight, contentH);
    }

    background: Rectangle {
        color: root.rowColor
        border.width: root.continuousGroups ? 0 : Style.layerOutlineWidth
        border.color: Style.outlineMedium
        topLeftRadius: root.topRadius
        topRightRadius: root.topRadius
        bottomLeftRadius: root.bottomRadius
        bottomRightRadius: root.bottomRadius

        Rectangle {
            visible: root.dividerBefore
            x: root.paddingH
            width: parent.width - root.paddingH * 2
            height: Style.dividerWidth
            color: Style.withAlpha(Style.outline, Style.sectionDividerOpacity)
        }
    }

    // Hover / press / focus state layer + ripple + full-row click target for clickable rows.
    Loader {
        anchors.fill: parent
        active: root.clickable && !root.planned

        sourceComponent: Item {
            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: root.hasBody ? root.headerBand : root.height
                color: root.contentColor
                opacity: {
                    if (!root.enabled)
                        return 0;
                    if (clickArea.pressed)
                        return Style.stateLayerPressed;
                    if (root.visualFocus)
                        return Style.stateLayerFocus;
                    return (clickArea.containsMouse && !root.resetChipHovered) ? Style.stateLayerHover : 0;
                }
                topLeftRadius: root.topRadius
                topRightRadius: root.topRadius
                bottomLeftRadius: root.hasBody ? 0 : root.bottomRadius
                bottomRightRadius: root.hasBody ? 0 : root.bottomRadius

                Behavior on opacity {
                    enabled: !Style.reduceMotion
                    NumberAnimation {
                        duration: Style.expressiveDurations.expressiveEffects
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Style.expressiveCurves.expressiveEffects
                    }
                }
            }

            Item {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: root.hasBody ? root.headerBand : root.height

                DRipple {
                    id: ripple
                    rippleColor: root.contentColor
                    topLeftRadius: root.topRadius
                    topRightRadius: root.topRadius
                    bottomLeftRadius: root.hasBody ? 0 : root.bottomRadius
                    bottomRightRadius: root.hasBody ? 0 : root.bottomRadius
                }

                MouseArea {
                    id: clickArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: root.enabled && !root.planned
                    cursorShape: Qt.PointingHandCursor
                    onPressed: mouse => {
                        root.forceActiveFocus(Qt.MouseFocusReason);
                        ripple.trigger(mouse.x, mouse.y);
                    }
                    onClicked: root.clicked(false)
                }
            }
        }
    }

    Rectangle {
        visible: root.searchMatched
        anchors.left: parent.left
        anchors.leftMargin: Style.spacingXS
        anchors.verticalCenter: parent.verticalCenter
        width: 3
        height: parent.height * 0.52
        radius: Style.cornerRadiusFull
        color: Style.primary
    }

    Column {
        id: contentColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: root.paddingH
        anchors.rightMargin: root.paddingH
        spacing: root.hasText && root.hasBody ? root.bodyGap : 0
        opacity: root.planned ? 0.45 : 1.0

        RowLayout {
            id: headerLine
            visible: root.hasText
            width: parent.width
            spacing: Style.spacingL

            Column {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: Style.spacingXXS

                StyledText {
                    id: titleText

                    readonly property bool resettable: root.resetInHeader && root.modified && root.title !== ""
                    readonly property real chipTrailing: Style.spacingXS + Style.iconSizeSmall + DS.SettingsMetrics.resetChipPaddingH

                    width: parent.width - (resettable ? chipTrailing : 0)
                    text: root.title
                    font.pixelSize: Style.fontSizeMedium
                    font.weight: Style.fontWeightMedium
                    elide: Text.ElideRight
                    color: root.contentColor
                    visible: root.title !== ""
                    horizontalAlignment: Text.AlignLeft

                    // Bleeding pill chip matching DCommon/Settings/SettingsRow.qml so the title never shifts when modified.
                    Loader {
                        id: resetChipLoader
                        anchors.left: parent.left
                        anchors.leftMargin: -DS.SettingsMetrics.resetChipPaddingH
                        y: -DS.SettingsMetrics.resetChipPaddingV
                        z: -1
                        width: DS.SettingsMetrics.resetChipPaddingH + titleText.contentWidth + titleText.chipTrailing
                        height: titleText.height + DS.SettingsMetrics.resetChipPaddingV * 2
                        active: titleText.resettable

                        sourceComponent: StyledButton {
                            id: chip
                            radius: Style.fullRadius(width, height)
                            color: hovered || visualFocus || down
                                ? DS.SettingsMetrics.controlColor
                                : Style.withAlpha(DS.SettingsMetrics.controlColor, 0)
                            enabled: root.enabled && !root.planned

                            Behavior on color {
                                enabled: !Style.reduceMotion
                                ColorAnimation {
                                    duration: DS.SettingsMetrics.fadeDuration
                                    easing.type: Easing.BezierSpline
                                    easing.bezierCurve: Style.expressiveCurves.expressiveEffects
                                }
                            }

                            Accessible.name: root.resetText
                            Accessible.description: root.title
                            onClicked: root.resetRequested()

                            FocusRing {
                                visible: chip.visualFocus
                            }

                            DIcon {
                                anchors.right: parent.right
                                anchors.rightMargin: DS.SettingsMetrics.resetChipPaddingH - Style.spacingXXS
                                anchors.verticalCenter: parent.verticalCenter
                                name: root.resetIconName
                                size: Style.iconSizeSmall
                                color: root.supportingContentColor
                                smoothTransform: true
                            }

                            StateLayer {
                                control: chip
                                stateColor: root.contentColor
                                tooltipText: root.resetText
                            }
                        }
                    }
                }

                StyledText {
                    visible: root.description !== ""
                    width: parent.width
                    text: root.description
                    font.pixelSize: Style.fontSizeSmall
                    elide: Text.ElideRight
                    color: root.supportingContentColor
                }
            }

            Row {
                id: controlSlot
                Layout.alignment: Qt.AlignVCenter
                spacing: Style.spacingS
                enabled: !root.planned
            }
        }

        Item {
            id: bodySlot
            visible: root.hasBody
            width: parent.width
            implicitHeight: childrenRect.height
            enabled: !root.planned
        }
    }
}
