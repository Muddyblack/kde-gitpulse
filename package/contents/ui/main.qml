// Gitpulse — Plasma 6 applet.
//
// This file is only the Plasma integration layer: configuration in, applet
// status and representations out. All GitHub behaviour lives in Engine.qml and
// the shared JS, which the Quickshell frontend reuses unchanged.
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.notification
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

import "../code/Format.js" as Fmt
import "../code/Forge.js" as Forge
import "../code/Triage.js" as Triage
import "engine" as EngineNS

PlasmoidItem {
    id: root

    // ── which tab the popup is showing ──────────────────────────────────────
    /** Where to open: also understands the tab ids from before For you. */
    readonly property var start: Triage.place(Plasmoid.configuration.defaultTab)
    readonly property string startKind: root.start.kind || "all"
    readonly property string startPane: root.start.pane || "profile"
    property string currentTab: root.tabs.some(t => t.id === root.start.tab) ? root.start.tab : "you"

    /** What Browse can show; "inbox" is always on. */
    readonly property var kinds: ["inbox"].concat(Plasmoid.configuration.pullsEnabled ? ["pulls"] : [], Plasmoid.configuration.issuesEnabled ? ["issues"] : [], Plasmoid.configuration.actionsEnabled ? ["actions"] : [])
    /** What the Profile tab can show. */
    readonly property var panes: [].concat(Plasmoid.configuration.profileEnabled ? ["profile"] : [], Plasmoid.configuration.copilotEnabled ? ["copilot"] : [], Plasmoid.configuration.statusEnabled ? ["status"] : [])

    readonly property Words words: Words {
        engine: root.engine
    }
    readonly property var tabs: root.words.tabs.filter(t => t.id !== "profile" || root.panes.length > 0)

    function cycleTab(delta) {
        var ids = root.tabs.map(function (t) {
            return t.id;
        });
        var i = ids.indexOf(root.currentTab);
        if (i < 0)
            i = 0;
        root.currentTab = ids[(i + delta + ids.length) % ids.length];
    }

    function openUrl(url) {
        if (url)
            Qt.openUrlExternally(url);
    }

    /** The web inbox of `item`'s forge, or of the first account. */
    function inboxUrl(item) {
        var acct = item ? root.engine.accountFor(item.account) : null;
        if (!acct)
            acct = root.engine.liveAccounts.length ? root.engine.liveAccounts[0] : null;
        return acct ? Forge.notificationsUrl(acct) : "";
    }

    /** The engine cannot persist anything; configuration is the applet's job. */
    function muteRepo(repo) {
        var list = String(Plasmoid.configuration.mutedRepos || "").split(",").map(function (s) {
            return s.trim();
        }).filter(function (s) {
            return s.length > 0;
        });
        if (list.indexOf(repo) < 0)
            list.push(repo);
        Plasmoid.configuration.mutedRepos = list.join(", ");
    }

    function unmuteRepo(repo) {
        Plasmoid.configuration.mutedRepos = String(Plasmoid.configuration.mutedRepos || "").split(",").map(s => s.trim()).filter(s => s.length > 0 && s !== repo).join(", ");
    }

    // ── signing in from the popup ───────────────────────────────────────────
    /** Set while the first-run page waits for the GitHub CLI. */
    property bool cliWanted: false
    readonly property string cliState: root.gh.state

    function addAccount(account) {
        Plasmoid.configuration.accounts = Forge.withAccount(Plasmoid.configuration.accounts, account);
        root.cliWanted = false;
        root.currentTab = "you";
    }

    // ── accounts ────────────────────────────────────────────────────────────
    //
    // One JSON string holds the whole account list; configAccount.qml edits it
    // and the engine parses it. Plasma's kcfg has no list type, and teaching
    // it one would put the account schema in three places instead of one.
    readonly property string accountsJson: Plasmoid.configuration.accounts

    readonly property var accounts: Forge.parse(root.accountsJson)

    /** Only ask `gh` for a token when an account actually wants to borrow it. */
    readonly property GhToken gh: GhToken {
        enabled: root.cliWanted || (root.notifyOwner && root.accounts.some(a => a.useCli))
    }

    /**
     * Carry a 1.x single-token configuration into the account list.
     *
     * Done once, on first run after the upgrade, and the old keys are cleared
     * so a later edit of the account cannot be silently overwritten by them.
     */
    function migrateLegacyConfig() {
        if (Plasmoid.configuration.accounts !== "")
            return;
        var moved = Forge.migrate(Plasmoid.configuration.token, Plasmoid.configuration.graphqlToken, Plasmoid.configuration.useGhCli);
        if (!moved.length)
            return;
        Plasmoid.configuration.accounts = Forge.stringify(moved);
        Plasmoid.configuration.token = "";
        Plasmoid.configuration.graphqlToken = "";
        Plasmoid.configuration.useGhCli = false;
    }

    // ── engine ──────────────────────────────────────────────────────────────
    //
    // Shared singleton (engine/Engine.qml + engine/qmldir): every placement of
    // this applet in this process — one per monitor is the common case for
    // this collection's per-screen panels — binds to the same object, so
    // there is exactly one poller against GitHub no matter how many panels
    // show it, instead of one independent poller (and one avatar/API fetch
    // set) per placement.
    readonly property var engine: EngineNS.Engine

    Binding {
        target: root.engine
        property: "accountsJson"
        value: root.accountsJson
    }
    Binding {
        target: root.engine
        property: "cliToken"
        when: root.notifyOwner
        value: root.gh.token
    }
    Binding {
        target: root.engine
        property: "quietFromHour"
        value: Plasmoid.configuration.quietHoursEnabled ? Plasmoid.configuration.quietFromHour : 0
    }
    Binding {
        target: root.engine
        property: "quietToHour"
        value: Plasmoid.configuration.quietHoursEnabled ? Plasmoid.configuration.quietToHour : 0
    }
    Binding {
        target: root.engine
        property: "active"
        value: true
    }
    Binding {
        target: root.engine
        property: "inboxIntervalSec"
        value: Plasmoid.configuration.inboxIntervalSec
    }
    Binding {
        target: root.engine
        property: "searchIntervalSec"
        value: Plasmoid.configuration.searchIntervalSec
    }
    Binding {
        target: root.engine
        property: "actionsIntervalSec"
        value: Plasmoid.configuration.actionsIntervalSec
    }
    Binding {
        target: root.engine
        property: "profileIntervalSec"
        value: Plasmoid.configuration.profileIntervalSec
    }
    Binding {
        target: root.engine
        property: "statusIntervalSec"
        value: Plasmoid.configuration.statusIntervalSec
    }
    Binding {
        target: root.engine
        property: "watchRepoCount"
        value: Plasmoid.configuration.watchRepoCount
    }
    Binding {
        target: root.engine
        property: "includeOrgRepos"
        value: Plasmoid.configuration.includeOrgRepos
    }
    Binding {
        target: root.engine
        property: "repoAllowlist"
        value: Plasmoid.configuration.repoAllowlist
    }
    Binding {
        target: root.engine
        property: "mutedRepos"
        value: Plasmoid.configuration.mutedRepos
    }
    Binding {
        target: root.engine
        property: "pinnedRepos"
        value: Plasmoid.configuration.pinnedRepos
    }
    Binding {
        target: root.engine
        property: "pinnedOnly"
        value: Plasmoid.configuration.pinnedOnly
    }
    Binding {
        target: root.engine
        property: "participatingOnly"
        value: Plasmoid.configuration.participatingOnly
    }
    Binding {
        target: root.engine
        property: "includeRead"
        value: Plasmoid.configuration.includeRead
    }
    Binding {
        target: root.engine
        property: "attention"
        value: Plasmoid.configuration.attention
    }
    // One placement keeps the ledger; the rest see it through the engine.
    Binding {
        target: root.engine
        property: "ledgerJson"
        when: root.notifyOwner
        value: Plasmoid.configuration.ledger
        restoreMode: Binding.RestoreNone
    }
    Binding {
        target: root.engine
        property: "undoWindowSec"
        value: Plasmoid.configuration.undoWindowSec
    }
    Binding {
        target: root.engine
        property: "copilotOrg"
        value: Plasmoid.configuration.copilotOrg
    }
    Binding {
        target: root.engine
        property: "actionsEnabled"
        value: Plasmoid.configuration.actionsEnabled
    }
    Binding {
        target: root.engine
        property: "pullsEnabled"
        value: Plasmoid.configuration.pullsEnabled
    }
    Binding {
        target: root.engine
        property: "issuesEnabled"
        value: Plasmoid.configuration.issuesEnabled
    }
    Binding {
        target: root.engine
        property: "profileEnabled"
        value: Plasmoid.configuration.profileEnabled
    }
    Binding {
        target: root.engine
        property: "copilotEnabled"
        value: Plasmoid.configuration.copilotEnabled
    }
    Binding {
        target: root.engine
        property: "statusEnabled"
        value: Plasmoid.configuration.statusEnabled
    }
    Binding {
        target: root.engine
        property: "showUserAvatars"
        value: Plasmoid.configuration.showUserAvatars
    }

    readonly property bool notifyOwner: root.engine.notificationOwner === root

    Component.onDestruction: root.engine.detachPanel(root)

    Connections {
        target: root.engine
        enabled: root.notifyOwner

        function onArrived(items) {
            root.announce(items);
        }
        function onMuteRequested(repo) {
            root.muteRepo(repo);
        }
        function onUnmuteRequested(repo) {
            root.unmuteRepo(repo);
        }
        function onPinsWanted(repos, only) {
            Plasmoid.configuration.pinnedRepos = repos;
            Plasmoid.configuration.pinnedOnly = only;
        }
        function onLedgerChanged(json) {
            Plasmoid.configuration.ledger = json;
        }
    }

    // ── applet status ───────────────────────────────────────────────────────
    //
    // The whole point of being a plasmoid: with nothing to report the icon
    // folds into the tray overflow instead of sitting there showing a zero.
    Plasmoid.status: {
        if (!root.engine.configured)
            return PlasmaCore.Types.ActiveStatus;
        if (root.engine.badge.needsYou > 0)
            return PlasmaCore.Types.NeedsAttentionStatus;
        if (root.engine.badge.tracked > 0 || root.engine.primaryError !== "")
            return PlasmaCore.Types.ActiveStatus;
        return PlasmaCore.Types.PassiveStatus;
    }

    Plasmoid.busy: root.engine.busy && !root.engine.everLoaded

    // "translucent" uses Plasma's own translucent dialog background, which KWin
    // already blurs — the most native frosting available. "glass" paints its
    // own card, so Plasma's background steps aside and only the shadow remains.
    Plasmoid.backgroundHints: {
        switch (Plasmoid.configuration.surfaceMode) {
        case "translucent":
            return PlasmaCore.Types.TranslucentBackground;
        case "glass":
            return PlasmaCore.Types.ShadowBackground;
        default:
            return PlasmaCore.Types.DefaultBackground;
        }
    }

    // Plasma's own "this widget needs setting up" affordance, already
    // translated and already wired to the config dialog. Plasma 6 exposes only
    // the flag to QML — the accompanying sentence is the popup banner's job.
    Plasmoid.configurationRequired: !root.engine.configured

    toolTipMainText: i18n("Gitpulse")
    toolTipSubText: root.words.headline

    toolTipItem: TrayTooltip {
        engine: root.engine
        words: root.words
    }

    // ── representations ─────────────────────────────────────────────────────
    preferredRepresentation: Plasmoid.formFactor === PlasmaCore.Types.Horizontal || Plasmoid.formFactor === PlasmaCore.Types.Vertical ? compactRepresentation : fullRepresentation

    compactRepresentation: PanelSlot {
        engine: root.engine
        host: root
    }

    fullRepresentation: PopupView {
        engine: root.engine
        host: root
    }

    switchWidth: Kirigami.Units.gridUnit * 18
    switchHeight: Kirigami.Units.gridUnit * 18

    // ── applet menu ─────────────────────────────────────────────────────────
    //
    // Zero UI cost: these only exist for people who go looking for them, and
    // Plasma merges them with its own entries.
    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: i18n("Refresh Now")
            icon.name: "view-refresh"
            onTriggered: root.engine.refreshAll(true)
        },
        PlasmaCore.Action {
            text: i18n("Clear Updates")
            icon.name: "mail-mark-read"
            enabled: root.engine.forYou.updates.length > 0
            // The popup is where the undo is, so the menu opens it.
            onTriggered: {
                root.expanded = true;
                root.engine.clearUpdates();
            }
        },
        PlasmaCore.Action {
            isSeparator: true
        },
        PlasmaCore.Action {
            text: i18n("Open Notifications…")
            icon.name: "internet-services"
            onTriggered: root.openUrl(root.inboxUrl(null))
        }
    ]

    // ── desktop notifications ───────────────────────────────────────────────
    //
    // Fire the event and stop. Sound, popup-versus-tray, Do Not Disturb and
    // history are all System Settings ▸ Notifications' job, which is where
    // users already look for them.
    function announce(items) {
        if (!Plasmoid.configuration.notifyEnabled || !items.length)
            return;
        notifier.pendingItems = items;
        if (items.length === 1) {
            notifier.title = i18n("%1 · %2", items[0].repo, root.words.detailForNews(items[0]));
            notifier.text = items[0].title;
            notifier.pendingUrl = items[0].url;
        } else {
            notifier.title = i18np("%1 new item needs you", "%1 new items need you", items.length);
            notifier.text = items.slice(0, 3).map(function (i) {
                return i.repo + " — " + i.title;
            }).join("\n");
            notifier.pendingUrl = root.inboxUrl(null);
        }
        notifier.sendEvent();
    }

    Notification {
        id: notifier

        property string pendingUrl: ""
        property var pendingItems: []

        componentName: "plasma_workspace"
        eventId: "notification"
        iconName: "org.muddyblack.gitpulse"
        urgency: Notification.NormalUrgency

        defaultAction: NotificationAction {
            label: i18n("Open")
            onActivated: {
                if (notifier.pendingItems.length === 1)
                    root.engine.opened(notifier.pendingItems[0]);
                root.openUrl(notifier.pendingUrl);
            }
        }

        actions: [
            NotificationAction {
                // Not "Done": from here there is no list to see it leave, and
                // no undo in sight.
                label: i18n("Tomorrow")
                onActivated: notifier.pendingItems.forEach(it => root.engine.later(it))
            }
        ]
    }

    Component.onCompleted: {
        root.migrateLegacyConfig();
        root.engine.attachPanel(root);
    }
}
