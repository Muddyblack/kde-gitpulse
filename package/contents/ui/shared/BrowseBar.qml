// Search, kinds and filters above the Browse list — and the list they yield.
//
// Platform-neutral — plain QtQuick only, driven by `theme`, `words`, `icons`.
// The rows themselves are each frontend's own; what is in them is `items`.
import QtQuick
import QtQuick.Layouts

import "../../code/Contract.js" as Contract
import "../../code/Triage.js" as Triage

ColumnLayout {
    id: bar

    required property var theme
    required property var words
    required property var icons
    required property var engine
    /** Section ids that are switched on, e.g. ["inbox", "pulls"]. */
    property var kinds: []
    property string kind: "all"
    property string filter: "all"
    property string query: ""
    property bool grouped: true

    signal groupToggled
    /** Down or Enter in the search field: on to the list. */
    signal proceed
    /** Alt and a digit while typing: a text field would swallow it. */
    signal tabWanted(int index)

    /** What was asked for no longer exists, e.g. its source was switched off. */
    readonly property string shown: bar.kinds.indexOf(bar.kind) >= 0 ? bar.kind : "all"
    readonly property var everything: Triage.everything(bar.engine.sections)
    /** Only pinned repositories. Remembered by the host, unlike the rest. */
    readonly property bool narrowed: bar.engine.pinnedOnly
    /** With nothing pinned, or nothing going on there, the choice is noise. */
    readonly property bool pinsMatter: bar.narrowed || bar.everything.some(it => bar.engine.pinned(it.repo))
    readonly property var pool: {
        var all = bar.shown === "all" ? bar.everything : (bar.engine.sections[bar.shown] || []);
        return bar.narrowed ? all.filter(it => bar.engine.pinned(it.repo)) : all;
    }
    readonly property var items: {
        var out = Contract.sortItems(Contract.search(Contract.applyChip(bar.pool, bar.filter), bar.query), bar.shown);
        return bar.grouped ? Contract.byRepo(out, repo => bar.engine.pinned(repo)) : out;
    }

    function pick(id) {
        bar.kind = id;
        bar.filter = "all";
    }

    function togglePinned() {
        if (bar.pinsMatter)
            bar.engine.showPinnedOnly(!bar.narrowed);
    }

    function reset() {
        bar.query = "";
        if (bar.narrowed)
            bar.engine.showPinnedOnly(false);
        bar.pick("all");
    }

    function focusSearch() {
        input.forceActiveFocus();
        input.selectAll();
    }

    spacing: Math.round(bar.theme.fontSize / 2)

    RowLayout {
        Layout.fillWidth: true
        spacing: Math.round(bar.theme.fontSize / 2)

        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Math.round(bar.theme.fontSize * 2.4)
            radius: bar.theme.radiusSmall
            color: bar.theme.track
            border.width: 1
            border.color: input.activeFocus ? bar.theme.accent : bar.theme.outline

            Glyph {
                id: lens

                anchors.left: parent.left
                anchors.leftMargin: Math.round(bar.theme.fontSize * 0.7)
                anchors.verticalCenter: parent.verticalCenter
                width: bar.theme.fontSize
                height: width
                icons: bar.icons
                role: "search"
                color: bar.theme.textDim
            }

            TextInput {
                id: input

                anchors.left: lens.right
                anchors.right: wipe.visible ? wipe.left : parent.right
                anchors.margins: Math.round(bar.theme.fontSize / 2)
                anchors.verticalCenter: parent.verticalCenter
                text: bar.query
                color: bar.theme.text
                selectionColor: bar.theme.accent
                selectedTextColor: bar.theme.accentText
                selectByMouse: true
                font.pixelSize: bar.theme.fontSize
                clip: true
                activeFocusOnTab: true
                Accessible.role: Accessible.EditableText
                Accessible.name: hint.text
                onTextEdited: bar.query = text
                Keys.priority: Keys.BeforeItem
                Keys.onPressed: event => {
                    if (!(event.modifiers & Qt.AltModifier) || event.key < Qt.Key_1 || event.key > Qt.Key_9)
                        return;
                    bar.tabWanted(event.key - Qt.Key_1);
                    event.accepted = true;
                }
                Keys.onDownPressed: bar.proceed()
                Keys.onReturnPressed: bar.proceed()
                Keys.onEscapePressed: event => {
                    if (bar.query === "")
                        event.accepted = false;
                    bar.query = "";
                    bar.proceed();
                }

                Text {
                    id: hint

                    anchors.fill: parent
                    visible: input.text === ""
                    text: bar.words.searchHint
                    color: bar.theme.textDim
                    font: input.font
                    elide: Text.ElideRight
                }
            }

            GlyphButton {
                id: wipe

                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: bar.query !== ""
                size: Math.round(bar.theme.fontSize * 2)
                theme: bar.theme
                icons: bar.icons
                role: "close"
                text: bar.words.clear
                onClicked: bar.query = ""
            }
        }

        GlyphButton {
            visible: bar.pinsMatter
            theme: bar.theme
            icons: bar.icons
            role: "pin"
            text: bar.words.pinnedOnly
            shortcut: "P"
            checked: bar.narrowed
            onClicked: bar.togglePinned()
        }

        GlyphButton {
            theme: bar.theme
            icons: bar.icons
            role: "group"
            text: bar.words.grouping
            shortcut: "G"
            checked: bar.grouped
            onClicked: bar.groupToggled()
        }
    }

    Flow {
        Layout.fillWidth: true
        spacing: Math.round(bar.theme.fontSize * 0.4)

        Repeater {
            model: ["all"].concat(bar.kinds)

            delegate: Chip {
                required property string modelData

                theme: bar.theme
                text: bar.words.kindName(modelData)
                active: bar.shown === modelData
                onClicked: bar.pick(modelData)
            }
        }
    }

    Flow {
        visible: bar.shown !== "all"
        Layout.fillWidth: true
        spacing: Math.round(bar.theme.fontSize * 0.4)

        Repeater {
            model: bar.words.filters(bar.shown)

            delegate: Chip {
                required property var modelData

                theme: bar.theme
                quiet: true
                text: modelData.label
                count: Contract.applyChip(bar.pool, modelData.id).length
                active: bar.filter === modelData.id
                enabled: count > 0 || modelData.id === "all" || active
                onClicked: bar.filter = modelData.id
            }
        }
    }
}
