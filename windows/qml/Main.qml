// Windows host for the shared Hyprland UI and forge engine.
import QtQuick
import "../../tests/Fixtures.js" as Fixtures
import "../../hyprland"
import "../../package/contents/ui/engine" as EngineNS
import "../../package/contents/code/Forge.js" as Forge

Window {
    id: root
    width: 440
    height: 620
    visible: false
    title: "GitPulse"
    color: "transparent"
    flags: Qt.Tool | Qt.FramelessWindowHint | Qt.WindowStaysOnTopHint
    onPopupVisibleChanged: {
        visible = popupVisible;
        if (!popupVisible)
            core.looked();
    }
    onVisibleChanged: popupVisible = visible
    readonly property string iconDir: Qt.resolvedUrl("../../package/contents/icons/")
    property bool popupVisible: false
    property bool settingsVisible: false
    property string currentTab: "you"

    /** What Browse can show; "inbox" is always on. */
    readonly property var kinds: ["inbox"].concat(cfg.pullsEnabled ? ["pulls"] : [], cfg.issuesEnabled ? ["issues"] : [], cfg.actionsEnabled ? ["actions"] : [])
    /** What the Profile tab can show. */
    readonly property var panes: [].concat(cfg.profileEnabled ? ["profile"] : [], cfg.copilotEnabled ? ["copilot"] : [], cfg.statusEnabled ? ["status"] : [])

    function mute(repo) {
        var list = String(cfg.mutedRepos || "").split(",").map(s => s.trim()).filter(s => s.length);
        if (list.indexOf(repo) < 0)
            list.push(repo);
        cfg.mutedRepos = list.join(", ");
    }

    function unmute(repo) {
        cfg.mutedRepos = String(cfg.mutedRepos || "").split(",").map(s => s.trim()).filter(s => s.length && s !== repo).join(", ");
    }

    // ── signing in from the popup ───────────────────────────────────────────
    /** Set while the first-run page waits for the GitHub CLI. */
    property bool cliWanted: false

    function addAccount(account) {
        cfg.accounts = Forge.withAccount(cfg.accounts, account);
        root.cliWanted = false;
        root.currentTab = "you";
        settingsPage.load();
    }

    // ── accounts ────────────────────────────────────────────────────────────
    //
    // The same JSON the Plasma side stores, so an account set up in one
    // frontend can be pasted into the other unchanged.
    readonly property var accounts: Forge.parse(cfg.accounts)

    /**
     * Carry a single-token config file into the account list, once.
     *
     * The host writes the settings on each change, so the legacy keys are
     * blanked in the same pass rather than left to shadow the new list.
     */
    function migrateLegacyConfig() {
        if (cfg.accounts !== "")
            return;
        var moved = Forge.migrate(cfg.token, cfg.graphqlToken, cfg.useGhCli);
        if (!moved.length)
            return;
        cfg.accounts = Forge.stringify(moved);
        cfg.token = "";
        cfg.graphqlToken = "";
        cfg.useGhCli = false;
    }

    Theme {
        id: ui

        accent: cfg.accent
        opacity: cfg.backgroundOpacity
    }

    QtObject {
        id: cfg
        property string accounts: ""
        // Read once by migrateLegacyConfig(), then blanked. Kept in the
        // adapter so an existing config file still has somewhere to land.
        property string token: ""
        property string graphqlToken: ""
        property bool useGhCli: false
        property bool quietHoursEnabled: false
        property int quietFromHour: 22
        property int quietToHour: 8
        property bool actionsEnabled: true
        property bool pullsEnabled: true
        property bool issuesEnabled: true
        property bool profileEnabled: true
        property bool copilotEnabled: false
        property bool statusEnabled: true
        property bool participatingOnly: false
        property int inboxIntervalSec: 60
        property int searchIntervalSec: 180
        property int actionsIntervalSec: 300
        property int watchRepoCount: 6
        property string repoAllowlist: ""
        property string mutedRepos: ""
        property string pinnedRepos: ""
        property bool pinnedOnly: false
        property string copilotOrg: ""
        property string accent: "#3daee9"
        property real backgroundOpacity: 0.85
        property bool glass: true
        property bool showUserAvatars: true
        // See package/contents/code/Triage.js for both.
        property string attention: ""
        property string ledger: ""
    }
    readonly property var core: EngineNS.Engine
    Binding {
        target: root.core
        property: "active"
        value: !backend.selftest
    }

    Binding {
        target: root.core
        property: "accountsJson"
        value: cfg.accounts
    }
    Binding {
        target: root.core
        property: "cliToken"
        value: backend.cliToken
    }
    Binding {
        target: root.core
        property: "quietFromHour"
        value: cfg.quietHoursEnabled ? cfg.quietFromHour : 0
    }
    Binding {
        target: root.core
        property: "quietToHour"
        value: cfg.quietHoursEnabled ? cfg.quietToHour : 0
    }
    Binding {
        target: root.core
        property: "actionsEnabled"
        value: cfg.actionsEnabled
    }
    Binding {
        target: root.core
        property: "pullsEnabled"
        value: cfg.pullsEnabled
    }
    Binding {
        target: root.core
        property: "issuesEnabled"
        value: cfg.issuesEnabled
    }
    Binding {
        target: root.core
        property: "profileEnabled"
        value: cfg.profileEnabled
    }
    Binding {
        target: root.core
        property: "copilotEnabled"
        value: cfg.copilotEnabled
    }
    Binding {
        target: root.core
        property: "statusEnabled"
        value: cfg.statusEnabled
    }
    Binding {
        target: root.core
        property: "attention"
        value: cfg.attention
    }
    Binding {
        target: root.core
        property: "ledgerJson"
        value: cfg.ledger
    }
    Binding {
        target: root.core
        property: "participatingOnly"
        value: cfg.participatingOnly
    }
    Binding {
        target: root.core
        property: "inboxIntervalSec"
        value: cfg.inboxIntervalSec
    }
    Binding {
        target: root.core
        property: "searchIntervalSec"
        value: cfg.searchIntervalSec
    }
    Binding {
        target: root.core
        property: "actionsIntervalSec"
        value: cfg.actionsIntervalSec
    }
    Binding {
        target: root.core
        property: "watchRepoCount"
        value: cfg.watchRepoCount
    }
    Binding {
        target: root.core
        property: "repoAllowlist"
        value: cfg.repoAllowlist
    }
    Binding {
        target: root.core
        property: "mutedRepos"
        value: cfg.mutedRepos
    }
    Binding {
        target: root.core
        property: "pinnedRepos"
        value: cfg.pinnedRepos
    }
    Binding {
        target: root.core
        property: "pinnedOnly"
        value: cfg.pinnedOnly
    }
    Binding {
        target: root.core
        property: "copilotOrg"
        value: cfg.copilotOrg
    }
    Binding {
        target: root.core
        property: "showUserAvatars"
        value: cfg.showUserAvatars
    }

    Connections {
        target: root.core
        function onMuteRequested(repo) {
            root.mute(repo);
        }
        function onUnmuteRequested(repo) {
            root.unmute(repo);
        }
        function onPinsWanted(repos, only) {
            cfg.pinnedRepos = repos;
            cfg.pinnedOnly = only;
        }
        function onLedgerChanged(json) {
            cfg.ledger = json;
        }
    }

    readonly property bool cliEnabled: root.cliWanted || accounts.some(a => a.useCli)
    onCliEnabledChanged: backend.setCliEnabled(cliEnabled)
    property bool loaded: false
    property string serializedSettings: JSON.stringify({
        accounts: cfg.accounts,
        token: cfg.token,
        graphqlToken: cfg.graphqlToken,
        useGhCli: cfg.useGhCli,
        quietHoursEnabled: cfg.quietHoursEnabled,
        quietFromHour: cfg.quietFromHour,
        quietToHour: cfg.quietToHour,
        actionsEnabled: cfg.actionsEnabled,
        pullsEnabled: cfg.pullsEnabled,
        issuesEnabled: cfg.issuesEnabled,
        profileEnabled: cfg.profileEnabled,
        copilotEnabled: cfg.copilotEnabled,
        statusEnabled: cfg.statusEnabled,
        participatingOnly: cfg.participatingOnly,
        inboxIntervalSec: cfg.inboxIntervalSec,
        searchIntervalSec: cfg.searchIntervalSec,
        actionsIntervalSec: cfg.actionsIntervalSec,
        watchRepoCount: cfg.watchRepoCount,
        repoAllowlist: cfg.repoAllowlist,
        mutedRepos: cfg.mutedRepos,
        pinnedRepos: cfg.pinnedRepos,
        pinnedOnly: cfg.pinnedOnly,
        copilotOrg: cfg.copilotOrg,
        accent: cfg.accent,
        backgroundOpacity: cfg.backgroundOpacity,
        glass: cfg.glass,
        showUserAvatars: cfg.showUserAvatars,
        attention: cfg.attention,
        ledger: cfg.ledger
    })
    onSerializedSettingsChanged: {
        if (loaded)
            saveTimer.restart();
    }
    Timer {
        id: saveTimer
        interval: 250
        onTriggered: root.saveSettings()
    }
    function saveSettings() {
        if (loaded)
            backend.saveSettings(serializedSettings);
    }
    function refresh() {
        backend.refreshCli();
        core.refreshAll(false);
    }
    function openSettings() {
        settingsVisible = true;
        popupVisible = true;
    }
    readonly property var smokeViews: [["you", ""], ["browse", ""], ["profile", "profile"], ["profile", "copilot"], ["profile", "status"]]
    function smokeStep(index) {
        if (index < smokeViews.length) {
            settingsVisible = false;
            currentTab = smokeViews[index][0];
            chrome.pane = smokeViews[index][1] || chrome.pane;
        } else {
            settingsVisible = true;
            settingsPage.section = index === smokeViews.length ? "settings" : "info";
        }
    }
    readonly property int smokeSteps: smokeViews.length + 2
    readonly property string traySummary: !core.configured ? qsTr("GitPulse — not configured") : qsTr("GitPulse — %1 need you").arg(core.badge.needsYou)
    onTraySummaryChanged: backend.setSummary(traySummary)
    Component.onCompleted: {
        var saved = JSON.parse(backend.loadSettings());
        for (var key in saved) {
            if (Object.prototype.hasOwnProperty.call(JSON.parse(serializedSettings), key) && typeof saved[key] === typeof cfg[key])
                cfg[key] = saved[key];
        }
        migrateLegacyConfig();
        settingsPage.load();
        loaded = true;
        if (!backend.selftest)
            core.start();
        else {
            cfg.copilotEnabled = true;
            cfg.showUserAvatars = false;
            Fixtures.install(core);
        }
    }
    // The popup handles its own Escape, which clears a search first.
    Shortcut {
        sequence: "Escape"
        enabled: root.settingsVisible
        onActivated: root.popupVisible = false
    }
    GlassPanel {
        anchors.fill: parent
        theme: ui
        glass: cfg.glass

        PopupChrome {
            id: chrome
            anchors.fill: parent
            visible: !root.settingsVisible
            focus: visible

            theme: ui
            engine: core
            kinds: root.kinds
            panes: root.panes
            cliState: backend.cliState
            currentTab: root.currentTab

            onTabPicked: id => root.currentTab = id
            onConfigure: root.settingsVisible = true
            onConnected: account => root.addAccount(account)
            onCliWanted: wanted => root.cliWanted = wanted
            onCloseRequested: root.popupVisible = false
            onOpenUrl: url => Qt.openUrlExternally(url)
        }

        SettingsPage {
            id: settingsPage
            anchors.fill: parent
            anchors.margins: ui.spacing * 1.5
            visible: root.settingsVisible

            shell: root
            theme: ui
            settings: cfg
            ghState: backend.cliState
            onClosed: root.settingsVisible = false
        }
    }
}
