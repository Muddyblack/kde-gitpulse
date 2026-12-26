// Sticky divider between list sections.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

import "shared" as Shared

Item {
    id: header

    readonly property Tones tones: Tones {}

    property string text: ""
    /** The "new since you last looked" divider earns the accent; repos do not. */
    property bool accented: false
    /** PopupView.qml, for a heading that names a repository to pin. */
    property var frame: null

    implicitHeight: label.implicitHeight + Kirigami.Units.smallSpacing * 2

    HoverHandler {
        id: hover
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Kirigami.Units.smallSpacing * 2
        anchors.rightMargin: Kirigami.Units.smallSpacing * 2
        spacing: Kirigami.Units.smallSpacing

        PlasmaComponents.Label {
            id: label

            text: header.text
            elide: Text.ElideRight
            font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * 0.95)
            font.weight: Font.DemiBold
            color: header.accented ? header.tones.accent : Kirigami.Theme.disabledTextColor
            Layout.maximumWidth: parent.width * 0.75
        }

        Kirigami.Separator {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
        }

        Loader {
            active: header.frame !== null
            visible: active
            // The heading is a line of text high; the button may reach past it.
            Layout.preferredHeight: label.implicitHeight
            Layout.alignment: Qt.AlignVCenter
            sourceComponent: Item {
                implicitWidth: pin.implicitWidth

                Shared.PinButton {
                    id: pin

                    anchors.verticalCenter: parent.verticalCenter
                    theme: header.frame.tones
                    words: header.frame.words
                    icons: header.frame.icons
                    engine: header.frame.engine
                    repo: header.text
                    offered: hover.hovered
                }
            }
        }
    }
}
