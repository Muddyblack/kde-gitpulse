// The top of the popup: the answer, how fresh it is, and three places to go.
//
// Platform-neutral — plain QtQuick only, driven by `theme`, `words`, `icons`.
import QtQuick
import QtQuick.Layouts

import "../../code/Http.js" as Http

ColumnLayout {
    id: head

    required property var theme
    required property var words
    required property var icons
    required property var engine
    /** [{ id, label }] */
    property var tabs: []
    property string currentTab: ""
    /** For a window without a frame of its own to close it with. */
    property bool closable: false
    /** Optional overrides for frontends that show an avatar + account summary. */
    property string titleOverride: ""
    property string subtitleOverride: ""
    property Component leading: null
    property bool showSearch: false
    property bool showGroup: false
    property bool grouped: false

    signal tabPicked(string id)
    signal searchRequested
    signal groupToggled
    signal configure
    signal closeRequested

    readonly property bool fresh: head.engine.primaryError === Http.ERR.NO_TOKEN
    /** Accounts failing while others work; nothing else would mention them. */
    readonly property var broken: head.engine.primaryError === "" ? head.engine.brokenAccounts : []
    readonly property bool signedOut: head.engine.primaryError === Http.ERR.AUTH || head.broken.some(b => b.error === Http.ERR.AUTH)
    readonly property string notice: head.fresh ? "" : head.words.notice(head.broken)

    spacing: 0

    // ── the answer ──────────────────────────────────────────────────────────
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: head.theme.fontSize
        Layout.rightMargin: Math.round(head.theme.fontSize / 2)
        Layout.topMargin: Math.round(head.theme.fontSize * 0.75)
        Layout.bottomMargin: Math.round(head.theme.fontSize / 2)
        spacing: head.leading !== null ? Math.round(head.theme.fontSize * 0.65) : 0

        Loader {
            visible: !head.fresh && head.leading !== null
            active: visible
            sourceComponent: head.leading
            Layout.alignment: Qt.AlignVCenter
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                Layout.fillWidth: true
                text: head.titleOverride !== "" && !head.fresh ? head.titleOverride : head.words.headline
                color: head.theme.text
                font.pixelSize: head.titleOverride !== "" && !head.fresh ? Math.round(head.theme.fontSize * 1.15) : head.theme.titleSize
                font.weight: head.titleOverride !== "" && !head.fresh ? Font.DemiBold : Font.Bold
                elide: Text.ElideRight
                Accessible.role: Accessible.Heading
                Accessible.name: text
            }

            Text {
                id: freshness

                /** Moves the "2 minutes ago" along between two polls. */
                property int tick: 0

                Layout.fillWidth: true
                visible: !head.fresh
                text: freshness.tick < 0 ? "" : (head.subtitleOverride !== "" ? head.subtitleOverride : head.words.freshness())
                color: head.theme.textDim
                font.pixelSize: head.theme.captionSize
                elide: Text.ElideRight

                Timer {
                    interval: 20000
                    repeat: true
                    running: freshness.visible && head.subtitleOverride === ""
                    onTriggered: freshness.tick++
                }
            }
        }

        GlyphButton {
            visible: !head.fresh && head.showSearch
            theme: head.theme
            icons: head.icons
            role: "search"
            text: "Search"
            shortcut: "/"
            onClicked: head.searchRequested()
        }

        GlyphButton {
            visible: !head.fresh && head.showGroup
            theme: head.theme
            icons: head.icons
            role: "group"
            text: "Group by repository"
            shortcut: "G"
            checked: head.grouped
            onClicked: head.groupToggled()
        }

        GlyphButton {
            visible: !head.fresh
            theme: head.theme
            icons: head.icons
            role: "refresh"
            text: head.words.refresh
            shortcut: "R"
            spinning: head.engine.busy
            onClicked: head.engine.refreshAll(false)
        }

        GlyphButton {
            theme: head.theme
            icons: head.icons
            role: "settings"
            text: head.words.settings
            onClicked: head.configure()
        }

        GlyphButton {
            visible: head.closable
            theme: head.theme
            icons: head.icons
            role: "close"
            text: head.words.close
            shortcut: "Esc"
            onClicked: head.closeRequested()
        }
    }

    // ── the three places ────────────────────────────────────────────────────
    RowLayout {
        visible: !head.fresh && head.tabs.length > 1
        Layout.fillWidth: true
        spacing: 0

        Repeater {
            model: head.tabs

            delegate: Item {
                id: tab

                required property var modelData

                readonly property bool active: head.currentTab === tab.modelData.id
                readonly property int count: tab.modelData.id === "you" ? head.engine.badge.needsYou : 0

                Layout.fillWidth: true
                Layout.preferredWidth: 1
                implicitHeight: Math.round(head.theme.fontSize * 2.8)
                activeFocusOnTab: true

                Accessible.role: Accessible.PageTab
                Accessible.name: tab.modelData.label
                Accessible.selected: tab.active
                Accessible.onPressAction: head.tabPicked(tab.modelData.id)
                Keys.onReturnPressed: head.tabPicked(tab.modelData.id)
                Keys.onSpacePressed: head.tabPicked(tab.modelData.id)

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 3
                    radius: head.theme.radiusSmall
                    color: area.containsMouse && !tab.active ? head.theme.track : "transparent"
                    border.width: tab.activeFocus ? 1 : 0
                    border.color: head.theme.accent
                }

                Row {
                    anchors.centerIn: parent
                    spacing: Math.round(head.theme.fontSize * 0.4)

                    Glyph {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !!tab.modelData.icon
                        implicitWidth: Math.round(head.theme.fontSize * 1.1)
                        implicitHeight: Math.round(head.theme.fontSize * 1.1)
                        icons: head.icons
                        role: tab.modelData.icon || ""
                        color: tab.active ? head.theme.text : head.theme.textDim
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: tab.modelData.label
                        color: tab.active ? head.theme.text : head.theme.textDim
                        font.pixelSize: head.theme.fontSize
                        font.weight: Font.DemiBold
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: tab.count > 0
                        width: Math.max(height, number.implicitWidth + head.theme.fontSize * 0.7)
                        height: Math.round(head.theme.captionSize * 1.55)
                        radius: height / 2
                        color: head.theme.accent

                        Text {
                            id: number

                            anchors.centerIn: parent
                            text: tab.count
                            color: head.theme.accentText
                            font.pixelSize: head.theme.captionSize
                            font.weight: Font.Bold
                        }
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: tab.active ? 3 : 1
                    color: tab.active ? head.theme.accent : head.theme.line
                }

                MouseArea {
                    id: area

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: head.tabPicked(tab.modelData.id)
                }
            }
        }
    }

    // ── what is wrong ───────────────────────────────────────────────────────
    Rectangle {
        visible: head.notice !== ""
        Layout.fillWidth: true
        implicitHeight: noticeRow.implicitHeight + head.theme.fontSize
        color: head.theme.wash("neutral", 0.2)

        RowLayout {
            id: noticeRow

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: head.theme.fontSize
            anchors.rightMargin: Math.round(head.theme.fontSize / 2)
            spacing: head.theme.fontSize

            Text {
                Layout.fillWidth: true
                text: head.notice
                color: head.theme.text
                font.pixelSize: head.theme.fontSize
                wrapMode: Text.Wrap
                Accessible.role: Accessible.AlertMessage
                Accessible.name: text
            }

            TextButton {
                theme: head.theme
                text: head.signedOut ? head.words.signIn : head.words.retry
                onClicked: {
                    if (head.signedOut)
                        head.configure();
                    else
                        head.engine.refreshAll(false);
                }
            }
        }
    }
}
