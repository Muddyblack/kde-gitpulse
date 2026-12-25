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
import "../package/contents/code/Triage.js" as Triage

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
        function onPinsWanted(repos, only) {
            suite.engine.pinnedRepos = repos;
            suite.engine.pinnedOnly = only;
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

    /** One clock for every fixture, so the same thread keeps the same time. */
    readonly property double now: Date.now()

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
        e._clearPending();
        e.ledgerJson = "";
        e._ledger = Triage.blank();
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

    /** The For you tab as text: "review: thread 1, thread 2 | reply: …". */
    function shown() {
        return suite.engine.forYou.groups.map(g => g.id + ": " + g.items.map(i => i.title).join(", ")).join(" | ");
    }

    function find(title) {
        var all = suite.engine.sections;
        return all.inbox.concat(all.pulls, all.issues, all.actions).filter(i => i.title === title)[0];
    }

    function failure(acct, id, minutesAgo, extra) {
        var raw = {
            id: id,
            workflow_id: 1,
            name: "ci",
            status: "completed",
            conclusion: "failure",
            head_branch: "main",
            updated_at: new Date(suite.now - minutesAgo * 60000).toISOString(),
            actor: {
                login: "me"
            },
            repository: {
                full_name: "me/app"
            }
        };
        for (var k in extra || {})
            raw[k] = extra[k];
        return GH.run(acct, raw);
    }

    /** The pull request behind note(acct, id), waiting for a review. */
    function asked(acct, id, minutesAgo) {
        var it = GH.searchItem(acct, {
            id: "p" + id,
            number: Number(id),
            title: "thread " + id,
            state: "open",
            updated_at: new Date(suite.now - minutesAgo * 60000).toISOString(),
            html_url: "https://127.0.0.1:9/me/app/pull/" + id,
            repository_url: "https://127.0.0.1:9/api/v3/repos/me/app",
            url: "https://127.0.0.1:9/api/v3/repos/me/app/issues/" + id,
            user: {
                login: "someone"
            },
            pull_request: {
                url: "https://127.0.0.1:9/api/v3/repos/me/app/pulls/" + id
            }
        });
        it.reviewRequested = true;
        return it;
    }

    /** A pull request of the user's own, as `node` describes its standing. */
    function mine(acct, id, minutesAgo, node) {
        var it = suite.asked(acct, id, minutesAgo);
        it.reviewRequested = false;
        it.yours = true;
        it.raw.node_id = "N" + id;
        if (node)
            node.id = "N" + id;
        GH.applyStanding([it], node ? [node] : null);
        return it;
    }

    /** What GitHub answers about a pull request with one review on one commit. */
    function review(state, extra) {
        var node = {
            isDraft: false,
            mergeable: "MERGEABLE",
            reviewDecision: state === "APPROVED" ? "APPROVED" : "CHANGES_REQUESTED",
            autoMergeRequest: null,
            latestOpinionatedReviews: {
                nodes: [
                    {
                        state: state,
                        submittedAt: "2026-01-02T00:00:00Z",
                        author: {
                            login: "anna"
                        }
                    }
                ]
            },
            commits: {
                nodes: [
                    {
                        commit: {
                            committedDate: "2026-01-01T00:00:00Z",
                            statusCheckRollup: {
                                state: "SUCCESS"
                            }
                        }
                    }
                ]
            }
        };
        for (var k in extra || {})
            node[k] = extra[k];
        return node;
    }

    function pinSuite() {
        var e = suite.engine;
        describe("Pinned repositories");
        e.pinnedRepos = "";
        e.pinnedOnly = false;
        e.togglePin("me/app");
        e.togglePin("me/lib");
        eq("are kept in order", e.pinnedRepos, "me/app, me/lib");
        eq("whatever their case", [e.pinned("Me/App"), e.pinned("me/ap")], [true, false]);
        e.showPinnedOnly(true);
        e.togglePin("ME/APP");
        eq("one pin out leaves the choice alone", [e.pinnedRepos, e.pinnedOnly], ["me/lib", true]);
        e.togglePin("me/lib");
        eq("the last one takes it along", [e.pinnedRepos, e.pinnedOnly], ["", false]);
        e.togglePin("");
        eq("nothing to pin, nothing pinned", e.pinnedRepos, "");
    }

    function calmSuite(a) {
        var e = suite.engine;
        var bot = function (id, minutesAgo) {
            var it = suite.asked(a, id, minutesAgo);
            it.bot = true;
            return it;
        };

        describe("Bots wait in a line of their own");
        signIn([a]);
        work([]);
        work([asked(a, "1", 5), bot("2", 4), bot("3", 3)]);
        eq("people are asked for, bots are not", [shown(), e.badge.needsYou], ["review: thread 1", 1]);
        eq("and nobody is told about a bot", suite.arrivals.map(l => l.map(i => i.title)), [["thread 1"]]);
        eq("they are still there", e.forYou.bots.map(i => i.title), ["thread 3", "thread 2"]);
        poll([good([note(a, "2", "review_requested", 4)])]);
        eq("their notification belongs to the pull request", [e.forYou.count, e.forYou.bots.length, e.forYou.updates.length], [1, 2, 0]);
        e.undoWindowSec = 6;
        e.clearBots();
        eq("one click clears them", [e.forYou.bots.length, e.forYou.updates.length, e.forYou.count, e.pendingAction.count], [0, 0, 1, 2]);
        e.undo();
        eq("and undo brings them back", e.forYou.bots.length, 2);
        e.attention = "bots:notify";
        eq("whoever wants them in the list can have them", shown(), "review: thread 1 | bots: thread 3, thread 2");
        e.attention = "";
        signIn([a]);
        var early = note(a, "9", "review_requested", 4);
        early.title = "Bump lodash from 4.17.20 to 4.17.21";
        poll([good([early])]);
        eq("a bot is known by its title until the pull request arrives", [e.forYou.count, e.forYou.bots.length], [0, 1]);
        work([asked(a, "9", 4)]);
        eq("and the pull request has the last word", [e.forYou.count, e.forYou.bots.length], [1, 0]);

        describe("Your own pull requests");
        signIn([a]);
        work([mine(a, "1", 9, review("COMMENTED", {
                reviewDecision: "REVIEW_REQUIRED"
            }))]);
        eq("one that waits for others is not on the list", e.forYou.count, 0);
        work([mine(a, "1", 8, review("CHANGES_REQUESTED"))]);
        eq("one with changes requested is", [shown(), suite.arrivals.length], ["yours: thread 1", 1]);
        work([mine(a, "1", 7, null)]);
        eq("no answer leaves it as it was", [shown(), suite.arrivals.length], ["yours: thread 1", 1]);
        e.done(find("thread 1"));
        eq("done takes it off", e.forYou.count, 0);
        work([mine(a, "1", 6, review("APPROVED"))]);
        eq("an approval is news again", [shown(), suite.arrivals.length], ["yours: thread 1", 2]);
        poll([good([note(a, "1", "author", 6)])]);
        eq("GitHub's own notification about it is not repeated", [e.forYou.count, e.forYou.updates.length], [1, 0]);
        work([]);
        eq("merged, it leaves by itself", e.forYou.count, 0);

        describe("One broken push");
        signIn([a]);
        runs([]);
        var push = {
            head_sha: "abc"
        };
        var red = (id, workflow, minutesAgo) => failure(a, id, minutesAgo, Object.assign({
                workflow_id: workflow,
                name: "ci " + workflow
            }, push));
        runs([red(1, 1, 9)]);
        runs([red(1, 1, 9), red(2, 2, 8), red(3, 3, 7)]);
        eq("is one row", [shown(), e.badge.needsYou], ["fix: ci 3", 1]);
        eq("which knows about the rest", e.forYou.groups[0].items[0].also.map(i => i.title), ["ci 2", "ci 1"]);
        eq("and one notification", suite.arrivals.length, 1);
        e.later(e.forYou.groups[0].items[0]);
        eq("put off as one", [e.forYou.count, e.forYou.later.length], [0, 1]);
        e.bringBack(e.forYou.later[0]);
        e.done(e.forYou.groups[0].items[0]);
        eq("and finished as one", [e.forYou.count, e.forYou.later.length], [0, 0]);
        e.undo();
        eq("with one undo", [e.forYou.count, e.forYou.groups[0].items[0].also.length], [1, 2]);
        e._clearPending();
        e.undoWindowSec = 0;
    }

    function pollSource(refresh, answer) {
        suite.engine._fanOutCall = done => done(answer);
        refresh();
        suite.engine._fanOutCall = null;
    }

    function work(pulls) {
        suite.engine.pullsEnabled = true;
        pollSource(suite.engine.refreshSearch, good({
            pulls: pulls,
            issues: []
        }));
    }

    function runs(list) {
        suite.engine.actionsEnabled = true;
        pollSource(suite.engine.refreshActions, good(list));
    }

    function forYouSuite(a, b) {
        var e = suite.engine;

        describe("For you groups what is waiting");
        signIn([a]);
        poll([good([note(a, "1", "review_requested", 5), note(a, "2", "mention", 6), note(a, "3", "subscribed", 7), note(a, "4", "assign", 8)])]);
        runs([failure(a, 50, 9)]);
        eq("by what is being asked", shown(), "review: thread 1 | reply: thread 2 | fix: ci | assigned: thread 4");
        eq("and the badge is the same number", [e.badge.needsYou, e.forYou.count], [4, 4]);
        eq("the rest are updates", e.forYou.updates.map(i => i.title), ["thread 3"]);
        work([asked(a, "1", 4)]);
        eq("a pull request and its notification are one item", e.forYou.count, 4);

        describe("Opening is not finishing");
        e.opened(find("thread 2"));
        eq("it stays", e.forYou.count, 4);
        poll([good([note(a, "1", "review_requested", 5)])]);
        eq("even once the forge calls it read", shown(), "review: thread 1 | reply: thread 2 | fix: ci");
        eq("and says so", find("thread 2").opened, true);
        var saved = Triage.stringify(e._ledger, Date.now());
        eq("without writing the raw answer to disk", saved.indexOf("subject\"") < 0 && saved.indexOf("raw") < 0, true);
        e._settleOpened(Object.keys(e._ledger.opened));
        eq("an answer finishes it", shown(), "review: thread 1 | fix: ci");
        poll([good([note(a, "1", "review_requested", 5), note(a, "2", "mention", 1)])]);
        eq("a second question brings it back", shown(), "review: thread 1 | reply: thread 2 | fix: ci");
        e.opened(find("thread 1"));
        e._ledger.opened[Object.keys(e._ledger.opened).filter(k => k.indexOf("/1") > 0)[0]].at -= 1000;
        poll([good([note(a, "2", "mention", 1)])]);
        work([asked(a, "1", 4)]);
        eq("an opened review stays while it is still requested", shown(), "review: thread 1 | reply: thread 2 | fix: ci");
        work([]);
        eq("and leaves once it is not", shown(), "reply: thread 2 | fix: ci");

        describe("Done");
        signIn([a]);
        e.undoWindowSec = 6;
        poll([good([note(a, "1", "review_requested", 200000)])]);
        work([asked(a, "1", 190000)]);
        e.done(find("thread 1"));
        eq("finishes the notification and the pull request together", e.forYou.count, 0);
        e.undo();
        eq("undo brings both back as one", e.forYou.count, 1);
        eq("quietly", suite.arrivals.length, 0);
        e.done(find("thread 1"));
        e.ledgerJson = Triage.stringify(e._ledger, Date.now());
        eq("survives a restart, however old the thread is", e.forYou.count, 0);
        work([asked(a, "1", 3)]);
        eq("a stranger's comment on the pull request does not undo it", e.forYou.count, 0);
        poll([good([note(a, "1", "review_requested", 1)])]);
        eq("being asked again does", [e.forYou.count, suite.arrivals.length], [1, 1]);

        describe("A failed pipeline");
        signIn([a]);
        runs([failure(a, 50, 30)]);
        e.done(find("ci"));
        runs([failure(a, 50, 30)]);
        eq("can be finished, which no forge can remember", e.forYou.count, 0);
        runs([failure(a, 51, 2), failure(a, 50, 30)]);
        eq("the next failure is a new one", [e.forYou.count, find("ci").opened], [1, false]);
        e.opened(find("ci"));
        eq("opening the log marks it", find("ci").opened, true);
        runs([failure(a, 52, -1), failure(a, 51, 2)]);
        eq("but not the failure after that", e.forYou.groups[0].items.map(i => i.opened), [false]);
        e.rerun(find("ci"));
        eq("re-running takes it off the list", [e.forYou.count, e.pendingAction.kind], [0, "rerun"]);
        e.undo();
        eq("until that is undone", e.forYou.count, 1);

        describe("Later");
        signIn([a]);
        poll([good([note(a, "1", "mention", 5)])]);
        e.later(find("thread 1"));
        eq("leaves the list and the badge", [e.forYou.count, e.badge.needsYou, e.forYou.later.length], [0, 0, 1]);
        eq("it is not an update either", e.forYou.updates.length, 0);
        var due = e._ledger.later[Object.keys(e._ledger.later)[0]];
        eq("until nine tomorrow", [new Date(due).getHours(), due > Date.now(), due - Date.now() < 34 * 3600000], [9, true, true]);
        e._wake(due - 1);
        eq("not a moment sooner", e.forYou.count, 0);
        e._wake(due);
        eq("then it is back, and announced", [e.forYou.count, suite.arrivals.length], [1, 1]);
        e.later(find("thread 1"));
        e.bringBack(e.forYou.later[0]);
        eq("bringing it back by hand is not news", [e.forYou.count, suite.arrivals.length], [1, 1]);

        describe("Clear");
        signIn([a]);
        poll([good([note(a, "1", "review_requested", 5), note(a, "2", "subscribed", 6), note(a, "3", "author", 7)])]);
        e.clearUpdates();
        eq("removes the updates and nothing else", [e.forYou.updates.length, e.forYou.count], [0, 1]);
        e.undo();
        eq("undo returns them", e.forYou.updates.length, 2);

        describe("Attention");
        e.attention = "review:off";
        eq("a group switched off is an update, not a demand", [e.forYou.count, e.forYou.updates.length], [0, 3]);
        e.attention = "review:count";
        poll([good([note(a, "1", "review_requested", 5), note(a, "8", "review_requested", 1)])]);
        eq("a group that only counts does not notify", [e.forYou.count, suite.arrivals.length], [2, 0]);
        e.attention = "";
        eq("the setting round-trips", Triage.parseAttention(Triage.setAttention("fix:off", "reply", "count")), {
            review: "notify",
            reply: "count",
            fix: "off",
            yours: "notify",
            assigned: "notify",
            bots: "off"
        });

        describe("Muting from the popup");
        signIn([a]);
        poll([good([note(a, "1", "mention", 5)])]);
        e.opened(find("thread 1"));
        poll([good([])]);
        e.mutedRepos = "me/app";
        eq("also hides what was only kept here", e.forYou.count, 0);
        e.mutedRepos = "";

        describe("Damaged settings");
        e.ledgerJson = "{not json";
        eq("start over instead of failing", e._ledger, Triage.blank());
        e.ledgerJson = "[1,2]";
        eq("whatever is in there", e._ledger, Triage.blank());
        e.ledgerJson = "";
        e.pullsEnabled = false;
        e.actionsEnabled = false;
    }

    function note(acct, id, reason, minutesAgo) {
        return GH.notification(acct, {
            id: id,
            unread: true,
            reason: reason,
            updated_at: new Date(suite.now - minutesAgo * 60000).toISOString(),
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

        forYouSuite(a, b);
        calmSuite(a);
        pinSuite();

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
