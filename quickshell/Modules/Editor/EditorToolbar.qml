pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services
import "core/Constants.js" as Constants

Item {
    id: root

    required property var editorState
    property bool frameOpen: false
    property bool scanBusy: false

    signal scanRequested
    signal frameToggled
    signal watermarkToggled

    implicitWidth: Math.max(mainPill.implicitWidth, optionsPill.implicitWidth)
    implicitHeight: mainPill.implicitHeight + optionsPill.implicitHeight + Style.spacingS

    readonly property bool showBorder: ConfigService.pref("showToolbarBorder", true)
    readonly property bool showHints: ConfigService.pref("showShortcutHints", true)
    readonly property var tools: Constants.ToolbarToolOrder.map(id => {
        const meta = Constants.getToolMeta(id);
        return {
            "id": id,
            "icon": meta.icon,
            "label": I18n.tr(meta.label) + (root.showHints ? " (" + meta.shortcut + ")" : "")
        };
    })

    readonly property var textToggleOptions: [
        { "icon": "format_bold", "key": "textBold", "label": I18n.tr("Bold") },
        { "icon": "format_italic", "key": "textItalic", "label": I18n.tr("Italic") },
        { "icon": "format_underlined", "key": "textUnderline", "label": I18n.tr("Underline") },
        { "icon": "layers", "key": "textBackground", "label": I18n.tr("Text Background") }
    ]

    readonly property var cropRatioOptions: [
        { "label": I18n.tr("Free"), "value": "free" },
        { "label": "1:1", "value": "1:1" },
        { "label": "4:3", "value": "4:3" },
        { "label": "16:9", "value": "16:9" },
        { "label": "3:2", "value": "3:2" },
        { "label": "9:16", "value": "9:16" }
    ]

    readonly property bool isCropMode: root.editorState.effectiveTool === "crop" && root.editorState.scanMode === ""
    readonly property bool hasSubOptions: {
        const t = root.editorState.effectiveTool;
        return t === "text" || t === "callout";
    }

    // Contextual options pill (color, size, framing)
    StyledRect {
        id: optionsPill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: mainPill.top
        anchors.bottomMargin: Style.spacingS
        implicitWidth: optionsRow.implicitWidth + Style.spacingL * 2
        implicitHeight: Style.buttonHeightS + Style.spacingXS * 2
        radius: Style.fullRadius(implicitWidth, implicitHeight)
        color: Style.surfaceContainerHigh
        border.width: root.showBorder ? Style.outlineWidth : 0
        border.color: Style.outlineVariant

        Row {
            id: optionsRow
            anchors.centerIn: parent
            spacing: Style.spacingM

            // Crop controls reuse the empty color/size slot area inside optionsPill
            Row {
                visible: root.isCropMode
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.spacingXS

                DButtonGroup {
                    anchors.verticalCenter: parent.verticalCenter
                    size: "small"
                    checkEnabled: false
                    minButtonWidth: 36
                    buttonPadding: Style.spacingS
                    model: root.cropRatioOptions.map(o => ({ "text": o.label }))
                    currentIndex: Math.max(0, root.cropRatioOptions.findIndex(o => o.value === root.editorState.cropAspectRatio))
                    onSelectionChanged: (idx, selected) => {
                        if (selected && idx >= 0 && idx < root.cropRatioOptions.length) {
                            root.editorState.applyCropAspectRatio(root.cropRatioOptions[idx].value);
                            root.editorState.focusModalAfterToolbarAction();
                        }
                    }
                }

                Rectangle {
                    width: Style.dividerWidth
                    height: Style.iconSizeSmall
                    anchors.verticalCenter: parent.verticalCenter
                    color: Style.outlineMedium
                }

                DIconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: Style.buttonHeightXS
                    iconSize: Style.iconSizeSmall
                    iconName: "rotate_left"
                    tooltipText: I18n.tr("Rotate Left") + (root.showHints ? " (Ctrl+←)" : "")
                    onClicked: {
                        root.editorState.rotateScreenshot("left");
                        root.editorState.focusModalAfterToolbarAction();
                    }
                }

                DIconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: Style.buttonHeightXS
                    iconSize: Style.iconSizeSmall
                    iconName: "rotate_right"
                    tooltipText: I18n.tr("Rotate Right") + (root.showHints ? " (Ctrl+→)" : "")
                    onClicked: {
                        root.editorState.rotateScreenshot("right");
                        root.editorState.focusModalAfterToolbarAction();
                    }
                }

                DIconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: Style.buttonHeightXS
                    iconSize: Style.iconSizeSmall
                    iconName: "flip"
                    tooltipText: I18n.tr("Flip Horizontal")
                    onClicked: {
                        root.editorState.mirrorScreenshot("horizontal");
                        root.editorState.focusModalAfterToolbarAction();
                    }
                }

                DIconButton {
                    id: flipVBtn
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: Style.buttonHeightXS
                    iconSize: Style.iconSizeSmall
                    iconName: ""
                    tooltipText: I18n.tr("Flip Vertical")
                    onClicked: {
                        root.editorState.mirrorScreenshot("vertical");
                        root.editorState.focusModalAfterToolbarAction();
                    }

                    DIcon {
                        anchors.centerIn: parent
                        name: "flip"
                        size: flipVBtn.iconSize
                        color: flipVBtn.enabled ? flipVBtn.iconColor : Style.onSurface_38
                        rotation: 90
                    }
                }

                Rectangle {
                    width: Style.dividerWidth
                    height: Style.iconSizeSmall
                    anchors.verticalCenter: parent.verticalCenter
                    color: Style.outlineMedium
                }

                DIconButton {
                    anchors.verticalCenter: parent.verticalCenter
                    buttonSize: Style.buttonHeightXS
                    iconSize: Style.iconSizeSmall
                    iconName: "refresh"
                    tooltipText: I18n.tr("Reset Crop")
                    onClicked: {
                        root.editorState.resetCrop();
                        root.editorState.focusModalAfterToolbarAction();
                    }
                }

                DButton {
                    anchors.verticalCenter: parent.verticalCenter
                    buttonHeight: Style.buttonHeightXS
                    iconName: "check"
                    text: I18n.tr("Done")
                    variant: "filled"
                    tooltipText: I18n.tr("Apply Crop") + (root.showHints ? " (Enter)" : "")
                    onClicked: root.editorState.applyCrop()
                }
            }

            // Color slots (grayed out instead of hidden to prevent toolbar flicker)
            Row {
                readonly property bool supportsColor: Constants.toolSupportsColor(root.editorState.effectiveTool)
                visible: !root.isCropMode
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.spacingXXS
                enabled: supportsColor
                opacity: supportsColor ? 1.0 : 0.38

                Repeater {
                    model: root.editorState.colorSlots
                    delegate: DColorButton {
                        id: swatch
                        required property int index
                        required property var modelData

                        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                        implicitWidth: Style.buttonHeightXS
                        implicitHeight: Style.buttonHeightXS
                        swatchColor: modelData
                        selected: root.editorState.displayColorSlotIndex === index
                        tooltipText: modelData.toString()
                        onClicked: {
                            root.editorState.selectColorSlot(swatch.index);
                            root.editorState.focusModalAfterToolbarAction();
                        }
                    }
                }
            }

            Rectangle {
                visible: !root.isCropMode
                width: Style.dividerWidth
                height: Style.iconSizeMedium
                anchors.verticalCenter: parent.verticalCenter
                color: Style.outlineMedium
            }

            // Stroke / Font size slider
            Row {
                id: sizeRow
                visible: !root.isCropMode
                enabled: Constants.toolSupportsIntensity(root.editorState.effectiveTool)
                opacity: enabled ? 1.0 : 0.0
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.spacingXS

                DIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: {
                        const t = root.editorState.effectiveTool;
                        if (t === "text")
                            return "format_size";
                        if (t === "callout")
                            return "zoom_in";
                        if (t === "spotlight")
                            return "highlight";
                        if (t === "pixelate" || t === "redact")
                            return "blur_on";
                        return "line_weight";
                    }
                    size: Style.iconSizeSmall
                    color: Style.onSurfaceVariant
                }

                DSlider {
                    id: sizeSlider
                    anchors.verticalCenter: parent.verticalCenter
                    width: 100
                    minimum: Constants.getIntensityConfig(root.editorState.effectiveTool).min
                    maximum: Constants.getIntensityConfig(root.editorState.effectiveTool).max
                    step: Constants.getToolMeta(root.editorState.effectiveTool).step || 1
                    onSliderValueChanged: val => root.editorState.updateActiveIntensity(val)

                    Binding {
                        target: sizeSlider
                        property: "value"
                        value: Math.round(root.editorState.activeIntensity)
                        when: !sizeSlider.isDragging
                        restoreMode: Binding.RestoreBindingOrValue
                    }
                }

                NumericText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(sizeSlider.value) + (Constants.getToolMeta(root.editorState.effectiveTool).unit || "px")
                    reserveText: "400%"
                    font.pixelSize: Style.fontSizeSmall
                    font.weight: Style.fontWeightMedium
                    font.features: ({ "tnum": 1 })
                    color: Style.onSurfaceVariant
                }
            }

            Rectangle {
                visible: !root.isCropMode
                width: Style.dividerWidth
                height: Style.iconSizeMedium
                anchors.verticalCenter: parent.verticalCenter
                color: Style.outlineMedium
            }

            // Frame / Background popup trigger
            DButton {
                visible: !root.isCropMode
                anchors.verticalCenter: parent.verticalCenter
                buttonHeight: Style.buttonHeightXS
                variant: (root.frameOpen || root.editorState.effectiveBackgroundMode !== "none") ? "tonal" : "text"
                iconName: "wallpaper"
                text: root.editorState.effectiveBackgroundMode === "none" ? I18n.tr("Frame") : (root.editorState.effectiveBackgroundMode === "gradient" ? I18n.tr("Gradient") : I18n.tr("Solid"))
                reserveText: I18n.tr("Gradient")
                tooltipText: I18n.tr("Background Frame Options (B)")
                onClicked: {
                    root.frameToggled();
                    root.editorState.focusModalAfterToolbarAction();
                }
            }

            // Watermark popup trigger
            DIconButton {
                visible: !root.isCropMode
                anchors.verticalCenter: parent.verticalCenter
                iconName: "branding_watermark"
                buttonSize: Style.buttonHeightXS
                checkable: true
                checked: Boolean(root.editorState.watermarkEnabled)
                tooltipText: I18n.tr("Watermark Options")
                onClicked: {
                    root.watermarkToggled();
                    root.editorState.focusModalAfterToolbarAction();
                }
            }
        }
    }

    // Separate contextual sub-options pill above optionsPill (prevents optionsPill from shifting/flickering)
    StyledRect {
        id: subOptionsPill
        visible: root.hasSubOptions
        opacity: root.hasSubOptions ? 1.0 : 0.0
        enabled: root.hasSubOptions
        scale: root.hasSubOptions ? 1.0 : 0.96
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: optionsPill.top
        anchors.bottomMargin: Style.spacingS
        implicitWidth: subOptionsRow.implicitWidth + Style.spacingL * 2
        implicitHeight: Style.buttonHeightS + Style.spacingXS * 2
        radius: Style.fullRadius(implicitWidth, implicitHeight)
        color: Style.surfaceContainerHigh
        border.width: root.showBorder ? Style.outlineWidth : 0
        border.color: Style.outlineVariant

        Behavior on opacity {
            enabled: root.hasSubOptions && !Style.reduceMotion
            NumberAnimation {
                duration: Style.expressiveDurations.expressiveEffects
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Style.expressiveCurves.expressiveEffects
            }
        }

        Behavior on scale {
            enabled: root.hasSubOptions && !Style.reduceMotion
            NumberAnimation {
                duration: Style.expressiveDurations.expressiveFastSpatial
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Style.expressiveCurves.expressiveFastSpatial
            }
        }

        Row {
            id: subOptionsRow
            anchors.centerIn: parent
            spacing: Style.spacingXS

            // Text sub-options (bold | italic | underline | background)
            DButtonGroup {
                id: textStyleGroup
                visible: root.editorState.effectiveTool === "text"
                anchors.verticalCenter: parent.verticalCenter
                size: "small"
                iconOnly: true
                checkEnabled: false
                minButtonWidth: Style.buttonHeightXS
                buttonPadding: Style.spacingS
                selectionMode: "multi"
                readonly property var groupModel: root.textToggleOptions.map(o => ({
                    "text": o.label,
                    "icon": o.icon,
                    "tooltip": o.label,
                    "key": o.key
                }))
                model: groupModel
                onSelectionChanged: (idx, _selected) => {
                    if (idx >= 0 && idx < root.textToggleOptions.length)
                        root.editorState.toggleTextStyle(root.textToggleOptions[idx].key);
                }

                Binding {
                    target: textStyleGroup
                    property: "currentSelection"
                    value: textStyleGroup.groupModel.filter(o => Boolean(root.editorState[o.key]))
                }
            }

            // Callout sub-options (border width slider)
            Row {
                visible: root.editorState.effectiveTool === "callout"
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.spacingXS

                DIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "border_outer"
                    size: Style.iconSizeSmall
                    color: Style.onSurfaceVariant
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: I18n.tr("Border")
                    font.pixelSize: Style.fontSizeSmall
                    color: Style.onSurfaceVariant
                }

                DSlider {
                    id: calloutBorderSlider
                    anchors.verticalCenter: parent.verticalCenter
                    width: 100
                    minimum: Constants.getToolMeta("callout").borderWidthMin || 1
                    maximum: Constants.getToolMeta("callout").borderWidthMax || 10
                    step: 1
                    onSliderValueChanged: val => {
                        const bw = Math.round(val);
                        root.editorState.calloutBorderWidth = bw;
                        const sel = (root.editorState.pastePreviewActive && root.editorState.copiedStroke)
                            ? root.editorState.copiedStroke
                            : root.editorState.selectedStroke;
                        if (sel && sel.tool === "callout") {
                            sel.borderWidth = bw;
                            root.editorState.requestAnnotationPaintAll();
                        }
                    }

                    Binding {
                        target: calloutBorderSlider
                        property: "value"
                        value: Math.round(root.editorState.calloutBorderWidth)
                        when: !calloutBorderSlider.isDragging
                        restoreMode: Binding.RestoreBindingOrValue
                    }
                }

                NumericText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Math.round(calloutBorderSlider.value) + "px"
                    reserveText: "10px"
                    font.pixelSize: Style.fontSizeSmall
                    font.weight: Style.fontWeightMedium
                    font.features: ({ "tnum": 1 })
                    color: Style.onSurfaceVariant
                }
            }
        }
    }

    // Main tool pill
    StyledRect {
        id: mainPill
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        implicitWidth: toolsRow.implicitWidth + Style.spacingM * 2
        implicitHeight: Style.buttonHeightM
        radius: Style.fullRadius(implicitWidth, implicitHeight)
        color: Style.surfaceContainerHigh
        border.width: root.showBorder ? Style.outlineWidth : 0
        border.color: Style.outlineVariant

        Row {
            id: toolsRow
            anchors.centerIn: parent
            spacing: Style.spacingXS

            Repeater {
                model: root.tools
                delegate: DIconButton {
                    required property var modelData
                    activeFocusOnTab: false
                    iconName: modelData.icon
                    tooltipText: modelData.label
                    checkable: true
                    checked: modelData.id === "crop"
                        ? (root.editorState.currentTool === "crop" && root.editorState.scanMode === "")
                        : (root.editorState.currentTool === modelData.id)
                    variant: checked ? "filled" : "standard"
                    onClicked: {
                        root.editorState.selectTool(modelData.id);
                        root.editorState.focusModalAfterToolbarAction();
                    }
                }
            }

            Rectangle {
                width: Style.dividerWidth
                height: Style.iconSize
                anchors.verticalCenter: parent.verticalCenter
                color: Style.outlineMedium
            }

            DIconButton {
                activeFocusOnTab: false
                iconName: Constants.getToolMeta("colorpicker").icon
                tooltipText: I18n.tr(Constants.getToolMeta("colorpicker").label) + (root.showHints ? " (" + Constants.getToolMeta("colorpicker").shortcut + ")" : "")
                checkable: true
                checked: root.editorState.currentTool === "colorpicker"
                variant: checked ? "filled" : "standard"
                onClicked: {
                    root.editorState.selectTool("colorpicker");
                    root.editorState.focusModalAfterToolbarAction();
                }
            }

            DIconButton {
                enabled: !root.scanBusy
                checkable: true
                checked: root.editorState.scanMode === "scan"
                variant: checked ? "filled" : "standard"
                iconName: "document_scanner"
                tooltipText: root.scanBusy ? I18n.tr("Scanning...") : I18n.tr("Scan QR / Text (Select Region)") + (root.showHints ? " (T)" : "")
                onClicked: root.scanRequested()
            }
        }
    }
}
