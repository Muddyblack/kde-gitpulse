// Every sentence the shared views say, for Plasma.
//
// package/contents/ui/shared/ is one copy of the interface for both frontends,
// but Plasma translates with i18n() and Quickshell with qsTr(), and neither
// exists on the other side. So the words are handed in, and this object is the
// only thing that differs.
//
// Its counterpart is hyprland/Words.qml; a name added to one belongs in both.
import QtQuick

import "../code/Forge.js" as Forge
import "../code/Format.js" as Fmt
import "../code/Http.js" as Http

QtObject {
    id: words

    required property var engine

    // ── buttons ─────────────────────────────────────────────────────────────
    readonly property string undo: i18n("Undo")
    readonly property string dismiss: i18n("Dismiss")
    readonly property string retry: i18n("Try again")
    readonly property string signIn: i18n("Sign in again")
    readonly property string later: i18n("Later")
    readonly property string done: i18n("Done")
    readonly property string more: i18n("More")
    readonly property string clear: i18n("Clear")
    readonly property string bringBack: i18n("Bring back")
    readonly property string copyLink: i18n("Copy link")
    readonly property string unsubscribe: i18n("Unsubscribe")
    readonly property string repository: i18n("Repository")
    readonly property string copied: i18n("Copied")
    readonly property string space: i18n("Space")
    readonly property string refresh: i18n("Refresh")
    readonly property string settings: i18n("Settings")
    readonly property string close: i18n("Close")
    readonly property string back: i18n("Back")

    function openVerb(item) {
        switch (item.kind) {
        case "run":
            return i18n("Open log");
        case "pull_request":
            return i18n("Open pull request");
        }
        return item.group === "reply" ? i18n("Open thread") : item.group === "review" || item.group === "bots" ? i18n("Open pull request") : i18n("Open");
    }

    function rerun(item) {
        return item.also.length ? i18np("Re-run %1 pipeline", "Re-run all %1", item.also.length + 1) : i18n("Re-run");
    }

    function openPull(number) {
        return i18n("Pull request #%1", number);
    }

    function mute(repo) {
        return i18n("Mute %1", repo.split("/").pop());
    }

    // ── for you ─────────────────────────────────────────────────────────────
    readonly property string headline: {
        switch (words.engine.primaryError) {
        case Http.ERR.NO_TOKEN:
            return i18n("Welcome to Gitpulse");
        case Http.ERR.OFFLINE:
        case Http.ERR.SERVER:
            if (!words.engine.everLoaded)
                return i18n("Can’t reach your forges");
        }
        if (!words.engine.everLoaded)
            return words.engine.primaryError === "" ? i18n("Checking…") : i18n("Nothing loaded yet");
        var n = words.engine.forYou.count;
        return n === 0 ? i18n("Nothing needs you") : i18np("%1 thing needs you", "%1 things need you", n);
    }

    function groupName(id) {
        return ({
                review: i18n("Review"),
                reply: i18n("Reply"),
                fix: i18n("Fix"),
                yours: i18n("Finish"),
                bots: i18n("Bots"),
                assigned: i18n("Assigned")
            })[id];
    }

    function groupHint(id) {
        return ({
                review: i18n("someone is waiting for your eyes"),
                reply: i18n("you were asked something"),
                fix: i18n("broken on a branch of yours"),
                yours: i18n("your pull requests, and it is your move"),
                bots: i18n("asked for by a program"),
                assigned: i18n("handed to you")
            })[id];
    }

    function outage(runs) {
        return runs.length === 1 ? i18n("GitHub Actions is having problems. %1 may not be your fault.", runs[0].title) : i18n("GitHub Actions is having problems. These may not be your fault.");
    }

    function heldBack(ms, title) {
        return i18n("%1: %2", words.until(ms), title);
    }

    readonly property string opened: i18n("Opened")

    /** Who or what is behind an item, in the words of its group. */
    function detail(item) {
        if (item.kind === "run")
            return item.also.length ? i18n("%1, %2", item.detail, i18np("and %1 more pipeline", "and %1 more pipelines", item.also.length)) : item.detail;
        if (item.group === "yours")
            return words.standing(item);
        if (item.kind === "notification")
            return item.group === "reply" ? i18n("mentioned you") : "";
        return item.actor;
    }

    /** Where a pull request of your own stands, and so what to do with it. */
    function standing(item) {
        switch (item.verdict) {
        case "ready":
            return item.checksPassed ? i18n("approved, checks passed") : i18n("approved");
        case "conflict":
            return i18n("approved, but it has conflicts");
        case "changes":
            return item.reviewer ? i18n("%1 asked for changes", item.reviewer) : i18n("changes requested");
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
                return i18np("Hide %1 review request from bots", "Hide %1 review requests from bots", count);
            return i18np("Show %1 review request from bots", "Show %1 review requests from bots", count);
        }
        if (open)
            return i18np("Hide %1 update that doesn’t need you", "Hide %1 updates that don’t need you", count);
        return i18np("Show %1 update that doesn’t need you", "Show %1 updates that don’t need you", count);
    }

    function until(ms) {
        var now = new Date();
        var due = new Date(ms);
        var days = Math.round((new Date(due.getFullYear(), due.getMonth(), due.getDate()) - new Date(now.getFullYear(), now.getMonth(), now.getDate())) / 86400000);
        var at = Fmt.hourLabel(due.getHours());
        return days === 1 ? i18n("Tomorrow %1", at) : days < 1 ? i18n("Today %1", at) : i18n("In %1 days, %2", days, at);
    }

    /** { tone, title, body } for a list with nothing in it. */
    readonly property var empty: {
        switch (words.engine.primaryError) {
        case Http.ERR.OFFLINE:
        case Http.ERR.SERVER:
            if (!words.engine.everLoaded)
                return {
                    tone: "neutral",
                    title: words.engine.primaryError === Http.ERR.OFFLINE ? i18n("You look offline") : i18n("The server is having trouble"),
                    body: i18n("Your list appears as soon as there is an answer. This is not an empty inbox.")
                };
            break;
        case Http.ERR.AUTH:
            if (!words.engine.everLoaded)
                return {
                    tone: "negative",
                    title: i18n("Your token was rejected"),
                    body: i18n("It may have expired or been revoked. Sign in again to see your list.")
                };
        }
        if (!words.engine.settled)
            return {
                tone: "muted",
                title: i18n("Checking your forges…"),
                body: i18n("The first look takes a few seconds.")
            };
        return {
            tone: "positive",
            title: i18n("All clear"),
            body: i18n("Reviews, questions, failing runs and pull requests ready to merge show up here.")
        };
    }

    // ── names ───────────────────────────────────────────────────────────────
    function forge(item) {
        var acct = item ? words.engine.accountFor(item.account) : null;
        return acct ? Forge.displayName(acct) : i18n("the server");
    }

    function named(accounts) {
        var list = accounts.map(a => Forge.displayName(a));
        return list.length < 2 ? list.join("") : i18n("%1 and %2", list.slice(0, -1).join(", "), list[list.length - 1]);
    }

    // ── what just happened ──────────────────────────────────────────────────
    function pending(action) {
        switch (action.kind) {
        case "read-all":
            return i18np("Marked %1 notification as read", "Marked %1 notifications as read", action.count);
        case "clear":
            return i18np("Cleared %1 update", "Cleared %1 updates", action.count);
        case "clear-bots":
            return i18np("Cleared %1 review request from bots", "Cleared %1 review requests from bots", action.count);
        case "done":
            return i18n("Done: %1", action.title);
        case "later":
            return i18n("Back tomorrow at 09:00: %1", action.title);
        case "rerun":
            return i18n("Re-running %1. It comes back if it fails again.", action.title);
        case "unsubscribe":
            return i18n("Unsubscribed from %1", action.title);
        case "mute":
            return i18n("Muted %1. Unmute it in the settings.", action.title);
        default:
            return action.title;
        }
    }

    function why(error, message) {
        switch (error) {
        case Http.ERR.AUTH:
            return i18n("The token was rejected.");
        case Http.ERR.FORBIDDEN:
        case Http.ERR.NOT_FOUND:
            return i18n("The token is not allowed to do that.");
        case Http.ERR.OFFLINE:
            return i18n("There is no connection.");
        case Http.ERR.RATE_LIMIT:
            return i18n("The request limit is used up for now.");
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
            return i18n("%1 did not mark “%2” as read. %3", forge, title, why);
        case "tell-read":
            return i18n("“%2” is done here, but %1 still shows it as unread. %3", forge, title, why);
        case "mark-all-read":
            return i18n("Not everything was marked as read. %1", why);
        case "unsubscribe":
            return i18n("%1 did not unsubscribe you from “%2”. %3", forge, title, why);
        case "rerun":
            return i18n("%1 did not re-run “%2”. %3", forge, title, why);
        default:
            return why;
        }
    }

    // ── browse ──────────────────────────────────────────────────────────────
    readonly property string searchHint: i18n("Search titles, repositories, people")
    readonly property string grouping: i18n("Group by repository")
    readonly property string pinnedOnly: i18n("Only pinned repositories")
    readonly property string pin: i18n("Pin: keep on top")
    readonly property string unpin: i18n("Unpin")
    readonly property string pinnedEmpty: i18n("Nothing in your pinned repositories right now.")

    function pinnedNoMatch(query) {
        return i18n("Nothing in your pinned repositories matches “%1”.", query);
    }

    function kindName(id) {
        return ({
                all: i18n("All"),
                inbox: i18n("Notifications"),
                pulls: i18n("Pull requests"),
                issues: i18n("Issues"),
                actions: i18n("Pipelines")
            })[id];
    }

    /** The second row of chips, by kind. Ids are Contract.applyChip()'s. */
    function filters(kind) {
        var all = {
            id: "all",
            label: i18n("Everything")
        };
        switch (kind) {
        case "inbox":
            return [all,
                {
                    id: "needs",
                    label: i18n("Needs you")
                },
                {
                    id: "mention",
                    label: i18n("Mentions")
                },
                {
                    id: "unread",
                    label: i18n("Unread")
                }
            ];
        case "actions":
            return [all,
                {
                    id: "failed",
                    label: i18n("Failed")
                },
                {
                    id: "active",
                    label: i18n("Running")
                }
            ];
        case "pulls":
            return [all,
                {
                    id: "review",
                    label: i18n("Review requested")
                },
                {
                    id: "mine",
                    label: i18n("Mine")
                }
            ];
        case "issues":
            return [all,
                {
                    id: "assigned",
                    label: i18n("Assigned to me")
                },
                {
                    id: "mine",
                    label: i18n("Opened by me")
                }
            ];
        }
        return [];
    }

    // ── places ──────────────────────────────────────────────────────────────
    readonly property var tabs: [
        {
            id: "you",
            label: i18n("For you"),
            icon: "you"
        },
        {
            id: "browse",
            label: i18n("Browse"),
            icon: "browse"
        },
        {
            id: "profile",
            label: i18n("Profile"),
            icon: "profile"
        },
        {
            id: "status",
            label: i18n("Status"),
            icon: "status"
        }
    ]

    function paneName(id) {
        return ({
                profile: i18n("Activity"),
                copilot: i18n("Copilot"),
                status: i18n("GitHub status")
            })[id];
    }

    // ── first run ───────────────────────────────────────────────────────────
    readonly property string whereIsCode: i18n("Where is your code?")
    readonly property string startWithOne: i18n("Start with one. You can add more later, and they share one list.")
    readonly property string ownServer: i18n("Your own server")
    readonly property string cliOffer: i18n("Already signed in to the GitHub command line?")
    readonly property string cliUse: i18n("Use that sign-in")
    readonly property string orToken: i18n("Or use a token of its own:")
    readonly property string createToken: i18n("Create token")
    readonly property string pasteToken: i18n("Paste the token here")
    readonly property string connect: i18n("Sign in")
    readonly property string checkingToken: i18n("Checking…")
    readonly property string allSettings: i18n("All settings")
    readonly property string promise: i18n("Gitpulse reads your activity. It marks things read, unsubscribes or re-runs only when you press the button for it.")

    function signInTo(name) {
        return i18n("Sign in to %1", name);
    }

    function willConnect(host) {
        return i18n("Will connect to %1", host);
    }

    function tokenStep(scopes) {
        return i18n("Create a token with these scopes: %1.", scopes);
    }

    function cliState(state) {
        switch (state) {
        case "missing":
            return i18n("gh is not installed. Install the GitHub CLI, or use a token below.");
        case "unauthenticated":
            return i18n("gh is installed but not signed in. Run “gh auth login”, then try again.");
        default:
            return i18n("Asking gh for its sign-in…");
        }
    }

    function signInProblem(account, res) {
        switch (res.error) {
        case Http.ERR.AUTH:
            return i18n("That token was not accepted. Check that all of it was copied and that it has not expired.");
        case Http.ERR.OFFLINE:
            return i18n("Could not reach %1.", account.host);
        case Http.ERR.FORBIDDEN:
            return i18n("That token works but may not read who you are. Create one with the scopes above.");
        case Http.ERR.NOT_FOUND:
            return i18n("%1 answered, but not like the kind of server you picked.", account.host);
        default:
            return res.message || i18n("That did not work. Try again in a moment.");
        }
    }

    // ── accounts that stopped updating ──────────────────────────────────────
    function broken(list) {
        var auth = list.filter(b => b.error === Http.ERR.AUTH);
        var worst = auth.length ? auth : list;
        var who = words.named(worst.map(b => b.account));
        if (auth.length)
            return i18n("%1 no longer accepts your token, so its items may be out of date.", who);
        return i18n("%1 is not answering, so its items may be out of date.", who);
    }

    /** The strip under the tabs; empty when there is nothing to say. */
    function notice(broken) {
        switch (words.engine.primaryError) {
        case Http.ERR.AUTH:
            return i18n("Your token was rejected. It may have expired or been revoked.");
        case Http.ERR.RATE_LIMIT:
            return i18n("The request limit is used up. Checking again when it resets.");
        case Http.ERR.OFFLINE:
            // With nothing loaded the empty list says this already.
            return words.engine.everLoaded ? i18n("You look offline. This is the last list that arrived.") : "";
        case Http.ERR.SERVER:
            return words.engine.everLoaded ? i18n("The server is having trouble. This is the last list that arrived.") : "";
        }
        return broken.length ? words.broken(broken) : "";
    }

    /** "Updated 2 minutes ago", and what that does not cover. */
    function freshness() {
        var last = words.engine.lastUpdateMs;
        var ago = last > 0 ? Fmt.since(new Date(last).toISOString()) : "";
        switch (words.engine.primaryError) {
        case Http.ERR.NO_TOKEN:
            return i18n("Not configured");
        case Http.ERR.AUTH:
            return ago ? i18n("Signed out · last update %1", ago) : i18n("Signed out");
        case Http.ERR.OFFLINE:
            return ago ? i18n("Offline · last update %1", ago) : i18n("Offline · no data yet");
        case Http.ERR.RATE_LIMIT:
            return ago ? i18n("Paused · last update %1", ago) : i18n("Paused");
        case Http.ERR.SERVER:
            return ago ? i18n("Server trouble · last update %1", ago) : i18n("Server trouble · no data yet");
        }
        if (!ago)
            return i18n("Waiting for first sync");
        var broken = words.engine.brokenAccounts;
        if (broken.length)
            return i18n("Updated %1 · %2 not updating", ago, words.named(broken.map(b => b.account)));
        // Only worth a word when it is about to matter.
        var left = words.engine.rateRemaining;
        if (words.engine.rateLimit > 0 && left < words.engine.rateLimit * 0.1)
            return i18n("Updated %1 · %2 requests left this hour", ago, left);
        return i18n("Updated %1", ago);
    }
}
