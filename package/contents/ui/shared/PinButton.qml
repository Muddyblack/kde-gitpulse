// The pin at the end of a repository's heading.
//
// Shown while the pointer is on the heading, and for as long as the pin is in.
// The keyboard reaches the same thing through a row's More.
//
// Platform-neutral — plain QtQuick only, driven by `theme`, `words`, `icons`.
import QtQuick

GlyphButton {
    id: pin

    required property var words
    required property var engine
    required property string repo
    property bool offered: false

    readonly property bool pinned: pin.engine.pinned(pin.repo)

    opacity: pin.pinned || pin.offered ? 1 : 0
    size: Math.round(pin.theme.fontSize * 1.9)
    role: "pin"
    text: pin.pinned ? pin.words.unpin : pin.words.pin
    tinted: pin.pinned
    activeFocusOnTab: false
    onClicked: pin.engine.togglePin(pin.repo)
}
