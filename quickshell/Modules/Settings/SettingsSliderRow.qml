pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets

SettingsRow {
    id: root

    property real value: 0
    property alias minimum: slider.minimum
    property alias maximum: slider.maximum
    property alias step: slider.step
    property alias unit: slider.unit
    readonly property alias isDragging: slider.isDragging

    signal sliderValueChanged(int newValue)
    signal sliderDragFinished(int finalValue)

    NumericText {
        anchors.verticalCenter: parent.verticalCenter
        text: Math.round(slider.value) + root.unit
        font.pixelSize: Style.fontSizeMedium
        font.weight: Style.fontWeightMedium
        font.features: ({ "tnum": 1 })
        color: Style.onSurfaceVariant
    }

    onValueChanged: {
        if (!slider.isDragging)
            slider.value = Math.round(root.value);
    }

    body: DSlider {
        id: slider
        width: parent.width
        showValue: false
        enabled: root.enabled && !root.planned
        Component.onCompleted: value = Math.round(root.value)
        onSliderValueChanged: newValue => root.sliderValueChanged(newValue)
        onSliderDragFinished: finalValue => root.sliderDragFinished(finalValue)
    }
}
