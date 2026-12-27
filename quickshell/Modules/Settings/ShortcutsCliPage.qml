pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.DCommon.Common
import qs.DCommon.Widgets

SettingsPage {
    id: root

    title: I18n.tr("Shortcuts")
    subtitle: I18n.tr("Keyboard shortcuts for tools, editing, and canvas navigation")

    readonly property bool twoColumns: Math.min(root.width - Style.spacingXL * 2, 920) >= 520

    component ShortcutGrid: GridLayout {
        id: grid
        property var items: []

        width: parent ? parent.width : 0
        columns: root.twoColumns ? 2 : 1
        columnSpacing: Style.spacingS
        rowSpacing: Style.spacingS

        Repeater {
            model: grid.items

            delegate: Rectangle {
                id: tile
                required property var modelData
                readonly property string _needle: root.searchQuery.trim().toLowerCase()
                readonly property bool searchMatched: _needle !== ""
                    && (modelData.title + " " + modelData.desc + " " + modelData.keys.join(" ")).toLowerCase().includes(_needle)

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 0
                implicitHeight: tileCol.implicitHeight + Style.spacingM * 2
                radius: Style.groupedListOuterRadius
                color: Style.foregroundColor(Style.cardSurface, Style.isFloatingWindow(root))
                border.width: Style.layerOutlineWidth
                border.color: Style.outlineMedium

                Rectangle {
                    visible: tile.searchMatched
                    anchors.left: parent.left
                    anchors.leftMargin: Style.spacingXS
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: parent.height * 0.52
                    radius: Style.cornerRadiusFull
                    color: Style.primary
                }

                ColumnLayout {
                    id: tileCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Style.spacingM
                    spacing: Style.spacingXS

                    StyledText {
                        Layout.fillWidth: true
                        text: tile.modelData.title
                        font.pixelSize: Style.fontSizeMedium
                        font.weight: Style.fontWeightMedium
                        color: Style.onSurface
                        wrapMode: Text.WordWrap
                    }

                    StyledText {
                        visible: tile.modelData.desc !== ""
                        Layout.fillWidth: true
                        text: tile.modelData.desc
                        font.pixelSize: Style.fontSizeSmall
                        color: Style.onSurfaceVariant
                        wrapMode: Text.WordWrap
                    }

                    Flow {
                        Layout.fillWidth: true
                        Layout.topMargin: Style.spacingXXS
                        spacing: Style.spacingXXS
                        Repeater {
                            model: tile.modelData.keys
                            delegate: DKeycap {
                                required property string modelData
                                text: modelData
                            }
                        }
                    }
                }
            }
        }
    }

    SettingsSectionLabel {
        text: I18n.tr("Tools & Overlays")
        topGap: 0
    }

    ShortcutGrid {
        items: [
            { "title": I18n.tr("Pen / Line / Arrow / Rect"), "desc": "", "keys": ["1", "2", "3", "4"] },
            { "title": I18n.tr("Ellipse / Text / Pixelate / Redact"), "desc": "", "keys": ["Q", "W", "E", "R"] },
            { "title": I18n.tr("Step Stamp / Highlighter / Spotlight / Callout"), "desc": "", "keys": ["A", "S", "D", "Z"] },
            { "title": I18n.tr("Select Tool"), "desc": "", "keys": ["V", "Tab"] },
            { "title": I18n.tr("Color Picker (Copy Hex)"), "desc": "", "keys": ["F"] },
            { "title": I18n.tr("Color Slots 1–8"), "desc": "", "keys": ["Ctrl", "1 2 3 4 Q W E R"] },
            { "title": I18n.tr("Tool Size / Intensity"), "desc": I18n.tr("Scroll adjusts step; Shift+Scroll adjusts ±1"), "keys": ["[", "]"] },
            { "title": I18n.tr("Magnifier Loupe"), "desc": I18n.tr("Hold to inspect pixels"), "keys": ["G"] },
            { "title": I18n.tr("Backdrop Frame"), "desc": "", "keys": ["B"] },
            { "title": I18n.tr("Watermark Overlay"), "desc": "", "keys": ["M"] },
            { "title": I18n.tr("Toggle Annotations"), "desc": "", "keys": ["X"] }
        ]
    }

    SettingsSectionLabel {
        text: I18n.tr("Editing & Text")
    }

    ShortcutGrid {
        items: [
            { "title": I18n.tr("Undo / Redo"), "desc": I18n.tr("Also Ctrl+Shift+Z for redo"), "keys": ["Ctrl", "Z / Y"] },
            { "title": I18n.tr("Bold / Italic / Underline"), "desc": I18n.tr("While editing or selecting text"), "keys": ["Ctrl", "B / I / U"] },
            { "title": I18n.tr("Duplicate Selection"), "desc": "", "keys": ["Ctrl", "D"] },
            { "title": I18n.tr("Copy / Paste Annotation"), "desc": I18n.tr("Paste preview follows cursor"), "keys": ["C"] },
            { "title": I18n.tr("Nudge Selection"), "desc": I18n.tr("Hold Shift for 10px step"), "keys": ["Arrow"] },
            { "title": I18n.tr("Delete Selection"), "desc": I18n.tr("Or middle-click any stroke"), "keys": ["Del / Backspace"] }
        ]
    }

    SettingsSectionLabel {
        text: I18n.tr("Canvas & Export")
    }

    ShortcutGrid {
        items: [
            { "title": I18n.tr("Pan Canvas"), "desc": "", "keys": ["Ctrl + Drag"] },
            { "title": I18n.tr("Move Selected Stroke"), "desc": I18n.tr("Hold Alt to move selected stroke with cursor"), "keys": ["Alt"] },
            { "title": I18n.tr("Peek Original"), "desc": I18n.tr("Hold to hide annotations temporarily"), "keys": ["Space"] },
            { "title": I18n.tr("Zoom In / Out"), "desc": "", "keys": ["Ctrl + Scroll", "+ / -"] },
            { "title": I18n.tr("Reset Zoom"), "desc": "", "keys": ["0", "Ctrl+0"] },
            { "title": I18n.tr("Crop Mode"), "desc": I18n.tr("Hold Shift to constrain 1:1"), "keys": ["Ctrl", "X"] },
            { "title": I18n.tr("Rotate 90° Left / Right"), "desc": "", "keys": ["Ctrl", "← / →"] },
            { "title": I18n.tr("Flip Horizontal / Vertical"), "desc": "", "keys": ["Shift", "H / V"] },
            { "title": I18n.tr("Copy Image"), "desc": "", "keys": ["Ctrl", "C"] },
            { "title": I18n.tr("Save Image"), "desc": "", "keys": ["Ctrl", "S"] },
            { "title": I18n.tr("Pin to Screen"), "desc": "", "keys": ["Ctrl", "F"] },
            { "title": I18n.tr("Open File / Clipboard"), "desc": "", "keys": ["Ctrl", "O / V"] },
            { "title": I18n.tr("History Drawer"), "desc": "", "keys": ["Ctrl", "H"] }
        ]
    }

    SettingsSectionLabel {
        text: I18n.tr("Advanced")
    }

    SettingsRow {
        firstInGroup: true
        lastInGroup: true
        planned: true
        title: I18n.tr("Custom Keybindings")
        keywords: "custom keybindings remap shortcuts reset"
        searchQuery: root.searchQuery

        DButton {
            variant: "outlined"
            buttonHeight: Style.buttonHeightXS
            text: I18n.tr("Reset Defaults")
        }
    }
}
