// Gitpulse — Quickshell UI smoke test.
//
//   qml -platform offscreen tests/hyprland-smoke.qml     (or: make test)
//
// Renders the whole Hyprland popup with fabricated data and cycles every tab
// and both row states. Every pane here is plain QtQuick, so none of it needs a
// running compositor — only GitpulseShell.qml itself pulls in Quickshell.
//
// The point is to surface binding errors (TypeError, ReferenceError, "Unable
// to assign") in CI instead of in someone's session. The runner greps stderr,
// so anything QML complains about fails the build.
import QtQuick
import "../hyprland" as H
import "../package/contents/ui/engine" as Core
import "../package/contents/code/Contract.js" as Contract
import "Fixtures.js" as Fixtures

Item {
    id: harness

    width: 440
    height: 620

    property int step: 0

    /**
     * Pass `--shot <dir>` to also write a PNG per tab. Handy for eyeballing a
     * change without a compositor, and for attaching to a pull request.
     */
    readonly property string shotDir: {
        var a = Qt.application.arguments;
        var i = a.indexOf("--shot");
        return i >= 0 && i + 1 < a.length ? a[i + 1] : "";
    }

    function shoot(label) {
        if (harness.shotDir === "")
            return;
        harness.grabToImage(function (result) {
            result.saveToFile(harness.shotDir + "/gitpulse-hyprland-" + label + ".png");
        });
    }

    H.Theme {
        id: ui

        opacity: harness.glass ? 0.85 : 1
    }

    /**
     * `--surface glass` paints the panel the shell would, at its default
     * opacity and with nothing behind it, so a screenshot can be laid over
     * something. Otherwise the panel is solid.
     */
    readonly property bool glass: Qt.application.arguments.indexOf("glass") >= 0

    H.GlassPanel {
        anchors.fill: parent
        theme: ui
        glass: harness.glass
        radius: harness.glass ? ui.radius : 0
    }

    readonly property var core: Core.Engine

    H.PopupChrome {
        id: chrome

        anchors.fill: parent
        theme: ui
        engine: core
        visible: !settings.visible
        currentTab: "you"
        kinds: ["inbox", "pulls", "issues", "actions"]
        panes: ["profile", "copilot", "status"]
    }

    H.SettingsPage {
        id: settings

        anchors.fill: parent
        anchors.margins: ui.spacing * 1.5
        visible: false
        theme: ui
        settings: fakeSettings
    }

    QtObject {
        id: fakeSettings

        property string accounts: JSON.stringify(Fixtures.accounts().slice(0, 1))
        property string attention: ""
        property int inboxIntervalSec: 60
        property int searchIntervalSec: 180
        property int actionsIntervalSec: 300
        property string token: ""
        property string graphqlToken: ""
        property bool useGhCli: false
        property bool actionsEnabled: true
        property bool pullsEnabled: true
        property bool issuesEnabled: true
        property bool profileEnabled: true
        property bool copilotEnabled: false
        property bool statusEnabled: true
        property bool participatingOnly: false
        property string mutedRepos: "muddyblack/noisy"
        property string accent: "#3daee9"
        property real backgroundOpacity: 0.85
        property bool glass: true
    }

    function fabricate() {
        Fixtures.install(harness.core);
    }

    Component.onCompleted: harness.fabricate()

    /** One entry per situation: which fixtures, which tab, then what to do. */
    readonly property var states: [
        {
            label: "you",
            tab: "you"
        },
        {
            label: "you-more",
            tab: "you",
            apply: v => {
                v.select(1);
                v.toggle(v.current);
            }
        },
        {
            label: "you-updates",
            tab: "you",
            apply: v => {
                v.openFold = "updates";
                core.later(v.rows[3]);
                core.settle();
                core.opened(v.rows[0]);
            }
        },
        {
            label: "you-bots",
            tab: "you",
            apply: v => v.openFold = "bots"
        },
        {
            label: "you-undo",
            tab: "you",
            apply: v => core.done(v.rows[0])
        },
        {
            label: "you-refused",
            tab: "you",
            apply: v => core._fail("rerun", {
                    error: "forbidden",
                    message: ""
                }, core.sections.actions[0])
        },
        {
            label: "you-clear",
            scenario: "clear",
            tab: "you"
        },
        {
            label: "you-expired",
            scenario: "expired",
            tab: "you"
        },
        {
            label: "you-offline",
            scenario: "offline",
            tab: "you"
        },
        {
            label: "first-run",
            scenario: "signed-out",
            tab: "you"
        },
        {
            label: "first-run-github",
            scenario: "signed-out",
            tab: "you",
            apply: v => v.pick("github", false)
        },
        {
            label: "first-run-own",
            scenario: "signed-out",
            tab: "you",
            apply: v => v.pick("codeberg", true)
        },
        {
            label: "browse",
            tab: "browse"
        },
        {
            label: "browse-pipelines",
            tab: "browse",
            apply: v => v.bar.kind = "actions"
        },
        {
            label: "browse-pinned-first",
            tab: "browse",
            apply: v => {
                v.bar.kind = "all";
                core.pinnedRepos = "muddyblack/nixos-config, kde/plasma-workspace";
            }
        },
        {
            label: "browse-pinned",
            tab: "browse",
            apply: v => {
                core.pinnedRepos = "muddyblack/nixos-config, kde/plasma-workspace";
                core.pinnedOnly = true;
            }
        },
        {
            label: "browse-pinned-empty",
            tab: "browse",
            apply: v => {
                core.pinnedRepos = "someone/quiet";
                core.pinnedOnly = true;
            }
        },
        {
            label: "browse-search",
            tab: "browse",
            apply: v => {
                v.bar.kind = "all";
                v.bar.query = "gitpulse";
            }
        },
        {
            label: "browse-inbox-by-time",
            tab: "browse",
            apply: v => {
                v.bar.query = "";
                v.bar.kind = "inbox";
                chrome.grouped = false;
                core._ledger.looked = Date.now() - 30 * 60000;
                core._ledger = Object.assign({}, core._ledger);
            }
        },
        {
            label: "profile",
            tab: "profile",
            pane: "profile"
        },
        {
            label: "copilot",
            tab: "profile",
            pane: "copilot"
        },
        {
            label: "status",
            tab: "profile",
            pane: "status"
        },
        {
            label: "settings",
            tab: "you",
            height: 1100,
            apply: () => settings.visible = true
        }
    ]

    // Two ticks per state: one to apply and render it, one to grab it.
    // grabToImage is asynchronous, so grabbing and mutating in the same tick
    // captures the state that comes next.
    Timer {
        interval: 90
        repeat: true
        running: true

        property bool pendingGrab: false

        onTriggered: {
            if (pendingGrab) {
                harness.shoot(harness.states[harness.step].label);
                pendingGrab = false;
                harness.step++;
                return;
            }
            if (harness.step >= harness.states.length) {
                console.warn("hyprland-smoke: rendered every tab and state");
                Qt.exit(0);
                return;
            }
            var state = harness.states[harness.step];
            harness.height = state.height || 620;
            settings.visible = false;
            Fixtures.scenario(harness.core, state.scenario || "");
            // Away and back, so no state inherits what the last one had open.
            chrome.currentTab = state.tab === "you" ? "browse" : "you";
            chrome.currentTab = state.tab;
            chrome.grouped = true;
            if (state.pane)
                chrome.pane = state.pane;
            if (state.apply)
                state.apply(chrome.view);
            pendingGrab = true;
        }
    }
}
