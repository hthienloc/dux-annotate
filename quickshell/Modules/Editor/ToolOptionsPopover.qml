pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.DCommon.Common
import qs.DCommon.Widgets
import "core/Constants.js" as Constants
import "core/Helpers.js" as Helpers

Item {
    id: root

    z: 2000
    anchors.fill: parent
    visible: opacity > 0
    opacity: opened ? 1.0 : 0.0

    Behavior on opacity {
        enabled: !Style.reduceMotion
        NumberAnimation {
            duration: Style.shortDuration
            easing.type: Easing.OutQuad
        }
    }

    property var editorState: null
    property string toolbarPosition: "bottom"
    property string tool: ""
    property bool opened: false
    property real menuX: 0
    property real menuY: 0

    readonly property var lineStyles: [
        { "icon": "line_weight", "value": "solid", "text": I18n.tr("Solid") },
        { "icon": "border_style", "value": "dashed", "text": I18n.tr("Dashed") },
        { "icon": "linear_scale", "value": "dotted", "text": I18n.tr("Dotted") }
    ]

    readonly property var arrowHeadStyles: [
        { "icon": "trending_flat", "value": "single-filled", "text": I18n.tr("Filled") },
        { "icon": "chevron_right", "value": "single-open", "text": I18n.tr("Open") },
        { "icon": "swap_horiz", "value": "double-filled", "text": I18n.tr("Double") }
    ]

    readonly property var stampFormats: [
        { "icon": "looks_one", "value": "numeric", "text": "1, 2" },
        { "icon": "title", "value": "alpha", "text": "A, B" },
        { "icon": "tag", "value": "roman", "text": "I, II" }
    ]

    readonly property var redactModes: [
        { "icon": "blur_on", "value": "pixelate", "text": I18n.tr("Blur") },
        { "icon": "square", "value": "solid", "text": I18n.tr("Solid") },
        { "icon": "auto_fix_high", "value": "clean", "text": I18n.tr("Clean") }
    ]

    readonly property var redactShapes: [
        { "icon": "crop_square", "value": "rect", "text": I18n.tr("Rect") },
        { "icon": "rounded_corner", "value": "roundRect", "text": I18n.tr("Round") },
        { "icon": "circle", "value": "ellipse", "text": I18n.tr("Ellipse") }
    ]

    readonly property var calloutShapes: [
        { "icon": "crop_square", "value": "rect", "text": I18n.tr("Rect") },
        { "icon": "circle", "value": "ellipse", "text": I18n.tr("Ellipse") }
    ]

    readonly property var calloutLinkOptions: [
        { "icon": "remove", "value": false, "text": I18n.tr("Single") },
        { "icon": "density_medium", "value": true, "text": I18n.tr("Linked") }
    ]

    readonly property var textToggles: [
        { "icon": "format_bold", "key": "textBold", "label": I18n.tr("Bold") },
        { "icon": "format_italic", "key": "textItalic", "label": I18n.tr("Italic") },
        { "icon": "format_underlined", "key": "textUnderline", "label": I18n.tr("Underline") },
        { "icon": "layers", "key": "textBackground", "label": I18n.tr("Background") }
    ]

    readonly property var supportedTools: [
        "pen", "highlighter", "line", "arrow", "rect", "ellipse",
        "text", "stamp", "pixelate", "redact", "spotlight", "callout"
    ]

    function supportsOptions(toolName) {
        return supportedTools.indexOf(toolName) >= 0;
    }

    function toolTitle(toolName) {
        const meta = Constants.ToolMetadata[toolName];
        return meta ? I18n.tr(meta.label) + " " + I18n.tr("Options") : I18n.tr("Tool Options");
    }

    function sliderLabel(toolName) {
        return I18n.tr(Constants.getToolMeta(toolName).sliderLabel || "Thickness");
    }

    function sliderMin(toolName) {
        return Constants.getIntensityConfig(toolName).min;
    }

    function sliderMax(toolName) {
        return Constants.getIntensityConfig(toolName).max;
    }

    function sliderUnit(toolName) {
        return Constants.getToolMeta(toolName).unit || "px";
    }

    function indexForValue(options, val) {
        for (let i = 0; i < options.length; i++) {
            if (options[i].value === val)
                return i;
        }
        return 0;
    }

    function openFor(toolName, x, y) {
        if (!supportsOptions(toolName))
            return false;
        root.tool = toolName;
        root.menuX = x;
        root.menuY = y;
        root.opened = true;
        return true;
    }

    function close() {
        root.opened = false;
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: mouse => {
            root.close();
            mouse.accepted = false;
        }
    }

    DCard {
        id: panel

        width: Math.max(260, contentCol.implicitWidth + Style.spacingL * 2)
        implicitHeight: contentCol.implicitHeight + Style.spacingL * 2
        pad: Style.spacingL
        radius: Style.cornerRadiusXL
        color: Style.surfaceContainerHigh
        border.width: Style.outlineWidth
        border.color: Style.outlineMedium
        scale: root.opened ? 1.0 : 0.95

        Behavior on scale {
            enabled: !Style.reduceMotion
            NumberAnimation {
                duration: Style.expressiveDurations.expressiveFastSpatial
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Style.expressiveCurves.expressiveFastSpatial
            }
        }

        x: Helpers.popoverX(root.width, width, root.menuX)
        y: Helpers.popoverY(root.height, height, root.menuY, root.toolbarPosition)

        MouseArea {
            anchors.fill: parent
        }

        Column {
            id: contentCol
            width: parent.width
            spacing: Style.spacingM

            Row {
                spacing: Style.spacingS

                DIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "tune"
                    size: Style.iconSizeMedium
                    color: Style.primary
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.toolTitle(root.tool)
                    font.pixelSize: Style.fontSizeMedium
                    font.weight: Style.fontWeightMedium
                    color: Style.onSurface
                }
            }

            // Line style
            DButtonGroup {
                visible: root.tool === "line"
                width: parent.width
                fillWidth: true
                size: "small"
                model: root.lineStyles
                currentIndex: root.editorState ? root.indexForValue(root.lineStyles, root.editorState.activeLineStyle) : 0
                onSelectionChanged: (index, selected) => {
                    if (selected && root.editorState) {
                        root.editorState.activeLineStyle = root.lineStyles[index].value;
                        root.editorState.requestAnnotationPaintAll();
                    }
                }
            }

            // Arrow head & line styles
            DButtonGroup {
                visible: root.tool === "arrow"
                width: parent.width
                fillWidth: true
                size: "small"
                model: root.arrowHeadStyles
                currentIndex: root.editorState ? root.indexForValue(root.arrowHeadStyles, root.editorState.activeArrowHeadStyle) : 0
                onSelectionChanged: (index, selected) => {
                    if (selected && root.editorState) {
                        root.editorState.activeArrowHeadStyle = root.arrowHeadStyles[index].value;
                        root.editorState.requestAnnotationPaintAll();
                    }
                }
            }

            DButtonGroup {
                visible: root.tool === "arrow"
                width: parent.width
                fillWidth: true
                size: "small"
                model: root.lineStyles
                currentIndex: root.editorState ? root.indexForValue(root.lineStyles, root.editorState.activeArrowLineStyle) : 0
                onSelectionChanged: (index, selected) => {
                    if (selected && root.editorState) {
                        root.editorState.activeArrowLineStyle = root.lineStyles[index].value;
                        root.editorState.requestAnnotationPaintAll();
                    }
                }
            }

            // Stamp format
            DButtonGroup {
                visible: root.tool === "stamp"
                width: parent.width
                fillWidth: true
                size: "small"
                model: root.stampFormats
                currentIndex: root.editorState ? root.indexForValue(root.stampFormats, root.editorState.stampCounterFormat) : 0
                onSelectionChanged: (index, selected) => {
                    if (selected && root.editorState) {
                        root.editorState.stampCounterFormat = root.stampFormats[index].value;
                        root.editorState.requestAnnotationPaintAll();
                    }
                }
            }

            // Redact mode & shape
            DButtonGroup {
                visible: root.tool === "redact"
                width: parent.width
                fillWidth: true
                size: "small"
                model: root.redactModes
                currentIndex: root.editorState ? root.indexForValue(root.redactModes, root.editorState.activeRedactMode) : 0
                onSelectionChanged: (index, selected) => {
                    if (selected && root.editorState) {
                        root.editorState.activeRedactMode = root.redactModes[index].value;
                        root.editorState.requestAnnotationPaintAll();
                    }
                }
            }

            DButtonGroup {
                visible: root.tool === "redact"
                width: parent.width
                fillWidth: true
                size: "small"
                model: root.redactShapes
                currentIndex: root.editorState ? root.indexForValue(root.redactShapes, root.editorState.activeRedactShape) : 0
                onSelectionChanged: (index, selected) => {
                    if (selected && root.editorState) {
                        root.editorState.activeRedactShape = root.redactShapes[index].value;
                        root.editorState.requestAnnotationPaintAll();
                    }
                }
            }

            // Callout shape & link lines
            DButtonGroup {
                visible: root.tool === "callout"
                width: parent.width
                fillWidth: true
                size: "small"
                model: root.calloutShapes
                currentIndex: root.editorState ? root.indexForValue(root.calloutShapes, root.editorState.calloutShape) : 0
                onSelectionChanged: (index, selected) => {
                    if (selected && root.editorState) {
                        root.editorState.calloutShape = root.calloutShapes[index].value;
                        root.editorState.requestAnnotationPaintAll();
                    }
                }
            }

            DButtonGroup {
                visible: root.tool === "callout"
                width: parent.width
                fillWidth: true
                size: "small"
                model: root.calloutLinkOptions
                currentIndex: root.editorState ? root.indexForValue(root.calloutLinkOptions, root.editorState.calloutLinkLines) : 0
                onSelectionChanged: (index, selected) => {
                    if (selected && root.editorState) {
                        root.editorState.calloutLinkLines = root.calloutLinkOptions[index].value;
                        root.editorState.requestAnnotationPaintAll();
                    }
                }
            }

            // Text formatting toggles
            Row {
                visible: root.tool === "text"
                spacing: Style.spacingXS

                Repeater {
                    model: root.textToggles
                    delegate: DIconButton {
                        id: textOptBtn
                        required property var modelData
                        iconName: modelData.icon
                        tooltipText: modelData.label
                        checkable: true
                        checked: root.editorState ? Boolean(root.editorState[modelData.key]) : false
                        variant: checked ? "filled" : "standard"
                        onClicked: {
                            if (root.editorState)
                                root.editorState.toggleTextStyle(textOptBtn.modelData.key);
                        }
                    }
                }
            }

            // Size / Intensity / Zoom slider
            Column {
                width: parent.width
                spacing: Style.spacingXS

                RowLayout {
                    width: parent.width
                    spacing: Style.spacingS

                    StyledText {
                        Layout.fillWidth: true
                        text: root.sliderLabel(root.tool)
                        font.pixelSize: Style.fontSizeSmall
                        color: Style.onSurfaceVariant
                    }

                    NumericText {
                        text: Math.round(intensitySlider.value) + root.sliderUnit(root.tool)
                        reserveText: "400%"
                        horizontalAlignment: Text.AlignRight
                        font.pixelSize: Style.fontSizeSmall
                        font.weight: Style.fontWeightMedium
                        font.features: ({ "tnum": 1 })
                        color: Style.onSurface
                    }
                }

                DSlider {
                    id: intensitySlider
                    width: parent.width
                    minimum: root.sliderMin(root.tool)
                    maximum: root.sliderMax(root.tool)
                    step: Constants.getToolMeta(root.tool).step || 1
                    onSliderValueChanged: val => {
                        if (root.editorState)
                            root.editorState.updateActiveIntensity(val);
                    }

                    Binding {
                        target: intensitySlider
                        property: "value"
                        value: root.editorState ? Math.round(root.editorState.activeIntensity) : 8
                        when: !intensitySlider.isDragging
                        restoreMode: Binding.RestoreBindingOrValue
                    }
                }
            }

            // Color swatches
            Row {
                visible: root.tool !== "pixelate" && root.tool !== "spotlight" && root.editorState !== null
                spacing: Style.spacingXXS

                Repeater {
                    model: root.editorState ? root.editorState.colorSlots : []
                    delegate: DColorButton {
                        id: colorBtn
                        required property int index
                        required property var modelData
                        implicitWidth: Style.buttonHeightXS
                        implicitHeight: Style.buttonHeightXS
                        swatchColor: modelData
                        selected: root.editorState ? root.editorState.activeColorSlotIndex === index : false
                        tooltipText: modelData.toString()
                        onClicked: {
                            if (!root.editorState)
                                return;
                            root.editorState.activeColorSlotIndex = colorBtn.index;
                            root.editorState.currentColor = colorBtn.modelData;
                        }
                    }
                }
            }
        }
    }
}
