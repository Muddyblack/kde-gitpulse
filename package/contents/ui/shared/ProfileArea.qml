// The third tab: your activity, and the two services worth watching.
//
// Each pane is the frontend's own; this only offers the choice, and only when
// there is one to make.
import QtQuick

Item {
    id: area

    required property var theme
    required property var words
    /** The panes that are switched on: "profile", "copilot", "status". */
    property var panes: []
    /** Pane id → Component. */
    property var views: ({})
    /** Side margins, for panes that bring none of their own. */
    property int inset: 0
    property string pane: "profile"

    readonly property string shown: area.panes.indexOf(area.pane) >= 0 ? area.pane : (area.panes[0] || "")

    Segments {
        id: choice

        visible: area.panes.length > 1
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: visible ? Math.round(area.theme.fontSize * 0.75) : 0
        height: visible ? implicitHeight : 0
        theme: area.theme
        currentId: area.shown
        tabs: area.panes.map(id => ({
                    id: id,
                    label: area.words.paneName(id)
                }))
        onSelected: id => area.pane = id
    }

    Loader {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: choice.bottom
        anchors.bottom: parent.bottom
        anchors.leftMargin: area.inset
        anchors.rightMargin: area.inset
        anchors.topMargin: Math.round(area.theme.fontSize / 2)
        sourceComponent: area.views[area.shown] || null
    }
}
