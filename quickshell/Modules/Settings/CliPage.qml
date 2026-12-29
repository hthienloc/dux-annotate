pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

SettingsPage {
    id: root

    title: I18n.tr("CLI & IPC")
    subtitle: I18n.tr("Copy-ready screenshot pipelines, daemon control, and IPC commands")

    component CommandCard: SettingsCard {
        id: card
        property var commands: []

        Repeater {
            model: card.commands

            delegate: DListRow {
                id: cmdRow
                required property int index
                required property var modelData
                property bool copied: false

                readonly property string _needle: root.searchQuery.trim().toLowerCase()
                readonly property bool searchMatched: _needle !== "" && (modelData.label + " " + modelData.cmd).toLowerCase().includes(_needle)

                width: parent ? parent.width : 0
                firstInGroup: index === 0
                lastInGroup: index === card.commands.length - 1
                implicitHeight: Style.listItemTwoLineHeight

                Timer {
                    id: copiedTimer
                    interval: 1500
                    onTriggered: cmdRow.copied = false
                }

                Rectangle {
                    visible: cmdRow.searchMatched
                    anchors.left: parent.left
                    anchors.leftMargin: Style.spacingXS
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3
                    height: parent.height * 0.52
                    radius: Style.cornerRadiusFull
                    color: Style.primary
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: Style.spacingL + Style.spacingXS
                    anchors.rightMargin: Style.spacingL
                    spacing: Style.spacingM

                    Column {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: Style.spacingXXS

                        StyledText {
                            width: parent.width
                            text: cmdRow.modelData.label
                            font.pixelSize: Style.fontSizeSmall
                            color: Style.onSurfaceVariant
                        }

                        StyledText {
                            width: parent.width
                            text: cmdRow.modelData.cmd
                            font.family: Style.monoFontFamily
                            font.pixelSize: Style.fontSizeSmall
                            wrapMode: Text.NoWrap
                            elide: Text.ElideRight
                            color: Style.onSurface
                        }
                    }

                    DIconButton {
                        Layout.alignment: Qt.AlignVCenter
                        buttonSize: Style.buttonHeightXS
                        iconSize: Style.iconSizeSmall
                        width: Style.buttonHeightXS
                        iconName: cmdRow.copied ? "check" : "content_copy"
                        iconColor: cmdRow.copied ? Style.primary : Style.onSurfaceVariant
                        tooltipText: cmdRow.copied ? I18n.tr("Copied!") : I18n.tr("Copy command")
                        onClicked: {
                            CaptureService.copyText(cmdRow.modelData.cmd, res => {
                                if (!res || !res.error) {
                                    cmdRow.copied = true;
                                    copiedTimer.restart();
                                }
                            });
                        }
                    }
                }
            }
        }
    }

    CommandCard {
        leadsPage: true
        title: I18n.tr("Screenshot Pipelines")
        commands: [
            { "label": I18n.tr("DMS Region → Editor"), "cmd": "dms screenshot region --stdout | dux-annotate -" },
            { "label": I18n.tr("DMS Fullscreen → Editor"), "cmd": "dms screenshot full --stdout | dux-annotate -" },
            { "label": I18n.tr("DMS Window → Editor"), "cmd": "dms screenshot window --stdout | dux-annotate -" },
            { "label": I18n.tr("DMS Region → Pin"), "cmd": "dms screenshot region --stdout | dux-annotate pin -" },
            { "label": I18n.tr("DMS Fullscreen → Pin"), "cmd": "dms screenshot full --stdout | dux-annotate pin -" },
            { "label": I18n.tr("Grim + Slurp → Editor"), "cmd": "grim -g \"$(slurp)\" - | dux-annotate -" },
            { "label": I18n.tr("Grim + Slurp → Pin"), "cmd": "grim -g \"$(slurp)\" - | dux-annotate pin -" },
            { "label": I18n.tr("Grim Fullscreen → Editor"), "cmd": "grim - | dux-annotate -" }
        ]
    }

    CommandCard {
        title: I18n.tr("App Control")
        commands: [
            { "label": I18n.tr("Show Window"), "cmd": "dux-annotate" },
            { "label": I18n.tr("Open Image File"), "cmd": "dux-annotate open /path/to/image.png" },
            { "label": I18n.tr("Open Image From Stdin"), "cmd": "dux-annotate open -" },
            { "label": I18n.tr("Pin Image File"), "cmd": "dux-annotate pin /path/to/image.png" },
            { "label": I18n.tr("Pin Image From Stdin"), "cmd": "dux-annotate pin -" },
            { "label": I18n.tr("Restart Background Daemon"), "cmd": "dux-annotate restart" },
            { "label": I18n.tr("Stop Background Daemon"), "cmd": "dux-annotate kill" },
            { "label": I18n.tr("Show Version"), "cmd": "dux-annotate version" }
        ]
    }

    CommandCard {
        title: I18n.tr("IPC Commands")
        commands: [
            { "label": I18n.tr("Pin Image File"), "cmd": "dux-annotate ipc pin.open path=/path/to/image.png" },
            { "label": I18n.tr("Pin From Clipboard"), "cmd": "dux-annotate ipc pin.openClipboard" },
            { "label": I18n.tr("Get Active Pin Insets"), "cmd": "dux-annotate ipc pin.insets" },
            { "label": I18n.tr("Get Editor State"), "cmd": "dux-annotate ipc editor.get" },
            { "label": I18n.tr("Open From Clipboard"), "cmd": "dux-annotate ipc editor.openClipboard" },
            { "label": I18n.tr("Scan QR / OCR (Auto)"), "cmd": "dux-annotate ipc tools.scan srcPath=/path/to/image.png" },
            { "label": I18n.tr("Run OCR Only"), "cmd": "dux-annotate ipc tools.ocr srcPath=/path/to/image.png" },
            { "label": I18n.tr("Scan QR Only"), "cmd": "dux-annotate ipc tools.qr srcPath=/path/to/image.png" },
            { "label": I18n.tr("Show Window"), "cmd": "dux-annotate ipc ui.show" },
            { "label": I18n.tr("Hide Window"), "cmd": "dux-annotate ipc ui.hide" },
            { "label": I18n.tr("Toggle Window"), "cmd": "dux-annotate ipc ui.toggle" },
            { "label": I18n.tr("Quit Daemon"), "cmd": "dux-annotate ipc ui.quit" },
            { "label": I18n.tr("Get Current Config"), "cmd": "dux-annotate ipc config.get" },
            { "label": I18n.tr("Enable Close on Copy"), "cmd": "dux-annotate ipc config.set closeOnCopy=true" },
            { "label": I18n.tr("Get Theme Palette"), "cmd": "dux-annotate ipc theme.get" },
            { "label": I18n.tr("List History"), "cmd": "dux-annotate ipc history.list" },
            { "label": I18n.tr("Delete History Item"), "cmd": "dux-annotate ipc history.delete id=<id>" },
            { "label": I18n.tr("Clear History"), "cmd": "dux-annotate ipc history.clear" }
        ]
    }
}
