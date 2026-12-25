// What needs you, when to say so, and which tab opens first.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

import "../code/Triage.js" as Triage

KCM.SimpleKCM {
    id: page

    property alias cfg_notifyEnabled: notifyBox.checked
    property alias cfg_quietHoursEnabled: quietBox.checked
    property alias cfg_quietFromHour: quietFrom.value
    property alias cfg_quietToHour: quietTo.value
    property alias cfg_groupByRepo: groupBox.checked
    property alias cfg_undoWindowSec: undoSpin.value
    property string cfg_defaultTab: "you"

    readonly property var tabChoices: [
        {
            id: "you",
            label: i18n("For you")
        },
        {
            id: "browse",
            label: i18n("Browse")
        },
        {
            id: "profile",
            label: i18n("Profile")
        },
        {
            id: "copilot",
            label: i18n("Copilot")
        },
        {
            id: "status",
            label: i18n("GitHub status")
        }
    ]

    /** See Triage.js: "review:notify,reply:count,…". */
    property string cfg_attention: ""
    readonly property var attention: Triage.parseAttention(page.cfg_attention)
    readonly property var groups: [
        {
            id: "review",
            label: i18n("Someone asks for your review")
        },
        {
            id: "reply",
            label: i18n("Someone mentions you or your team")
        },
        {
            id: "fix",
            label: i18n("A pipeline of yours fails, or a security alert")
        },
        {
            id: "yours",
            label: i18n("Your pull request is approved or needs changes")
        },
        {
            id: "assigned",
            label: i18n("An issue is assigned to you")
        },
        {
            id: "bots",
            label: i18n("A bot asks for your review")
        }
    ]

    Kirigami.FormLayout {
        anchors.left: parent.left
        anchors.right: parent.right

        GridLayout {
            Kirigami.FormData.label: i18n("What needs you:")
            Kirigami.FormData.labelAlignment: Qt.AlignTop
            columns: 3
            columnSpacing: Kirigami.Units.largeSpacing
            rowSpacing: Kirigami.Units.smallSpacing

            Item {
                Layout.fillWidth: true
            }

            QQC2.Label {
                text: i18n("In For you")
                font: Kirigami.Theme.smallFont
                Layout.alignment: Qt.AlignHCenter
            }

            QQC2.Label {
                text: i18n("Notify me")
                font: Kirigami.Theme.smallFont
                Layout.alignment: Qt.AlignHCenter
            }

            // Three repeaters over one list: a GridLayout fills by order, and a
            // delegate is a single item, so a row cannot be one.
            Repeater {
                model: page.groups.length * 3

                delegate: Loader {
                    id: cell

                    required property int index

                    readonly property var group: page.groups[Math.floor(cell.index / 3)]
                    readonly property string mode: page.attention[cell.group.id]

                    Layout.alignment: cell.index % 3 === 0 ? Qt.AlignLeft : Qt.AlignHCenter
                    sourceComponent: cell.index % 3 === 0 ? name : cell.index % 3 === 1 ? lists : notifies

                    Component {
                        id: name

                        QQC2.Label {
                            text: cell.group.label
                        }
                    }

                    Component {
                        id: lists

                        QQC2.CheckBox {
                            checked: cell.mode !== "off"
                            Accessible.name: i18n("%1: in For you", cell.group.label)
                            onToggled: page.cfg_attention = Triage.setAttention(page.cfg_attention, cell.group.id, checked ? "notify" : "off")
                        }
                    }

                    Component {
                        id: notifies

                        QQC2.CheckBox {
                            enabled: cell.mode !== "off" && notifyBox.checked
                            checked: cell.mode === "notify"
                            Accessible.name: i18n("%1: notify me", cell.group.label)
                            onToggled: page.cfg_attention = Triage.setAttention(page.cfg_attention, cell.group.id, checked ? "notify" : "count")
                        }
                    }
                }
            }
        }

        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            color: Kirigami.Theme.disabledTextColor
            text: i18n("Whatever is not in For you still shows up below it, among the updates, and in Browse.")
        }

        Item {
            Kirigami.FormData.isSection: true
        }

        QQC2.CheckBox {
            id: notifyBox

            Kirigami.FormData.label: i18n("Notifications:")
            text: i18n("Tell the desktop when something new needs me")
        }

        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            color: Kirigami.Theme.disabledTextColor
            text: i18n("Gitpulse raises a normal desktop notification. Whether that makes a sound, shows a popup or stays silent during Do Not Disturb is decided in System Settings ▸ Notifications, alongside every other application.")
        }

        QQC2.CheckBox {
            id: quietBox

            Kirigami.FormData.label: i18n("Quiet hours:")
            enabled: notifyBox.checked
            text: i18n("Do not interrupt me between")
        }

        RowLayout {
            enabled: quietBox.checked && notifyBox.checked
            spacing: Kirigami.Units.smallSpacing

            QQC2.SpinBox {
                id: quietFrom

                from: 0
                to: 23
                textFromValue: (value, locale) => ("0" + value).slice(-2) + ":00"
                valueFromText: text => parseInt(text, 10) || 0
            }

            QQC2.Label {
                text: i18n("and")
            }

            QQC2.SpinBox {
                id: quietTo

                from: 0
                to: 23
                textFromValue: (value, locale) => ("0" + value).slice(-2) + ":00"
                valueFromText: text => parseInt(text, 10) || 0
            }
        }

        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            color: Kirigami.Theme.disabledTextColor
            // Deliberately not "pause polling": the point is that the badge is
            // right when you next look at it, without having been interrupted.
            text: i18n("The tray badge and every list keep updating during quiet hours — only the notification is withheld, so nothing is missed.")
        }

        Item {
            Kirigami.FormData.isSection: true
        }

        QQC2.ComboBox {
            id: tabCombo

            implicitContentWidthPolicy: QQC2.ComboBox.WidestText

            Kirigami.FormData.label: i18n("Open on:")
            textRole: "label"
            valueRole: "id"
            model: page.tabChoices
            onActivated: page.cfg_defaultTab = currentValue

            Component.onCompleted: {
                for (var i = 0; i < page.tabChoices.length; i++) {
                    if (page.tabChoices[i].id === page.cfg_defaultTab) {
                        currentIndex = i;
                        return;
                    }
                }
                // An older id, such as "pulls": Browse is where it went.
                currentIndex = page.cfg_defaultTab === "inbox" ? 0 : 1;
            }
        }

        QQC2.CheckBox {
            id: groupBox

            Kirigami.FormData.label: i18n("Lists:")
            text: i18n("Group Browse by repository")
        }

        Item {
            Kirigami.FormData.isSection: true
        }

        QQC2.SpinBox {
            id: undoSpin

            Kirigami.FormData.label: i18n("Undo window:")
            from: 0
            to: 30
            textFromValue: (value, locale) => value === 0 ? i18n("no undo") : i18np("%1 second", "%1 seconds", value)
            valueFromText: text => parseInt(text, 10) || 0
        }

        QQC2.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            font: Kirigami.Theme.smallFont
            color: Kirigami.Theme.disabledTextColor
            text: i18n("Done, Clear, Unsubscribe and Re-run wait this long before contacting the server, because it cannot take them back. Set it to zero to send immediately.")
        }
    }
}
