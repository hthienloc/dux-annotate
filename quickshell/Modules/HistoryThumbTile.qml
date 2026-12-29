pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Services

// Shared image-first thumbnail tile using true ClippingRectangle rounding, keyboard focus,
// power-of-two async decoding, and standard M3 press/hover feedback.
StyledButton {
    id: root

    required property var item
    property bool sourceActive: true
    property bool includeFilenameInHover: false

    readonly property bool isPdfFile: /\.pdf$/i.test(item?.path || "")
    readonly property bool active: hovered || visualFocus || actionPill.containsPointer || actionPill.hasFocus
    // Bucket decode sizes to powers of two so resizing avoids reloading thumbnails on every pixel.
    readonly property int decodeWidth: Math.pow(2, Math.ceil(Math.log2(Math.max(width, 1) * Screen.devicePixelRatio)))
    readonly property int decodeHeight: Math.pow(2, Math.ceil(Math.log2(Math.max(height, 1) * Screen.devicePixelRatio)))

    signal openRequested
    signal copyRequested
    signal pinRequested
    signal removeRequested

    function hoverLabel() {
        const parts = [];
        if (item?.width > 0 && item?.height > 0)
            parts.push(item.width + "×" + item.height);
        if (includeFilenameInHover) {
            const name = (item?.path || "").split("/").pop();
            if (name)
                parts.push(name);
        } else if (item?.createdAt > 0) {
            parts.push(Qt.formatDateTime(new Date(item.createdAt), "MMM d, hh:mm"));
        }
        return parts.length > 0 ? parts.join(" · ") : (item?.path || "").split("/").pop();
    }

    radius: Style.cornerRadiusL
    color: "transparent"
    Accessible.role: Accessible.Button
    Accessible.name: (item?.path || "").split("/").pop() || I18n.tr("History image")
    onClicked: root.openRequested()

    ClippingRectangle {
        anchors.fill: parent
        radius: root.radius
        color: Style.surfaceContainerHighest

        Image {
            id: thumbImg
            anchors.fill: parent
            visible: !root.isPdfFile
            source: (root.sourceActive && !root.isPdfFile && root.item?.path) ? FilesService.toFileUri(root.item.path) : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            retainWhileLoading: true
            sourceSize.width: root.decodeWidth
            sourceSize.height: root.decodeHeight
        }

        Column {
            anchors.centerIn: parent
            width: parent.width - Style.spacingM * 2
            visible: root.isPdfFile || thumbImg.status !== Image.Ready
            spacing: Style.spacingXS

            DIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: root.isPdfFile ? "picture_as_pdf" : (thumbImg.status === Image.Error ? "broken_image" : "image")
                size: Style.iconSizeLarge
                color: Style.onSurfaceVariant
            }

            StyledText {
                visible: root.isPdfFile
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideMiddle
                text: (root.item?.path || "").split("/").pop()
                font.pixelSize: Style.fontSizeXSmall
                color: Style.onSurfaceVariant
            }
        }

        // Compact info strip (hover/focus only)
        Rectangle {
            visible: root.active
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: hoverMeta.implicitHeight + Style.spacingXS * 2
            color: Style.withAlpha(Style.scrimColor, 0.72)

            StyledText {
                id: hoverMeta
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.spacingS
                anchors.rightMargin: Style.spacingS
                elide: Text.ElideMiddle
                text: root.hoverLabel()
                font.pixelSize: Style.fontSizeXSmall
                font.features: ({ "tnum": 1 })
                color: Style.contrastLight
            }
        }
    }

    StateLayer {
        anchors.fill: parent
        cornerRadius: root.radius
        control: root
        stateColor: Style.primary
    }

    DPressFeedback {
        control: root
    }

    FocusRing {
        visible: root.visualFocus
        radius: root.radius
    }

    // Border drawn above ClippingRectangle so images never paint over the focus/hover outline.
    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: "transparent"
        border.width: root.active ? Style.outlineWidthFocused : Style.outlineWidth
        border.color: root.active ? Style.primary : Style.outlineVariant

        Behavior on border.color {
            enabled: !Style.reduceMotion
            ColorAnimation { duration: Style.expressiveDurations.expressiveFastEffects }
        }
    }

    HistoryActionPill {
        id: actionPill
        visible: root.active
        showImageActions: !root.isPdfFile
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: Style.spacingXS
        onCopyClicked: root.copyRequested()
        onPinClicked: root.pinRequested()
        onRemoveClicked: root.removeRequested()
    }
}
