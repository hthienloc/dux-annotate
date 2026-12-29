pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services
import "../Editor/core/Constants.js" as Constants

SettingsPage {
    id: root

    title: I18n.tr("Tools")
    subtitle: I18n.tr("Default annotation tools, shapes, and toolbar behavior")

    SettingsCard {
        leadsPage: true
        title: I18n.tr("Tools & Defaults")

        SettingsDropdownRow {
            title: I18n.tr("Default Annotation Tool")
            keywords: "default annotation tool select pen line arrow rect ellipse text pixelate redact stamp highlighter spotlight callout eraser crop"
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
                I18n.tr("Eraser"),
                I18n.tr("Crop")
            ]
            optionValues: ["select", "pen", "line", "arrow", "rect", "ellipse", "text", "pixelate", "redact", "stamp", "highlighter", "spotlight", "callout", "eraser", "crop"]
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
}
