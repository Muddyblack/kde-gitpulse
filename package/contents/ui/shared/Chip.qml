// A choice in a row of choices, optionally with how much it would show.
//
// The count is the cheapest way to answer "is it worth clicking this?" — a
// filter that turns out to be empty is a wasted interaction.
//
// Platform-neutral — plain QtQuick only, driven by `theme`.
import QtQuick

Rectangle {
    id: chip

    required property var theme
    property string text: ""
    property int count: 0
    property bool active: false
    /** For a second row that refines the first: selected, but not as loud. */
    property bool quiet: false

    signal clicked

    readonly property color ink: !chip.active ? chip.theme.text : chip.quiet ? chip.theme.text : chip.theme.accentText

    implicitWidth: row.implicitWidth + chip.theme.fontSize * 1.4
    implicitHeight: Math.round(chip.theme.captionSize * 2.2)
    radius: chip.theme.radiusSmall
    color: !chip.active ? (hover.containsMouse ? chip.theme.track : "transparent") : chip.quiet ? chip.theme.wash("accent", 0.22) : chip.theme.accent
    border.width: chip.active && !chip.quiet ? 0 : 1
    border.color: chip.activeFocus || chip.active ? chip.theme.accent : chip.theme.outline
    opacity: chip.enabled ? 1 : 0.45
    activeFocusOnTab: chip.enabled

    Accessible.role: Accessible.RadioButton
    Accessible.name: chip.text
    Accessible.checked: chip.active
    Accessible.onPressAction: chip.clicked()

    Keys.onReturnPressed: chip.clicked()
    Keys.onSpacePressed: chip.clicked()

    MouseArea {
        id: hover

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: chip.clicked()
    }

    Row {
        id: row

        anchors.centerIn: parent
        spacing: Math.round(chip.theme.captionSize / 2)

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: chip.text
            color: chip.ink
            font.pixelSize: chip.theme.captionSize
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: chip.count > 0
            text: chip.count
            color: chip.ink
            font.pixelSize: chip.theme.captionSize
            opacity: 0.7
        }
    }
}
