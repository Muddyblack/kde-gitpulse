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

    // ── accounts that stopped updating ──────────────────────────────────────
    function broken(list) {
        var auth = list.filter(b => b.error === Http.ERR.AUTH);
        var worst = auth.length ? auth : list;
        var who = words.named(worst.map(b => b.account));
        if (auth.length)
            return i18n("%1 no longer accepts your token, so its items may be out of date.", who);
        return i18n("%1 is not answering, so its items may be out of date.", who);
    }

    /** "updated 2 minutes ago", and what that does not cover. */
    function freshness() {
        var last = words.engine.lastUpdateMs;
        var ago = last > 0 ? Fmt.since(new Date(last).toISOString()) : "";
        switch (words.engine.primaryError) {
        case Http.ERR.NO_TOKEN:
            return i18n("not configured");
        case Http.ERR.AUTH:
            return ago ? i18n("signed out · last update %1", ago) : i18n("signed out");
        case Http.ERR.OFFLINE:
            return ago ? i18n("offline · last update %1", ago) : i18n("offline · no data yet");
        case Http.ERR.RATE_LIMIT:
            return ago ? i18n("paused · last update %1", ago) : i18n("paused");
        case Http.ERR.SERVER:
            return ago ? i18n("server trouble · last update %1", ago) : i18n("server trouble · no data yet");
        }
        if (!ago)
            return i18n("waiting for first sync");
        var broken = words.engine.brokenAccounts;
        return broken.length ? i18n("updated %1 · %2 not updating", ago, words.named(broken.map(b => b.account))) : i18n("updated %1", ago);
    }
}
