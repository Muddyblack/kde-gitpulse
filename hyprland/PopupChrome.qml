// Everything inside the popup frame: the head, one of three views, and the
// undo bar. Split out of GitpulseShell so the shell stays about wiring.
//
// The views come from package/contents/ui/shared/, the same files Plasma uses.
import QtQuick
import QtQuick.Layouts

import "../package/contents/code/Http.js" as Http
import "../package/contents/ui/shared" as Shared

FocusScope {
    id: chrome

    required property var theme
    required property var engine
    required property string currentTab

    /** What Browse can show, and what the Profile tab can. */
    property var kinds: ["inbox"]
    property var panes: []
    property bool statusEnabled: true
    /** See FirstRun.qml. */
    property string cliState: ""

    property string kind: "all"
    property string pane: "profile"
    property string filter: "all"
    property string query: ""
    property bool grouped: true
    property string expandedId: ""

    signal tabPicked(string id)
    signal configure
    signal closeRequested
    signal openUrl(string url)
    signal connected(var account)
    signal cliWanted(bool wanted)

    readonly property Words words: Words {
        engine: chrome.engine
    }
    readonly property QuickshellIconAdapter icons: QuickshellIconAdapter {}
    readonly property bool signedIn: chrome.engine.primaryError !== Http.ERR.NO_TOKEN
    readonly property var tabs: chrome.words.tabs.filter(t => (t.id !== "profile" || chrome.panes.length > 0) && (t.id !== "status" || chrome.statusEnabled))
    /** The view on show, for the smoke test to drive. */
    readonly property var view: view.item

    focus: true

    /** The nth tab, if there is one. */
    function pickTab(index) {
        if (index < 0 || index >= chrome.tabs.length)
            return false;
        chrome.tabPicked(chrome.tabs[index].id);
        return true;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Shared.Head {
            Layout.fillWidth: true
            theme: chrome.theme
            words: chrome.words
            icons: chrome.icons
            engine: chrome.engine
            tabs: chrome.tabs
            currentTab: chrome.currentTab
            closable: true
            onTabPicked: id => chrome.tabPicked(id)
            onConfigure: chrome.configure()
            onCloseRequested: chrome.closeRequested()
        }

        Loader {
            id: view

            Layout.fillWidth: true
            Layout.fillHeight: true
            focus: true
            sourceComponent: !chrome.signedIn ? firstRun : chrome.currentTab === "browse" ? browse : chrome.currentTab === "profile" ? profile : chrome.currentTab === "status" ? statusPane : forYou
            onLoaded: item.forceActiveFocus()
        }
    }

    Shared.UndoBar {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: chrome.theme.spacing
        theme: chrome.theme
        words: chrome.words
        engine: chrome.engine
        z: 10
    }

    // ── keyboard ────────────────────────────────────────────────────────────
    //
    // Whatever the view with the focus did not claim. Typing in the search
    // field never gets this far.
    Keys.onPressed: event => {
        if (event.modifiers & Qt.AltModifier) {
            event.accepted = chrome.pickTab(event.key - Qt.Key_1);
            return;
        }
        if (event.modifiers & Qt.ControlModifier) {
            if (event.key === Qt.Key_Z && chrome.engine.pendingAction !== null) {
                chrome.engine.undo();
                event.accepted = true;
            }
            return;
        }
        if (event.key === Qt.Key_Escape) {
            chrome.closeRequested();
            event.accepted = true;
            return;
        }
        if (!chrome.signedIn)
            return;
        switch (event.key) {
        case Qt.Key_Slash:
            chrome.tabPicked("browse");
            view.item.focusSearch();
            break;
        case Qt.Key_R:
            chrome.engine.refreshAll(false);
            break;
        case Qt.Key_G:
            chrome.grouped = !chrome.grouped;
            break;
        case Qt.Key_P:
            if (chrome.currentTab !== "browse")
                return;
            view.item.bar.togglePinned();
            break;
        case Qt.Key_M:
            if (!(event.modifiers & Qt.ShiftModifier))
                return;
            chrome.engine.clearUpdates();
            break;
        default:
            return;
        }
        event.accepted = true;
    }

    // ── views ───────────────────────────────────────────────────────────────

    Component {
        id: forYou

        Shared.ForYou {
            theme: chrome.theme
            words: chrome.words
            icons: chrome.icons
            engine: chrome.engine
            onOpenUrl: (url, keepOpen) => {
                chrome.openUrl(url);
                if (!keepOpen)
                    chrome.closeRequested();
            }
        }
    }

    Component {
        id: firstRun

        Shared.FirstRun {
            theme: chrome.theme
            words: chrome.words
            cliState: chrome.cliState
            onConnected: account => chrome.connected(account)
            onCliWanted: wanted => chrome.cliWanted(wanted)
            onOpenUrl: url => chrome.openUrl(url)
            onConfigure: chrome.configure()
        }
    }

    Component {
        id: profile

        Shared.ProfileArea {
            theme: chrome.theme
            words: chrome.words
            panes: chrome.panes
            inset: chrome.theme.spacing * 1.5
            pane: chrome.pane
            views: ({
                    profile: profilePane,
                    copilot: copilotPane,
                    status: statusPane
                })
            onPaneChanged: chrome.pane = pane
        }
    }

    Component {
        id: browse

        FocusScope {
            id: browser

            /** The search, kind and filter in force. */
            readonly property alias bar: bar

            function focusSearch() {
                bar.focusSearch();
            }

            /** The one grouping that tells you something you did not know. */
            readonly property string sectionRole: bar.grouped ? "repo" : (bar.shown === "inbox" && bar.query === "" && chrome.engine.lastLookedMs > 0 ? "bucket" : "")
            readonly property var visibleItems: {
                if (browser.sectionRole !== "bucket")
                    return bar.items;
                bar.items.forEach(it => it.bucket = Date.parse(it.updatedAt) > chrome.engine.lastLookedMs ? "fresh" : "older");
                // Newest first, or the two halves would each appear twice.
                return bar.items.slice().sort((a, b) => Date.parse(b.updatedAt) - Date.parse(a.updatedAt));
            }

            readonly property string emptyText: {
                if (chrome.engine.primaryError === Http.ERR.NO_TOKEN)
                    return qsTr("Add an account in settings to start syncing.");
                var slot = bar.shown === "pulls" || bar.shown === "issues" ? "search" : bar.shown === "all" ? "inbox" : bar.shown;
                switch (chrome.engine.errorFor(slot)) {
                case "":
                    break;
                case Http.ERR.OFFLINE:
                    return qsTr("You look offline. Your list appears as soon as there is a connection.");
                case Http.ERR.FORBIDDEN:
                    return qsTr("This needs a scope the current token does not have.");
                default:
                    return qsTr("Not loaded yet. %1").arg(chrome.engine.messageFor(slot));
                }
                if (!chrome.engine.answered(slot))
                    return qsTr("Syncing…");
                if (bar.narrowed)
                    return bar.query !== "" ? chrome.words.pinnedNoMatch(bar.query) : chrome.words.pinnedEmpty;
                if (bar.query !== "")
                    return qsTr("Nothing matches “%1”.").arg(bar.query);
                return qsTr("Nothing here.");
            }

            Shared.BrowseBar {
                id: bar

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: chrome.theme.spacing * 1.5
                theme: chrome.theme
                words: chrome.words
                icons: chrome.icons
                engine: chrome.engine
                kinds: chrome.kinds
                grouped: chrome.grouped
                onGroupToggled: chrome.grouped = !chrome.grouped
                onTabWanted: index => chrome.pickTab(index)
                onProceed: list.forceActiveFocus()

                Component.onCompleted: {
                    bar.kind = chrome.kind;
                    bar.filter = chrome.filter;
                    bar.query = chrome.query;
                }
                Component.onDestruction: {
                    chrome.kind = bar.kind;
                    chrome.filter = bar.filter;
                    chrome.query = bar.query;
                }
            }

            ListView {
                id: list

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: bar.bottom
                anchors.bottom: parent.bottom
                anchors.margins: chrome.theme.spacing
                clip: true
                spacing: 3
                model: browser.visibleItems

                section.property: browser.sectionRole
                section.criteria: ViewSection.FullString
                section.delegate: Item {
                    id: heading

                    required property string section

                    width: ListView.view.width
                    implicitHeight: 24

                    HoverHandler {
                        id: headingHover
                    }

                    Shared.PinButton {
                        visible: browser.sectionRole === "repo"
                        anchors.right: parent.right
                        anchors.rightMargin: chrome.theme.spacing
                        anchors.verticalCenter: parent.verticalCenter
                        theme: chrome.theme
                        words: chrome.words
                        icons: chrome.icons
                        engine: chrome.engine
                        repo: heading.section
                        offered: headingHover.hovered
                    }

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 2
                        spacing: 8

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: browser.sectionRole === "bucket" ? (section === "fresh" ? qsTr("New since you last looked") : qsTr("Earlier")) : section
                            color: browser.sectionRole === "bucket" && section === "fresh" ? chrome.theme.accent : chrome.theme.textDim
                            font.pixelSize: chrome.theme.fontSize
                            font.weight: Font.Bold
                        }
                    }
                }

                delegate: Column {
                    id: entry

                    required property var modelData

                    width: ListView.view.width
                    spacing: 3

                    ActivityItem {
                        width: parent.width
                        item: entry.modelData
                        theme: chrome.theme
                        engine: chrome.engine
                        expanded: chrome.expandedId === entry.modelData.id

                        onActivated: keepOpen => {
                            chrome.engine.opened(entry.modelData);
                            chrome.openUrl(entry.modelData.url);
                        }
                        onDismissed: chrome.engine.dismiss(entry.modelData)
                        onToggleExpanded: chrome.expandedId = (chrome.expandedId === entry.modelData.id ? "" : entry.modelData.id)
                    }

                    RowDrawer {
                        width: parent.width
                        visible: chrome.expandedId === entry.modelData.id
                        theme: chrome.theme
                        item: entry.modelData
                        engine: chrome.engine

                        onOpenUrl: url => chrome.openUrl(url)
                        onDone: chrome.expandedId = ""
                    }
                }

                Text {
                    anchors.centerIn: parent
                    width: list.width - 60
                    visible: list.count === 0
                    text: browser.emptyText
                    color: chrome.theme.textDim
                    font.pixelSize: 12
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                }
            }
        }
    }

    Component {
        id: profilePane

        ProfilePane {
            theme: chrome.theme
            engine: chrome.engine
        }
    }

    Component {
        id: copilotPane

        CopilotPane {
            theme: chrome.theme
            engine: chrome.engine
        }
    }

    Component {
        id: statusPane

        StatusPane {
            theme: chrome.theme
            engine: chrome.engine
        }
    }
}
