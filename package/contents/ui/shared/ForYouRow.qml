// One thing that is waiting for you.
//
// Clicking opens it. Later, Done and More appear on the row the pointer or the
// keyboard is on, in the place where the others show their age, so nothing
// moves when they do.
//
// Platform-neutral — plain QtQuick only, driven by `theme`, `words`, `icons`.
import QtQuick
import QtQuick.Layouts

import "../../code/Forge.js" as Forge
import "../../code/Format.js" as Fmt

Item {
    id: row

    required property var item
    required property var theme
    required property var words
    required property var icons
    required property var engine
    property bool selected: false
    property bool expanded: false

    signal hovered
    signal opened(bool keepOpen)
    signal openUrl(string url)
    signal more
    signal later
    signal done

    readonly property string tone: ({
            review: "accent",
            reply: "neutral",
            fix: "negative",
            yours: row.item.verdict === "ready" ? "positive" : "neutral"
        })[row.item.group] || "muted"
    readonly property var acct: row.engine.accountFor(row.item.account)
    readonly property var caps: Forge.capabilities({
        provider: row.item.provider
    })
    readonly property bool isRun: row.item.kind === "run"
    readonly property bool unseen: row.engine.lastLookedMs > 0 && Date.parse(row.item.updatedAt) > row.engine.lastLookedMs

    readonly property string meta: {
        var parts = [];
        if (row.item.opened)
            parts.push(row.words.opened);
        var repo = row.item.repo;
        // Your own name in front of every repository says nothing.
        if (row.acct && row.acct.login && repo.indexOf(row.acct.login + "/") === 0)
            repo = repo.slice(row.acct.login.length + 1);
        parts.push(row.isRun || !row.item.number ? repo : repo + " " + row.item.number);
        var detail = row.words.detail(row.item);
        if (detail)
            parts.push(detail);
        if (row.engine.liveAccounts.length > 1)
            parts.push(row.words.forge(row.item));
        return parts.join(" · ");
    }

    implicitHeight: body.implicitHeight

    Accessible.role: Accessible.ListItem
    Accessible.name: row.item.title
    Accessible.description: row.meta + ", " + Fmt.since(row.item.updatedAt)
    Accessible.selected: row.selected
    Accessible.onPressAction: row.opened(false)

    Rectangle {
        anchors.fill: parent
        radius: row.theme.radiusSmall
        color: row.selected ? row.theme.wash("accent", 0.16) : "transparent"
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: Qt.PointingHandCursor
        // Movement, not entry: a list that shifts under a resting pointer must
        // not steal the selection from the keyboard.
        onPositionChanged: row.hovered()
        onClicked: event => {
            if (event.button === Qt.MiddleButton)
                row.done();
            else
                row.opened((event.modifiers & Qt.ControlModifier) !== 0);
        }
    }

    ColumnLayout {
        id: body

        width: row.width
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Math.round(row.theme.fontSize * 0.6)
            Layout.rightMargin: Math.round(row.theme.fontSize * 0.4)
            Layout.minimumHeight: Math.round(row.theme.fontSize * 3.8)
            spacing: Math.round(row.theme.fontSize * 0.75)

            Glyph {
                Layout.preferredWidth: Math.round(row.theme.fontSize * 1.3)
                Layout.preferredHeight: Layout.preferredWidth
                icons: row.icons
                role: row.item.group
                color: row.theme.of(row.tone)
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.minimumWidth: 0
                spacing: 1

                Text {
                    Layout.fillWidth: true
                    text: row.item.title
                    textFormat: Text.PlainText
                    color: row.theme.text
                    font.pixelSize: row.theme.fontSize
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }

                // Positioned by hand: a layout that has to share the width
                // between two texts elides the first while there is still room.
                Item {
                    id: line

                    Layout.fillWidth: true
                    implicitHeight: meta.implicitHeight

                    Text {
                        id: meta

                        width: Math.min(Math.ceil(implicitWidth), line.width - (diff.visible ? diff.width + diff.anchors.leftMargin : 0))
                        text: row.meta
                        textFormat: Text.PlainText
                        color: row.theme.textDim
                        font.pixelSize: row.theme.captionSize
                        elide: Text.ElideRight
                    }

                    DiffStat {
                        id: diff

                        anchors.left: meta.right
                        anchors.leftMargin: Math.round(row.theme.fontSize / 2)
                        anchors.verticalCenter: meta.verticalCenter
                        theme: row.theme
                        additions: row.item.additions
                        deletions: row.item.deletions
                    }
                }
            }

            Text {
                visible: !row.selected
                Layout.rightMargin: Math.round(row.theme.fontSize / 2)
                text: Fmt.relative(row.item.updatedAt)
                color: row.unseen ? row.theme.accent : row.theme.textDim
                font.pixelSize: row.theme.captionSize
                font.weight: row.unseen ? Font.DemiBold : Font.Normal
            }

            Row {
                visible: row.selected

                GlyphButton {
                    theme: row.theme
                    icons: row.icons
                    role: "later"
                    text: row.words.later
                    shortcut: "L"
                    activeFocusOnTab: false
                    onClicked: row.later()
                }

                GlyphButton {
                    theme: row.theme
                    icons: row.icons
                    role: "done"
                    text: row.words.done
                    shortcut: "D"
                    activeFocusOnTab: false
                    onClicked: row.done()
                }

                GlyphButton {
                    theme: row.theme
                    icons: row.icons
                    role: "more"
                    text: row.words.more
                    shortcut: row.words.space
                    checked: row.expanded
                    activeFocusOnTab: false
                    onClicked: row.more()
                }
            }
        }

        Flow {
            visible: row.expanded
            Layout.fillWidth: true
            Layout.leftMargin: Math.round(row.theme.fontSize * 2.65)
            Layout.rightMargin: Math.round(row.theme.fontSize / 2)
            Layout.bottomMargin: Math.round(row.theme.fontSize * 0.75)
            spacing: Math.round(row.theme.fontSize / 2)

            TextButton {
                theme: row.theme
                text: row.words.openVerb(row.item)
                onClicked: row.opened(false)
            }

            TextButton {
                visible: row.isRun && row.item.pullNumber > 0
                theme: row.theme
                text: row.words.openPull(row.item.pullNumber)
                onClicked: row.openUrl(Forge.itemPullUrl(row.item))
            }

            TextButton {
                visible: row.isRun && row.caps.rerun
                theme: row.theme
                text: row.words.rerun(row.item)
                onClicked: row.engine.rerun(row.item)
            }

            TextButton {
                theme: row.theme
                text: copied.running ? row.words.copied : row.words.copyLink
                onClicked: {
                    clipboard.text = row.item.url;
                    clipboard.selectAll();
                    clipboard.copy();
                    copied.restart();
                }

                Timer {
                    id: copied

                    interval: 2000
                }
            }

            TextButton {
                visible: row.item.threadId !== "" && row.caps.unsubscribe
                theme: row.theme
                text: row.words.unsubscribe
                onClicked: row.engine.unsubscribe(row.item)
            }

            TextButton {
                theme: row.theme
                text: row.words.repository
                onClicked: row.openUrl(Forge.itemRepoUrl(row.item))
            }

            TextButton {
                theme: row.theme
                text: row.words.mute(row.item.repo)
                onClicked: row.engine.muteRepo(row.item.repo)
            }
        }
    }

    // QML has no clipboard API; a hidden TextEdit is the standard way in.
    TextEdit {
        id: clipboard

        visible: false
        width: 0
        height: 0
    }
}
