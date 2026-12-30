pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services
import "core/Constants.js" as Constants
import "core/Helpers.js" as Helpers

DCard {
    id: root

    required property var editorState

    width: 340
    implicitHeight: col.implicitHeight + Style.spacingL * 2
    pad: Style.spacingL
    radius: Style.cornerRadiusXL
    color: Style.surfaceContainerHigh
    border.width: Style.outlineWidth
    border.color: Style.outlineMedium

    readonly property var modes: ["none", "gradient", "solid"]
    readonly property var gradientPresets: [
        { "start": Constants.defaultFrameGradientStart, "end": Constants.defaultFrameGradientEnd, "name": "Indigo" },
        { "start": "#ff758c", "end": "#ff7eb3", "name": "Rose" },
        { "start": "#43e97b", "end": "#38f9d7", "name": "Mint" },
        { "start": "#fa709a", "end": "#fee140", "name": "Sunset" },
        { "start": "#4facfe", "end": "#00f2fe", "name": "Ocean" },
        { "start": "#f6d365", "end": "#fda085", "name": "Peach" },
        { "start": "#232526", "end": "#414345", "name": "Slate" }
    ]
    readonly property var solidPresets: [
        Constants.defaultFrameSolidColor, "#2b2930", Constants.defaultFrameGradientStart, "#ff758c", "#43e97b", "#4facfe", "#ffffff"
    ]

    // Absorb clicks and hover inside the popover (including card padding) so they don't reach items behind it.
    MouseArea {
        anchors.fill: parent
        anchors.margins: -root.pad
        hoverEnabled: true
    }

    Column {
        id: col
        width: parent.width
        spacing: Style.spacingM

        // Gradient angle slider
        Column {
            visible: root.editorState.effectiveBackgroundMode === "gradient"
            width: parent.width
            spacing: Style.spacingXS

            StyledText {
                width: parent.width
                text: I18n.tr("Gradient Angle")
                font.pixelSize: Style.fontSizeSmall
                color: Style.onSurfaceVariant
            }

            Row {
                spacing: Style.spacingXS

                Repeater {
                    model: [
                        { "angle": 0, "icon": "east", "label": "0°" },
                        { "angle": 45, "icon": "south_east", "label": "45°" },
                        { "angle": 90, "icon": "south", "label": "90°" },
                        { "angle": 135, "icon": "south_west", "label": "135°" }
                    ]
                    delegate: DIconButton {
                        required property var modelData
                        buttonSize: Style.buttonHeightXS
                        iconName: modelData.icon
                        tooltipText: modelData.label
                        checkable: true
                        checked: Math.round(root.editorState.backgroundGradientAngle) === modelData.angle
                        variant: checked ? "filled" : "standard"
                        onClicked: root.editorState.backgroundGradientAngle = modelData.angle
                    }
                }
            }
        }

        // Shadow slider
        Column {
            visible: root.editorState.effectiveBackgroundMode !== "none"
            width: parent.width
            spacing: Style.spacingXS

            RowLayout {
                width: parent.width
                spacing: Style.spacingS

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Shadow")
                    font.pixelSize: Style.fontSizeSmall
                    color: Style.onSurfaceVariant
                }

                NumericText {
                    text: Math.round(root.editorState.backgroundShadow) + "%"
                    reserveText: "100%"
                    horizontalAlignment: Text.AlignRight
                    font.pixelSize: Style.fontSizeSmall
                    font.weight: Style.fontWeightMedium
                    font.features: ({ "tnum": 1 })
                    color: Style.onSurface
                }
            }

            DSlider {
                id: shadowSlider
                width: parent.width
                minimum: 0
                maximum: 100
                step: 10
                onSliderValueChanged: val => root.editorState.backgroundShadow = Math.round(val)

                Binding {
                    target: shadowSlider
                    property: "value"
                    value: Math.round(root.editorState.backgroundShadow)
                    when: !shadowSlider.isDragging
                    restoreMode: Binding.RestoreBindingOrValue
                }
            }
        }

        // Radius slider
        Column {
            visible: root.editorState.effectiveBackgroundMode !== "none"
            width: parent.width
            spacing: Style.spacingXS

            RowLayout {
                width: parent.width
                spacing: Style.spacingS

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Corner Radius")
                    font.pixelSize: Style.fontSizeSmall
                    color: Style.onSurfaceVariant
                }

                NumericText {
                    text: Math.round(root.editorState.backgroundRadius).toString()
                    reserveText: "10"
                    horizontalAlignment: Text.AlignRight
                    font.pixelSize: Style.fontSizeSmall
                    font.weight: Style.fontWeightMedium
                    font.features: ({ "tnum": 1 })
                    color: Style.onSurface
                }
            }

            DSlider {
                id: radiusSlider
                width: parent.width
                minimum: 0
                maximum: 10
                step: 1
                onSliderValueChanged: val => root.editorState.backgroundRadius = Math.round(val)

                Binding {
                    target: radiusSlider
                    property: "value"
                    value: Math.round(root.editorState.backgroundRadius)
                    when: !radiusSlider.isDragging
                    restoreMode: Binding.RestoreBindingOrValue
                }
            }
        }

        // Padding slider
        Column {
            visible: root.editorState.effectiveBackgroundMode !== "none"
            width: parent.width
            spacing: Style.spacingXS

            RowLayout {
                width: parent.width
                spacing: Style.spacingS

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Padding")
                    font.pixelSize: Style.fontSizeSmall
                    color: Style.onSurfaceVariant
                }

                NumericText {
                    text: Math.round(root.editorState.backgroundPadding).toString()
                    reserveText: "10"
                    horizontalAlignment: Text.AlignRight
                    font.pixelSize: Style.fontSizeSmall
                    font.weight: Style.fontWeightMedium
                    font.features: ({ "tnum": 1 })
                    color: Style.onSurface
                }
            }

            DSlider {
                id: paddingSlider
                width: parent.width
                minimum: 0
                maximum: 10
                step: 1
                onSliderValueChanged: val => root.editorState.backgroundPadding = Math.round(val)

                Binding {
                    target: paddingSlider
                    property: "value"
                    value: Math.round(root.editorState.backgroundPadding)
                    when: !paddingSlider.isDragging
                    restoreMode: Binding.RestoreBindingOrValue
                }
            }
        }

        // Gradient presets
        Flow {
            visible: root.editorState.effectiveBackgroundMode === "gradient"
            width: parent.width
            spacing: Style.spacingXS

            Repeater {
                model: root.gradientPresets
                delegate: StyledButton {
                    id: gradBtn
                    required property var modelData
                    readonly property bool selected: Helpers.colorsEqual(root.editorState.backgroundGradientStart, modelData.start)

                    implicitWidth: Style.iconButtonSize
                    implicitHeight: Style.iconButtonSize
                    radius: Style.fullRadius(width, height)
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: modelData.name
                    Accessible.checked: selected
                    onClicked: {
                        root.editorState.backgroundGradientStart = modelData.start;
                        root.editorState.backgroundGradientEnd = modelData.end;
                    }

                    DColorSwatch {
                        anchors.centerIn: parent
                        width: parent.width - Style.spacingS
                        height: width
                        swatchColor: gradBtn.modelData.start
                        secondaryColor: gradBtn.modelData.end
                        tertiaryColor: gradBtn.modelData.end
                        ringColor: gradBtn.selected ? Style.primary : Style.outlineVariant
                        ringWidth: gradBtn.selected ? Style.outlineWidthFocused : Style.outlineWidth
                    }

                    StateLayer {
                        control: gradBtn
                        stateColor: Style.onSurface
                        tooltipText: gradBtn.modelData.name
                    }
                }
            }
        }

        // Solid presets
        Flow {
            visible: root.editorState.effectiveBackgroundMode === "solid"
            width: parent.width
            spacing: Style.spacingXS

            Repeater {
                model: root.solidPresets
                delegate: DColorButton {
                    required property string modelData
                    implicitWidth: Style.iconButtonSize
                    implicitHeight: Style.iconButtonSize
                    swatchColor: modelData
                    selected: Helpers.colorsEqual(root.editorState.backgroundSolidColor, modelData)
                    tooltipText: modelData
                    onClicked: root.editorState.backgroundSolidColor = modelData
                }
            }
        }

        DButtonGroup {
            width: parent.width
            fillWidth: true
            size: "small"
            model: [
                { "text": I18n.tr("None") },
                { "text": I18n.tr("Gradient") },
                { "text": I18n.tr("Solid") }
            ]
            currentIndex: Math.max(0, root.modes.indexOf(root.editorState.effectiveBackgroundMode))
            onSelectionChanged: (index, selected) => {
                if (selected && index >= 0 && index < root.modes.length)
                    root.editorState.effectiveBackgroundMode = root.modes[index];
            }
        }
    }
}
