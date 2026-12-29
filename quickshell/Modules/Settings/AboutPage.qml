pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

SettingsPage {
    id: root

    title: I18n.tr("About")
    subtitle: I18n.tr("Material 3 Expressive screenshot annotator for the dux desktop")

    property string appVersion: ""

    Component.onCompleted: {
        Backend.call("version", null, res => {
            if (root && res && res.version)
                root.appVersion = String(res.version);
        });
    }

    DCard {
        width: parent ? parent.width : 0
        implicitHeight: cardRow.implicitHeight + Style.spacingL * 2

        RowLayout {
            id: cardRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Style.spacingL
            spacing: Style.spacingL

            AppIconRenderer {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 56
                implicitHeight: 56
                iconValue: "org.duxlabs.annotate"
                iconSize: 56
                fallbackText: "A"
            }

            Column {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: Style.spacingXS

                StyledText {
                    text: "Dux Annotate"
                    font.pixelSize: Style.fontSizeLarge
                    font.weight: Style.fontWeightBold
                    color: Style.onSurface
                }

                StyledText {
                    width: parent.width
                    text: I18n.tr("Standalone Wayland screenshot annotation and markup app built with Quickshell and Go.")
                    font.pixelSize: Style.fontSizeSmall
                    color: Style.onSurfaceVariant
                    wrapMode: Text.WordWrap
                }

                Flow {
                    width: parent.width
                    spacing: Style.spacingS

                    DDetailChip {
                        label: I18n.tr("UI")
                        value: "Quickshell"
                    }

                    DDetailChip {
                        label: I18n.tr("Core")
                        value: "Go"
                    }

                    DDetailChip {
                        label: I18n.tr("Display")
                        value: "Wayland"
                    }
                }
            }
        }
    }

    SettingsSectionLabel {
        text: I18n.tr("Application")
    }

    SettingsRow {
        firstInGroup: true
        lastInGroup: false
        title: I18n.tr("Version")
        description: root.appVersion || "—"
        keywords: "version build release"
        searchQuery: root.searchQuery
    }

    SettingsRow {
        firstInGroup: false
        lastInGroup: false
        title: I18n.tr("Application ID")
        description: "org.duxlabs.annotate"
        keywords: "application id desktop org.duxlabs.annotate"
        searchQuery: root.searchQuery

        DIconButton {
            buttonSize: Style.buttonHeightXS
            iconSize: Style.iconSizeSmall
            width: Style.buttonHeightXS
            iconName: "content_copy"
            tooltipText: I18n.tr("Copy Application ID")
            onClicked: CaptureService.copyText("org.duxlabs.annotate", null)
        }
    }

    SettingsRow {
        firstInGroup: false
        lastInGroup: false
        title: I18n.tr("Capabilities")
        description: I18n.tr("Annotations, blur/redact, backdrop frames, OCR, QR scan, and screen pinning")
        keywords: "capabilities features ocr qr pin blur redact"
        searchQuery: root.searchQuery
    }

    SettingsRow {
        firstInGroup: false
        lastInGroup: true
        title: I18n.tr("License")
        description: "MIT License"
        keywords: "license mit open source"
        searchQuery: root.searchQuery
    }
}
