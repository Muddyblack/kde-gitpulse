// The drawer behind a row's chevron: details, then the rarer verbs.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents

import "../code/Contract.js" as Contract
import "../code/Format.js" as Fmt
import "../code/Forge.js" as Forge

ColumnLayout {
    id: drawer

    required property var item
    required property var engine
    required property var tones

    signal openRequested
    signal openUrlRequested(string url)
    signal done

    readonly property bool isNotification: drawer.item.kind === Contract.KIND.NOTIFICATION
    readonly property bool isRun: drawer.item.kind === Contract.KIND.RUN
    /**
     * What this item's forge can actually do.
     *
     * Forgejo has no API to re-run a workflow and no per-thread subscription;
     * offering the buttons anyway would make them look broken rather than
     * absent.
     */
    readonly property var caps: Forge.capabilities({
        provider: drawer.item.provider
    })

    readonly property int runPull: drawer.isRun && drawer.item.pullNumber ? drawer.item.pullNumber : 0

    // Styled to match shared/TextButton.qml (icon + label pill) instead of
    // heavy stock Plasma buttons that clash with the translucent popup.
    component DrawerButton: Rectangle {
        id: btn

        property string iconName: ""
        property string text: ""
        property string toolTipText: ""

        signal clicked

        implicitWidth: content.implicitWidth + drawer.tones.fontSize * 1.1
        implicitHeight: Math.round(drawer.tones.fontSize * 2.0)
        radius: drawer.tones.radiusSmall
        color: area.containsMouse || btn.activeFocus ? drawer.tones.wash("accent", 0.18) : "transparent"
        border.width: 1
        border.color: btn.activeFocus || area.containsMouse ? drawer.tones.accent : drawer.tones.outline
        opacity: btn.enabled ? 1 : 0.45
        activeFocusOnTab: true

        Accessible.role: Accessible.Button
        Accessible.name: btn.text
        Accessible.onPressAction: btn.clicked()

        Keys.onReturnPressed: btn.clicked()
        Keys.onEnterPressed: btn.clicked()
        Keys.onSpacePressed: btn.clicked()

        Behavior on color {
            ColorAnimation {
                duration: drawer.tones.shortDuration
            }
        }

        Row {
            id: content

            anchors.centerIn: parent
            spacing: Math.round(drawer.tones.fontSize * 0.4)

            Kirigami.Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: btn.iconName !== ""
                source: btn.iconName
                isMask: true
                color: drawer.tones.text
                implicitWidth: Math.round(drawer.tones.fontSize * 1.05)
                implicitHeight: Math.round(drawer.tones.fontSize * 1.05)
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: btn.text
                color: drawer.tones.text
                font.pixelSize: drawer.tones.captionSize
                font.weight: Font.Medium
            }
        }

        MouseArea {
            id: area

            anchors.fill: parent
            hoverEnabled: true
            enabled: btn.enabled
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }

        PlasmaComponents.ToolTip.text: btn.toolTipText
        PlasmaComponents.ToolTip.visible: btn.toolTipText !== "" && area.containsMouse
        PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
    }

    spacing: Kirigami.Units.smallSpacing

    Rectangle {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.rightMargin: Kirigami.Units.smallSpacing
        Layout.bottomMargin: Kirigami.Units.smallSpacing
        Layout.preferredHeight: inner.implicitHeight + Kirigami.Units.smallSpacing * 2
        radius: drawer.tones.radiusSmall
        color: drawer.tones.track
        border.width: 1
        border.color: drawer.tones.line

        ColumnLayout {
            id: inner

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Kirigami.Units.smallSpacing
            anchors.leftMargin: Kirigami.Units.gridUnit * 1.6
            spacing: Kirigami.Units.smallSpacing

            // ── details ─────────────────────────────────────────────────────
            Repeater {
                model: drawer.details

                delegate: RowLayout {
                    required property var modelData

                    spacing: Kirigami.Units.smallSpacing * 2
                    Layout.fillWidth: true

                    PlasmaComponents.Label {
                        text: parent.modelData.key
                        font.family: "monospace"
                        font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * 0.9)
                        color: Kirigami.Theme.disabledTextColor
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 3.5
                    }

                    PlasmaComponents.Label {
                        text: parent.modelData.value
                        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            // ── verbs ───────────────────────────────────────────────────────
            Flow {
                Layout.fillWidth: true
                Layout.topMargin: Kirigami.Units.smallSpacing
                spacing: Kirigami.Units.smallSpacing

                DrawerButton {
                    iconName: "internet-services"
                    text: i18n("Open")
                    onClicked: drawer.openRequested()
                }

                DrawerButton {
                    visible: drawer.isNotification
                    iconName: "mail-mark-read"
                    text: i18n("Done")
                    enabled: drawer.item.unread === true || drawer.item.counts === true
                    onClicked: {
                        drawer.engine.dismiss(drawer.item);
                        drawer.done();
                    }
                }

                DrawerButton {
                    visible: drawer.isNotification && drawer.caps.unsubscribe
                    iconName: "notifications-disabled"
                    text: i18n("Unsubscribe")
                    toolTipText: i18n("Stop receiving notifications for this thread")
                    onClicked: {
                        drawer.engine.unsubscribe(drawer.item);
                        drawer.done();
                    }
                }

                DrawerButton {
                    visible: drawer.runPull > 0
                    iconName: "vcs-merge-request"
                    text: i18n("Pull request #%1", drawer.runPull)
                    toolTipText: i18n("Open the pull request this run belongs to")
                    onClicked: {
                        drawer.openUrlRequested(Forge.itemPullUrl(drawer.item));
                        drawer.done();
                    }
                }

                DrawerButton {
                    visible: drawer.isRun && drawer.caps.rerun
                    iconName: "view-refresh"
                    text: i18n("Re-run")
                    onClicked: {
                        drawer.engine.rerun(drawer.item);
                        drawer.done();
                    }
                }

                DrawerButton {
                    iconName: "folder-git"
                    text: i18n("Repository")
                    onClicked: {
                        drawer.openUrlRequested(Forge.itemRepoUrl(drawer.item));
                        drawer.done();
                    }
                }

                DrawerButton {
                    readonly property bool pinned: drawer.engine.pinned(drawer.item.repo)

                    iconName: pinned ? "window-unpin" : "window-pin"
                    text: pinned ? i18n("Unpin repo") : i18n("Pin repo")
                    toolTipText: i18n("Pinned repositories come first in Browse")
                    onClicked: {
                        drawer.engine.togglePin(drawer.item.repo);
                        drawer.done();
                    }
                }

                DrawerButton {
                    iconName: "notifications-disabled"
                    text: i18n("Mute repo")
                    toolTipText: i18n("Hide everything from %1 until you unmute it in settings", drawer.item.repo)
                    onClicked: {
                        drawer.engine.muteRepo(drawer.item.repo);
                        drawer.done();
                    }
                }

                DrawerButton {
                    iconName: "edit-copy"
                    text: i18n("Copy link")
                    onClicked: {
                        clipboard.text = drawer.item.url;
                        clipboard.selectAll();
                        clipboard.copy();
                        drawer.done();
                    }
                }
            }
        }

        // QML has no clipboard API; a hidden TextEdit is the standard way in.
        // It lives inside the Rectangle so no layout tries to manage it.
        TextEdit {
            id: clipboard

            visible: false
            width: 0
            height: 0
        }
    }

    readonly property var details: {
        var d = [];
        if (drawer.item.actor)
            d.push({
                key: i18n("actor"),
                value: drawer.item.actor
            });
        if (drawer.item.reason)
            d.push({
                key: i18n("reason"),
                value: Fmt.humanise(drawer.item.reason)
            });
        if (drawer.item.detail)
            d.push({
                key: i18n("detail"),
                value: drawer.item.detail
            });
        d.push({
            key: i18n("updated"),
            value: Fmt.since(drawer.item.updatedAt)
        });
        if (drawer.item.duplicate)
            d.push({
                key: i18n("note"),
                value: i18n("also shown on another tab; counted once")
            });
        return d;
    }
}
