// Signing in, inside the popup, for someone who has just installed this.
//
// Two steps: where is your code, and how may we read it. A token is checked
// against the forge before anything is saved, so the popup never moves on to a
// list that cannot load.
//
// Platform-neutral — plain QtQuick only, driven by `theme`, `words`, `icons`.
import QtQuick
import QtQuick.Controls.Basic as QC
import QtQuick.Layouts

import "../../code/Forge.js" as Forge
import "../../code/Http.js" as Http

Flickable {
    id: view

    required property var theme
    required property var words
    /** "", "probing", "ok", "missing", "unauthenticated" — see GhToken.qml. */
    property string cliState: ""

    /** A checked account, ready to be saved. */
    signal connected(var account)
    /** Start or stop asking the GitHub CLI for its token. */
    signal cliWanted(bool wanted)
    signal openUrl(string url)
    signal configure

    property string provider: ""
    property bool ownServer: false
    property bool viaCli: false
    property bool checking: false
    property string problem: ""

    readonly property var draft: Forge.normalise({
        provider: view.provider || "github",
        host: view.ownServer ? address.text : "",
        token: token.text.trim(),
        useCli: view.viaCli
    })
    readonly property bool hasAddress: !view.ownServer || address.text.trim() !== ""

    function pick(provider, own) {
        view.provider = provider;
        view.ownServer = own;
        view.problem = "";
    }

    function back() {
        view.provider = "";
        view.viaCli = false;
        view.checking = false;
        view.problem = "";
        token.text = "";
        view.cliWanted(false);
    }

    function check() {
        if (view.checking || !view.hasAddress || token.text.trim() === "")
            return;
        var draft = view.draft;
        view.checking = true;
        view.problem = "";
        Forge.viewer(draft, function (res) {
            // Went back, or edited the token, while it was being checked.
            if (!view.checking || view.draft.token !== draft.token || view.draft.host !== draft.host)
                return;
            view.checking = false;
            if (res.ok)
                view.connected(draft);
            else
                view.problem = view.words.signInProblem(draft, res);
        });
    }

    onCliStateChanged: {
        if (view.viaCli && view.cliState === "ok")
            view.connected(view.draft);
    }

    contentWidth: width
    contentHeight: page.implicitHeight + view.theme.fontSize * 3
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    component Field: Rectangle {
        id: field

        property alias text: input.text
        property string hint: ""
        property bool secret: false

        signal accepted

        Layout.fillWidth: true
        implicitHeight: Math.round(view.theme.fontSize * 2.8)
        radius: view.theme.radiusSmall
        color: view.theme.track
        border.width: 1
        border.color: input.activeFocus ? view.theme.accent : view.theme.outline

        QC.TextField {
            id: input

            anchors.fill: parent
            leftPadding: Math.round(view.theme.fontSize * 0.8)
            rightPadding: leftPadding
            background: null
            color: view.theme.text
            placeholderText: field.hint
            placeholderTextColor: view.theme.textDim
            font.pixelSize: view.theme.fontSize
            echoMode: field.secret ? TextInput.Password : TextInput.Normal
            onTextEdited: view.problem = ""
            onAccepted: field.accepted()
        }
    }

    component Note: Text {
        Layout.fillWidth: true
        color: view.theme.textDim
        font.pixelSize: view.theme.fontSize
        wrapMode: Text.Wrap
    }

    ColumnLayout {
        id: page

        x: Math.round(view.theme.fontSize * 1.6)
        y: x
        width: view.width - x * 2
        spacing: view.theme.fontSize

        Pulse {
            color: view.theme.accent
        }

        Text {
            Layout.fillWidth: true
            text: view.provider === "" ? view.words.whereIsCode : view.ownServer ? view.words.ownServer : view.words.signInTo(Forge.descriptor(view.provider).label)
            color: view.theme.text
            font.pixelSize: Math.round(view.theme.titleSize * 1.15)
            font.weight: Font.Bold
            wrapMode: Text.Wrap
        }

        // ── where ───────────────────────────────────────────────────────────
        Note {
            visible: view.provider === ""
            text: view.words.startWithOne
        }

        Repeater {
            model: view.provider !== "" ? [] : Forge.PROVIDERS.map(p => ({
                        id: p.id,
                        label: p.label,
                        sub: p.defaultHost.replace("https://", ""),
                        own: false
                    })).concat([
                {
                    id: "codeberg",
                    label: view.words.ownServer,
                    sub: "Forgejo, Gitea, GitLab, GitHub Enterprise",
                    own: true
                }
            ])

            delegate: Rectangle {
                id: choice

                required property var modelData

                Layout.fillWidth: true
                implicitHeight: names.implicitHeight + view.theme.fontSize * 1.3
                radius: view.theme.radiusSmall
                color: area.containsMouse ? view.theme.wash("accent", 0.16) : view.theme.track
                border.width: 1
                border.color: choice.activeFocus || area.containsMouse ? view.theme.accent : view.theme.outline
                activeFocusOnTab: true

                Accessible.role: Accessible.Button
                Accessible.name: choice.modelData.label
                Accessible.onPressAction: view.pick(choice.modelData.id, choice.modelData.own)
                Keys.onReturnPressed: view.pick(choice.modelData.id, choice.modelData.own)
                Keys.onSpacePressed: view.pick(choice.modelData.id, choice.modelData.own)

                Column {
                    id: names

                    anchors.left: parent.left
                    anchors.leftMargin: view.theme.fontSize
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                        text: choice.modelData.label
                        color: view.theme.text
                        font.pixelSize: Math.round(view.theme.fontSize * 1.1)
                        font.weight: Font.DemiBold
                    }

                    Text {
                        text: choice.modelData.sub
                        color: view.theme.textDim
                        font.pixelSize: view.theme.captionSize
                    }
                }

                MouseArea {
                    id: area

                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: view.pick(choice.modelData.id, choice.modelData.own)
                }
            }
        }

        // ── how ─────────────────────────────────────────────────────────────
        Segments {
            visible: view.provider !== "" && view.ownServer
            Layout.fillWidth: true
            theme: view.theme
            currentId: view.provider
            tabs: [
                {
                    id: "codeberg",
                    label: "Forgejo / Gitea"
                },
                {
                    id: "gitlab",
                    label: "GitLab"
                },
                {
                    id: "github",
                    label: "GitHub Enterprise"
                }
            ]
            onSelected: id => view.pick(id, true)
        }

        Field {
            id: address

            visible: view.provider !== "" && view.ownServer
            hint: "git.example.com"
        }

        Note {
            visible: address.visible && address.text.trim() !== ""
            text: view.words.willConnect(view.draft.host)
            font.pixelSize: view.theme.captionSize
        }

        Rectangle {
            visible: view.provider === "github" && !view.ownServer
            Layout.fillWidth: true
            implicitHeight: cli.implicitHeight + view.theme.fontSize * 2
            radius: view.theme.radiusSmall
            color: view.theme.wash("accent", 0.16)

            ColumnLayout {
                id: cli

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.margins: view.theme.fontSize
                spacing: Math.round(view.theme.fontSize * 0.75)

                Text {
                    Layout.fillWidth: true
                    text: view.words.cliOffer
                    color: view.theme.text
                    font.pixelSize: view.theme.fontSize
                    font.weight: Font.DemiBold
                    wrapMode: Text.Wrap
                }

                Text {
                    Layout.fillWidth: true
                    visible: text !== ""
                    text: view.viaCli ? view.words.cliState(view.cliState) : ""
                    color: view.cliState === "missing" || view.cliState === "unauthenticated" ? view.theme.neutral : view.theme.textDim
                    font.pixelSize: view.theme.captionSize
                    wrapMode: Text.Wrap
                }

                TextButton {
                    Layout.fillWidth: true
                    implicitHeight: Math.round(view.theme.fontSize * 2.8)
                    theme: view.theme
                    primary: true
                    text: view.words.cliUse
                    onClicked: {
                        // Off and on again, so a second press asks again.
                        view.cliWanted(false);
                        view.viaCli = true;
                        view.cliWanted(true);
                    }
                }
            }
        }

        Note {
            visible: view.provider === "github" && !view.ownServer
            text: view.words.orToken
        }

        RowLayout {
            visible: view.provider !== ""
            Layout.fillWidth: true
            spacing: view.theme.fontSize

            Note {
                text: view.words.tokenStep(Forge.descriptor(view.provider || "github").scopes)
            }

            TextButton {
                theme: view.theme
                enabled: view.hasAddress
                text: view.words.createToken
                onClicked: view.openUrl(Forge.tokenUrl(view.draft))
            }
        }

        RowLayout {
            visible: view.provider !== ""
            Layout.fillWidth: true
            spacing: Math.round(view.theme.fontSize / 2)

            Field {
                id: token

                secret: true
                hint: view.words.pasteToken
                onAccepted: view.check()
            }

            TextButton {
                implicitHeight: token.implicitHeight
                theme: view.theme
                primary: token.text.trim() !== ""
                enabled: !view.checking && view.hasAddress && token.text.trim() !== ""
                text: view.checking ? view.words.checkingToken : view.words.connect
                onClicked: view.check()
            }
        }

        Text {
            Layout.fillWidth: true
            visible: view.problem !== ""
            text: view.problem
            color: view.theme.negative
            font.pixelSize: view.theme.fontSize
            wrapMode: Text.Wrap
            Accessible.role: Accessible.AlertMessage
            Accessible.name: text
        }

        Note {
            visible: view.provider !== ""
            text: view.words.promise
            font.pixelSize: view.theme.captionSize
        }

        RowLayout {
            Layout.fillWidth: true

            TextButton {
                visible: view.provider !== ""
                theme: view.theme
                text: view.words.back
                onClicked: view.back()
            }

            Item {
                Layout.fillWidth: true
            }

            TextButton {
                theme: view.theme
                quiet: true
                text: view.words.allSettings
                onClicked: view.configure()
            }
        }
    }
}
