// One icon, drawn by whichever side is hosting.
//
// Views in this folder name icons by role — "refresh", "later" — and `icons`
// (KirigamiIconAdapter or QuickshellIconAdapter) turns that into a name from
// the user's icon theme or into a drawn path.
import QtQuick

Item {
    id: glyph

    required property var icons
    property string role: ""
    property color color: "white"
    property bool spinning: false

    implicitWidth: 16
    implicitHeight: 16

    Loader {
        id: loader

        anchors.fill: parent
        sourceComponent: glyph.icons.delegate
        active: glyph.role !== ""
    }

    Binding {
        target: loader.item
        property: "iconName"
        value: glyph.icons.nameFor(glyph.role)
        when: loader.item !== null
    }
    Binding {
        target: loader.item
        property: "color"
        value: glyph.color
        when: loader.item !== null
    }
    Binding {
        target: loader.item
        property: "spinning"
        value: glyph.spinning
        when: loader.item !== null
    }
}
