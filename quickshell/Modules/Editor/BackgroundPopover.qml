pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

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
        { "start": "#667eea", "end": "#764ba2", "name": "Indigo" },
        { "start": "#ff758c", "end": "#ff7eb3", "name": "Rose" },
        { "start": "#43e97b", "end": "#38f9d7", "name": "Mint" },
        { "start": "#fa709a", "end": "#fee140", "name": "Sunset" },
        { "start": "#4facfe", "end": "#00f2fe", "name": "Ocean" },
        { "start": "#232526", "end": "#414345", "name": "Slate" }
    ]
    readonly property var solidPresets: [
        "#1e1e2e", "#2b2930", "#667eea", "#ff758c", "#43e97b", "#4facfe", "#ffffff"
    ]

    Column {
        id: col
        width: parent.width
        spacing: Style.spacingM

        Row {
            spacing: Style.spacingS

            DIcon {
                anchors.verticalCenter: parent.verticalCenter
                name: "wallpaper"
                size: Style.iconSizeMedium
                color: Style.primary
            }

            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: I18n.tr("Background Frame")
                font.pixelSize: Style.fontSizeMedium
                font.weight: Style.fontWeightMedium
                color: Style.onSurface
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

        // Gradient presets
        Row {
            visible: root.editorState.effectiveBackgroundMode === "gradient"
            spacing: Style.spacingS

            Repeater {
                model: root.gradientPresets
                delegate: StyledButton {
                    id: gradBtn
                    required property var modelData
                    readonly property bool selected: root.editorState.backgroundGradientStart.toString().toLowerCase() === modelData.start.toLowerCase()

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
        Row {
            visible: root.editorState.effectiveBackgroundMode === "solid"
            spacing: Style.spacingXS

            Repeater {
                model: root.solidPresets
                delegate: DColorButton {
                    required property string modelData
                    implicitWidth: Style.buttonHeightXS + Style.spacingXXS
                    implicitHeight: Style.buttonHeightXS + Style.spacingXXS
                    swatchColor: modelData
                    selected: root.editorState.backgroundSolidColor.toString().toLowerCase() === modelData.toLowerCase()
                    tooltipText: modelData
                    onClicked: root.editorState.backgroundSolidColor = modelData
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
                    text: Math.round(root.editorState.backgroundPadding) + "px"
                    reserveText: "120px"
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
                maximum: 120
                step: 5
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

        // Gradient angle slider
        Column {
            visible: root.editorState.effectiveBackgroundMode === "gradient"
            width: parent.width
            spacing: Style.spacingXS

            RowLayout {
                width: parent.width
                spacing: Style.spacingS

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Gradient Angle")
                    font.pixelSize: Style.fontSizeSmall
                    color: Style.onSurfaceVariant
                }

                NumericText {
                    text: Math.round(root.editorState.backgroundGradientAngle) + "°"
                    reserveText: "360°"
                    horizontalAlignment: Text.AlignRight
                    font.pixelSize: Style.fontSizeSmall
                    font.weight: Style.fontWeightMedium
                    font.features: ({ "tnum": 1 })
                    color: Style.onSurface
                }
            }

            DSlider {
                id: angleSlider
                width: parent.width
                minimum: 0
                maximum: 360
                step: 15
                onSliderValueChanged: val => root.editorState.backgroundGradientAngle = Math.round(val / 15) * 15

                Binding {
                    target: angleSlider
                    property: "value"
                    value: Math.round(root.editorState.backgroundGradientAngle)
                    when: !angleSlider.isDragging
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
                    text: Math.round(root.editorState.backgroundRadius) + "px"
                    reserveText: "48px"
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
                maximum: 48
                step: 2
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
                step: 5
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

        // Watermark toggle & text
        DToggle {
            width: parent.width
            text: I18n.tr("Watermark")
            checked: Boolean(root.editorState.watermarkEnabled)
            checkedIcon: ThemeService.toggleCheckedIcon
            uncheckedIcon: ThemeService.toggleUncheckedIcon
            onToggled: isChecked => root.editorState.watermarkEnabled = isChecked
        }

        DTextField {
            visible: Boolean(root.editorState.watermarkEnabled)
            width: parent.width
            placeholderText: I18n.tr("© {user}")
            text: root.editorState.watermarkText ?? ""
            onTextChanged: {
                if (root.editorState && root.editorState.watermarkText !== text)
                    root.editorState.watermarkText = text;
            }
        }
    }
}
