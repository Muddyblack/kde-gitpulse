// Full representation: the head, one of three views, and the undo bar.
//
// Assembly only — the views live in shared/, where the Quickshell frontend
// uses the same files, and what they show is decided in Contract.js and
// Triage.js.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasmoid

import "../code/Http.js" as Http
import "shared" as Shared

PlasmaExtras.Representation {
    id: popup

    required property var engine
    required property var host

    readonly property string tab: popup.host.currentTab
    readonly property bool signedIn: popup.engine.primaryError !== Http.ERR.NO_TOKEN

    // Kept here rather than in the views, so leaving a tab and coming back is
    // not a reset.
    property string pane: popup.host.startPane
    property string kind: popup.host.startKind
    property string filter: "all"
    property string query: ""
    /** The view on show, for the smoke test to drive. */
    readonly property var view: view.item
    property alias shortcutsVisible: sheet.visible

    property bool grouped: Plasmoid.configuration.groupByRepo

    readonly property Tones tones: Tones {}
    readonly property KirigamiIconAdapter icons: KirigamiIconAdapter {}
    readonly property Words words: Words {
        engine: popup.engine
    }

    function toggleGroup() {
        popup.grouped = !popup.grouped;
        Plasmoid.configuration.groupByRepo = popup.grouped;
    }

    /** The nth tab, if there is one. */
    function pickTab(index) {
        if (index < 0 || index >= popup.host.tabs.length)
            return false;
        popup.host.currentTab = popup.host.tabs[index].id;
        return true;
    }

    function configure() {
        Plasmoid.internalAction("configure").trigger();
    }

    Layout.minimumWidth: Kirigami.Units.gridUnit * 22
    Layout.minimumHeight: Kirigami.Units.gridUnit * 22
    Layout.preferredWidth: Kirigami.Units.gridUnit * 24
    Layout.preferredHeight: Kirigami.Units.gridUnit * 32

    readonly property bool glass: Plasmoid.configuration.surfaceMode === "glass"

    // Glass is its own card with no Plasma margin around it to reach into.
    collapseMarginsHint: !popup.glass
    focus: true

    // Only painted in "glass" mode; in the other two Plasma's own dialog
    // background is doing the job and this would double up on it.
    background: Rectangle {
        anchors.fill: parent
        visible: popup.glass
        radius: Kirigami.Units.cornerRadius * 2
        color: Qt.rgba(Kirigami.Theme.backgroundColor.r, Kirigami.Theme.backgroundColor.g, Kirigami.Theme.backgroundColor.b, Plasmoid.configuration.popupOpacity)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.13)

        // The lit top edge is what sells glass: real frosted surfaces catch
        // light where they meet the bezel.
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: parent.radius
            anchors.rightMargin: parent.radius
            anchors.topMargin: 1
            height: 1
            color: Qt.rgba(1, 1, 1, 0.22)
        }
    }

    readonly property string headerSummary: {
        switch (popup.engine.primaryError) {
        case Http.ERR.NO_TOKEN:
            return i18n("Not configured");
        case Http.ERR.AUTH:
            return i18n("Token rejected");
        case Http.ERR.RATE_LIMIT:
            return i18n("Rate limited");
        case Http.ERR.OFFLINE:
            return i18n("Offline");
        case Http.ERR.SERVER:
            return i18n("Server trouble");
        }
        var b = popup.engine.badge;
        var who = popup.engine.viewerLogin;
        if (b.needsYou === 0)
            return who ? i18n("%1 · nothing needs you", who) : i18n("Nothing needs you");
        var extra = Math.max(0, b.unread - b.perTab.inbox);
        var core = i18np("%1 needs you", "%1 need you", b.needsYou);
        return extra > 0 ? i18n("%1 · %2 · %3 more unread", who, core, extra) : i18n("%1 · %2", who, core);
    }

    header: PlasmaExtras.PlasmoidHeading {
        id: heading

        // The tab line is this heading's lower edge.
        // Plasma lets the content run out over the popup's own margin; the
        // heading goes along, or its title sits beside the list's edge.
        leftPadding: popup.leftPadding
        rightPadding: popup.rightPadding
        topPadding: 0
        bottomPadding: 0

        // Plasma's own header bar is solid, which would cap the glass.
        Binding {
            target: heading.background
            property: "opacity"
            value: popup.glass ? 0 : 1
        }

        contentItem: Shared.Head {
            theme: popup.tones
            words: popup.words
            icons: popup.icons
            engine: popup.engine
            tabs: popup.host.tabs
            currentTab: popup.tab
            titleOverride: i18n("Gitpulse")
            subtitleOverride: popup.headerSummary
            leading: headerAvatar
            showSearch: true
            showGroup: true
            grouped: popup.grouped
            onTabPicked: id => popup.host.currentTab = id
            onSearchRequested: {
                popup.host.currentTab = "browse";
                Qt.callLater(function () {
                    if (view.item && view.item.focusSearch)
                        view.item.focusSearch();
                });
            }
            onGroupToggled: popup.toggleGroup()
            onConfigure: popup.configure()
        }
    }

    Component {
        id: headerAvatar

        Avatar {
            login: popup.engine.viewerLogin
            source: popup.engine.avatarSource
            implicitWidth: Kirigami.Units.iconSizes.smallMedium
            implicitHeight: Kirigami.Units.iconSizes.smallMedium
        }
    }

    footer: FooterBar {
        visible: popup.signedIn
        engine: popup.engine
        glass: popup.glass
        onMarkAllRead: popup.engine.markAllRead()
    }

    contentItem: Item {
        Loader {
            id: view

            anchors.fill: parent
            focus: true
            sourceComponent: !popup.signedIn ? firstRun : popup.tab === "browse" ? browse : popup.tab === "profile" ? profile : popup.tab === "status" ? statusPane : forYou
            onLoaded: item.forceActiveFocus()
        }

        Shared.UndoBar {
            theme: popup.tones
            words: popup.words
            engine: popup.engine
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Kirigami.Units.smallSpacing * 2
            z: 10
        }

        ShortcutSheet {
            id: sheet

            anchors.fill: parent
            visible: false
            z: 20
            onDismissed: {
                sheet.visible = false;
                popup.forceActiveFocus();
            }
        }
    }

    Component {
        id: forYou

        Shared.ForYou {
            theme: popup.tones
            words: popup.words
            icons: popup.icons
            engine: popup.engine
            onOpenUrl: (url, keepOpen) => {
                popup.host.openUrl(url);
                if (!keepOpen)
                    popup.host.expanded = false;
            }
        }
    }

    Component {
        id: browse

        BrowseView {
            frame: popup
        }
    }

    Component {
        id: profile

        Shared.ProfileArea {
            theme: popup.tones
            words: popup.words
            panes: popup.host.panes
            pane: popup.pane
            views: ({
                    profile: activityPane,
                    copilot: copilotPane,
                    status: statusPane
                })
            onPaneChanged: popup.pane = pane
        }
    }

    Component {
        id: firstRun

        Shared.FirstRun {
            theme: popup.tones
            words: popup.words
            cliState: popup.host.cliState
            onConnected: account => popup.host.addAccount(account)
            onCliWanted: wanted => popup.host.cliWanted = wanted
            onOpenUrl: url => popup.host.openUrl(url)
            onConfigure: popup.configure()
        }
    }

    Component {
        id: activityPane

        ProfileTab {
            engine: popup.engine
            host: popup.host
        }
    }

    Component {
        id: copilotPane

        CopilotTab {
            engine: popup.engine
            host: popup.host
        }
    }

    Component {
        id: statusPane

        StatusTab {
            engine: popup.engine
            host: popup.host
        }
    }

    // ── keyboard ────────────────────────────────────────────────────────────
    //
    // Whatever the view with the focus did not claim. Typing in the search
    // field never gets this far.
    Keys.onPressed: event => {
        if (event.modifiers & Qt.AltModifier) {
            event.accepted = popup.pickTab(event.key - Qt.Key_1);
            return;
        }
        if (event.modifiers & Qt.ControlModifier) {
            if (event.key === Qt.Key_Z && popup.engine.pendingAction !== null) {
                popup.engine.undo();
                event.accepted = true;
            }
            return;
        }
        if (!popup.signedIn)
            return;
        switch (event.key) {
        case Qt.Key_Slash:
            popup.host.currentTab = "browse";
            view.item.focusSearch();
            break;
        case Qt.Key_Question:
            sheet.visible = !sheet.visible;
            break;
        case Qt.Key_R:
            popup.engine.refreshAll(false);
            break;
        case Qt.Key_G:
            popup.toggleGroup();
            break;
        case Qt.Key_P:
            if (popup.tab !== "browse")
                return;
            view.item.bar.togglePinned();
            break;
        case Qt.Key_M:
            if (!(event.modifiers & Qt.ShiftModifier))
                return;
            popup.engine.clearUpdates();
            break;
        default:
            return;
        }
        event.accepted = true;
    }
}
