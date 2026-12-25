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

    // ── accounts that stopped updating ──────────────────────────────────────
    function broken(list) {
        var auth = list.filter(b => b.error === Http.ERR.AUTH);
        var worst = auth.length ? auth : list;
        var who = words.named(worst.map(b => b.account));
        if (auth.length)
            return qsTr("%1 no longer accepts your token, so its items may be out of date.").arg(who);
        return qsTr("%1 is not answering, so its items may be out of date.").arg(who);
    }

    /** "updated 2 minutes ago", and what that does not cover. */
    function freshness() {
        var last = words.engine.lastUpdateMs;
        var ago = last > 0 ? Fmt.since(new Date(last).toISOString()) : "";
        switch (words.engine.primaryError) {
        case Http.ERR.NO_TOKEN:
            return qsTr("not configured");
        case Http.ERR.AUTH:
            return ago ? qsTr("signed out · last update %1").arg(ago) : qsTr("signed out");
        case Http.ERR.OFFLINE:
            return ago ? qsTr("offline · last update %1").arg(ago) : qsTr("offline · no data yet");
        case Http.ERR.RATE_LIMIT:
            return ago ? qsTr("paused · last update %1").arg(ago) : qsTr("paused");
        case Http.ERR.SERVER:
            return ago ? qsTr("server trouble · last update %1").arg(ago) : qsTr("server trouble · no data yet");
        }
        if (!ago)
            return qsTr("waiting for first sync");
        var broken = words.engine.brokenAccounts;
        return broken.length ? qsTr("updated %1 · %2 not updating").arg(ago).arg(words.named(broken.map(b => b.account))) : qsTr("updated %1").arg(ago);
    }
}
