// The first tab: what is waiting for you, and nothing else until you ask.
//
// Platform-neutral — plain QtQuick only, driven by `theme`, `words`, `icons`.
// What belongs here is decided by code/Triage.js; this only lays it out.
import QtQuick
import QtQuick.Controls.Basic as QC
import QtQuick.Layouts

import "../../code/Contract.js" as Contract
import "../../code/Format.js" as Fmt

FocusScope {
    id: view

    required property var theme
    required property var words
    required property var icons
    required property var engine

    /** Asked to show `url`; `keepOpen` when the popup should stay. */
    signal openUrl(string url, bool keepOpen)

    readonly property var list: view.engine.forYou
    readonly property var rows: view.list.groups.reduce((all, g) => all.concat(g.items), [])
    /** Which row the pointer or the keyboard is on, by key: rows come and go. */
    property string currentKey: ""
    property int currentIndex: 0
    property string expandedKey: ""
    /** Which of the lines at the bottom is unfolded: "bots", "updates" or "". */
    property string openFold: ""
    readonly property var folds: [
        {
            id: "bots",
            items: view.list.bots
        },
        {
            id: "updates",
            items: view.list.updates
        }
    ].filter(f => f.items.length > 0)

    readonly property var current: view.rows[view.currentIndex] || null

    function select(index) {
        if (!view.rows.length)
            return;
        view.currentIndex = Math.max(0, Math.min(view.rows.length - 1, index));
        view.currentKey = Contract.itemKey(view.rows[view.currentIndex]);
        if (view.expandedKey !== view.currentKey)
            view.expandedKey = "";
    }

    function open(item, keepOpen) {
        view.engine.opened(item);
        view.openUrl(item.url, keepOpen);
    }

    function toggle(item) {
        var key = Contract.itemKey(item);
        view.expandedKey = view.expandedKey === key ? "" : key;
    }

    // The row under the cursor keeps it while others arrive or leave. When it
    // is the one that left, the next one takes its place.
    onRowsChanged: {
        for (var i = 0; i < view.rows.length; i++) {
            if (Contract.itemKey(view.rows[i]) === view.currentKey) {
                view.currentIndex = i;
                return;
            }
        }
        view.select(view.currentIndex);
    }

    /** Scroll just far enough for `row` to be visible. */
    function reveal(row) {
        var top = row.mapToItem(content, 0, 0).y;
        if (top < flick.contentY)
            flick.contentY = Math.max(0, top - view.theme.fontSize * 2);
        else if (top + row.height > flick.contentY + flick.height)
            flick.contentY = top + row.height - flick.height;
    }

    /** After the layout has settled: a row that just grew has no height yet. */
    Timer {
        id: revealSoon

        property Item row: null

        interval: 16
        running: revealSoon.row !== null
        onTriggered: {
            view.reveal(revealSoon.row);
            revealSoon.row = null;
        }
    }

    /** Clearing one line brings up the undo bar, right where the next one is. */
    Timer {
        id: endSoon

        interval: 16
        onTriggered: flick.contentY = Math.max(0, flick.contentHeight - flick.height)
    }

    signal revealCurrent

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
            view.select(view.currentIndex + (event.key === Qt.Key_Down ? 1 : -1));
            view.revealCurrent();
            event.accepted = true;
            return;
        }
        if (!view.current || (event.modifiers & (Qt.ShiftModifier | Qt.AltModifier)))
            return;
        switch (event.key) {
        case Qt.Key_Return:
        case Qt.Key_Enter:
            view.open(view.current, (event.modifiers & Qt.ControlModifier) !== 0);
            break;
        case Qt.Key_L:
            view.engine.later(view.current);
            break;
        case Qt.Key_D:
        case Qt.Key_M:
            view.engine.done(view.current);
            break;
        case Qt.Key_Space:
            view.toggle(view.current);
            break;
        default:
            return;
        }
        event.accepted = true;
    }

    Flickable {
        id: flick

        anchors.fill: parent
        contentWidth: width
        // The undo bar lies over the last rows, so they get room to scroll clear.
        contentHeight: content.implicitHeight + view.theme.fontSize * (view.engine.pendingAction !== null || view.engine.failure !== null ? 5 : 1)
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        QC.ScrollBar.vertical: QC.ScrollBar {
            id: bar

            width: 8
            contentItem: Rectangle {
                radius: 4
                color: view.theme.outline
                visible: bar.size < 1
            }
        }

        Column {
            id: content

            width: flick.width

            // ── nothing waiting ─────────────────────────────────────────────
            Item {
                visible: view.list.count === 0
                width: content.width
                height: empty.implicitHeight + view.theme.fontSize * 7

                Column {
                    id: empty

                    anchors.centerIn: parent
                    width: Math.min(parent.width - view.theme.fontSize * 4, view.theme.fontSize * 24)
                    spacing: Math.round(view.theme.fontSize / 2)

                    Pulse {
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: view.theme.of(view.words.empty.tone)
                        broken: view.words.empty.tone === "neutral" || view.words.empty.tone === "negative"
                    }

                    Text {
                        width: parent.width
                        text: view.words.empty.title
                        color: view.theme.text
                        font.pixelSize: Math.round(view.theme.fontSize * 1.25)
                        font.weight: Font.Bold
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                    }

                    Text {
                        width: parent.width
                        text: view.words.empty.body
                        color: view.theme.textDim
                        font.pixelSize: view.theme.fontSize
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                    }
                }
            }

            // ── waiting ─────────────────────────────────────────────────────
            Repeater {
                model: view.list.groups

                delegate: Column {
                    id: group

                    required property var modelData
                    required property int index

                    readonly property int offset: {
                        var n = 0;
                        for (var i = 0; i < group.index; i++)
                            n += view.list.groups[i].items.length;
                        return n;
                    }
                    /** A run on GitHub while GitHub's own runners are in trouble. */
                    readonly property var suspect: group.modelData.id === "fix" && view.engine.actionsTrouble ? group.modelData.items.filter(it => it.kind === "run" && it.provider === "github") : []

                    width: content.width

                    Row {
                        x: view.theme.fontSize
                        height: Math.round(view.theme.fontSize * 2.3)
                        spacing: Math.round(view.theme.fontSize / 2)

                        Text {
                            id: name

                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: Math.round(view.theme.fontSize * 0.3)
                            text: view.words.groupName(group.modelData.id)
                            color: view.theme.text
                            font.pixelSize: view.theme.fontSize
                            font.weight: Font.Bold
                            Accessible.role: Accessible.Heading
                            Accessible.name: text
                        }

                        Text {
                            anchors.baseline: name.baseline
                            text: view.words.groupHint(group.modelData.id)
                            color: view.theme.textDim
                            font.pixelSize: view.theme.captionSize
                        }
                    }

                    Text {
                        visible: group.suspect.length > 0
                        x: view.theme.fontSize
                        width: parent.width - view.theme.fontSize * 2
                        bottomPadding: 4
                        text: group.suspect.length > 0 ? view.words.outage(group.suspect) : ""
                        color: view.theme.neutral
                        font.pixelSize: view.theme.captionSize
                        wrapMode: Text.Wrap
                    }

                    Repeater {
                        model: group.modelData.items

                        delegate: ForYouRow {
                            id: row

                            required property var modelData
                            required property int index

                            readonly property int place: group.offset + row.index

                            x: Math.round(view.theme.fontSize / 2)
                            width: group.width - x * 2
                            item: row.modelData
                            theme: view.theme
                            words: view.words
                            icons: view.icons
                            engine: view.engine
                            selected: view.currentIndex === row.place
                            expanded: view.expandedKey === Contract.itemKey(row.modelData)

                            onHovered: {
                                if (view.currentIndex !== row.place)
                                    view.select(row.place);
                            }
                            onOpened: keepOpen => view.open(row.modelData, keepOpen)
                            onOpenUrl: url => view.openUrl(url, false)
                            onMore: view.toggle(row.modelData)
                            onLater: view.engine.later(row.modelData)
                            onDone: view.engine.done(row.modelData)
                            onExpandedChanged: {
                                if (row.expanded)
                                    revealSoon.row = row;
                            }

                            Connections {
                                target: view
                                enabled: row.selected

                                function onRevealCurrent() {
                                    view.reveal(row);
                                }
                            }
                        }
                    }
                }
            }

            // ── not waiting ─────────────────────────────────────────────────
            Item {
                visible: view.folds.length > 0 || view.list.later.length > 0
                width: content.width
                height: view.theme.fontSize

                Rectangle {
                    x: view.theme.fontSize
                    width: parent.width - x * 2
                    anchors.verticalCenter: parent.verticalCenter
                    height: 1
                    color: view.theme.line
                }
            }

            Repeater {
                model: view.folds

                delegate: Column {
                    id: section

                    required property var modelData

                    readonly property bool open: view.openFold === section.modelData.id

                    function toggle() {
                        view.openFold = section.open ? "" : section.modelData.id;
                    }

                    function drop(item) {
                        if (section.modelData.id === "bots")
                            view.engine.done(item);
                        else
                            view.engine.markRead(item);
                    }

                    width: content.width

                    RowLayout {
                        x: view.theme.fontSize
                        width: content.width - x * 2

                        Text {
                            id: fold

                            Layout.fillWidth: true
                            text: view.words.fold(section.modelData.id, section.modelData.items.length, section.open)
                            color: foldArea.containsMouse || fold.activeFocus ? view.theme.text : view.theme.textDim
                            font.pixelSize: view.theme.fontSize
                            elide: Text.ElideRight
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: text
                            Accessible.onPressAction: section.toggle()
                            Keys.onReturnPressed: section.toggle()
                            Keys.onSpacePressed: section.toggle()

                            MouseArea {
                                id: foldArea

                                anchors.fill: parent
                                anchors.topMargin: -view.theme.fontSize / 2
                                anchors.bottomMargin: -view.theme.fontSize / 2
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: section.toggle()
                            }
                        }

                        TextButton {
                            theme: view.theme
                            quiet: true
                            text: view.words.clear
                            onClicked: {
                                endSoon.restart();
                                if (section.modelData.id === "bots")
                                    view.engine.clearBots();
                                else
                                    view.engine.clearUpdates();
                            }
                        }
                    }

                    Repeater {
                        model: section.open ? section.modelData.items : []

                        delegate: Item {
                            id: update

                            required property var modelData

                            x: Math.round(view.theme.fontSize / 2)
                            width: content.width - x * 2
                            height: updateBody.implicitHeight + view.theme.fontSize * 0.7

                            Accessible.role: Accessible.ListItem
                            Accessible.name: update.modelData.title
                            Accessible.onPressAction: view.open(update.modelData, false)

                            Rectangle {
                                anchors.fill: parent
                                radius: view.theme.radiusSmall
                                color: updateArea.containsMouse ? view.theme.track : "transparent"
                            }

                            MouseArea {
                                id: updateArea

                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: event => {
                                    if (event.button === Qt.MiddleButton)
                                        section.drop(update.modelData);
                                    else
                                        view.open(update.modelData, (event.modifiers & Qt.ControlModifier) !== 0);
                                }
                            }

                            Column {
                                id: updateBody

                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.round(view.theme.fontSize / 2)
                                width: parent.width - x * 2

                                Text {
                                    width: parent.width
                                    text: update.modelData.title
                                    textFormat: Text.PlainText
                                    color: view.theme.text
                                    font.pixelSize: view.theme.fontSize
                                    elide: Text.ElideRight
                                }

                                Text {
                                    width: parent.width
                                    text: [update.modelData.repo, section.modelData.id === "bots" ? update.modelData.actor : update.modelData.label, Fmt.since(update.modelData.updatedAt)].filter(s => s).join(" · ")
                                    textFormat: Text.PlainText
                                    color: view.theme.textDim
                                    font.pixelSize: view.theme.captionSize
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }
            }

            Repeater {
                model: view.list.later

                delegate: RowLayout {
                    id: held

                    required property var modelData

                    x: view.theme.fontSize
                    width: content.width - x * 2

                    Text {
                        Layout.fillWidth: true
                        text: view.words.heldBack(view.engine.laterUntil(held.modelData), held.modelData.title)
                        textFormat: Text.PlainText
                        color: view.theme.textDim
                        font.pixelSize: view.theme.fontSize
                        elide: Text.ElideRight
                    }

                    TextButton {
                        theme: view.theme
                        quiet: true
                        text: view.words.bringBack
                        onClicked: view.engine.bringBack(held.modelData)
                    }
                }
            }
        }
    }
}
