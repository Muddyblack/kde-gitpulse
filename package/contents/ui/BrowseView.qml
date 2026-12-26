// The second tab: everything there is, for looking something up.
import QtQuick
import org.kde.kirigami as Kirigami

import "shared" as Shared

FocusScope {
    id: view

    /** PopupView.qml, which remembers what was searched for between visits. */
    required property var frame

    /** The search, kind and filter in force. */
    readonly property alias bar: bar

    function focusSearch() {
        bar.focusSearch();
    }

    Shared.BrowseBar {
        id: bar

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Kirigami.Units.smallSpacing * 2
        theme: view.frame.tones
        words: view.frame.words
        icons: view.frame.icons
        engine: view.frame.engine
        kinds: view.frame.host.kinds
        grouped: view.frame.grouped
        onGroupToggled: view.frame.toggleGroup()
        onTabWanted: index => view.frame.pickTab(index)
        onProceed: list.focusList()

        Component.onCompleted: {
            bar.kind = view.frame.kind;
            bar.filter = view.frame.filter;
            bar.query = view.frame.query;
        }
        Component.onDestruction: {
            view.frame.kind = bar.kind;
            view.frame.filter = bar.filter;
            view.frame.query = bar.query;
        }
    }

    ActivityList {
        id: list

        focus: true
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: bar.bottom
        anchors.bottom: parent.bottom
        anchors.topMargin: Kirigami.Units.smallSpacing
        engine: view.frame.engine
        host: view.frame.host
        frame: view.frame
        tab: bar.shown
        items: bar.items
        filtered: bar.filter !== "all" || bar.narrowed
        query: bar.query
        grouped: bar.grouped
        onClearFilters: bar.reset()
    }
}
