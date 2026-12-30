pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services
import "../Editor/core/Constants.js" as Constants
import "../Editor/core/PalettePresets.js" as PalettePresets

SettingsPage {
    id: root

    title: I18n.tr("Tools")
    subtitle: I18n.tr("Default tools, shapes, toolbar, and color palette")

    SettingsCard {
        leadsPage: true
        title: I18n.tr("Tools & Defaults")

        SettingsDropdownRow {
            title: I18n.tr("Default Annotation Tool")
            keywords: "default annotation tool select pen line arrow rect ellipse text pixelate redact stamp highlighter spotlight callout crop"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("defaultTool", "arrow")
            onResetRequested: ConfigService.resetPref("defaultTool")
            dropdownWidth: 180
            options: [
                I18n.tr("Select"),
                I18n.tr("Pen"),
                I18n.tr("Line"),
                I18n.tr("Arrow"),
                I18n.tr("Rectangle"),
                I18n.tr("Ellipse"),
                I18n.tr("Text"),
                I18n.tr("Pixelate"),
                I18n.tr("Redact"),
                I18n.tr("Stamp"),
                I18n.tr("Highlighter"),
                I18n.tr("Spotlight"),
                I18n.tr("Callout"),
                I18n.tr("Crop")
            ]
            optionValues: ["select", "pen", "line", "arrow", "rect", "ellipse", "text", "pixelate", "redact", "stamp", "highlighter", "spotlight", "callout", "crop"]
            currentValue: ConfigService.pref("defaultTool", "arrow")
            onValueChanged: value => ConfigService.setPref("defaultTool", value)
        }

        SettingsSliderRow {
            title: I18n.tr("Default Stroke Width")
            keywords: "stroke width thickness size slider"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("defaultStrokeWidth")
            onResetRequested: ConfigService.resetPref("defaultStrokeWidth")
            value: ConfigService.pref("defaultStrokeWidth")
            minimum: Constants.ToolMetadata.pen.min
            maximum: Constants.ToolMetadata.pen.max
            step: Constants.ToolMetadata.pen.step
            unit: "px"
            onSliderValueChanged: val => ConfigService.setPref("defaultStrokeWidth", Math.round(val))
        }

        SettingsSliderRow {
            title: I18n.tr("Pixelate Intensity")
            keywords: "pixelate blur intensity block size"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("defaultPixelateIntensity")
            onResetRequested: ConfigService.resetPref("defaultPixelateIntensity")
            value: ConfigService.pref("defaultPixelateIntensity")
            minimum: Constants.ToolMetadata.pixelate.min
            maximum: Constants.ToolMetadata.pixelate.max
            step: Constants.ToolMetadata.pixelate.step
            unit: "px"
            onSliderValueChanged: val => ConfigService.setPref("defaultPixelateIntensity", Math.round(val))
        }

        SettingsSliderRow {
            title: I18n.tr("Spotlight Opacity")
            keywords: "spotlight dim opacity intensity"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("defaultSpotlightIntensity")
            onResetRequested: ConfigService.resetPref("defaultSpotlightIntensity")
            value: ConfigService.pref("defaultSpotlightIntensity")
            minimum: Constants.ToolMetadata.spotlight.min
            maximum: Constants.ToolMetadata.spotlight.max
            step: Constants.ToolMetadata.spotlight.step
            unit: "%"
            onSliderValueChanged: val => ConfigService.setPref("defaultSpotlightIntensity", Math.round(val))
        }

        SettingsSliderRow {
            title: I18n.tr("Callout Zoom")
            keywords: "callout magnifier zoom factor"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("defaultCalloutZoom")
            onResetRequested: ConfigService.resetPref("defaultCalloutZoom")
            value: ConfigService.pref("defaultCalloutZoom")
            minimum: Constants.ToolMetadata.callout.min
            maximum: Constants.ToolMetadata.callout.max
            step: Constants.ToolMetadata.callout.step
            unit: "%"
            onSliderValueChanged: val => ConfigService.setPref("defaultCalloutZoom", Math.round(val))
        }

        SettingsToggleRow {
            title: I18n.tr("Remember Last Tool & Color")
            keywords: "remember last tool color slot persist"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("rememberToolColor", false)
            onResetRequested: ConfigService.resetPref("rememberToolColor")
            checked: ConfigService.pref("rememberToolColor", false)
            onToggled: val => ConfigService.setPref("rememberToolColor", val)
        }
    }

    SettingsCard {
        title: I18n.tr("Text & Shapes")

        SettingsSliderRow {
            title: I18n.tr("Default Text Font Size")
            keywords: "text font size default"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("defaultTextFontSize")
            onResetRequested: ConfigService.resetPref("defaultTextFontSize")
            value: ConfigService.pref("defaultTextFontSize")
            minimum: Constants.ToolMetadata.text.min
            maximum: Constants.ToolMetadata.text.max
            step: Constants.ToolMetadata.text.step
            unit: "px"
            onSliderValueChanged: val => ConfigService.setPref("defaultTextFontSize", Math.round(val))
        }

        SettingsRow {
            title: I18n.tr("Default Text Style")
            keywords: "text bold italic underline background pill default"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("defaultTextBold", false)
                || ConfigService.isPrefModified("defaultTextItalic", false)
                || ConfigService.isPrefModified("defaultTextUnderline", false)
                || ConfigService.isPrefModified("defaultTextBackground", false)
            onResetRequested: {
                ConfigService.resetPref("defaultTextBold");
                ConfigService.resetPref("defaultTextItalic");
                ConfigService.resetPref("defaultTextUnderline");
                ConfigService.resetPref("defaultTextBackground");
            }

            DButtonGroup {
                id: defaultTextStyleGroup
                readonly property var styleOptions: [
                    { "key": "defaultTextBold", "icon": "format_bold", "text": I18n.tr("Bold") },
                    { "key": "defaultTextItalic", "icon": "format_italic", "text": I18n.tr("Italic") },
                    { "key": "defaultTextUnderline", "icon": "format_underlined", "text": I18n.tr("Underline") },
                    { "key": "defaultTextBackground", "icon": "layers", "text": I18n.tr("Text Background") }
                ]
                readonly property var groupModel: styleOptions.map(o => ({
                    "key": o.key,
                    "icon": o.icon,
                    "text": o.text,
                    "tooltip": o.text
                }))
                size: "small"
                iconOnly: true
                checkEnabled: false
                minButtonWidth: Style.buttonHeightXS
                buttonPadding: Style.spacingS
                selectionMode: "multi"
                model: groupModel
                onSelectionChanged: (idx, selected) => {
                    if (idx >= 0 && idx < styleOptions.length)
                        ConfigService.setPref(styleOptions[idx].key, selected);
                }

                Binding {
                    target: defaultTextStyleGroup
                    property: "currentSelection"
                    value: defaultTextStyleGroup.groupModel.filter(o => Boolean(ConfigService.pref(o.key, false)))
                }
            }
        }

        SettingsToggleRow {
            title: I18n.tr("Round Rectangle Corners")
            keywords: "round rectangle corners sharp rect"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("roundRect", true)
            onResetRequested: ConfigService.resetPref("roundRect")
            checked: ConfigService.pref("roundRect", true)
            onToggled: val => ConfigService.setPref("roundRect", val)
        }

        SettingsToggleRow {
            title: I18n.tr("Round Highlighter Tips")
            keywords: "round highlighter tips cap"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("roundHighlighter", false)
            onResetRequested: ConfigService.resetPref("roundHighlighter")
            checked: ConfigService.pref("roundHighlighter", false)
            onToggled: val => ConfigService.setPref("roundHighlighter", val)
        }

        SettingsToggleRow {
            title: I18n.tr("Stamp Contrast Ring")
            keywords: "stamp outer ring contrast"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("stampOuterRing", false)
            onResetRequested: ConfigService.resetPref("stampOuterRing")
            checked: ConfigService.pref("stampOuterRing", false)
            onToggled: val => ConfigService.setPref("stampOuterRing", val)
        }

        SettingsButtonGroupRow {
            title: I18n.tr("Stamp Format")
            keywords: "stamp counter format numeric alpha roman 1 2 3 a b c"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("stampCounterFormat", "numeric")
            onResetRequested: ConfigService.resetPref("stampCounterFormat")
            values: ["numeric", "alpha", "roman"]
            fallbackValue: "numeric"
            model: ["1, 2, 3", "A, B, C", "I, II, III"]
            value: ConfigService.pref("stampCounterFormat", "numeric")
            onValueSelected: val => ConfigService.setPref("stampCounterFormat", val)
        }
    }

    SettingsCard {
        title: I18n.tr("Toolbar")

        SettingsToggleRow {
            title: I18n.tr("Show Toolbar Border")
            keywords: "show toolbar border outline"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("showToolbarBorder", true)
            onResetRequested: ConfigService.resetPref("showToolbarBorder")
            checked: ConfigService.pref("showToolbarBorder", true)
            onToggled: val => ConfigService.setPref("showToolbarBorder", val)
        }

        SettingsToggleRow {
            title: I18n.tr("Show Shortcut Hints")
            keywords: "shortcut hints tooltips badges"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("showShortcutHints", true)
            onResetRequested: ConfigService.resetPref("showShortcutHints")
            checked: ConfigService.pref("showShortcutHints", true)
            onToggled: val => ConfigService.setPref("showShortcutHints", val)
        }
    }

    SettingsCard {
        id: paletteCard
        title: I18n.tr("Toolbar Palette")

        readonly property string preset: ConfigService.pref("palettePreset", "adaptive")
        readonly property string variant: ConfigService.pref("paletteVariant", "dark")
        readonly property string catFlavor: ConfigService.pref("catppuccinVariant", "mocha")
        readonly property var customSlots: {
            const saved = ConfigService.pref("customPaletteSlots", null);
            return (Array.isArray(saved) && saved.length === 8) ? saved : PalettePresets.DefaultCustomSlots;
        }
        readonly property var resolvedSlots: PalettePresets.resolvePalette(preset, variant, catFlavor, customSlots, Style.primary.toString())
        property int selectedCustomSlot: 0
        readonly property var quickColors: PalettePresets.QuickColors

        function setCustomSlot(index, hex) {
            const next = paletteCard.customSlots.slice();
            next[index] = hex;
            ConfigService.setPref("customPaletteSlots", next);
        }

        SettingsDropdownRow {
            title: I18n.tr("Palette Preset")
            keywords: "palette preset adaptive classic nord dracula gruvbox catppuccin everforest rose pine kanagawa tokyo night synthwave dux violet custom"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("palettePreset", "adaptive")
            onResetRequested: ConfigService.resetPref("palettePreset")
            dropdownWidth: 180
            optionValues: PalettePresets.PresetOrder
            options: PalettePresets.PresetOrder.map(k => I18n.tr(PalettePresets.PresetLabels[k]))
            currentValue: paletteCard.preset
            onValueChanged: val => {
                ConfigService.setConfig({
                    "prefs": ({
                        "palettePreset": val,
                        "colorSource": val === "adaptive" ? "auto" : "preset"
                    })
                }, null);
            }
        }

        SettingsButtonGroupRow {
            visible: PalettePresets.isRegistryPalette(paletteCard.preset)
            title: I18n.tr("Variant")
            keywords: "palette variant dark light"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("paletteVariant", "dark")
            onResetRequested: ConfigService.resetPref("paletteVariant")
            values: ["dark", "light"]
            fallbackValue: "dark"
            model: [I18n.tr("Dark"), I18n.tr("Light")]
            value: paletteCard.variant
            onValueSelected: val => ConfigService.setPref("paletteVariant", val)
        }

        SettingsDropdownRow {
            visible: paletteCard.preset === "catppuccin"
            title: I18n.tr("Flavor")
            keywords: "catppuccin latte frappe macchiato mocha"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("catppuccinVariant", "mocha")
            onResetRequested: ConfigService.resetPref("catppuccinVariant")
            dropdownWidth: 180
            optionValues: ["latte", "frappe", "macchiato", "mocha"]
            options: ["Latte", "Frappé", "Macchiato", "Mocha"]
            currentValue: paletteCard.catFlavor
            onValueChanged: val => ConfigService.setPref("catppuccinVariant", val)
        }

        SettingsRow {
            title: ""
            description: ""
            paddingV: Style.spacingS

            body: Rectangle {
                width: parent.width
                height: Style.buttonHeightS
                radius: Style.cornerRadiusM
                color: Style.surfaceContainer
                border.width: Style.layerOutlineWidth
                border.color: Style.outlineMedium

                Row {
                    anchors.fill: parent
                    anchors.margins: Style.spacingXS
                    spacing: Style.spacingXXS

                    Repeater {
                        model: paletteCard.resolvedSlots
                        delegate: Item {
                            id: slotItem
                            required property int index
                            required property string modelData
                            readonly property bool editable: paletteCard.preset === "custom"
                            readonly property bool isSelected: editable && paletteCard.selectedCustomSlot === index

                            width: (parent.width - Style.spacingXXS * 7) / 8
                            height: parent.height

                            Rectangle {
                                anchors.fill: parent
                                radius: Style.cornerRadiusS
                                color: slotItem.modelData
                                border.width: slotItem.isSelected ? Style.outlineWidthFocused : Style.outlineWidth
                                border.color: slotItem.isSelected ? Style.primary : Style.withAlpha(Style.outline, 0.35)
                            }

                            Rectangle {
                                visible: slotItem.isSelected
                                width: 6
                                height: 6
                                radius: 3
                                color: Style.primary
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: -Style.spacingXXS
                            }

                            MouseArea {
                                anchors.fill: parent
                                enabled: slotItem.editable
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: paletteCard.selectedCustomSlot = slotItem.index
                            }
                        }
                    }
                }
            }
        }

        SettingsRow {
            visible: paletteCard.preset === "custom"
            title: I18n.tr("Slot %1 Color").arg(paletteCard.selectedCustomSlot + 1)
            keywords: "custom slot color swatch"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("customPaletteSlots", null)
            onResetRequested: ConfigService.resetPref("customPaletteSlots")

            Row {
                spacing: Style.spacingXXS
                anchors.verticalCenter: parent.verticalCenter

                Repeater {
                    model: paletteCard.quickColors
                    delegate: DColorButton {
                        required property string modelData
                        implicitWidth: Style.buttonHeightXS
                        implicitHeight: Style.buttonHeightXS
                        swatchColor: modelData
                        selected: (paletteCard.customSlots[paletteCard.selectedCustomSlot] || "").toLowerCase() === modelData.toLowerCase()
                        tooltipText: modelData.toUpperCase()
                        onClicked: paletteCard.setCustomSlot(paletteCard.selectedCustomSlot, modelData)
                    }
                }
            }
        }
    }
}
