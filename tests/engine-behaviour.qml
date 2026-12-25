// Gitpulse — what the engine does when forges answer, refuse or vanish.
//
//   qml -platform offscreen tests/engine-behaviour.qml   (or: make test)
//
// The network is replaced by handing _fanOut's callbacks the answers a forge
// would give, so every failure here is one the user can hit, without a request
// leaving the machine. The one exception is the offline check at the end, which
// asks a port on this machine that nothing listens on.
import QtQuick
import "../package/contents/ui/engine" as Core
import "../package/contents/code/Forge.js" as Forge
import "../package/contents/code/GitHub.js" as GH
import "../package/contents/code/Http.js" as Http

QtObject {
    id: suite

    readonly property var engine: Core.Engine

    property int passed: 0
    property int failed: 0
    property var arrivals: []
    property var failures: []

    property Connections watcher: Connections {
        target: suite.engine
        function onArrived(items) {
            suite.arrivals = suite.arrivals.concat([items]);
        }
        function onActionFailed(what, message) {
            suite.failures = suite.failures.concat([what]);
        }
    }

    function describe(name) {
        console.warn("\n  " + name);
    }

    function eq(label, actual, expected) {
        var good = JSON.stringify(actual) === JSON.stringify(expected);
        suite.passed += good ? 1 : 0;
        suite.failed += good ? 0 : 1;
        console.warn((good ? "    ✓ " : "    ✗ ") + label + (good ? "" : "  — got " + JSON.stringify(actual) + ", want " + JSON.stringify(expected)));
    }

    readonly property var one: suite.account("one")
    readonly property var two: suite.account("two")

    function account(id) {
        return Forge.normalise({
            id: id,
            provider: "github",
            host: "https://127.0.0.1:9",
            token: "x"
        });
    }

    /** Sign in without asking anyone. */
    function signIn(accounts) {
        var e = suite.engine;
        e.active = false;
        e.accountsJson = Forge.stringify(accounts);
        e._restartTimer.stop();
        e.cancel();
        var who = {};
        accounts.forEach(a => who[a.id] = {
                login: "me",
                avatarUrl: ""
            });
        e.identities = who;
        e._bootstrapped = accounts.length;
        e._raw = {
            inbox: [],
            actions: [],
            pulls: [],
            issues: []
        };
        e._readHere = {};
        e._answered = {};
        e._seeded = {};
        e._announced = {};
        e._accountSlots = {};
        e.errors = {};
        e.everLoaded = false;
        e.lastUpdateMs = 0;
        e.failure = null;
        e._render(true);
        suite.arrivals = [];
        suite.failures = [];
    }

    function good(items) {
        return {
            ok: true,
            status: 200,
            error: "",
            message: "",
            data: items,
            notModified: false,
            rate: null
        };
    }

    function bad(error) {
        return {
            ok: false,
            status: 0,
            error: error,
            message: "",
            data: null,
            notModified: false,
            rate: null
        };
    }

    /** One inbox poll in which account i gets answers[i]. */
    function poll(answers) {
        var i = 0;
        suite.engine._fanOutCall = done => done(answers[i++]);
        suite.engine.refreshInbox();
        suite.engine._fanOutCall = null;
    }

    function note(acct, id, reason, minutesAgo) {
        return GH.notification(acct, {
            id: id,
            unread: true,
            reason: reason,
            updated_at: new Date(Date.now() - minutesAgo * 60000).toISOString(),
            repository: {
                full_name: "me/app"
            },
            subject: {
                title: "thread " + id,
                type: "PullRequest",
                url: "https://127.0.0.1:9/api/v3/repos/me/app/pulls/" + id
            }
        });
    }

    Component.onCompleted: {
        var e = suite.engine;
        e.statusEnabled = false;
        e.profileEnabled = false;
        e.copilotEnabled = false;
        e.actionsEnabled = false;
        e.pullsEnabled = false;
        e.issuesEnabled = false;
        var a = suite.one;
        var b = suite.two;

        describe("Offline before anything loaded");
        signIn([a]);
        poll([bad(Http.ERR.OFFLINE)]);
        eq("the error is named", e.primaryError, Http.ERR.OFFLINE);
        eq("nothing claims to have loaded", e.everLoaded, false);
        eq("there is no update time to show", e.lastUpdateMs, 0);
        poll([good([])]);
        eq("an empty answer afterwards really is an empty inbox", [e.primaryError, e.everLoaded, e.settled], ["", true, true]);

        describe("A failed check is not an update");
        signIn([a]);
        poll([good([note(a, "1", "mention", 5)])]);
        var hourAgo = Date.now() - 3600000;
        e.lastUpdateMs = hourAgo;
        poll([bad(Http.ERR.OFFLINE)]);
        eq("the time stays where it was", e.lastUpdateMs, hourAgo);
        eq("and so does the list", e.sections.inbox.length, 1);
        poll([good([note(a, "1", "mention", 5)])]);
        eq("a real answer moves it", e.lastUpdateMs > hourAgo, true);

        describe("One account expires while the other works");
        signIn([a, b]);
        poll([good([note(a, "1", "mention", 5)]), good([note(b, "2", "mention", 6)])]);
        poll([good([note(a, "1", "mention", 5)]), bad(Http.ERR.AUTH)]);
        eq("the widget as a whole is fine", e.primaryError, "");
        eq("the account is named", e.brokenAccounts.map(x => [x.account.id, x.error]), [["two", Http.ERR.AUTH]]);
        eq("its rows stay until it is back", e.sections.inbox.map(i => i.account).sort(), ["one", "two"]);
        poll([good([note(a, "1", "mention", 5)]), good([])]);
        eq("and it clears once it answers", [e.brokenAccounts.length, e.sections.inbox.length], [0, 1]);

        describe("An action a forge refuses");
        e._fail("rerun", bad(Http.ERR.FORBIDDEN), null);
        eq("is kept for the popup to show", [e.failure.what, e.failure.error], ["rerun", Http.ERR.FORBIDDEN]);
        eq("and signalled once", suite.failures, ["rerun"]);

        describe("Mark all read waits");
        signIn([a]);
        poll([good([note(a, "1", "mention", 5), note(a, "2", "subscribed", 6)])]);
        e.undoWindowSec = 6;
        e.requestMarkAllRead();
        eq("both leave the count at once", e.badge.unread, 0);
        eq("the action is still undoable", [e.pendingAction.kind, e.pendingAction.count], ["read-all", 2]);
        poll([good([note(a, "1", "mention", 5), note(a, "2", "subscribed", 6)])]);
        eq("a poll in between does not bring them back", e.badge.unread, 0);
        e.undo();
        eq("undo does", [e.badge.unread, e.pendingAction], [2, null]);
        eq("and nothing was announced as new", suite.arrivals.length, 0);

        describe("What counts as news");
        signIn([a, b]);
        poll([good([note(a, "1", "mention", 5)]), bad(Http.ERR.OFFLINE)]);
        eq("the first answer is backlog", suite.arrivals.length, 0);
        poll([good([note(a, "1", "mention", 5)]), good([note(b, "9", "mention", 50)])]);
        eq("also for a forge that comes back late", suite.arrivals.length, 0);
        poll([good([note(a, "1", "mention", 5), note(a, "3", "mention", 1)]), good([note(b, "9", "mention", 50)])]);
        eq("a new mention is announced alone", suite.arrivals.map(l => l.map(i => i.title)), [["thread 3"]]);

        describe("Muting");
        e.mutedRepos = "me/app";
        eq("takes effect without waiting for a poll", e.sections.inbox.length, 0);
        e.mutedRepos = "";
        eq("and so does unmuting, quietly", [e.sections.inbox.length, suite.arrivals.length], [3, 1]);

        describe("Since you last looked");
        e.looked();
        eq("is when the popup was last closed", Date.now() - e.lastLookedMs < 1000, true);

        describe("A server nobody answers");
        signIn([a]);
        e.identities = {};
        e.start();
        offline.start();
    }

    property Timer offline: Timer {
        interval: 50
        repeat: true
        property int waited: 0
        onTriggered: {
            waited += interval;
            if (suite.engine.primaryError === "" && waited < 5000)
                return;
            stop();
            eq("is reported on the first try", suite.engine.primaryError, Http.ERR.OFFLINE);
            eq("and not as an empty inbox", [suite.engine.everLoaded, suite.engine.lastUpdateMs], [false, 0]);
            console.warn("\n  " + suite.passed + " passed, " + suite.failed + " failed\n");
            Qt.exit(suite.failed > 0 ? 1 : 0);
        }
    }
}
