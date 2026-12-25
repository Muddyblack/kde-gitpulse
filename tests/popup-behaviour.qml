// Gitpulse — what keys and clicks do in the popup.
//
//   qml -platform offscreen tests/popup-behaviour.qml   (or: make test)
//
// Real key and mouse events against the real popup. The Quickshell chrome is
// the one driven here because it needs no stand-ins; the views under test are
// the files in package/contents/ui/shared/, which Plasma uses as well.
import QtQuick
import QtTest

import "../hyprland" as H
import "../package/contents/code/Forge.js" as Forge
import "../package/contents/code/Pace.js" as Pace
import "../package/contents/code/Triage.js" as Triage
import "../package/contents/ui/engine" as Core
import "Fixtures.js" as Fixtures

Item {
    id: suite

    width: 440
    height: 620

    readonly property var core: Core.Engine
    property int passed: 0
    property int failed: 0
    property var urls: []
    property int closed: 0
    property int news: 0
    property string muted: ""

    TestCase {
        id: hand

        when: false
    }

    H.Theme {
        id: ui
    }

    H.PopupChrome {
        id: chrome

        anchors.fill: parent
        theme: ui
        engine: suite.core
        currentTab: "you"
        kinds: ["inbox", "pulls", "issues", "actions"]
        panes: ["profile"]
        onTabPicked: id => currentTab = id
        onOpenUrl: url => suite.urls = suite.urls.concat([url])
        onCloseRequested: suite.closed++
    }

    // What every host does with these.
    Connections {
        target: suite.core
        function onLedgerChanged(json) {
            suite.core.ledgerJson = json;
        }
        function onMuteRequested(repo) {
            suite.core.mutedRepos = repo;
        }
        function onUnmuteRequested() {
            suite.core.mutedRepos = "";
        }
        function onPinsWanted(repos, only) {
            suite.core.pinnedRepos = repos;
            suite.core.pinnedOnly = only;
        }
        function onArrived(items) {
            suite.news += items.length;
        }
    }

    function describe(name) {
        console.warn("\n  " + name);
        suite.urls = [];
        suite.closed = 0;
        suite.news = 0;
        Fixtures.scenario(suite.core, "");
        chrome.currentTab = "browse";
        chrome.currentTab = "you";
        chrome.view.select(0);
        hand.wait(30);
    }

    function eq(label, actual, expected) {
        var good = JSON.stringify(actual) === JSON.stringify(expected);
        suite.passed += good ? 1 : 0;
        suite.failed += good ? 0 : 1;
        console.warn((good ? "    ✓ " : "    ✗ ") + label + (good ? "" : "  — got " + JSON.stringify(actual) + ", want " + JSON.stringify(expected)));
    }

    function titles() {
        return chrome.view.rows.map(r => r.title);
    }

    /** The visible item under `root` for which `test` holds. */
    function find(root, test) {
        if (!root.visible)
            return null;
        for (var i = 0; i < root.children.length; i++) {
            var hit = suite.find(root.children[i], test);
            if (hit)
                return hit;
        }
        return test(root) ? root : null;
    }

    function press(label) {
        // Layouts settle on the next frame, as they do for a person.
        hand.wait(40);
        var button = suite.find(chrome, it => it.text === label && it.clicked !== undefined);
        if (!button)
            throw new Error("no button “" + label + "”");
        hand.mouseClick(button);
    }

    Component.onCompleted: start.start()

    Timer {
        id: start

        interval: 50
        onTriggered: {
            Fixtures.install(suite.core);
            try {
                suite.run();
            } catch (e) {
                suite.failed++;
                console.warn("    ✗ stopped: " + e + "\n" + e.stack);
            }
            console.warn("\n  " + suite.passed + " passed, " + suite.failed + " failed\n");
            Qt.exit(suite.failed > 0 ? 1 : 0);
        }
    }

    function run() {
        var core = suite.core;
        core.undoWindowSec = 6;

        describe("The keyboard, without clicking anything first");
        var before = titles();
        hand.keyClick(Qt.Key_Down);
        eq("down moves on", chrome.view.current.title, before[1]);
        hand.keyClick(Qt.Key_D);
        eq("D finishes it", titles(), before.filter((t, i) => i !== 1));
        eq("and the next one takes its place", chrome.view.current.title, before[2]);
        hand.keyClick(Qt.Key_Z, Qt.ControlModifier);
        eq("Ctrl+Z brings it back", titles(), before);
        hand.keyClick(Qt.Key_L);
        eq("L puts it off", [titles().length, core.forYou.later.length], [before.length - 1, 1]);
        hand.keyClick(Qt.Key_Up);
        hand.keyClick(Qt.Key_Up);
        hand.keyClick(Qt.Key_Up);
        eq("up stops at the top", chrome.view.currentIndex, 0);
        hand.keyClick(Qt.Key_Space);
        eq("space shows the rest", chrome.view.expandedKey !== "", true);
        hand.keyClick(Qt.Key_Return, Qt.ControlModifier);
        eq("Ctrl+Enter opens and stays", [suite.urls.length, suite.closed], [1, 0]);
        eq("what was opened is still listed, and says so", chrome.view.current.opened, true);
        hand.keyClick(Qt.Key_Return);
        eq("Enter opens and closes", [suite.urls.length, suite.closed], [2, 1]);
        hand.keyClick(Qt.Key_M, Qt.ShiftModifier);
        eq("Shift+M clears the updates only", [core.forYou.updates.length, titles().length], [0, before.length - 1]);
        core.undo();
        hand.keyClick(Qt.Key_Escape);
        eq("Escape closes", suite.closed, 2);

        describe("The mouse");
        press("More");
        press("Mute gitpulse");
        eq("mute hides the repository", titles().length, before.length - 1);
        press("Undo");
        eq("and undo unmutes it", [titles().length, core.mutedRepos], [before.length, ""]);
        press("Done");
        eq("done", titles().length, before.length - 1);
        press("Undo");
        press("Later");
        press("Bring back");
        eq("later and back", titles().length, before.length);
        press("Clear");
        eq("the first Clear is for the bots", [core.forYou.bots.length, core.forYou.updates.length > 0], [0, true]);
        press("Clear");
        eq("the next for the updates", core.forYou.updates.length, 0);
        press("Undo");
        eq("neither touches what needs you", titles().length, before.length);
        core._useLedger(Triage.blank());
        hand.wait(40);
        var line = suite.find(chrome, it => String(it.text).indexOf("review requests from bots") > 0);
        hand.mouseClick(line);
        hand.wait(40);
        eq("the line about bots unfolds", [chrome.view.openFold, suite.find(chrome, it => it.text === "Bump actions/checkout from 4 to 5") !== null], ["bots", true]);
        hand.mouseClick(suite.find(chrome, it => String(it.text).indexOf("review requests from bots") > 0));
        eq("and folds", chrome.view.openFold, "");
        eq("nothing of this counted as news", suite.news, 0);

        describe("Search");
        hand.keyClick(Qt.Key_Slash);
        eq("slash goes to Browse", chrome.currentTab, "browse");
        "fix int".split("").forEach(c => hand.keyClick(c));
        eq("typing filters, and d, l, r or g are only letters there", chrome.view.bar.items.map(i => i.title), ["Fix interpreter resolution"]);
        hand.keyClick(Qt.Key_1, Qt.AltModifier);
        eq("Alt+1 goes back", chrome.currentTab, "you");
        hand.keyClick(Qt.Key_2, Qt.AltModifier);
        eq("the search is still there", chrome.view.bar.query, "fix int");
        hand.keyClick(Qt.Key_Slash);
        hand.keyClick(Qt.Key_Escape);
        eq("Escape clears it first", [chrome.view.bar.query, suite.closed], ["", 0]);
        chrome.view.bar.pick("pulls");
        chrome.kinds = ["inbox"];
        eq("switching a source off does not strand the list", chrome.view.bar.shown, "all");
        chrome.kinds = ["inbox", "pulls", "issues", "actions"];
        var repos = chrome.view.bar.items.map(i => i.repo);
        eq("every repository appears in one block", repos.filter((r, i) => i === 0 || repos[i - 1] !== r).length, repos.filter((r, i) => repos.indexOf(r) === i).length);

        describe("Pinned repositories");
        chrome.currentTab = "browse";
        chrome.view.bar.reset();
        chrome.view.forceActiveFocus();
        hand.wait(40);
        var bar = chrome.view.bar;
        var total = bar.items.length;
        var last = repos[repos.length - 1];
        var button = role => suite.find(chrome, it => it.role === role && it.clicked !== undefined && it.repo === undefined);
        eq("nothing pinned, no button for it", button("pin"), null);
        hand.keyClick(Qt.Key_P);
        eq("and no way to end up in an empty list", core.pinnedOnly, false);
        var pin = suite.find(chrome, it => it.repo !== undefined && it.offered !== undefined);
        eq("a heading keeps its pin to itself", pin.opacity, 0);
        hand.mouseMove(pin);
        hand.wait(40);
        eq("until the pointer is there", pin.opacity, 1);
        var wanted = pin.repo;
        hand.mouseClick(pin);
        eq("a click pins it", core.pinnedRepos, wanted);
        core.togglePin(last);
        core.togglePin(wanted);
        eq("a pinned one comes first", bar.items[0].repo, last);
        hand.wait(40);
        hand.mouseClick(button("pin"));
        eq("the button leaves only those", bar.items.every(i => i.repo === last) && bar.items.length < total, true);
        bar.query = "no such thing";
        eq("an empty result says where it looked", suite.find(chrome, it => String(it.text).indexOf("Nothing in your pinned") === 0) !== null, true);
        bar.query = "";
        chrome.view.forceActiveFocus();
        hand.keyClick(Qt.Key_P);
        eq("P is the same switch", [core.pinnedOnly, bar.items.length], [false, total]);
        core.togglePin(last);

        describe("Coming back tomorrow, with a host that saves");
        // Not the first answer, which is backlog rather than news.
        core._seeded = {
            "gh|inbox": true,
            "gh|search": true,
            "cb|inbox": true,
            "gh|actions": true,
            "cb|actions": true
        };
        core.later(chrome.view.rows[0]);
        core.settle();
        core._wake(core.laterUntil(core.forYou.later[0]));
        eq("is news once", [suite.news, titles().length], [1, before.length]);
        core._render();
        eq("and only once", suite.news, 1);

        describe("Signing in");
        Fixtures.scenario(core, "signed-out");
        hand.wait(30);
        eq("the popup asks where the code is", chrome.words.headline, "Welcome to Gitpulse");
        chrome.view.pick("github", false);
        eq("nothing to check, nothing to press", suite.find(chrome, it => it.text === "Sign in" && it.clicked !== undefined).enabled, false);
        var one = Forge.withAccount("", {
            provider: "gitlab",
            host: "https://git.example.com",
            token: "t",
            useCli: false
        });
        eq("an account is saved with its server", Forge.parse(one).map(a => [a.provider, a.host, a.token]), [["gitlab", "https://git.example.com", "t"]]);
        var half = Forge.stringify([Forge.normalise({
                id: "a",
                provider: "github"
            })]);
        eq("a half-made account is completed, not doubled", Forge.parse(Forge.withAccount(half, {
            provider: "github",
            host: "https://github.com",
            token: "t",
            useCli: false
        })).length, 1);
        eq("a second one is kept beside it", Forge.parse(Forge.withAccount(one, {
            provider: "github",
            host: "https://github.com",
            token: "t",
            useCli: false
        })).length, 2);

        describe("Settings carried over");
        eq("old tab ids still lead somewhere", ["inbox", "pulls", "status", "", undefined].map(t => Triage.place(t).tab), ["you", "browse", "profile", "you", "you"]);
        eq("the shipped intervals are called normal", Pace.of(60, 180, 300), "normal");
        eq("anything else is custom", Pace.of(45, 180, 300), "custom");
    }
}
