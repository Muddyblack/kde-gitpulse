// An icon that can be pressed, large enough to hit.
//
// Platform-neutral — plain QtQuick only, driven by `theme` and `icons`.
import QtQuick

Rectangle {
    id: button

    required property var theme
    required property var icons
    property string role: ""
    /** Spoken by screen readers and shown on hover; the icon has no label. */
    property string text: ""
    property string shortcut: ""
    property bool checked: false
    /** The colour of `checked` without its background, for tight places. */
    property bool tinted: false
    property bool spinning: false
    property int size: Math.round(button.theme.fontSize * 2.4)

    signal clicked

    implicitWidth: button.size
    implicitHeight: button.size
    radius: button.theme.radiusSmall
    color: button.checked ? button.theme.wash("accent", 0.22) : area.containsMouse || button.activeFocus ? button.theme.track : "transparent"
    border.width: button.activeFocus ? 1 : 0
    border.color: button.theme.accent
    opacity: button.enabled ? 1 : 0.5
    activeFocusOnTab: true

    Accessible.role: Accessible.Button
    Accessible.name: button.text
    Accessible.onPressAction: button.clicked()

    Keys.onReturnPressed: button.clicked()
    Keys.onEnterPressed: button.clicked()
    Keys.onSpacePressed: button.clicked()

    // A MouseArea rather than a TapHandler, so a press here never also reaches
    // the row underneath.
    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: button.clicked()
    }

    Glyph {
        anchors.centerIn: parent
        width: Math.round(button.theme.fontSize * 1.25)
        height: width
        icons: button.icons
        role: button.role
        spinning: button.spinning
        color: button.checked || button.tinted ? button.theme.accent : button.theme.text
    }

    Tip {
        theme: button.theme
        visible: area.containsMouse && button.text !== ""
        text: button.shortcut !== "" ? button.text + "  (" + button.shortcut + ")" : button.text
    }
}
