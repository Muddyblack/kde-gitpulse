// The Hyprland side of the icon injection every shared view uses: draws the
// glyph set from Icon.qml/Icons.js. See package/contents/ui/shared/Glyph.qml
// for why this is injected rather than baked into the shared component.
import QtQuick

QtObject {
    /** A role from shared/ → the glyph for it. Most are named the same. */
    function nameFor(role) {
        return ({
                settings: "gear",
                later: "clock",
                done: "check",
                review: "pull",
                reply: "comment",
                fix: "crossCircle",
                yours: "merge",
                bots: "pull",
                assigned: "issue",
                you: "bell",
                browse: "search",
                profile: "person",
                status: "pulse"
            })[role] || role;
    }

    readonly property Component delegate: Component {
        Icon {
            property string iconName: ""

            name: iconName
        }
    }
}
