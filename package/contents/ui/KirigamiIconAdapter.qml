// The KDE side of the icon injection every shared view uses: resolves a named
// icon through the system icon theme via Kirigami.Icon. See shared/Glyph.qml
// for why this is injected rather than baked into the shared component.
import QtQuick
import org.kde.kirigami as Kirigami

QtObject {
    /** A role from shared/ → the Breeze name for it. */
    function nameFor(role) {
        return ({
                refresh: "view-refresh",
                settings: "configure",
                close: "window-close",
                search: "search",
                group: "view-list-tree",
                pin: "window-pin",
                later: "clock",
                done: "checkmark",
                more: "overflow-menu",
                review: "vcs-merge-request",
                reply: "dialog-messages",
                fix: "dialog-error",
                yours: "vcs-merge",
                bots: "vcs-merge-request",
                assigned: "view-task",
                you: "mail-message",
                browse: "search",
                profile: "user-identity",
                status: "network-server"
            })[role] || role;
    }

    readonly property Component delegate: Component {
        Kirigami.Icon {
            id: icon

            property string iconName: ""
            property bool spinning: false

            source: icon.iconName
            isMask: true

            RotationAnimator on rotation {
                running: icon.spinning
                loops: Animation.Infinite
                from: 0
                to: 360
                duration: Kirigami.Units.veryLongDuration * 3
                // An animator keeps the angle it stopped at.
                onRunningChanged: {
                    if (!running)
                        icon.rotation = 0;
                }
            }
        }
    }
}
