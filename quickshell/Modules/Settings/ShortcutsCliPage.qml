pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.DCommon.Common
import qs.DCommon.Widgets
import "ShortcutsData.js" as ShortcutsData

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

    readonly property var sections: ShortcutsData.sections(I18n)

    Repeater {
        model: root.sections

        delegate: Column {
            id: secCol
            required property int index
            required property var modelData
            width: parent ? parent.width : 0
            spacing: Style.groupedListGap

            SettingsSectionLabel {
                text: secCol.modelData.section
                topGap: secCol.index === 0 ? 0 : Style.spacingM
            }

            ShortcutGrid {
                items: secCol.modelData.items.map(it => ({
                    "title": it.label,
                    "desc": it.desc,
                    "keys": it.keys
                }))
            }
        }
    }
}
