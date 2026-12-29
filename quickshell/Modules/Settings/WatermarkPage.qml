pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services
import "../Editor/core/Constants.js" as Constants

SettingsPage {
    id: root

    title: I18n.tr("Watermark")
    subtitle: I18n.tr("Default text watermark placement, opacity, and size")

    SettingsCard {
        leadsPage: true
        title: I18n.tr("Preview")

        SettingsRow {
            title: ""
            description: ""
            paddingV: Style.spacingM

            body: Rectangle {
                id: wmPreviewBox
                readonly property string pos: String(ConfigService.pref("watermarkPosition", "bottom_right"))
                readonly property string wmText: {
                    const t = String(ConfigService.pref("watermarkText", "")).trim();
                    return t !== "" ? t : "{date}";
                }
                readonly property real wmOpacity: Math.max(Constants.watermarkMinOpacity / 100.0, Math.min(Constants.watermarkMaxOpacity / 100.0, Number(ConfigService.pref("watermarkOpacity")) / 100.0))
                readonly property real wmFontPx: Math.max(10, Math.round(height * Number(ConfigService.pref("watermarkScale")) / 100.0 * 1.4))

                width: parent.width
                height: 140
                radius: Style.cornerRadiusL
                color: Style.surfaceContainerHighest
                border.width: Style.layerOutlineWidth
                border.color: Style.outlineMedium
                clip: true

                StyledText {
                    id: wmSampleText
                    readonly property real pad: Style.spacingM
                    text: wmPreviewBox.wmText
                    font.pixelSize: wmPreviewBox.wmFontPx
                    font.weight: Style.fontWeightBold
                    color: ThemeService.contrastLight
                    opacity: wmPreviewBox.wmOpacity
                    x: {
                        if (wmPreviewBox.pos.includes("left")) return pad;
                        if (wmPreviewBox.pos.includes("right")) return parent.width - width - pad;
                        return (parent.width - width) / 2;
                    }
                    y: {
                        if (wmPreviewBox.pos.includes("top")) return pad;
                        if (wmPreviewBox.pos.includes("bottom")) return parent.height - height - pad;
                        return (parent.height - height) / 2;
                    }
                }
            }
        }
    }

    SettingsCard {
        title: I18n.tr("Text Watermark")

        SettingsToggleRow {
            title: I18n.tr("Enable by Default")
            keywords: "watermark enable default toggle"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("watermarkEnabled", false)
            onResetRequested: ConfigService.resetPref("watermarkEnabled")
            checked: ConfigService.pref("watermarkEnabled", false)
            onToggled: val => ConfigService.setPref("watermarkEnabled", val)
        }

        SettingsTextFieldRow {
            labelText: I18n.tr("Watermark Text")
            supportingText: I18n.tr("Supports {user}, {date}, {time}")
            placeholderText: ConfigService.prefDefaults.watermarkText
            keywords: "watermark text stamp user date time"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("watermarkText", ConfigService.prefDefaults.watermarkText)
            onResetRequested: ConfigService.resetPref("watermarkText")
            text: ConfigService.pref("watermarkText", ConfigService.prefDefaults.watermarkText)
            onEditingFinished: val => ConfigService.setPref("watermarkText", val.trim() || ConfigService.prefDefaults.watermarkText)
            onAccepted: val => ConfigService.setPref("watermarkText", val.trim() || ConfigService.prefDefaults.watermarkText)
        }

        SettingsButtonGroupRow {
            title: I18n.tr("Position")
            keywords: "watermark position corner center top bottom left right"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("watermarkPosition", "bottom_right")
            onResetRequested: ConfigService.resetPref("watermarkPosition")
            values: ["top_left", "top_right", "bottom_left", "bottom_right", "center"]
            fallbackValue: "bottom_right"
            model: ["↖", "↗", "↙", "↘", "•"]
            value: ConfigService.pref("watermarkPosition", "bottom_right")
            onValueSelected: val => ConfigService.setPref("watermarkPosition", val)
        }

        SettingsSliderRow {
            title: I18n.tr("Opacity")
            keywords: "watermark opacity transparency"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("watermarkOpacity")
            onResetRequested: ConfigService.resetPref("watermarkOpacity")
            value: Math.round(ConfigService.pref("watermarkOpacity"))
            minimum: Constants.watermarkMinOpacity
            maximum: Constants.watermarkMaxOpacity
            step: 5
            unit: "%"
            onSliderValueChanged: val => ConfigService.setPref("watermarkOpacity", Math.round(val))
        }

        SettingsSliderRow {
            title: I18n.tr("Text Size")
            keywords: "watermark size scale font height"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("watermarkScale")
            onResetRequested: ConfigService.resetPref("watermarkScale")
            value: Math.min(Constants.watermarkMaxScale, Math.max(Constants.watermarkMinScale, Math.round(ConfigService.pref("watermarkScale"))))
            minimum: Constants.watermarkMinScale
            maximum: Constants.watermarkMaxScale
            step: 1
            unit: ""
            onSliderValueChanged: val => ConfigService.setPref("watermarkScale", Math.round(val))
        }
    }
}
