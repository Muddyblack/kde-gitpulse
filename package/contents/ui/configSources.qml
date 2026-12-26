// What is fetched, and how often.
//
// The intervals are separate on purpose: the notifications endpoint is cheap
// and wants to be current, the search API is expensive, and a profile changes
// about once a day.
import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami

import "../code/Pace.js" as Pace

KCM.SimpleKCM {
    id: page

    property alias cfg_actionsEnabled: actionsBox.checked
    property alias cfg_pullsEnabled: pullsBox.checked
    property alias cfg_issuesEnabled: issuesBox.checked
    property alias cfg_profileEnabled: profileBox.checked
    property alias cfg_copilotEnabled: copilotBox.checked
    property alias cfg_statusEnabled: statusBox.checked

    property alias cfg_inboxIntervalSec: inboxSpin.value
    property alias cfg_searchIntervalSec: searchSpin.value
    property alias cfg_actionsIntervalSec: actionsSpin.value
    property alias cfg_profileIntervalSec: profileSpin.value
    property alias cfg_statusIntervalSec: statusSpin.value

    property alias cfg_participatingOnly: participatingBox.checked
    property alias cfg_includeRead: includeReadBox.checked

    /** Rough worst case, so the cost of a setting is visible while changing it. */
    readonly property int requestsPerHour: {
        var n = 3600 / Math.max(30, inboxSpin.value);
        if (pullsBox.checked)
            n += 2 * 3600 / Math.max(60, searchSpin.value);
        if (issuesBox.checked)
            n += 3600 / Math.max(60, searchSpin.value);
        if (actionsBox.checked)
            n += (1 + cfgWatchCount) * 3600 / Math.max(60, actionsSpin.value);
        if (profileBox.checked)
            n += 3600 / Math.max(300, profileSpin.value);
        return Math.round(n);
    }
    // The Account page owns this value; 6 is its default and a fair estimate.
    readonly property int cfgWatchCount: 6

    Kirigami.FormLayout {
        anchors.left: parent.left
        anchors.right: parent.right

        QQC2.CheckBox {
            id: actionsBox

            Kirigami.FormData.label: i18n("Look at:")
            text: i18n("Pipelines — workflow runs")
        }

        QQC2.CheckBox {
            id: pullsBox

            text: i18n("Pull requests")
        }

        QQC2.CheckBox {
            id: issuesBox

            text: i18n("Issues")
        }

        QQC2.CheckBox {
            id: profileBox

            text: i18n("Profile — stats and contribution graph")
        }

        QQC2.CheckBox {
            id: copilotBox

            text: i18n("Copilot")
        }

        QQC2.CheckBox {
            id: statusBox

            text: i18n("GitHub service status")
        }

        Item {
            Kirigami.FormData.isSection: true
        }

        QQC2.CheckBox {
            id: participatingBox

            Kirigami.FormData.label: i18n("Notifications:")
            text: i18n("Only threads I participate in")
        }

        QQC2.CheckBox {
            id: includeReadBox

            text: i18n("Also show already-read ones in Browse")
        }

        Item {
            Kirigami.FormData.isSection: true
        }

        QQC2.ComboBox {
            id: speedCombo

            implicitContentWidthPolicy: QQC2.ComboBox.WidestText

            readonly property string speed: Pace.of(inboxSpin.value, searchSpin.value, actionsSpin.value)
            /** Asked for the numbers, whatever they currently are. */
            property bool custom: false

            Kirigami.FormData.label: i18n("Check for news:")
            textRole: "label"
            valueRole: "id"
            model: [
                {
                    id: "relaxed",
                    label: i18n("Relaxed: every 3 minutes")
                },
                {
                    id: "normal",
                    label: i18n("Normal: every minute")
                },
                {
                    id: "fast",
                    label: i18n("Fast: every 30 seconds")
                },
                {
                    id: "custom",
                    label: i18n("Custom")
                }
            ]
            currentIndex: speedCombo.custom ? 3 : ["relaxed", "normal", "fast", "custom"].indexOf(speedCombo.speed)
            onActivated: index => {
                var pick = Pace.get(["relaxed", "normal", "fast", "custom"][index]);
                speedCombo.custom = pick === null;
                if (pick) {
                    inboxSpin.value = pick.inbox;
                    searchSpin.value = pick.search;
                    actionsSpin.value = pick.actions;
                }
                // Choosing an entry replaced the binding above.
                speedCombo.currentIndex = Qt.binding(() => speedCombo.custom ? 3 : ["relaxed", "normal", "fast", "custom"].indexOf(speedCombo.speed));
            }
        }

        QQC2.SpinBox {
            id: inboxSpin

            visible: speedCombo.currentIndex === 3
            Kirigami.FormData.label: i18n("Notifications every:")
            from: 30
            to: 3600
            stepSize: 30
            textFromValue: (value, locale) => i18np("%1 second", "%1 seconds", value)
            valueFromText: text => parseInt(text, 10)
        }

        QQC2.SpinBox {
            id: searchSpin

            visible: speedCombo.currentIndex === 3
            Kirigami.FormData.label: i18n("Pulls and issues every:")
            from: 60
            to: 3600
            stepSize: 30
            enabled: pullsBox.checked || issuesBox.checked
            textFromValue: (value, locale) => i18np("%1 second", "%1 seconds", value)
            valueFromText: text => parseInt(text, 10)
        }

        QQC2.SpinBox {
            id: actionsSpin

            visible: speedCombo.currentIndex === 3
            Kirigami.FormData.label: i18n("Pipelines every:")
            from: 60
            to: 3600
            stepSize: 60
            enabled: actionsBox.checked
            textFromValue: (value, locale) => i18np("%1 second", "%1 seconds", value)
            valueFromText: text => parseInt(text, 10)
        }

        QQC2.SpinBox {
            id: profileSpin

            visible: speedCombo.currentIndex === 3
            Kirigami.FormData.label: i18n("Profile every:")
            from: 300
            to: 86400
            stepSize: 300
            enabled: profileBox.checked || copilotBox.checked
            textFromValue: (value, locale) => i18np("%1 minute", "%1 minutes", Math.round(value / 60))
            valueFromText: text => parseInt(text, 10) * 60
        }

        QQC2.SpinBox {
            id: statusSpin

            visible: speedCombo.currentIndex === 3
            Kirigami.FormData.label: i18n("Service status every:")
            from: 60
            to: 3600
            stepSize: 60
            enabled: statusBox.checked
            textFromValue: (value, locale) => i18np("%1 second", "%1 seconds", value)
            valueFromText: text => parseInt(text, 10)
        }

        Kirigami.InlineMessage {
            Layout.fillWidth: true
            visible: true
            type: page.requestsPerHour > 4000 ? Kirigami.MessageType.Warning : Kirigami.MessageType.Information
            text: i18n("About %1 requests an hour, of GitHub's 5000. Unchanged data answers 304 and costs nothing, so the real figure is usually far lower.", page.requestsPerHour)
        }
    }
}
