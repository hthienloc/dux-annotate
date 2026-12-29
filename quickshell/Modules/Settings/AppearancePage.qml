pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services
import "../Editor/core/PalettePresets.js" as PalettePresets

SettingsPage {
    id: root

    title: I18n.tr("Appearance")
    subtitle: I18n.tr("Theme, palette, surface shape, typography, and window opacity")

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

        SettingsButtonGroupRow {
            title: I18n.tr("Color Source")
            keywords: "color source palette dms preset accent"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("colorSource", "auto")
            onResetRequested: ConfigService.resetPref("colorSource")
            values: ["auto", "preset"]
            fallbackValue: "auto"
            model: [I18n.tr("Auto (DMS)"), I18n.tr("Preset")]
            value: ConfigService.pref("colorSource", "auto")
            onValueSelected: val => ConfigService.setPref("colorSource", val)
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

        SettingsNoteRow {
            text: I18n.tr("Pick a palette preset for the 8 toolbar color slots, or select Custom to edit individual slots.")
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
            onValueChanged: val => ConfigService.setPref("palettePreset", val)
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
            title: I18n.tr("Catppuccin Variant")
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
            paddingV: Style.spacingM

            body: Grid {
                width: parent.width
                columns: 4
                columnSpacing: Style.spacingS
                rowSpacing: Style.spacingS

                Repeater {
                    model: paletteCard.resolvedSlots
                    delegate: Rectangle {
                        id: slotItem
                        required property int index
                        required property string modelData
                        readonly property bool isSelected: paletteCard.preset === "custom" && paletteCard.selectedCustomSlot === index

                        width: (parent.width - Style.spacingS * 3) / 4
                        height: 44
                        radius: Style.cornerRadiusM
                        color: isSelected ? Style.withAlpha(Style.primary, 0.14) : Style.surfaceContainerHigh
                        border.width: isSelected ? 2 : 1
                        border.color: isSelected ? Style.primary : Style.withAlpha(Style.outline, 0.25)

                        Row {
                            anchors.centerIn: parent
                            spacing: Style.spacingXS

                            DColorSwatch {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 22
                                height: 22
                                swatchColor: slotItem.modelData
                                ringColor: Style.outlineVariant
                            }

                            Column {
                                anchors.verticalCenter: parent.verticalCenter

                                StyledText {
                                    text: I18n.tr("Slot %1").arg(slotItem.index + 1)
                                    font.pixelSize: Style.fontSizeXSmall
                                    font.weight: Style.fontWeightMedium
                                    color: Style.onSurface
                                }

                                StyledText {
                                    text: slotItem.modelData.toUpperCase()
                                    font.pixelSize: Style.fontSizeXSmall
                                    color: Style.onSurfaceVariant
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            enabled: paletteCard.preset === "custom"
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: paletteCard.selectedCustomSlot = slotItem.index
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
