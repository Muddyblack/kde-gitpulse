// The scrolling list behind Browse, whichever kind is being looked at.
//
// Which items those are is shared/BrowseBar.qml's business; every kind has the
// same shape, which is the whole point of normalising it in Contract.js.
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.extras as PlasmaExtras

import "../code/Http.js" as Http

FocusScope {
    id: view

    required property var engine
    required property var host
    /** PopupView.qml, whose theme and words the headings share. */
    required property var frame
    required property string tab
    /** Filtered, searched and sorted already. */
    required property var items
    property bool filtered: false
    required property string query
    required property bool grouped

    signal clearFilters

    /** Only one drawer open at a time, the way Plasma's own list items behave. */
    property string expandedId: ""

    /**
     * Section headers. Grouping by repository wins when asked for; otherwise
     * the inbox gets a "new since you last looked" divider, which is the only
     * grouping that tells you something you did not already know.
     */
    readonly property string sectionRole: view.grouped ? "repo" : (view.tab === "inbox" && view.query === "" && view.engine.lastLookedMs > 0 ? "freshness" : "")

    readonly property var visibleItems: {
        if (view.sectionRole === "freshness") {
            // Annotating the item is cheaper than copying the list, and these
            // objects are rebuilt from scratch on every poll anyway.
            view.items.forEach(it => it.freshness = Date.parse(it.updatedAt) > view.engine.lastLookedMs ? "fresh" : "older");
            // Newest first, or the two halves would each appear twice.
            return view.items.slice().sort((a, b) => Date.parse(b.updatedAt) - Date.parse(a.updatedAt));
        }
        return view.items;
    }

    function open(item, keepOpen) {
        if (!item)
            return;
        view.host.openUrl(item.url);
        view.engine.opened(item);
        if (!keepOpen)
            view.host.expanded = false;
    }

    function focusList() {
        list.forceActiveFocus();
        if (list.currentIndex < 0 && list.count > 0)
            list.currentIndex = 0;
    }

    PlasmaComponents.ScrollView {
        anchors.fill: parent
        visible: list.count > 0

        ListView {
            id: list

            model: view.visibleItems
            currentIndex: -1
            keyNavigationEnabled: true
            keyNavigationWraps: true
            highlightMoveDuration: Kirigami.Units.shortDuration
            clip: true
            focus: true

            section.property: view.sectionRole
            section.criteria: ViewSection.FullString
            section.delegate: SectionHeader {
                required property string section

                width: ListView.view.width
                text: view.sectionRole === "freshness" ? (section === "fresh" ? i18n("New since you last looked") : i18n("Earlier")) : section
                accented: view.sectionRole === "freshness" && section === "fresh"
                frame: view.sectionRole === "repo" ? view.frame : null
            }

            delegate: ActivityRow {
                required property var modelData
                required property int index

                width: ListView.view.width
                item: modelData
                engine: view.engine
                selected: list.currentIndex === index
                expanded: view.expandedId === modelData.id

                onActivated: keepOpen => view.open(modelData, keepOpen)
                onOpenUrlRequested: url => view.host.openUrl(url)
                onFocusRequested: list.currentIndex = index
                onToggleExpanded: view.expandedId = (view.expandedId === modelData.id ? "" : modelData.id)
            }

            Keys.onPressed: event => {
                var item = list.currentIndex >= 0 ? view.visibleItems[list.currentIndex] : null;
                if (!item)
                    return;
                switch (event.key) {
                case Qt.Key_Return:
                case Qt.Key_Enter:
                    view.open(item, (event.modifiers & Qt.ControlModifier) !== 0);
                    event.accepted = true;
                    break;
                case Qt.Key_Space:
                    view.expandedId = (view.expandedId === item.id ? "" : item.id);
                    event.accepted = true;
                    break;
                case Qt.Key_D:
                case Qt.Key_M:
                    if (!(event.modifiers & Qt.ShiftModifier)) {
                        view.engine.dismiss(item);
                        event.accepted = true;
                    }
                    break;
                }
            }
        }
    }

    PlasmaExtras.PlaceholderMessage {
        anchors.centerIn: parent
        width: parent.width - Kirigami.Units.gridUnit * 3
        visible: list.count === 0

        iconName: view.placeholder.icon
        text: view.placeholder.title
        explanation: view.placeholder.body

        helpfulAction: Kirigami.Action {
            text: i18n("Clear filter")
            icon.name: "edit-clear"
            visible: view.query !== "" || view.filtered
            onTriggered: view.clearFilters()
        }
    }

    readonly property var placeholder: {
        var slot = (view.tab === "pulls" || view.tab === "issues") ? "search" : view.tab === "all" ? "inbox" : view.tab;
        var err = view.engine.errorFor(slot);
        if (view.engine.primaryError === Http.ERR.NO_TOKEN)
            return {
                icon: "network-disconnect",
                title: i18n("Not configured"),
                body: i18n("Add a GitHub, GitLab or Codeberg account in the widget settings.")
            };
        if (err === Http.ERR.OFFLINE)
            return {
                icon: "network-disconnect",
                title: i18n("You look offline"),
                body: i18n("Your list appears as soon as there is a connection. This is not an empty inbox.")
            };
        if (err === Http.ERR.AUTH || err === Http.ERR.RATE_LIMIT || err === Http.ERR.SERVER)
            return {
                icon: "dialog-warning",
                title: i18n("Not loaded yet"),
                body: view.engine.messageFor(slot) || i18n("The server did not answer this one.")
            };
        if (err === Http.ERR.FORBIDDEN)
            return {
                icon: "object-locked",
                title: i18n("Token lacks access"),
                body: i18n("This needs a scope the current token does not have.")
            };
        if (view.query !== "")
            return {
                icon: "search",
                title: i18n("No matches"),
                body: view.engine.pinnedOnly ? view.frame.words.pinnedNoMatch(view.query) : i18n("Nothing here matches “%1”.", view.query)
            };
        if (!view.engine.answered(slot))
            return {
                icon: "state-sync",
                title: i18n("Syncing…"),
                body: i18n("Fetching your activity.")
            };
        return {
            icon: "checkmark",
            title: i18n("Nothing here"),
            body: view.engine.pinnedOnly ? view.frame.words.pinnedEmpty : view.filtered ? i18n("Nothing matches the current filter.") : i18n("There is nothing of this kind right now.")
        };
    }
}
