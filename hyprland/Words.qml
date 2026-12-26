// Every sentence the shared views say, for Quickshell.
//
// package/contents/ui/shared/ is one copy of the interface for both frontends,
// but Plasma translates with i18n() and Quickshell with qsTr(), and neither
// exists on the other side. So the words are handed in, and this object is the
// only thing that differs.
//
// Its counterpart is package/contents/ui/Words.qml; a name added to one belongs in both.
import QtQuick

import "../package/contents/code/Forge.js" as Forge
import "../package/contents/code/Format.js" as Fmt
import "../package/contents/code/Http.js" as Http

QtObject {
    id: words

    required property var engine

    // ── buttons ─────────────────────────────────────────────────────────────
    readonly property string undo: qsTr("Undo")
    readonly property string dismiss: qsTr("Dismiss")
    readonly property string retry: qsTr("Try again")
    readonly property string signIn: qsTr("Sign in again")
    readonly property string later: qsTr("Later")
    readonly property string done: qsTr("Done")
    readonly property string more: qsTr("More")
    readonly property string clear: qsTr("Clear")
    readonly property string bringBack: qsTr("Bring back")
    readonly property string copyLink: qsTr("Copy link")
    readonly property string unsubscribe: qsTr("Unsubscribe")
    readonly property string repository: qsTr("Repository")
    readonly property string copied: qsTr("Copied")
    readonly property string space: qsTr("Space")
    readonly property string refresh: qsTr("Refresh")
    readonly property string settings: qsTr("Settings")
    readonly property string close: qsTr("Close")
    readonly property string back: qsTr("Back")

    function openVerb(item) {
        switch (item.kind) {
        case "run":
            return qsTr("Open log");
        case "pull_request":
            return qsTr("Open pull request");
        }
        return item.group === "reply" ? qsTr("Open thread") : item.group === "review" || item.group === "bots" ? qsTr("Open pull request") : qsTr("Open");
    }

    function rerun(item) {
        return item.also.length ? (item.also.length + 1 === 1 ? qsTr("Re-run %1 pipeline") : qsTr("Re-run all %1")).arg(item.also.length + 1) : qsTr("Re-run");
    }

    function openPull(number) {
        return qsTr("Pull request #%1").arg(number);
    }

    function mute(repo) {
        return qsTr("Mute %1").arg(repo.split("/").pop());
    }

    // ── for you ─────────────────────────────────────────────────────────────
    readonly property string headline: {
        switch (words.engine.primaryError) {
        case Http.ERR.NO_TOKEN:
            return qsTr("Welcome to Gitpulse");
        case Http.ERR.OFFLINE:
        case Http.ERR.SERVER:
            if (!words.engine.everLoaded)
                return qsTr("Can’t reach your forges");
        }
        if (!words.engine.everLoaded)
            return words.engine.primaryError === "" ? qsTr("Checking…") : qsTr("Nothing loaded yet");
        var n = words.engine.forYou.count;
        return n === 0 ? qsTr("Nothing needs you") : (n === 1 ? qsTr("%1 thing needs you") : qsTr("%1 things need you")).arg(n);
    }

    function groupName(id) {
        return ({
                review: qsTr("Review"),
                reply: qsTr("Reply"),
                fix: qsTr("Fix"),
                yours: qsTr("Finish"),
                bots: qsTr("Bots"),
                assigned: qsTr("Assigned")
            })[id];
    }

    function groupHint(id) {
        return ({
                review: qsTr("someone is waiting for your eyes"),
                reply: qsTr("you were asked something"),
                fix: qsTr("broken on a branch of yours"),
                yours: qsTr("your pull requests, and it is your move"),
                bots: qsTr("asked for by a program"),
                assigned: qsTr("handed to you")
            })[id];
    }

    function outage(runs) {
        return runs.length === 1 ? qsTr("GitHub Actions is having problems. %1 may not be your fault.").arg(runs[0].title) : qsTr("GitHub Actions is having problems. These may not be your fault.");
    }

    function heldBack(ms, title) {
        return qsTr("%1: %2").arg(words.until(ms)).arg(title);
    }

    readonly property string opened: qsTr("Opened")

    /** Who or what is behind an item, in the words of its group. */
    function detail(item) {
        if (item.kind === "run")
            return item.also.length ? qsTr("%1, %2").arg(item.detail).arg((item.also.length === 1 ? qsTr("and %1 more pipeline") : qsTr("and %1 more pipelines")).arg(item.also.length)) : item.detail;
        if (item.group === "yours")
            return words.standing(item);
        if (item.kind === "notification")
            return item.group === "reply" ? qsTr("mentioned you") : "";
        return item.actor;
    }

    /** Where a pull request of your own stands, and so what to do with it. */
    function standing(item) {
        switch (item.verdict) {
        case "ready":
            return item.checksPassed ? qsTr("approved, checks passed") : qsTr("approved");
        case "conflict":
            return qsTr("approved, but it has conflicts");
        case "changes":
            return item.reviewer ? qsTr("%1 asked for changes").arg(item.reviewer) : qsTr("changes requested");
        }
        return "";
    }

    /** Why something is worth a desktop notification, in a few words. */
    function detailForNews(item) {
        return words.standing(item) || Fmt.reasonLabel(item.reason) || item.label;
    }

    /** The line that folds away what is not waiting. */
    function fold(id, count, open) {
        if (id === "bots") {
            if (open)
                return (count === 1 ? qsTr("Hide %1 review request from bots") : qsTr("Hide %1 review requests from bots")).arg(count);
            return (count === 1 ? qsTr("Show %1 review request from bots") : qsTr("Show %1 review requests from bots")).arg(count);
        }
        if (open)
            return (count === 1 ? qsTr("Hide %1 update that doesn’t need you") : qsTr("Hide %1 updates that don’t need you")).arg(count);
        return (count === 1 ? qsTr("Show %1 update that doesn’t need you") : qsTr("Show %1 updates that don’t need you")).arg(count);
    }

    function until(ms) {
        var now = new Date();
        var due = new Date(ms);
        var days = Math.round((new Date(due.getFullYear(), due.getMonth(), due.getDate()) - new Date(now.getFullYear(), now.getMonth(), now.getDate())) / 86400000);
        var at = Fmt.hourLabel(due.getHours());
        return days === 1 ? qsTr("Tomorrow %1").arg(at) : days < 1 ? qsTr("Today %1").arg(at) : qsTr("In %1 days, %2").arg(days).arg(at);
    }

    /** { tone, title, body } for a list with nothing in it. */
    readonly property var empty: {
        switch (words.engine.primaryError) {
        case Http.ERR.OFFLINE:
        case Http.ERR.SERVER:
            if (!words.engine.everLoaded)
                return {
                    tone: "neutral",
                    title: words.engine.primaryError === Http.ERR.OFFLINE ? qsTr("You look offline") : qsTr("The server is having trouble"),
                    body: qsTr("Your list appears as soon as there is an answer. This is not an empty inbox.")
                };
            break;
        case Http.ERR.AUTH:
            if (!words.engine.everLoaded)
                return {
                    tone: "negative",
                    title: qsTr("Your token was rejected"),
                    body: qsTr("It may have expired or been revoked. Sign in again to see your list.")
                };
        }
        if (!words.engine.settled)
            return {
                tone: "muted",
                title: qsTr("Checking your forges…"),
                body: qsTr("The first look takes a few seconds.")
            };
        return {
            tone: "positive",
            title: qsTr("All clear"),
            body: qsTr("Reviews, questions, failing runs and pull requests ready to merge show up here.")
        };
    }

    // ── names ───────────────────────────────────────────────────────────────
    function forge(item) {
        var acct = item ? words.engine.accountFor(item.account) : null;
        return acct ? Forge.displayName(acct) : qsTr("the server");
    }

    function named(accounts) {
        var list = accounts.map(a => Forge.displayName(a));
        return list.length < 2 ? list.join("") : qsTr("%1 and %2").arg(list.slice(0, -1).join(", ")).arg(list[list.length - 1]);
    }

    // ── what just happened ──────────────────────────────────────────────────
    function pending(action) {
        switch (action.kind) {
        case "read-all":
            return (action.count === 1 ? qsTr("Marked %1 notification as read") : qsTr("Marked %1 notifications as read")).arg(action.count);
        case "clear":
            return (action.count === 1 ? qsTr("Cleared %1 update") : qsTr("Cleared %1 updates")).arg(action.count);
        case "clear-bots":
            return (action.count === 1 ? qsTr("Cleared %1 review request from bots") : qsTr("Cleared %1 review requests from bots")).arg(action.count);
        case "done":
            return qsTr("Done: %1").arg(action.title);
        case "later":
            return qsTr("Back tomorrow at 09:00: %1").arg(action.title);
        case "rerun":
            return qsTr("Re-running %1. It comes back if it fails again.").arg(action.title);
        case "unsubscribe":
            return qsTr("Unsubscribed from %1").arg(action.title);
        case "mute":
            return qsTr("Muted %1. Unmute it in the settings.").arg(action.title);
        default:
            return action.title;
        }
    }

    function why(error, message) {
        switch (error) {
        case Http.ERR.AUTH:
            return qsTr("The token was rejected.");
        case Http.ERR.FORBIDDEN:
        case Http.ERR.NOT_FOUND:
            return qsTr("The token is not allowed to do that.");
        case Http.ERR.OFFLINE:
            return qsTr("There is no connection.");
        case Http.ERR.RATE_LIMIT:
            return qsTr("The request limit is used up for now.");
        default:
            return message;
        }
    }

    function failed(failure) {
        var title = failure.item ? failure.item.title : "";
        var forge = words.forge(failure.item);
        var why = words.why(failure.error, failure.message);
        switch (failure.what) {
        case "mark-read":
            return qsTr("%1 did not mark “%2” as read. %3").arg(forge).arg(title).arg(why);
        case "tell-read":
            return qsTr("“%2” is done here, but %1 still shows it as unread. %3").arg(forge).arg(title).arg(why);
        case "mark-all-read":
            return qsTr("Not everything was marked as read. %1").arg(why);
        case "unsubscribe":
            return qsTr("%1 did not unsubscribe you from “%2”. %3").arg(forge).arg(title).arg(why);
        case "rerun":
            return qsTr("%1 did not re-run “%2”. %3").arg(forge).arg(title).arg(why);
        default:
            return why;
        }
    }

    // ── browse ──────────────────────────────────────────────────────────────
    readonly property string searchHint: qsTr("Search titles, repositories, people")
    readonly property string grouping: qsTr("Group by repository")
    readonly property string pinnedOnly: qsTr("Only pinned repositories")
    readonly property string pin: qsTr("Pin: keep on top")
    readonly property string unpin: qsTr("Unpin")
    readonly property string pinnedEmpty: qsTr("Nothing in your pinned repositories right now.")

    function pinnedNoMatch(query) {
        return qsTr("Nothing in your pinned repositories matches “%1”.").arg(query);
    }

    function kindName(id) {
        return ({
                all: qsTr("All"),
                inbox: qsTr("Notifications"),
                pulls: qsTr("Pull requests"),
                issues: qsTr("Issues"),
                actions: qsTr("Pipelines")
            })[id];
    }

    /** The second row of chips, by kind. Ids are Contract.applyChip()'s. */
    function filters(kind) {
        var all = {
            id: "all",
            label: qsTr("Everything")
        };
        switch (kind) {
        case "inbox":
            return [all,
                {
                    id: "needs",
                    label: qsTr("Needs you")
                },
                {
                    id: "mention",
                    label: qsTr("Mentions")
                },
                {
                    id: "unread",
                    label: qsTr("Unread")
                }
            ];
        case "actions":
            return [all,
                {
                    id: "failed",
                    label: qsTr("Failed")
                },
                {
                    id: "active",
                    label: qsTr("Running")
                }
            ];
        case "pulls":
            return [all,
                {
                    id: "review",
                    label: qsTr("Review requested")
                },
                {
                    id: "mine",
                    label: qsTr("Mine")
                }
            ];
        case "issues":
            return [all,
                {
                    id: "assigned",
                    label: qsTr("Assigned to me")
                },
                {
                    id: "mine",
                    label: qsTr("Opened by me")
                }
            ];
        }
        return [];
    }

    // ── places ──────────────────────────────────────────────────────────────
    readonly property var tabs: [
        {
            id: "you",
            label: qsTr("For you"),
            icon: "you"
        },
        {
            id: "browse",
            label: qsTr("Browse"),
            icon: "browse"
        },
        {
            id: "profile",
            label: qsTr("Profile"),
            icon: "profile"
        },
        {
            id: "status",
            label: qsTr("Status"),
            icon: "status"
        }
    ]

    function paneName(id) {
        return ({
                profile: qsTr("Activity"),
                copilot: qsTr("Copilot"),
                status: qsTr("GitHub status")
            })[id];
    }

    // ── first run ───────────────────────────────────────────────────────────
    readonly property string whereIsCode: qsTr("Where is your code?")
    readonly property string startWithOne: qsTr("Start with one. You can add more later, and they share one list.")
    readonly property string ownServer: qsTr("Your own server")
    readonly property string cliOffer: qsTr("Already signed in to the GitHub command line?")
    readonly property string cliUse: qsTr("Use that sign-in")
    readonly property string orToken: qsTr("Or use a token of its own:")
    readonly property string createToken: qsTr("Create token")
    readonly property string pasteToken: qsTr("Paste the token here")
    readonly property string connect: qsTr("Sign in")
    readonly property string checkingToken: qsTr("Checking…")
    readonly property string allSettings: qsTr("All settings")
    readonly property string promise: qsTr("Gitpulse reads your activity. It marks things read, unsubscribes or re-runs only when you press the button for it.")

    function signInTo(name) {
        return qsTr("Sign in to %1").arg(name);
    }

    function willConnect(host) {
        return qsTr("Will connect to %1").arg(host);
    }

    function tokenStep(scopes) {
        return qsTr("Create a token with these scopes: %1.").arg(scopes);
    }

    function cliState(state) {
        switch (state) {
        case "missing":
            return qsTr("gh is not installed. Install the GitHub CLI, or use a token below.");
        case "unauthenticated":
            return qsTr("gh is installed but not signed in. Run “gh auth login”, then try again.");
        default:
            return qsTr("Asking gh for its sign-in…");
        }
    }

    function signInProblem(account, res) {
        switch (res.error) {
        case Http.ERR.AUTH:
            return qsTr("That token was not accepted. Check that all of it was copied and that it has not expired.");
        case Http.ERR.OFFLINE:
            return qsTr("Could not reach %1.").arg(account.host);
        case Http.ERR.FORBIDDEN:
            return qsTr("That token works but may not read who you are. Create one with the scopes above.");
        case Http.ERR.NOT_FOUND:
            return qsTr("%1 answered, but not like the kind of server you picked.").arg(account.host);
        default:
            return res.message || qsTr("That did not work. Try again in a moment.");
        }
    }

    // ── accounts that stopped updating ──────────────────────────────────────
    function broken(list) {
        var auth = list.filter(b => b.error === Http.ERR.AUTH);
        var worst = auth.length ? auth : list;
        var who = words.named(worst.map(b => b.account));
        if (auth.length)
            return qsTr("%1 no longer accepts your token, so its items may be out of date.").arg(who);
        return qsTr("%1 is not answering, so its items may be out of date.").arg(who);
    }

    /** The strip under the tabs; empty when there is nothing to say. */
    function notice(broken) {
        switch (words.engine.primaryError) {
        case Http.ERR.AUTH:
            return qsTr("Your token was rejected. It may have expired or been revoked.");
        case Http.ERR.RATE_LIMIT:
            return qsTr("The request limit is used up. Checking again when it resets.");
        case Http.ERR.OFFLINE:
            // With nothing loaded the empty list says this already.
            return words.engine.everLoaded ? qsTr("You look offline. This is the last list that arrived.") : "";
        case Http.ERR.SERVER:
            return words.engine.everLoaded ? qsTr("The server is having trouble. This is the last list that arrived.") : "";
        }
        return broken.length ? words.broken(broken) : "";
    }

    /** "Updated 2 minutes ago", and what that does not cover. */
    function freshness() {
        var last = words.engine.lastUpdateMs;
        var ago = last > 0 ? Fmt.since(new Date(last).toISOString()) : "";
        switch (words.engine.primaryError) {
        case Http.ERR.NO_TOKEN:
            return qsTr("Not configured");
        case Http.ERR.AUTH:
            return ago ? qsTr("Signed out · last update %1").arg(ago) : qsTr("Signed out");
        case Http.ERR.OFFLINE:
            return ago ? qsTr("Offline · last update %1").arg(ago) : qsTr("Offline · no data yet");
        case Http.ERR.RATE_LIMIT:
            return ago ? qsTr("Paused · last update %1").arg(ago) : qsTr("Paused");
        case Http.ERR.SERVER:
            return ago ? qsTr("Server trouble · last update %1").arg(ago) : qsTr("Server trouble · no data yet");
        }
        if (!ago)
            return qsTr("Waiting for first sync");
        var broken = words.engine.brokenAccounts;
        if (broken.length)
            return qsTr("Updated %1 · %2 not updating").arg(ago).arg(words.named(broken.map(b => b.account)));
        // Only worth a word when it is about to matter.
        var left = words.engine.rateRemaining;
        if (words.engine.rateLimit > 0 && left < words.engine.rateLimit * 0.1)
            return qsTr("Updated %1 · %2 requests left this hour").arg(ago).arg(left);
        return qsTr("Updated %1").arg(ago);
    }
}
