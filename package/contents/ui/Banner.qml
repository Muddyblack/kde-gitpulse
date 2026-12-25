// One inline message, at the top, explaining the whole popup's condition.
//
// It exists so individual rows never have to lie: during a GitHub Actions
// outage every red run is explained once here instead of implying your code
// broke seven times.
import QtQuick
import org.kde.kirigami as Kirigami

import "../code/Format.js" as Fmt
import "../code/Http.js" as Http

Kirigami.InlineMessage {
    id: banner

    required property var engine
    required property var words
    signal configure

    /** One forge failing while the others work still deserves a sentence. */
    readonly property var broken: banner.engine.primaryError === "" ? banner.engine.brokenAccounts : []
    readonly property bool signedOut: banner.engine.primaryError === Http.ERR.AUTH || banner.broken.some(b => b.error === Http.ERR.AUTH)

    readonly property int outages: {
        var n = 0;
        for (var i = 0; i < banner.engine.statusComponents.length; i++) {
            if (banner.engine.statusComponents[i].tone !== "positive")
                n++;
        }
        return n;
    }

    /** Bumped once a second so the countdown below re-evaluates. */
    property int tick: 0
    readonly property int resetInSec: banner.tick >= 0 && banner.engine.rateResetMs > 0 ? Math.max(0, Math.round((banner.engine.rateResetMs - Date.now()) / 1000)) : 0

    visible: banner.text !== ""
    position: Kirigami.InlineMessage.Position.Header

    type: {
        switch (banner.engine.primaryError) {
        case Http.ERR.AUTH:
        case Http.ERR.RATE_LIMIT:
            return Kirigami.MessageType.Error;
        case Http.ERR.OFFLINE:
        case Http.ERR.SERVER:
        case Http.ERR.NO_TOKEN:
            return Kirigami.MessageType.Warning;
        default:
            return banner.broken.length > 0 || banner.outages > 0 ? Kirigami.MessageType.Warning : Kirigami.MessageType.Information;
        }
    }

    text: {
        switch (banner.engine.primaryError) {
        case Http.ERR.NO_TOKEN:
            return i18n("Add an account to start syncing.");
        case Http.ERR.AUTH:
            return i18n("Your token was rejected. It may have expired or been revoked.");
        case Http.ERR.RATE_LIMIT:
            return banner.resetInSec > 0 ? i18n("Rate limit reached. Polling resumes in %1.", Fmt.until(banner.resetInSec)) : i18n("Rate limit reached. Polling is paused.");
        case Http.ERR.OFFLINE:
            return banner.engine.everLoaded ? i18n("Offline — showing the last data received.") : i18n("You look offline. Nothing has been loaded yet.");
        case Http.ERR.SERVER:
            return banner.engine.everLoaded ? i18n("The server is having trouble — showing the last data received.") : i18n("The server is having trouble. Nothing has been loaded yet.");
        }
        if (banner.broken.length > 0)
            return banner.words.broken(banner.broken);
        if (banner.outages > 0)
            return i18np("GitHub is reporting a problem with %1 service.", "GitHub is reporting problems with %1 services.", banner.outages);
        return "";
    }

    actions: [
        Kirigami.Action {
            text: banner.signedOut ? banner.words.signIn : i18n("Configure…")
            icon.name: "configure"
            visible: banner.engine.primaryError === Http.ERR.NO_TOKEN || banner.signedOut
            onTriggered: banner.configure()
        },
        Kirigami.Action {
            text: banner.words.retry
            icon.name: "view-refresh"
            visible: banner.engine.primaryError === Http.ERR.OFFLINE || banner.engine.primaryError === Http.ERR.SERVER || (banner.broken.length > 0 && !banner.signedOut)
            onTriggered: banner.engine.refreshAll(false)
        }
    ]

    // Keeps the countdown honest while the popup stays open.
    Timer {
        interval: 1000
        repeat: true
        running: banner.visible && banner.engine.primaryError === Http.ERR.RATE_LIMIT
        onTriggered: banner.tick++
    }
}
