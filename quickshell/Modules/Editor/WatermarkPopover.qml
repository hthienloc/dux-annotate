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

    readonly property var positionValues: ["top_left", "top_right", "bottom_left", "bottom_right", "center"]
    readonly property var positionLabels: ["↖", "↗", "↙", "↘", "•"]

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
                    text: Math.min(10, Math.max(1, Math.round(root.editorState.watermarkScale ?? 4))).toString()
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
                minimum: 1
                maximum: 10
                step: 1
                onSliderValueChanged: val => {
                    root.editorState.watermarkScale = Math.round(val);
                    root.editorState.requestAnnotationPaintAll();
                }
                Binding {
                    target: sizeSlider
                    property: "value"
                    value: Math.min(10, Math.max(1, Math.round(root.editorState.watermarkScale ?? 4)))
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
                    text: Math.round(root.editorState.watermarkOpacity ?? 25) + "%"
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
                minimum: 5
                maximum: 100
                step: 5
                onSliderValueChanged: val => {
                    root.editorState.watermarkOpacity = Math.round(val);
                    root.editorState.requestAnnotationPaintAll();
                }
                Binding {
                    target: opacitySlider
                    property: "value"
                    value: Math.round(root.editorState.watermarkOpacity ?? 25)
                    when: !opacitySlider.isDragging
                    restoreMode: Binding.RestoreBindingOrValue
                }
            }
        }

        Column {
            width: parent.width
            spacing: Style.spacingXS

            StyledText {
                text: I18n.tr("Position")
                font.pixelSize: Style.fontSizeSmall
                color: Style.onSurfaceVariant
            }

            DButtonGroup {
                width: parent.width
                fillWidth: true
                size: "small"
                model: root.positionLabels.map(label => ({ "text": label }))
                currentIndex: Math.max(0, root.positionValues.indexOf(root.editorState.watermarkPosition || "bottom_right"))
                onSelectionChanged: (idx, selected) => {
                    if (!selected)
                        return;
                    const pos = root.positionValues[idx] || "bottom_right";
                    root.editorState.watermarkPosition = pos;
                    root.editorState.requestAnnotationPaintAll();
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
