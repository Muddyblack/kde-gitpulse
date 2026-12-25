// Hover breakdown for the tray icon.
//
// Answers "is there anything for me?" without opening anything — which is the
// question the badge raises and cannot itself answer.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.extras as PlasmaExtras

import "../code/Format.js" as Fmt

ColumnLayout {
    id: tip

    required property var engine
    required property var words

    Layout.minimumWidth: Kirigami.Units.gridUnit * 14
    spacing: Kirigami.Units.smallSpacing

    RowLayout {
        spacing: Kirigami.Units.smallSpacing * 2

        Avatar {
            login: tip.engine.viewerLogin
            source: tip.engine.avatarSource
            Layout.preferredWidth: Kirigami.Units.iconSizes.medium
            Layout.preferredHeight: Kirigami.Units.iconSizes.medium
        }

        ColumnLayout {
            spacing: 0

            PlasmaExtras.Heading {
                level: 4
                text: i18n("Gitpulse")
                Layout.fillWidth: true
            }

            PlasmaComponents.Label {
                Layout.fillWidth: true
                elide: Text.ElideRight
                font: Kirigami.Theme.smallFont
                color: Kirigami.Theme.disabledTextColor
                text: tip.words.headline
            }
        }
    }

    Kirigami.Separator {
        Layout.fillWidth: true
        visible: tip.engine.everLoaded
    }

    Repeater {
        model: tip.engine.forYou.groups.map(g => ({
                    label: tip.words.groupName(g.id),
                    value: g.items.length
                })).concat([
            {
                label: i18n("Updates"),
                value: tip.engine.forYou.updates.length
            }
        ])

        delegate: RowLayout {
            required property var modelData

            visible: tip.engine.everLoaded
            spacing: Kirigami.Units.gridUnit
            Layout.fillWidth: true

            PlasmaComponents.Label {
                text: parent.modelData.label
                font: Kirigami.Theme.smallFont
                color: Kirigami.Theme.disabledTextColor
                Layout.fillWidth: true
            }

            PlasmaComponents.Label {
                text: Fmt.compact(parent.modelData.value)
                font.family: "monospace"
                font.pixelSize: Kirigami.Theme.smallFont.pixelSize
                color: parent.modelData.value > 0 ? Kirigami.Theme.textColor : Kirigami.Theme.disabledTextColor
            }
        }
    }

    PlasmaComponents.Label {
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.smallSpacing
        font: Kirigami.Theme.smallFont
        color: Kirigami.Theme.disabledTextColor
        text: tip.words.freshness()
    }
}
