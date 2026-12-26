// Popup footer: how fresh the data is, how much API budget is left, and the
// one bulk action.
import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.extras as PlasmaExtras

import "../code/Format.js" as Fmt
import "../code/Http.js" as Http

PlasmaExtras.PlasmoidHeading {
    id: footer

    required property var engine
    property bool glass: false

    signal markAllRead

    position: PlasmaExtras.PlasmoidHeading.Position.Footer

    Binding {
        target: footer.background
        property: "opacity"
        value: footer.glass ? 0 : 1
    }

    /** Re-evaluates the relative timestamp without polling anything. */
    property int tick: 0

    Timer {
        interval: 10000
        repeat: true
        running: footer.visible
        onTriggered: footer.tick++
    }

    readonly property string freshness: {
        if (footer.tick < 0)
            return "";
        switch (footer.engine.primaryError) {
        case Http.ERR.NO_TOKEN:
            return i18n("not configured");
        case Http.ERR.OFFLINE:
            return footer.engine.lastUpdateMs > 0 ? i18n("offline · cache %1 old", Fmt.relative(new Date(footer.engine.lastUpdateMs).toISOString())) : i18n("offline");
        case Http.ERR.RATE_LIMIT:
            return i18n("paused · last %1", Fmt.since(new Date(footer.engine.lastUpdateMs).toISOString()));
        }
        if (footer.engine.lastUpdateMs === 0)
            return i18n("waiting for first sync");
        return i18n("updated %1", Fmt.since(new Date(footer.engine.lastUpdateMs).toISOString()));
    }

    readonly property string freshTone: {
        switch (footer.engine.primaryError) {
        case Http.ERR.OFFLINE:
        case Http.ERR.AUTH:
            return "negative";
        case Http.ERR.RATE_LIMIT:
        case Http.ERR.NO_TOKEN:
            return "neutral";
        default:
            return "positive";
        }
    }

    readonly property Tones tones: Tones {}

    contentItem: RowLayout {
        spacing: Kirigami.Units.smallSpacing * 2

        Rectangle {
            Layout.alignment: Qt.AlignVCenter
            implicitWidth: Math.max(6, Math.round(Kirigami.Units.smallSpacing * 1.6))
            implicitHeight: implicitWidth
            radius: width / 2
            color: footer.tones.of(footer.freshTone)
        }

        PlasmaComponents.Label {
            text: footer.freshness
            font: Kirigami.Theme.smallFont
            color: Kirigami.Theme.disabledTextColor
            elide: Text.ElideRight
            Layout.fillWidth: true
        }

        // Rate meter — hidden until the forge has actually reported a limit.
        RowLayout {
            visible: footer.engine.rateLimit > 0
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.ToolTip.text: i18n("%1 of %2 GitHub API requests left this hour", footer.engine.rateRemaining, footer.engine.rateLimit)
            PlasmaComponents.ToolTip.visible: meterHover.hovered
            PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay

            HoverHandler {
                id: meterHover
            }

            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: Kirigami.Units.gridUnit * 2
                implicitHeight: Math.max(3, Math.round(Kirigami.Units.smallSpacing * 0.9))
                radius: height / 2
                color: footer.tones.track

                Rectangle {
                    readonly property real frac: footer.engine.rateLimit > 0 ? Math.max(0, footer.engine.rateRemaining) / footer.engine.rateLimit : 0

                    width: Math.max(parent.height, parent.width * frac)
                    height: parent.height
                    radius: parent.radius
                    color: frac <= 0.02 ? footer.tones.negative : frac < 0.25 ? footer.tones.neutral : footer.tones.positive

                    Behavior on width {
                        NumberAnimation {
                            duration: Kirigami.Units.longDuration
                        }
                    }
                }
            }

            PlasmaComponents.Label {
                text: Fmt.compact(footer.engine.rateRemaining)
                font.family: "monospace"
                font.pixelSize: Math.round(Kirigami.Theme.smallFont.pixelSize * 0.95)
                color: Kirigami.Theme.disabledTextColor
            }
        }

        Rectangle {
            id: markAllBtn

            readonly property bool active: footer.engine.badge.unread > 0

            implicitWidth: markAllRow.implicitWidth + Kirigami.Units.smallSpacing * 3
            implicitHeight: Math.round(footer.tones.fontSize * 1.9)
            radius: footer.tones.radiusSmall
            color: markAllArea.containsMouse && markAllBtn.active ? footer.tones.wash("accent", 0.18) : "transparent"
            opacity: markAllBtn.active ? 1 : 0.45

            Row {
                id: markAllRow

                anchors.centerIn: parent
                spacing: Math.round(Kirigami.Units.smallSpacing * 1.3)

                Kirigami.Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    source: "mail-mark-read"
                    isMask: true
                    color: footer.tones.text
                    implicitWidth: Kirigami.Units.iconSizes.small
                    implicitHeight: Kirigami.Units.iconSizes.small
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: i18n("Mark all read")
                    color: footer.tones.text
                    font.pixelSize: footer.tones.captionSize
                    font.weight: Font.Medium
                }
            }

            MouseArea {
                id: markAllArea

                anchors.fill: parent
                hoverEnabled: true
                enabled: markAllBtn.active
                cursorShape: Qt.PointingHandCursor
                onClicked: footer.markAllRead()
            }

            PlasmaComponents.ToolTip.text: i18n("Mark all notifications as read  ( Shift+M )")
            PlasmaComponents.ToolTip.visible: markAllArea.containsMouse
            PlasmaComponents.ToolTip.delay: Kirigami.Units.toolTipDelay
        }
    }
}
