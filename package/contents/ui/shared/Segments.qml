// A few choices of equal weight, one of them on.
//
// Platform-neutral — plain QtQuick only, driven by `theme`.
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: bar

    required property var theme
    property string currentId: ""
    /** [{ id, label }] */
    property var tabs: []

    signal selected(string id)

    implicitHeight: Math.round(bar.theme.fontSize * 2.2)
    implicitWidth: 200
    radius: bar.theme.radiusSmall
    color: bar.theme.track

    RowLayout {
        anchors.fill: parent
        anchors.margins: 2
        spacing: 2

        Repeater {
            model: bar.tabs

            delegate: Rectangle {
                id: segment

                required property var modelData

                readonly property bool active: bar.currentId === segment.modelData.id

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 1
                radius: Math.max(0, bar.theme.radiusSmall - 2)
                color: segment.active ? bar.theme.wash("accent", 0.28) : area.containsMouse ? bar.theme.track : "transparent"
                border.width: segment.activeFocus ? 1 : 0
                border.color: bar.theme.accent
                activeFocusOnTab: true

                Accessible.role: Accessible.RadioButton
                Accessible.name: segment.modelData.label
                Accessible.checked: segment.active
                Accessible.onPressAction: bar.selected(segment.modelData.id)

                Keys.onReturnPressed: bar.selected(segment.modelData.id)
                Keys.onSpacePressed: bar.selected(segment.modelData.id)

                Text {
                    anchors.centerIn: parent
                    width: parent.width - 4
                    horizontalAlignment: Text.AlignHCenter
                    text: segment.modelData.label
                    font.pixelSize: bar.theme.captionSize
                    font.weight: segment.active ? Font.DemiBold : Font.Normal
                    color: segment.active ? bar.theme.text : bar.theme.textDim
                    elide: Text.ElideRight
                }

                MouseArea {
                    id: area

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bar.selected(segment.modelData.id)
                }
            }
        }
    }
}
