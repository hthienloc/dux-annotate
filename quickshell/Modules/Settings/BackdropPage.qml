pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

SettingsPage {
    id: root

    title: I18n.tr("Backdrop & Canvas")
    subtitle: I18n.tr("Default frame padding, radius, shadow, gradient angle, and guides")

    SettingsCard {
        leadsPage: true
        title: I18n.tr("Preview")

        SettingsRow {
            title: ""
            description: ""
            paddingV: Style.spacingM

            body: Rectangle {
                id: backdropPreviewBox
                readonly property string mode: ConfigService.pref("defaultBackdropMode")
                readonly property real padPx: Math.round(ConfigService.pref("defaultBackdropPadding") * 2.4)
                readonly property real radPx: Math.round(ConfigService.pref("defaultBackdropRadius") * 1.6)
                readonly property real shadowPct: Math.max(0, Math.min(1, ConfigService.pref("defaultBackdropShadow") / 100.0))

                readonly property real angleDeg: Math.round(Number(ConfigService.pref("defaultBackdropAngle")))

                width: parent.width
                height: 150
                radius: Style.cornerRadiusL
                color: mode === "solid" ? Style.primaryContainer : "transparent"
                clip: true

                Shape {
                    id: gradShape
                    anchors.fill: parent
                    visible: backdropPreviewBox.mode === "gradient"
                    readonly property real rad: backdropPreviewBox.angleDeg * Math.PI / 180
                    readonly property real dx: Math.cos(rad)
                    readonly property real dy: Math.sin(rad)

                    ShapePath {
                        strokeColor: "transparent"
                        strokeWidth: 0
                        fillGradient: LinearGradient {
                            x1: gradShape.width * (0.5 - 0.5 * gradShape.dx)
                            y1: gradShape.height * (0.5 - 0.5 * gradShape.dy)
                            x2: gradShape.width * (0.5 + 0.5 * gradShape.dx)
                            y2: gradShape.height * (0.5 + 0.5 * gradShape.dy)
                            GradientStop { position: 0.0; color: Style.primary }
                            GradientStop { position: 1.0; color: Style.tertiary }
                        }
                        PathLine { x: 0; y: 0 }
                        PathLine { x: backdropPreviewBox.width; y: 0 }
                        PathLine { x: backdropPreviewBox.width; y: backdropPreviewBox.height }
                        PathLine { x: 0; y: backdropPreviewBox.height }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: Math.min(44, backdropPreviewBox.padPx)
                    radius: backdropPreviewBox.radPx
                    color: Style.surfaceContainerHigh
                    border.width: Style.layerOutlineWidth
                    border.color: Style.withAlpha(Style.outline, 0.35)

                    ElevationShadow {
                        anchors.fill: parent
                        z: -1
                        visible: backdropPreviewBox.shadowPct > 0
                        level: Math.max(1, Math.round(backdropPreviewBox.shadowPct * 5))
                        targetColor: parent.color
                        targetRadius: parent.radius
                    }

                    Row {
                        anchors.centerIn: parent
                        spacing: Style.spacingS

                        DIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "image"
                            size: Style.iconSize
                            color: Style.onSurfaceVariant
                        }

                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: I18n.tr("Sample Screenshot")
                            font.pixelSize: Style.fontSizeSmall
                            color: Style.onSurfaceVariant
                        }
                    }
                }
            }
        }
    }

    SettingsCard {
        title: I18n.tr("Frame & Backdrop")

        SettingsButtonGroupRow {
            title: I18n.tr("Default Backdrop Mode")
            keywords: "backdrop frame gradient solid"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("defaultBackdropMode", "gradient")
            onResetRequested: ConfigService.resetPref("defaultBackdropMode")
            values: ["solid", "gradient"]
            fallbackValue: "gradient"
            model: [I18n.tr("Solid"), I18n.tr("Gradient")]
            value: ConfigService.pref("defaultBackdropMode", "gradient")
            onValueSelected: val => ConfigService.setPref("defaultBackdropMode", val)
        }

        SettingsSliderRow {
            title: I18n.tr("Backdrop Padding")
            keywords: "backdrop frame padding margin"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("defaultBackdropPadding", 5)
            onResetRequested: ConfigService.resetPref("defaultBackdropPadding")
            value: ConfigService.pref("defaultBackdropPadding", 5)
            minimum: 0
            maximum: 10
            step: 1
            unit: ""
            onSliderValueChanged: val => ConfigService.setPref("defaultBackdropPadding", Math.round(val))
        }

        SettingsSliderRow {
            title: I18n.tr("Backdrop Corner Radius")
            keywords: "backdrop frame corner radius round"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("defaultBackdropRadius", 2)
            onResetRequested: ConfigService.resetPref("defaultBackdropRadius")
            value: ConfigService.pref("defaultBackdropRadius", 2)
            minimum: 0
            maximum: 10
            step: 1
            unit: ""
            onSliderValueChanged: val => ConfigService.setPref("defaultBackdropRadius", Math.round(val))
        }

        SettingsSliderRow {
            title: I18n.tr("Backdrop Shadow Strength")
            keywords: "backdrop shadow strength elevation"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("defaultBackdropShadow", 50)
            onResetRequested: ConfigService.resetPref("defaultBackdropShadow")
            value: ConfigService.pref("defaultBackdropShadow", 50)
            minimum: 0
            maximum: 100
            step: 10
            unit: "%"
            onSliderValueChanged: val => ConfigService.setPref("defaultBackdropShadow", Math.round(val))
        }

        SettingsButtonGroupRow {
            title: I18n.tr("Gradient Angle")
            keywords: "backdrop gradient angle degrees direction"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("defaultBackdropAngle")
            onResetRequested: ConfigService.resetPref("defaultBackdropAngle")
            values: ["0", "45", "90", "135"]
            fallbackValue: "45"
            model: ["→", "↘", "↓", "↙"]
            value: String(Math.round(ConfigService.pref("defaultBackdropAngle")))
            onValueSelected: val => ConfigService.setPref("defaultBackdropAngle", Number(val))
        }

        SettingsToggleRow {
            title: I18n.tr("Auto-Apply Backdrop")
            keywords: "backdrop auto apply padding radius shadow"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("autoApplyBackdrop", false)
            onResetRequested: ConfigService.resetPref("autoApplyBackdrop")
            checked: ConfigService.pref("autoApplyBackdrop", false)
            onToggled: val => ConfigService.setPref("autoApplyBackdrop", val)
        }
    }

    SettingsCard {
        title: I18n.tr("Canvas")

        SettingsToggleRow {
            title: I18n.tr("Show Canvas Border")
            keywords: "canvas border outline frame"
            searchQuery: root.searchQuery
            modified: ConfigService.isPrefModified("showCanvasBorder", true)
            onResetRequested: ConfigService.resetPref("showCanvasBorder")
            checked: ConfigService.pref("showCanvasBorder", true)
            onToggled: val => ConfigService.setPref("showCanvasBorder", val)
        }
    }
}
