// A tooltip in the popup's own colours, on both desktops.
import QtQuick
import QtQuick.Controls.Basic as QC

QC.ToolTip {
    id: tip

    required property var theme

    delay: 600
    padding: Math.round(tip.theme.fontSize / 2)

    contentItem: Text {
        text: tip.text
        color: tip.theme.text
        font.pixelSize: tip.theme.captionSize
    }

    background: Rectangle {
        radius: tip.theme.radiusSmall
        color: tip.theme.raised
        border.width: 1
        border.color: tip.theme.outline
    }
}
