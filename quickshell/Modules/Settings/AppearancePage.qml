pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

SettingsPage {
    id: root

    title: I18n.tr("Appearance")
    subtitle: I18n.tr("Theme, surface shape, typography, and window opacity")

    SettingsCard {
        leadsPage: true
        title: I18n.tr("Theme")

        SettingsButtonGroupRow {
            title: I18n.tr("Theme Mode")
            keywords: "theme mode auto light dark"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("themeMode", "auto")
            onResetRequested: ConfigService.resetPref("themeMode")
            values: ["auto", "light", "dark"]
            fallbackValue: "auto"
            model: [I18n.tr("Auto"), I18n.tr("Light"), I18n.tr("Dark")]
            value: ConfigService.pref("themeMode", "auto")
            onValueSelected: val => ConfigService.setPref("themeMode", val)
        }
    }

    SettingsCard {
        title: I18n.tr("Interface")

        SettingsButtonGroupRow {
            title: I18n.tr("Interface Style")
            keywords: "interface style expressive classic"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("interfaceStyle", "expressive")
            onResetRequested: ConfigService.resetPref("interfaceStyle")
            values: ["expressive", "classic"]
            fallbackValue: "expressive"
            model: [I18n.tr("Expressive"), I18n.tr("Classic")]
            value: ConfigService.pref("interfaceStyle", "expressive")
            onValueSelected: val => ConfigService.setPref("interfaceStyle", val)
        }

        SettingsSliderRow {
            title: I18n.tr("Corner Rounding")
            keywords: "corner rounding radius shape"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("cornerRounding", 50)
            onResetRequested: ConfigService.resetPref("cornerRounding")
            value: Math.round(ConfigService.pref("cornerRounding", 50))
            minimum: 0
            maximum: 100
            step: 5
            unit: "%"
            onSliderValueChanged: val => ConfigService.setPref("cornerRounding", val)
        }

        SettingsButtonGroupRow {
            title: I18n.tr("Interface Density")
            keywords: "density compact standard padding"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("interfaceDensity", "standard")
            onResetRequested: ConfigService.resetPref("interfaceDensity")
            values: ["compact", "standard"]
            fallbackValue: "standard"
            model: [I18n.tr("Compact"), I18n.tr("Standard")]
            value: ConfigService.pref("interfaceDensity", "standard")
            onValueSelected: val => ConfigService.setPref("interfaceDensity", val)
        }
    }

    SettingsCard {
        title: I18n.tr("Typography")

        SettingsButtonGroupRow {
            title: I18n.tr("Font Source")
            keywords: "font source family typeface dms system"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("fontSource", "auto")
            onResetRequested: ConfigService.resetPref("fontSource")
            values: ["auto", "system"]
            fallbackValue: "auto"
            model: [I18n.tr("Auto"), I18n.tr("System")]
            value: ConfigService.pref("fontSource", "auto")
            onValueSelected: val => ConfigService.setPref("fontSource", val)
        }

        SettingsSliderRow {
            title: I18n.tr("Font Scale")
            keywords: "font scale size text zoom typography"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("fontScale", 100)
            onResetRequested: ConfigService.resetPref("fontScale")
            value: Math.round(ConfigService.pref("fontScale", 100))
            minimum: 80
            maximum: 130
            step: 5
            unit: "%"
            onSliderValueChanged: val => ConfigService.setPref("fontScale", val)
        }
    }

    SettingsCard {
        title: I18n.tr("Windows")

        SettingsSliderRow {
            title: I18n.tr("Window Opacity")
            keywords: "window opacity transparency translucent glass"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("windowOpacity", 100)
            onResetRequested: ConfigService.resetPref("windowOpacity")
            value: Math.round(ConfigService.pref("windowOpacity", 100))
            minimum: 60
            maximum: 100
            step: 5
            unit: "%"
            onSliderValueChanged: val => ConfigService.setPref("windowOpacity", val)
        }

        SettingsToggleRow {
            title: I18n.tr("Background Blur")
            description: I18n.tr("Requires opacity below 100%")
            keywords: "background blur frosted glass compositor"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("backgroundBlur", false)
            onResetRequested: ConfigService.resetPref("backgroundBlur")
            checked: ConfigService.pref("backgroundBlur", false)
            onToggled: val => ConfigService.setPref("backgroundBlur", val)
        }
    }
}
