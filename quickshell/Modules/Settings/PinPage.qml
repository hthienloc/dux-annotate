pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

SettingsPage {
    id: root

    title: I18n.tr("Pin")
    subtitle: I18n.tr("Floating always-on-top window behavior")

    SettingsCard {
        leadsPage: true
        title: I18n.tr("Floating Pin Window")

        SettingsSliderRow {
            title: I18n.tr("Default Pin Opacity")
            keywords: "pin opacity transparency floating window"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("pinOpacity", 100)
            onResetRequested: ConfigService.resetPref("pinOpacity")
            value: ConfigService.pref("pinOpacity", 100)
            minimum: 20
            maximum: 100
            step: 5
            unit: "%"
            onSliderValueChanged: val => ConfigService.setPref("pinOpacity", Math.round(val))
        }

        SettingsToggleRow {
            title: I18n.tr("Always on Top")
            keywords: "always on top floating pin layer"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("pinAlwaysOnTop", true)
            onResetRequested: ConfigService.resetPref("pinAlwaysOnTop")
            checked: ConfigService.pref("pinAlwaysOnTop", true)
            onToggled: val => ConfigService.setPref("pinAlwaysOnTop", val)
        }
    }

    SettingsCard {
        title: I18n.tr("Size & Placement")

        SettingsDropdownRow {
            title: I18n.tr("Spawn Position")
            keywords: "spawn position corner top right left bottom center"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("pinSpawnPosition", "top-right")
            onResetRequested: ConfigService.resetPref("pinSpawnPosition")
            dropdownWidth: 180
            options: [
                I18n.tr("Top Left"),
                I18n.tr("Top"),
                I18n.tr("Top Right"),
                I18n.tr("Left"),
                I18n.tr("Center"),
                I18n.tr("Right"),
                I18n.tr("Bottom Left"),
                I18n.tr("Bottom"),
                I18n.tr("Bottom Right")
            ]
            optionValues: ["top-left", "top", "top-right", "left", "center", "right", "bottom-left", "bottom", "bottom-right"]
            currentValue: ConfigService.pref("pinSpawnPosition", "top-right")
            onValueChanged: value => ConfigService.setPref("pinSpawnPosition", value)
        }

        SettingsSliderRow {
            title: I18n.tr("Initial Width")
            keywords: "initial width size pin window"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("pinInitialWidth", 400)
            onResetRequested: ConfigService.resetPref("pinInitialWidth")
            value: ConfigService.pref("pinInitialWidth", 400)
            minimum: 100
            maximum: 2000
            step: 10
            unit: "px"
            onSliderValueChanged: val => ConfigService.setPref("pinInitialWidth", Math.round(val))
        }

        SettingsSliderRow {
            title: I18n.tr("Max Height")
            keywords: "max height limit tall screenshot pin window"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("pinMaxHeight", 0)
            onResetRequested: ConfigService.resetPref("pinMaxHeight")
            value: ConfigService.pref("pinMaxHeight", 0)
            minimum: 0
            maximum: 2000
            step: 50
            unit: "px"
            onSliderValueChanged: val => ConfigService.setPref("pinMaxHeight", Math.round(val))
        }

        SettingsSliderRow {
            title: I18n.tr("Edge Spacing")
            keywords: "edge spacing margin screen pin"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("pinEdgeSpacing", 8)
            onResetRequested: ConfigService.resetPref("pinEdgeSpacing")
            value: ConfigService.pref("pinEdgeSpacing", 8)
            minimum: 0
            maximum: 100
            step: 5
            unit: "px"
            onSliderValueChanged: val => ConfigService.setPref("pinEdgeSpacing", Math.round(val))
        }

        SettingsSliderRow {
            title: I18n.tr("Border Width")
            keywords: "border width frame pin"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("pinBorderWidth", 2)
            onResetRequested: ConfigService.resetPref("pinBorderWidth")
            value: ConfigService.pref("pinBorderWidth", 2)
            minimum: 0
            maximum: 20
            step: 1
            unit: "px"
            onSliderValueChanged: val => ConfigService.setPref("pinBorderWidth", Math.round(val))
        }

        SettingsDropdownRow {
            title: I18n.tr("Border Color")
            keywords: "border color outline primary transparent pin"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("pinBorderColor", "outlineVariant")
            onResetRequested: ConfigService.resetPref("pinBorderColor")
            dropdownWidth: 180
            options: [I18n.tr("Outline"), I18n.tr("Primary"), I18n.tr("Surface"), I18n.tr("Transparent")]
            optionValues: ["outlineVariant", "primary", "surfaceContainerHighest", "transparent"]
            currentValue: ConfigService.pref("pinBorderColor", "outlineVariant")
            onValueChanged: val => ConfigService.setPref("pinBorderColor", val)
        }

        SettingsToggleRow {
            title: I18n.tr("Transparent Background")
            keywords: "transparent background alpha pin"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("pinTransparentBg", true)
            onResetRequested: ConfigService.resetPref("pinTransparentBg")
            checked: ConfigService.pref("pinTransparentBg", true)
            onToggled: val => ConfigService.setPref("pinTransparentBg", val)
        }

        SettingsToggleRow {
            title: I18n.tr("Auto-Tiling")
            keywords: "auto tiling minimize stack pins"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("pinAutoTile", false)
            onResetRequested: ConfigService.resetPref("pinAutoTile")
            checked: ConfigService.pref("pinAutoTile", false)
            onToggled: val => ConfigService.setPref("pinAutoTile", val)
        }
    }

    SettingsCard {
        title: I18n.tr("Auto-Minimize")

        SettingsToggleRow {
            title: I18n.tr("Auto-Minimize")
            keywords: "auto minimize pill collapse idle"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("pinAutoMinimize", false)
            onResetRequested: ConfigService.resetPref("pinAutoMinimize")
            checked: ConfigService.pref("pinAutoMinimize", false)
            onToggled: val => ConfigService.setPref("pinAutoMinimize", val)
        }

        SettingsSliderRow {
            title: I18n.tr("Minimize Delay")
            keywords: "minimize delay timeout ms"
            searchQuery: root.searchQuery
            enabled: ConfigService.pref("pinAutoMinimize", false)
            modified: ConfigService.isPrefModified("pinMinimizeDelay", 3000)
            onResetRequested: ConfigService.resetPref("pinMinimizeDelay")
            value: ConfigService.pref("pinMinimizeDelay", 3000)
            minimum: 500
            maximum: 10000
            step: 100
            unit: "ms"
            onSliderValueChanged: val => ConfigService.setPref("pinMinimizeDelay", Math.round(val))
        }
    }
}
