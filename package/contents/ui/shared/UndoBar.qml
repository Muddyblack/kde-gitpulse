// What just happened, and the way back.
//
// Two states, one place on screen: an action still inside its undo window, or
// the last action a forge refused. Both come from the engine, so it does not
// matter which button, key or menu started them.
//
// Platform-neutral — plain QtQuick only, driven by `theme` and `words`.
import QtQuick
import QtQuick.Layouts

Rectangle {
    id: bar

    required property var theme
    required property var words
    required property var engine

    readonly property var pending: bar.engine.pendingAction
    readonly property var failure: bar.engine.failure
    readonly property bool failed: bar.pending === null && bar.failure !== null

    visible: bar.pending !== null || bar.failure !== null
    implicitHeight: row.implicitHeight + bar.theme.fontSize
    radius: bar.theme.radiusSmall
    color: Qt.rgba(bar.theme.surface.r, bar.theme.surface.g, bar.theme.surface.b, 0.94)
    border.width: 1
    border.color: bar.failed ? bar.theme.of("negative") : bar.theme.outline

    Accessible.role: Accessible.AlertMessage
    Accessible.name: message.text

    // Nothing behind the bar should react to a click that missed the button.
    MouseArea {
        anchors.fill: parent
    }

    RowLayout {
        id: row

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: bar.theme.fontSize
        anchors.rightMargin: Math.round(bar.theme.fontSize / 2)
        spacing: bar.theme.fontSize

        Text {
            id: message

            Layout.fillWidth: true
            text: bar.pending !== null ? bar.words.pending(bar.pending) : bar.failure !== null ? bar.words.failed(bar.failure) : ""
            color: bar.theme.text
            font.pixelSize: bar.theme.fontSize
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
        }

        TextButton {
            theme: bar.theme
            text: bar.failed ? bar.words.dismiss : bar.words.undo
            primary: !bar.failed
            onClicked: {
                if (bar.failed)
                    bar.engine.failure = null;
                else
                    bar.engine.undo();
            }
        }
    }

    // How long is left, without a number to read.
    Rectangle {
        visible: bar.pending !== null
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 1
        height: 2
        radius: 1
        width: (parent.width - 2) * (bar.engine.undoWindowSec > 0 ? bar.engine.undoLeft / bar.engine.undoWindowSec : 0)
        color: bar.theme.accent

        Behavior on width {
            NumberAnimation {
                duration: 1000
            }
        }
    }
}
