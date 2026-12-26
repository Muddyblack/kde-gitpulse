// A verb: bordered by default, filled when it is the one to press.
//
// Platform-neutral — plain QtQuick only, driven by `theme`.
import QtQuick

Rectangle {
    id: button

    required property var theme
    property string text: ""
    property bool primary: false
    /** No border until hovered, for a verb that sits inside a line of text. */
    property bool quiet: false

    signal clicked

    readonly property color ink: button.primary ? button.theme.accentText : button.quiet ? button.theme.accent : button.theme.text

    implicitWidth: label.implicitWidth + button.theme.fontSize * 1.6
    implicitHeight: Math.round(button.theme.fontSize * 2.1)
    radius: button.theme.radiusSmall
    color: button.primary ? Qt.lighter(button.theme.accent, area.containsMouse ? 1.12 : 1) : area.containsMouse || button.activeFocus ? button.theme.wash("accent", 0.18) : "transparent"
    border.width: button.primary || button.quiet ? 0 : 1
    border.color: button.activeFocus || area.containsMouse ? button.theme.accent : button.theme.outline
    opacity: button.enabled ? 1 : 0.5
    activeFocusOnTab: true

    Accessible.role: Accessible.Button
    Accessible.name: button.text
    Accessible.onPressAction: button.clicked()

    Keys.onReturnPressed: button.clicked()
    Keys.onEnterPressed: button.clicked()
    Keys.onSpacePressed: button.clicked()

    Behavior on color {
        ColorAnimation {
            duration: button.theme.shortDuration
        }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.clicked()
    }

    Text {
        id: label

        anchors.centerIn: parent
        text: button.text
        color: button.ink
        font.pixelSize: button.theme.fontSize
        font.weight: button.primary || button.quiet ? Font.DemiBold : Font.Normal
    }
}
