pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services
import "core/Constants.js" as Constants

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

    readonly property var positionOptions: [
        { "value": "top_left", "icon": "north_west", "label": I18n.tr("Top Left") },
        { "value": "top_right", "icon": "north_east", "label": I18n.tr("Top Right") },
        { "value": "bottom_left", "icon": "south_west", "label": I18n.tr("Bottom Left") },
        { "value": "bottom_right", "icon": "south_east", "label": I18n.tr("Bottom Right") },
        { "value": "center", "icon": "circle", "label": I18n.tr("Center") }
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

        DToggle {
            width: parent.width
            text: I18n.tr("Watermark")
            checked: Boolean(root.editorState.watermarkEnabled)
            checkedIcon: ThemeService.toggleCheckedIcon
            uncheckedIcon: ThemeService.toggleUncheckedIcon
            onToggled: isChecked => root.editorState.watermarkEnabled = isChecked
        }

        Column {
            width: parent.width
            spacing: Style.spacingXS

            StyledText {
                text: I18n.tr("Position")
                font.pixelSize: Style.fontSizeSmall
                color: Style.onSurfaceVariant
            }

            Row {
                spacing: Style.spacingXS

                Repeater {
                    model: root.positionOptions
                    delegate: DIconButton {
                        required property var modelData
                        buttonSize: Style.buttonHeightXS
                        iconName: modelData.icon
                        tooltipText: modelData.label
                        checkable: true
                        checked: (root.editorState.watermarkPosition || "bottom_right") === modelData.value
                        variant: checked ? "filled" : "standard"
                        onClicked: {
                            root.editorState.watermarkPosition = modelData.value;
                            root.editorState.requestAnnotationPaintAll();
                        }
                    }
                }
            }
        }

        Column {
            width: parent.width
            spacing: Style.spacingXS
            enabled: Boolean(root.editorState.watermarkEnabled)
            opacity: enabled ? 1.0 : 0.45

            RowLayout {
                width: parent.width
                spacing: Style.spacingS

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Size")
                    font.pixelSize: Style.fontSizeSmall
                    color: Style.onSurfaceVariant
                }

                NumericText {
                    text: Math.min(Constants.watermarkMaxScale, Math.max(Constants.watermarkMinScale, Math.round(root.editorState.watermarkScale ?? ConfigService.prefDefaults.watermarkScale))).toString()
                    reserveText: "10"
                    horizontalAlignment: Text.AlignRight
                    font.pixelSize: Style.fontSizeSmall
                    font.weight: Style.fontWeightMedium
                    font.features: ({ "tnum": 1 })
                    color: Style.onSurface
                }
            }

            DSlider {
                id: sizeSlider
                width: parent.width
                minimum: Constants.watermarkMinScale
                maximum: Constants.watermarkMaxScale
                step: 1
                onSliderValueChanged: val => {
                    root.editorState.watermarkScale = Math.round(val);
                    root.editorState.requestAnnotationPaintAll();
                }
                Binding {
                    target: sizeSlider
                    property: "value"
                    value: Math.min(Constants.watermarkMaxScale, Math.max(Constants.watermarkMinScale, Math.round(root.editorState.watermarkScale ?? ConfigService.prefDefaults.watermarkScale)))
                    when: !sizeSlider.isDragging
                    restoreMode: Binding.RestoreBindingOrValue
                }
            }
        }

        Column {
            width: parent.width
            spacing: Style.spacingXS

            RowLayout {
                width: parent.width
                spacing: Style.spacingS

                StyledText {
                    Layout.fillWidth: true
                    text: I18n.tr("Opacity")
                    font.pixelSize: Style.fontSizeSmall
                    color: Style.onSurfaceVariant
                }

                NumericText {
                    text: Math.round(root.editorState.watermarkOpacity ?? ConfigService.prefDefaults.watermarkOpacity) + "%"
                    reserveText: "100%"
                    horizontalAlignment: Text.AlignRight
                    font.pixelSize: Style.fontSizeSmall
                    font.weight: Style.fontWeightMedium
                    font.features: ({ "tnum": 1 })
                    color: Style.onSurface
                }
            }

            DSlider {
                id: opacitySlider
                width: parent.width
                minimum: Constants.watermarkMinOpacity
                maximum: Constants.watermarkMaxOpacity
                step: 5
                onSliderValueChanged: val => {
                    root.editorState.watermarkOpacity = Math.round(val);
                    root.editorState.requestAnnotationPaintAll();
                }
                Binding {
                    target: opacitySlider
                    property: "value"
                    value: Math.round(root.editorState.watermarkOpacity ?? ConfigService.prefDefaults.watermarkOpacity)
                    when: !opacitySlider.isDragging
                    restoreMode: Binding.RestoreBindingOrValue
                }
            }
        }

        DTextField {
            width: parent.width
            enabled: Boolean(root.editorState.watermarkEnabled)
            opacity: enabled ? 1.0 : 0.45
            placeholderText: I18n.tr("{date}")
            text: root.editorState.watermarkText ?? ""
            onTextChanged: {
                if (root.editorState && root.editorState.watermarkText !== text)
                    root.editorState.watermarkText = text;
            }
        }
    }
}
