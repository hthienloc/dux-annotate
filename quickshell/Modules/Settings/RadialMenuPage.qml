pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services
import "../Editor/core/Constants.js" as Constants
import "../Editor/core/PalettePresets.js" as PalettePresets

SettingsPage {
    id: root

    title: I18n.tr("Radial Menu")
    subtitle: I18n.tr("Quick-access right-click wheel presets and hover behavior")

    property int activeSlot: 0

    readonly property var quickColors: ["primary"].concat(PalettePresets.QuickColors)

    readonly property var defaultPresets: {
        const tools = Constants.defaultRadialTools || [];
        const colors = Constants.defaultRadialColors || [];
        const list = [];
        for (let i = 0; i < Constants.defaultRadialTools.length; i++) {
            const toolId = tools[i] || "pen";
            const meta = Constants.getToolMeta(toolId);
            list.push({
                "tool": toolId,
                "color": colors[i] || "primary",
                "thickness": meta ? meta.defaultValue : 8
            });
        }
        return list;
    }

    readonly property var presets: {
        const saved = ConfigService.pref("radialPresets", null);
        if (Array.isArray(saved) && saved.length === Constants.defaultRadialTools.length)
            return saved;
        return root.defaultPresets;
    }

    readonly property var activePreset: root.presets[root.activeSlot] || { "tool": "pen", "color": "primary", "thickness": 8 }
    readonly property var activeToolMeta: Constants.getToolMeta(root.activePreset.tool || "pen")
    readonly property bool activeToolHasSize: root.activePreset.tool !== "none" && root.activeToolMeta && root.activeToolMeta.max > root.activeToolMeta.min

    function updatePreset(index, patch) {
        const next = [];
        for (let i = 0; i < root.presets.length; i++) {
            const p = root.presets[i] || { "tool": "pen", "color": "primary", "thickness": 8 };
            next.push(i === index ? Object.assign({}, p, patch) : Object.assign({}, p));
        }
        ConfigService.setPref("radialPresets", next);
    }

    function selectTool(toolId) {
        const meta = Constants.getToolMeta(toolId);
        const curThick = Number(root.activePreset.thickness);
        const patch = { "tool": toolId };
        if (meta && (isNaN(curThick) || curThick < meta.min || curThick > meta.max))
            patch.thickness = meta.defaultValue;
        root.updatePreset(root.activeSlot, patch);
    }

    function resetPresets() {
        ConfigService.resetPref("radialPresets");
    }

    SettingsCard {
        leadsPage: true
        title: I18n.tr("Presets")

        SettingsNoteRow {
            text: I18n.tr("Hover or click a sector in the wheel to edit its tool, color, and size. Right-click in the editor to open the radial menu.")
        }

        SettingsRow {
            title: ""
            description: ""
            paddingV: Style.spacingL

            body: Item {
                width: parent.width
                height: preview.implicitHeight

                RadialMenuPreview {
                    id: preview
                    anchors.horizontalCenter: parent.horizontalCenter
                    presets: root.presets
                    activeIndex: root.activeSlot
                    menuOpacity: ConfigService.pref("radialOpacity", 100) / 100.0
                    onActiveIndexChanged: root.activeSlot = activeIndex
                }
            }
        }

        SettingsDropdownRow {
            title: I18n.tr("Preset %1 Tool").arg(root.activeSlot + 1)
            keywords: "radial preset tool pen line arrow rect ellipse text pixelate redact stamp highlighter spotlight callout eraser none"
            searchQuery: root.searchQuery
            dropdownWidth: 180
            options: [
                I18n.tr("Disabled"),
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
                I18n.tr("Eraser")
            ]
            optionValues: ["none", "pen", "line", "arrow", "rect", "ellipse", "text", "pixelate", "redact", "stamp", "highlighter", "spotlight", "callout", "eraser"]
            currentValue: root.activePreset.tool || "pen"
            onValueChanged: val => root.selectTool(val)
        }

        SettingsRow {
            visible: root.activePreset.tool !== "none"
            title: I18n.tr("Color")
            keywords: "radial preset color swatch primary hex"
            searchQuery: root.searchQuery

            Row {
                spacing: Style.spacingXXS
                anchors.verticalCenter: parent.verticalCenter

                Repeater {
                    model: root.quickColors
                    delegate: DColorButton {
                        required property string modelData
                        implicitWidth: Style.buttonHeightXS
                        implicitHeight: Style.buttonHeightXS
                        swatchColor: modelData === "primary" ? Style.primary : modelData
                        selected: (root.activePreset.color || "primary").toLowerCase() === modelData.toLowerCase()
                        tooltipText: modelData === "primary" ? I18n.tr("Theme Primary") : modelData
                        onClicked: root.updatePreset(root.activeSlot, { "color": modelData })
                    }
                }
            }
        }

        SettingsSliderRow {
            visible: root.activeToolHasSize
            title: I18n.tr("Size / Intensity")
            keywords: "radial preset thickness size intensity"
            searchQuery: root.searchQuery
            value: {
                const v = Number(root.activePreset.thickness);
                const meta = root.activeToolMeta;
                if (!meta)
                    return 8;
                return isNaN(v) ? meta.defaultValue : Math.max(meta.min, Math.min(meta.max, v));
            }
            minimum: root.activeToolMeta ? root.activeToolMeta.min : 1
            maximum: root.activeToolMeta ? root.activeToolMeta.max : 40
            step: root.activeToolMeta ? (root.activeToolMeta.step || 1) : 1
            unit: root.activeToolMeta ? (root.activeToolMeta.unit || "px") : "px"
            onSliderValueChanged: val => root.updatePreset(root.activeSlot, { "thickness": Math.round(val) })
        }

        SettingsRow {
            title: I18n.tr("Reset All Presets")
            keywords: "reset radial presets defaults"
            searchQuery: root.searchQuery

            DButton {
                variant: "outlined"
                buttonHeight: Style.buttonHeightXS
                enabled: ConfigService.isPrefModified("radialPresets", null)
                text: I18n.tr("Reset Defaults")
                onClicked: root.resetPresets()
            }
        }
    }

    SettingsCard {
        title: I18n.tr("Behavior")

        SettingsSliderRow {
            title: I18n.tr("Menu Opacity")
            keywords: "radial menu opacity transparency right click"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("radialOpacity", 100)
            onResetRequested: ConfigService.resetPref("radialOpacity")
            value: ConfigService.pref("radialOpacity", 100)
            minimum: 10
            maximum: 100
            step: 5
            unit: "%"
            onSliderValueChanged: val => ConfigService.setPref("radialOpacity", Math.round(val))
        }

        SettingsToggleRow {
            title: I18n.tr("Trigger on Hover")
            keywords: "radial menu hover trigger"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("radialHoverTrigger", true)
            onResetRequested: ConfigService.resetPref("radialHoverTrigger")
            checked: ConfigService.pref("radialHoverTrigger", true)
            onToggled: val => ConfigService.setPref("radialHoverTrigger", val)
        }

        SettingsSliderRow {
            visible: ConfigService.pref("radialHoverTrigger", true)
            title: I18n.tr("Hover Trigger Delay")
            keywords: "radial menu hover delay ms"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("radialHoverDelay", 220)
            onResetRequested: ConfigService.resetPref("radialHoverDelay")
            value: ConfigService.pref("radialHoverDelay", 220)
            minimum: 100
            maximum: 500
            step: 10
            unit: "ms"
            onSliderValueChanged: val => ConfigService.setPref("radialHoverDelay", Math.round(val))
        }
    }
}
