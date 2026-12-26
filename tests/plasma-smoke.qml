// Gitpulse — Plasma UI smoke test.
//
//   qml -platform offscreen tests/plasma-smoke.qml      (or: make test)
//
// The Quickshell frontend has had a smoke test since day one; the Plasma one
// had only qmllint, which cannot see a binding that throws at runtime. This
// renders the real PopupView.qml and PanelSlot.qml against the stand-in Plasma
// modules in tests/stubs/, cycles every tab with the same fabricated data the
// Quickshell test uses, and fails on any binding error.
//
// It is not a substitute for looking at it in a real Plasma session — the
// stubs approximate Kirigami rather than implement it — but it does catch the
// class of bug that otherwise reaches someone's panel.
import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid

import "../package/contents/ui" as UI
import "../package/contents/ui/engine" as Core
import "Fixtures.js" as Fixtures
import "I18n.js" as I18n

Item {
    id: harness

    // Plasma's own preferred popup size: gridUnit * 24 by gridUnit * 32.
    readonly property int baseHeight: 576

    width: 432
    height: harness.baseHeight

    readonly property var core: Core.Engine

    // ── the applet, as far as the popup is concerned ────────────────────────
    //
    // PopupView and its panes only ever ask the host for these; main.qml is
    // out of scope here because it needs the notification and process APIs,
    // neither of which belongs in a test.
    QtObject {
        id: fakeHost

        property string currentTab: "you"

        property bool expanded: true
        property bool cliWanted: false
        readonly property string cliState: ""
        readonly property string startKind: "all"
        readonly property string startPane: "profile"
        readonly property var kinds: ["inbox", "pulls", "issues", "actions"]
        readonly property var panes: ["profile", "copilot", "status"]
        readonly property var tabs: harness.popup ? harness.popup.words.tabs : []

        function addAccount(account) {
        }

        function openUrl(url) {
        }

        function muteRepo(repo) {
        }

        function cycleTab(delta) {
        }

        function inboxUrl(item) {
            return "";
        }
    }

    /**
     * Pass `--shot <dir>` to also write a PNG per tab. Handy for eyeballing a
     * change without a Plasma session, and for attaching to a pull request.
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
            result.saveToFile(harness.shotDir + "/gitpulse-plasma-" + label + ".png");
        });
    }

    /**
     * `--surface solid|translucent|glass` renders that surface mode. The last
     * two leave the window behind the popup transparent, as Plasma would, so a
     * screenshot can be laid over something.
     */
    readonly property string surface: {
        var a = Qt.application.arguments;
        var i = a.indexOf("--surface");
        return i >= 0 && i + 1 < a.length ? a[i + 1] : "solid";
    }

    Rectangle {
        anchors.fill: parent
        visible: harness.surface !== "glass"
        radius: harness.surface === "solid" ? 0 : 8
        color: harness.surface === "solid" ? "#1b1e20" : Qt.rgba(0.106, 0.118, 0.125, 0.6)
    }

    // Behind a Loader on purpose: `i18n()` has to exist on the JS global
    // before the first binding that calls it is evaluated, and every one of
    // these files calls it. Component.onCompleted on the root runs too late.
    Loader {
        id: popupLoader

        anchors.fill: parent
        active: false

        sourceComponent: UI.PopupView {
            engine: harness.core
            host: fakeHost
        }
    }

    readonly property var popup: popupLoader.item

    Loader {
        active: popupLoader.active
        opacity: 0

        sourceComponent: UI.TrayTooltip {
            engine: harness.core
            words: harness.popup.words
        }
    }

    // The panel representation, rendered off to the side so a broken compact
    // view is caught too.
    Loader {
        anchors.top: parent.top
        active: popupLoader.active
        opacity: 0

        sourceComponent: UI.PanelSlot {
            width: 120
            height: 26
            engine: harness.core
            host: fakeHost
        }
    }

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
                harness.popup.grouped = false;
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
            // The tab scrolls at the default popup height, so this one is
            // rendered tall enough to show what lives below the fold.
            label: "profile-full",
            height: 960,
            tab: "profile",
            pane: "profile"
        },
        {
            label: "shortcuts",
            tab: "you",
            apply: () => harness.popup.shortcutsVisible = true
        }
    ]

    property int step: 0

    Component.onCompleted: {
        I18n.install();
        Plasmoid.configuration.surfaceMode = harness.surface;
        Fixtures.install(harness.core);
        popupLoader.active = true;
    }

    /**
     * One tick to change state, the next to photograph it.
     *
     * Canvas paints asynchronously — the heatmap, the trend chart and the hour
     * dial are all Canvas — so grabbing in the same tick that switched the tab
     * captured them blank.
     */
    property string pendingShot: ""

    Timer {
        interval: 90
        repeat: true
        running: true
        onTriggered: {
            if (harness.pendingShot !== "") {
                harness.shoot(harness.pendingShot);
                harness.pendingShot = "";
                return;
            }
            if (harness.step >= harness.states.length) {
                running = false;
                console.warn("plasma-smoke: rendered every tab and state");
                Qt.exit(0);
                return;
            }
            var state = harness.states[harness.step];
            harness.height = state.height || harness.baseHeight;
            Fixtures.scenario(harness.core, state.scenario || "");
            // Away and back, so no state inherits what the last one had open.
            fakeHost.currentTab = state.tab === "you" ? "browse" : "you";
            fakeHost.currentTab = state.tab;
            harness.popup.grouped = true;
            harness.popup.shortcutsVisible = false;
            if (state.pane)
                harness.popup.pane = state.pane;
            if (state.apply)
                state.apply(harness.popup.view);
            harness.pendingShot = state.label;
            harness.step++;
        }
    }
}
