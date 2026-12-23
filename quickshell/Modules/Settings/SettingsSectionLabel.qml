import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets

StyledText {
    property real topGap: Style.spacingL

    width: parent ? parent.width : 0
    leftPadding: Style.spacingS
    topPadding: topGap
    bottomPadding: Style.spacingM
    font.pixelSize: Style.fontSizeMedium
    font.weight: Style.fontWeightMedium
    color: Style.primary
}
