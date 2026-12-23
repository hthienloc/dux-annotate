pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

SettingsPage {
    id: root

    title: I18n.tr("Motion & Accessibility")
    subtitle: I18n.tr("Animations, ripples, focus rings, and readability")

    SettingsCard {
        leadsPage: true
        title: I18n.tr("Motion")

        SettingsButtonGroupRow {
            title: I18n.tr("Spring Feel")
            keywords: "spring feel bounce animation motion"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("springFeel", 1)
            onResetRequested: ConfigService.resetPref("springFeel")
            values: [0, 1, 2]
            fallbackValue: 1
            model: [I18n.tr("Smooth"), I18n.tr("Balanced"), I18n.tr("Playful")]
            value: ConfigService.pref("springFeel", 1)
            onValueSelected: val => ConfigService.setPref("springFeel", val)
        }

        SettingsToggleRow {
            title: I18n.tr("Ripple Effects")
            keywords: "ripple effects animation click feedback"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("rippleEffects", true)
            onResetRequested: ConfigService.resetPref("rippleEffects")
            checked: ConfigService.pref("rippleEffects", true)
            onToggled: val => ConfigService.setPref("rippleEffects", val)
        }
    }

    SettingsCard {
        title: I18n.tr("Accessibility")

        SettingsToggleRow {
            title: I18n.tr("Reduce Motion")
            keywords: "reduce motion accessibility animations"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("reduceMotion", false)
            onResetRequested: ConfigService.resetPref("reduceMotion")
            checked: ConfigService.pref("reduceMotion", false)
            onToggled: val => ConfigService.setPref("reduceMotion", val)
        }

        SettingsToggleRow {
            title: I18n.tr("Focus Ring")
            keywords: "focus ring keyboard outline accessibility"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("focusRing", true)
            onResetRequested: ConfigService.resetPref("focusRing")
            checked: ConfigService.pref("focusRing", true)
            onToggled: val => ConfigService.setPref("focusRing", val)
        }

        SettingsToggleRow {
            title: I18n.tr("Scrollbars")
            keywords: "scrollbars scrolling list"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("scrollbars", true)
            onResetRequested: ConfigService.resetPref("scrollbars")
            checked: ConfigService.pref("scrollbars", true)
            onToggled: val => ConfigService.setPref("scrollbars", val)
        }

        SettingsToggleRow {
            title: I18n.tr("Toggle Indicators")
            keywords: "toggle indicators check x switch accessibility"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("toggleIndicators", true)
            onResetRequested: ConfigService.resetPref("toggleIndicators")
            checked: ConfigService.pref("toggleIndicators", true)
            onToggled: val => ConfigService.setPref("toggleIndicators", val)
        }
    }
}
