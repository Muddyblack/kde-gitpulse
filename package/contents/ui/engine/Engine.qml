// Gitpulse — polling engine and state store.
//
// Deliberately free of any Plasma import: the Quickshell frontend instantiates
// this exact file. Hosts set the input properties, read the output properties
// and call the action methods; nothing in here knows what a plasmoid is, and
// nothing in here knows what a forge is either — Forge.js dispatches to
// GitHub, GitLab or Forgejo per account.
//
// Singleton (pragma below + engine/qmldir): a host may place several copies of
// the UI in one process — one Gitpulse panel widget per monitor is exactly
// that — and without this each copy ran its own independent poller against
// the same tokens, tripling API usage for no benefit. One process, one
// engine, however many views are looking at it.
pragma Singleton
import QtQuick

import "../../code/Http.js" as Http
import "../../code/Forge.js" as Forge
import "../../code/GitHub.js" as GitHub
import "../../code/Contract.js" as Contract
import "../../code/Triage.js" as Triage

QtObject {
    id: engine

    // ── inputs ──────────────────────────────────────────────────────────────
    /**
     * The configured accounts, as the JSON string the host persists.
     *
     * A string rather than a list because both hosts store settings in flat
     * key/value files (Plasma's kcfg, Quickshell's JsonAdapter), and a string
     * survives both without either of them learning the account schema.
     */
    property string accountsJson: ""
    /** Whatever `gh auth token` produced; accounts with useCli borrow it. */
    property string cliToken: ""

    property bool active: true // false while the host is hidden/asleep

    property int inboxIntervalSec: 60
    property int searchIntervalSec: 180
    property int actionsIntervalSec: 300
    property int profileIntervalSec: 1800
    property int statusIntervalSec: 180

    property int watchRepoCount: 6
    /** Off by default: one big org otherwise floods Actions with strangers' runs. */
    property bool includeOrgRepos: false
    /**
     * What each group of For you may do: "review:notify,fix:count,…", where
     * "notify" also raises `arrived`, "count" only counts, and "off" leaves
     * the group's items among the updates.
     */
    property string attention: ""
    /** What the user opened, finished and put off — see Triage.js. */
    property string ledgerJson: ""
    /** Comma or newline separated "owner/repo" allowlist. Empty = auto. */
    property string repoAllowlist: ""
    /** Repositories the user has muted; filtered out of every section. */
    property string mutedRepos: ""
    /** Repositories the user keeps on top in Browse, separated by commas. */
    property string pinnedRepos: ""
    /** Whether Browse shows nothing but those. */
    property bool pinnedOnly: false
    property bool participatingOnly: false
    property bool includeRead: false
    /** Organisation to pull Copilot metrics from; empty = personal only. */
    property string copilotOrg: ""

    property bool actionsEnabled: true
    property bool pullsEnabled: true
    property bool issuesEnabled: true
    property bool profileEnabled: true
    property bool copilotEnabled: true
    property bool statusEnabled: true
    property bool showUserAvatars: true

    /**
     * Quiet hours, as 0–23 local hours. While inside the window the badge and
     * the lists keep updating and `arrived` simply does not fire — the widget
     * stays honest without interrupting anyone. Equal values disable it.
     */
    property int quietFromHour: 0
    property int quietToHour: 0

    /** Which account the Profile tab is showing; empty means the first one. */
    property string profileAccountId: ""

    // ── accounts ────────────────────────────────────────────────────────────
    readonly property var accounts: Forge.active(Forge.parse(engine.accountsJson), engine.cliToken)
    readonly property bool configured: engine.accounts.length > 0
    /** Identity per account id, filled in by the bootstrap call. */
    property var identities: ({})

    /** Accounts with their resolved login and id merged back in. */
    readonly property var liveAccounts: engine.accounts.map(function (a) {
        var who = engine.identities[a.id];
        if (!who)
            return a;
        var copy = {};
        for (var k in a)
            copy[k] = a[k];
        copy.login = who.login;
        copy.userId = who.id;
        copy.avatarUrl = who.avatarUrl;
        return copy;
    })

    function accountFor(id) {
        var list = engine.liveAccounts;
        for (var i = 0; i < list.length; i++) {
            if (list[i].id === id)
                return list[i];
        }
        return null;
    }

    // ── outputs ─────────────────────────────────────────────────────────────
    property var sections: ({
            inbox: [],
            actions: [],
            pulls: [],
            issues: []
        })
    /**
     * What the forges last said, before muting or anything done here.
     *
     * `sections` is always derived from this by _render(), so muting a
     * repository, reading a thread or undoing either shows at once instead of
     * whenever the forge next has something new to say.
     */
    property var _raw: ({
            inbox: [],
            actions: [],
            pulls: [],
            issues: []
        })
    /** The For you tab: { count, groups: [{ id, items }], updates, later }. */
    property var forYou: Triage.forYou({})
    property var _ledger: Triage.blank()
    property string _ledgerSaved: ""
    /** Notification id → the updatedAt that was read here. */
    property var _readHere: ({})
    /** The first account's identity — what the tray avatar and header use. */
    readonly property var viewer: engine.liveAccounts.length && engine.identities[engine.liveAccounts[0].id] ? engine.identities[engine.liveAccounts[0].id] : null

    /** Per-account { profile, calendar, languages, clock }. */
    property var profiles: ({})

    readonly property string activeProfileId: {
        var list = engine.liveAccounts;
        if (!list.length)
            return "";
        for (var i = 0; i < list.length; i++) {
            if (list[i].id === engine.profileAccountId)
                return list[i].id;
        }
        return list[0].id;
    }
    readonly property var activeProfileAccount: engine.accountFor(engine.activeProfileId)
    readonly property var _profileBundle: engine.profiles[engine.activeProfileId] || null

    property var statusSummary: null
    property var statusComponents: []
    property var copilotComponents: []
    property var incidents: []
    property var copilot: null // billing usage, when reachable
    property var badge: ({
            needsYou: 0,
            unread: 0,
            tracked: 0,
            failing: 0,
            toReview: 0,
            assigned: 0,
            perTab: {
                inbox: 0,
                actions: 0,
                pulls: 0,
                issues: 0
            }
        })

    // The Profile tab reads these four; which account they describe is
    // `activeProfileId`, and the tab offers a picker when there is more than
    // one.
    readonly property var profile: engine._profileBundle ? engine._profileBundle.profile : null
    readonly property var calendar: engine._profileBundle ? engine._profileBundle.calendar : null
    readonly property var languages: engine._profileBundle ? engine._profileBundle.languages : []
    /** Contract.clock() output: 24 hourly buckets in local time. */
    readonly property var clock: engine._profileBundle ? engine._profileBundle.clock : null
    readonly property var rhythm: Contract.rhythm(engine.clock)

    /** Per-source error codes, so one forbidden endpoint cannot blank the rest. */
    property var errors: ({})
    /** Account id → source → { error, message }, for everything failing now. */
    property var _accountSlots: ({})
    /** Account id → its worst { error, message, slot }. */
    readonly property var accountErrors: {
        var out = {};
        for (var id in engine._accountSlots) {
            var slots = engine._accountSlots[id];
            for (var slot in slots) {
                if (!out[id] || engine._rank(slots[slot].error) > engine._rank(out[id].error))
                    out[id] = {
                        error: slots[slot].error,
                        message: slots[slot].message,
                        slot: slot
                    };
            }
        }
        return out;
    }
    /**
     * Accounts that are not updating at all, so the UI can name them.
     *
     * A missing scope is a per-tab fact and is reported there. The Profile tab
     * can use a token of its own, so a failure there says nothing about whether
     * the account's lists are current.
     */
    readonly property var brokenAccounts: engine.liveAccounts.map(function (a) {
        var slots = engine._accountSlots[a.id] || {};
        var worst = null;
        for (var slot in slots) {
            var e = slots[slot];
            if (slot === "profile" || [Http.ERR.AUTH, Http.ERR.OFFLINE, Http.ERR.RATE_LIMIT, Http.ERR.SERVER].indexOf(e.error) < 0)
                continue;
            if (!worst || engine._rank(e.error) > engine._rank(worst.error))
                worst = {
                    account: a,
                    error: e.error,
                    message: e.message
                };
        }
        return worst;
    }).filter(function (b) {
        return b !== null;
    })

    /**
     * Busy is a counter, not a flag.
     *
     * Five sources finish at five different times, and a plain boolean meant
     * whichever finished first switched the spinner off while the other four
     * were still running — a spinner that flickers on every poll.
     */
    property int _pending: 0
    /** GitHub's own runners are in trouble, so a red run may not be yours. */
    readonly property bool actionsTrouble: engine.statusEnabled && engine.statusComponents.some(c => c.name === "Actions" && c.tone !== "positive")
    readonly property bool busy: engine._pending > 0
    property bool everLoaded: false
    /**
     * When the popup was last closed, for "new since you last looked".
     *
     * Moves on close rather than on open, so the line does not disappear the
     * moment someone opens the popup to see it. Zero until there is one.
     */
    readonly property double lastLookedMs: engine._ledger.looked
    /** When a forge last answered. A failed check leaves it alone. */
    property double lastUpdateMs: 0

    property int rateLimit: -1
    property int rateRemaining: -1
    property double rateResetMs: 0

    /**
     * Fatal-for-everything conditions, in the order the banner should report
     * them. A Copilot 403 is not in here: that is a per-tab fact.
     */
    readonly property string primaryError: {
        if (!engine.configured)
            return Http.ERR.NO_TOKEN;
        var order = ["inbox", "search", "actions", "profile"];
        for (var i = 0; i < order.length; i++) {
            var e = engine.errors[order[i]];
            if (e === Http.ERR.AUTH || e === Http.ERR.RATE_LIMIT || e === Http.ERR.OFFLINE || e === Http.ERR.SERVER)
                return e;
        }
        return "";
    }
    readonly property bool stale: engine.everLoaded && engine.primaryError !== ""
    readonly property string viewerLogin: engine.viewer ? engine.viewer.login : ""
    readonly property string avatarUrl: engine.viewer ? engine.viewer.avatarUrl : ""
    // All avatar consumers use this versioned source instead of the raw URL.
    // Qt's image cache then serves the same user picture to every tab, while a
    // new cache key every six hours lets changed avatars appear without
    // keeping an old picture indefinitely.
    property int avatarCacheTtlMs: 6 * 60 * 60 * 1000
    property int _avatarCacheVersion: Math.floor(Date.now() / avatarCacheTtlMs)
    readonly property string avatarSource: engine.avatarSourceFor(engine.avatarUrl)

    /** True while the local clock is inside the configured quiet window. */
    readonly property bool quiet: {
        if (engine.quietFromHour === engine.quietToHour)
            return false;
        var h = engine._nowHour;
        return engine.quietFromHour < engine.quietToHour ? h >= engine.quietFromHour && h < engine.quietToHour : h >= engine.quietFromHour || h < engine.quietToHour;
    }
    property int _nowHour: new Date().getHours()

    /** Emitted with the items that newly became "needs you" since the last poll. */
    signal arrived(var items)
    signal actionFailed(string what, string message)
    /** The last action a forge refused, until it is dismissed: { what, error, message, item }. */
    property var failure: null
    /** The engine cannot persist anything; the host owns settings. */
    signal muteRequested(string repo)
    signal unmuteRequested(string repo)
    signal ledgerChanged(string json)
    signal pinsWanted(string repos, bool only)

    /** Hide a repository. Applies at once; undo takes it back. */
    function muteRepo(repo) {
        if (!repo)
            return;
        engine._offerUndo({
            kind: "mute",
            title: repo,
            count: 1
        }, () => {}, () => engine.unmuteRequested(repo));
        engine.muteRequested(repo);
    }

    readonly property var _pins: engine.pinnedRepos.split(",").map(r => r.trim()).filter(r => r !== "")

    function pinned(repo) {
        var name = String(repo).toLowerCase();
        return engine._pins.some(r => r.toLowerCase() === name);
    }

    /** Pin a repository, or take the pin out again. */
    function togglePin(repo) {
        if (!repo)
            return;
        var name = String(repo).toLowerCase();
        var next = engine._pins.filter(r => r.toLowerCase() !== name);
        if (next.length === engine._pins.length)
            next.push(repo);
        // Without the last pin there is nothing to narrow the list to, and the
        // next one should not hide everything else by surprise.
        engine.pinsWanted(next.join(", "), engine.pinnedOnly && next.length > 0);
    }

    function showPinnedOnly(only) {
        engine.pinsWanted(engine.pinnedRepos, only);
    }

    /**
     * Return one shared, expiring source URL for any avatar.
     *
     * The version is deliberately identical for every use during its TTL: a
     * header, profile and activity entry for the same account therefore hit
     * Qt's one in-memory image entry, not the network independently.
     */
    function avatarSourceFor(url, force) {
        if (!url || (!engine.showUserAvatars && !force))
            return "";
        return url + (url.indexOf("?") === -1 ? "?" : "&") + "gitpulse-avatar=" + engine._avatarCacheVersion;
    }

    property Timer _avatarCacheTimer: Timer {
        interval: engine.avatarCacheTtlMs
        repeat: true
        running: true
        onTriggered: engine._avatarCacheVersion = Math.floor(Date.now() / engine.avatarCacheTtlMs)
    }

    /** Re-evaluates `quiet` without a binding on Date.now(), which never changes. */
    property Timer _clockTimer: Timer {
        interval: 60000
        repeat: true
        running: engine.quietFromHour !== engine.quietToHour
        onTriggered: engine._nowHour = new Date().getHours()
    }

    // Keys already reported, so a re-poll does not re-notify.
    property var _announced: ({})
    property var _inflight: []
    /** Bumped by cancel(), so an aborted request cannot report as a failure. */
    property int _epoch: 0
    /**
     * "account|source" pairs that have answered at least once.
     *
     * Everything present in a source's first answer is backlog, not news, so
     * nothing from it is announced. Kept per account because a forge that was
     * unreachable at login still has a backlog when it comes back.
     */
    property var _seeded: ({})
    /** Sources that have put something on screen, or tried and failed. */
    property var _answered: ({})
    /** True once every enabled source has answered, so "nothing here" is a fact. */
    readonly property bool settled: ["inbox"].concat(engine.pullsEnabled || engine.issuesEnabled ? ["search"] : [], engine.actionsEnabled ? ["actions"] : []).every(function (s) {
        return engine._answered[s] === true;
    })
    property int _bootstrapped: 0

    // ── lifecycle ───────────────────────────────────────────────────────────

    // Non-Plasma hosts manage visibility themselves. Plasma shares one engine
    // across all placements, including the initial credential bootstrap.
    property var panels: null
    // Only the first live panel handles notifications, mute writes and CLI auth.
    readonly property var notificationOwner: panels && panels.length ? panels[0] : null
    readonly property bool popupOpen: panels === null || panels.some(panel => panel && panel.expanded)
    property double lastDetails: 0
    property double lastStatus: 0

    function attachPanel(panel) {
        const first = !panels || !panels.length;
        panels = (panels || []).concat([panel]);
        if (first)
            _restartTimer.restart();
    }

    function detachPanel(panel) {
        panels = (panels || []).filter(item => item !== panel);
        if (!panels.length) {
            _restartTimer.stop();
            settle();
            cancel();
        }
    }

    onPopupOpenChanged: {
        if (!popupOpen && panels)
            looked();
        if (!popupOpen || !panels || _restartTimer.running)
            return;
        const now = Date.now();
        if (statusEnabled && now - lastStatus >= _statusTimer.interval)
            refreshStatus();
        if (_bootstrapped && now - lastDetails >= _slowTimer.interval)
            refreshDetails();
    }

    /** The host calls this when its popup closes. */
    function looked() {
        const next = Triage.copy(_ledger);
        next.looked = Date.now();
        _saveLedger(next);
    }

    function refreshDetails() {
        lastDetails = Date.now();
        if (profileEnabled)
            refreshProfile();
        if (copilotEnabled)
            refreshCopilot();
    }

    function start() {
        _restartTimer.stop();
        if (panels && !panels.length)
            return;
        lastDetails = 0;
        lastStatus = 0;
        engine.cancel();
        engine._bootstrapped = 0;
        engine._seeded = {};
        engine._answered = {};
        Http.clearCache();
        engine.errors = {};
        engine._accountSlots = {};

        var list = engine.accounts;
        if (!list.length) {
            engine._raw = {
                inbox: [],
                actions: [],
                pulls: [],
                issues: []
            };
            engine._render();
            engine.identities = {};
            engine.profiles = {};
            engine.everLoaded = false;
            // The status tab needs no credentials, and is the one thing worth
            // showing to a user who has not set an account up yet.
            engine.refreshStatus();
            return;
        }

        var known = {};
        list.forEach(function (a) {
            if (engine.identities[a.id])
                known[a.id] = engine.identities[a.id];
        });
        engine.identities = known;
        engine._identify(list);
    }

    /**
     * Ask each forge who these accounts are, then poll.
     *
     * Identity comes first: the login is what decides "yours" on a pipeline
     * and what the search filters key on. An account whose forge cannot be
     * reached is reported straight away and asked again on the next tick.
     */
    function _identify(list) {
        var epoch = engine._epoch;
        var left = list.length;
        var results = new Array(list.length);
        engine._pending += 1;
        list.forEach(function (acct, i) {
            engine._track(Forge.viewer(acct, function (res) {
                if (epoch !== engine._epoch)
                    return;
                results[i] = res;
                if (res.ok && res.data) {
                    var next = {};
                    for (var k in engine.identities)
                        next[k] = engine.identities[k];
                    next[acct.id] = res.data;
                    engine.identities = next;
                }
                engine._absorbAccount(acct, "identity", res);
                if (--left > 0)
                    return;
                engine._pending -= 1;
                engine._bootstrapped = Object.keys(engine.identities).length;
                if (!engine._bootstrapped)
                    engine._absorbSlot("inbox", list, results);
                else if (results.some(r => r.ok && r.data))
                    engine.refreshAll(true);
                else
                    engine.refreshInbox();
            }));
        });
    }

    /** One inbox tick, picking up any account that has not answered yet. */
    function _tick() {
        var strangers = engine.accounts.filter(function (a) {
            return !engine.identities[a.id];
        });
        if (strangers.length)
            engine._identify(strangers);
        else
            engine.refreshInbox();
    }

    function refreshAll(includeSlow) {
        if (!engine.configured) {
            engine.refreshStatus();
            return;
        }
        if (!engine._bootstrapped) {
            engine.start();
            return;
        }
        engine.refreshInbox();
        if (engine.pullsEnabled || engine.issuesEnabled)
            engine.refreshSearch();
        if (engine.actionsEnabled)
            engine.refreshActions();
        if (engine.statusEnabled)
            engine.refreshStatus();
        if (includeSlow && engine.popupOpen)
            engine.refreshDetails();
    }

    /** Abort every in-flight request — an account changed, or the host is closing. */
    function cancel() {
        engine._epoch += 1;
        engine._inflight.forEach(function (x) {
            try {
                if (x)
                    x.abort();
            } catch (e) {}
        });
        engine._inflight = [];
        engine._pending = 0;
    }

    // ── sources ─────────────────────────────────────────────────────────────
    //
    // Every source is the same shape: fan out over the accounts that support
    // it, merge what came back, and record the worst error. `_fanOut` is that
    // shape, written once.

    /** What tests/Fixtures.js filled the lists with, to switch back to. */
    property var _fixture: null

    /** Stands in for the network in tests/engine-behaviour.qml; null otherwise. */
    property var _fanOutCall: null

    /**
     * Run `call(account, done)` for every account supporting `source` and
     * hand the merged results to `finish(perAccount)`.
     */
    function _fanOut(slot, source, call, finish) {
        var list = engine.liveAccounts.filter(function (a) {
            return Forge.capabilities(a)[source];
        });
        if (!list.length) {
            finish([], []);
            return;
        }
        var epoch = engine._epoch;
        engine._pending += 1;
        var results = new Array(list.length);
        var left = list.length;
        list.forEach(function (acct, i) {
            engine._track((engine._fanOutCall ? (a, done) => engine._fanOutCall(done) : call)(acct, function (res) {
                if (epoch !== engine._epoch)
                    return;
                results[i] = res;
                engine._absorbAccount(acct, slot, res);
                if (--left > 0)
                    return;
                engine._pending -= 1;
                engine._absorbSlot(slot, list, results);
                if (results.some(engine._usable))
                    engine._touch();
                finish(results, list);
            }));
        });
    }

    function refreshInbox() {
        engine._fanOut("inbox", "inbox", function (acct, done) {
            return Forge.inbox(acct, {
                participating: engine.participatingOnly,
                includeRead: engine.includeRead,
                perPage: 50
            }, done);
        }, function (results, list) {
            // Nobody answered: what is on screen is still the best there is,
            // and an empty list would claim an inbox that was never seen.
            if (!results.some(engine._usable))
                return;
            var items = engine._carry(engine._raw.inbox, list, results);
            var changed = false;
            results.forEach(function (res) {
                if (!engine._usable(res))
                    return;
                if (!res.notModified)
                    changed = true;
                items = items.concat(res.data);
            });
            if (!changed && engine._answered.inbox)
                return;
            engine._commit("inbox", {
                inbox: items
            }, list, results);
            engine._checkReplies();
        });
    }

    /** True when `res` carries an answer, even an incomplete one. */
    function _usable(res) {
        if (!res || !res.ok || !res.data)
            return false;
        // Several requests stand behind one pipeline answer. When none of them
        // got through the list is empty because of the error, not despite it.
        return !res.error || (res.data.length === undefined ? res.data.pulls.length + res.data.issues.length : res.data.length) > 0;
    }

    /**
     * The part of `previous` this round of answers does not speak for.
     *
     * An account that failed keeps the rows it had — the banner says they may
     * be old — and one that answered in part keeps the repositories missing
     * from the answer.
     */
    function _carry(previous, list, results, answer) {
        var states = {};
        list.forEach(function (acct, i) {
            var res = results[i];
            if (!engine._usable(res)) {
                states[acct.id] = "all";
                return;
            }
            if (!res.error)
                return;
            var repos = {};
            (answer ? answer(res.data) : res.data).forEach(function (it) {
                repos[it.repo] = true;
            });
            states[acct.id] = repos;
        });
        return (previous || []).filter(function (it) {
            var state = states[it.account];
            return state === "all" || (state !== undefined && !state[it.repo]);
        });
    }

    /**
     * A pull request nobody could tell the standing of keeps the last one, so
     * a hiccup does not take the row away and announce it again a minute later.
     */
    function _keepStanding(it, before) {
        if (it.verdict !== null)
            return it;
        it.verdict = before ? before.verdict : "";
        it.checksPassed = !!before && before.checksPassed;
        it.reviewer = before ? before.reviewer : "";
        return it;
    }

    function refreshSearch() {
        if (!engine.pullsEnabled && !engine.issuesEnabled)
            return;
        var asked = Date.now();
        engine._fanOut("search", "pulls", function (acct, done) {
            return Forge.work(acct, {
                pulls: engine.pullsEnabled,
                issues: engine.issuesEnabled
            }, done);
        }, function (results, list) {
            if (!results.some(engine._usable))
                return;
            var pulls = engine._carry(engine._raw.pulls, list, results, data => data.pulls || []);
            var issues = engine._carry(engine._raw.issues, list, results, data => data.issues || []);
            var known = {};
            engine._raw.pulls.forEach(it => known[it.id] = it);
            results.forEach(function (res) {
                if (!engine._usable(res))
                    return;
                pulls = pulls.concat((res.data.pulls || []).map(it => engine._keepStanding(it, known[it.id])));
                issues = issues.concat(res.data.issues || []);
            });

            engine._finishFromSearch(list.filter((a, i) => engine._usable(results[i]) && !results[i].error), pulls, issues, asked);
            engine._commit("search", {
                pulls: engine.pullsEnabled ? pulls : [],
                issues: engine.issuesEnabled ? issues : []
            }, list, results);
        });
    }

    function refreshActions() {
        var manual = engine._allowlist();
        engine._fanOut("actions", "pipelines", function (acct, done) {
            return Forge.pipelines(acct, {
                repos: manual,
                count: engine.watchRepoCount,
                includeOrgs: engine.includeOrgRepos
            }, done);
        }, function (results, list) {
            if (!results.some(engine._usable))
                return;
            var runs = engine._carry(engine._raw.actions, list, results);
            results.forEach(function (res) {
                if (engine._usable(res))
                    runs = runs.concat(res.data);
            });
            engine._commit("actions", {
                actions: Contract.trimRuns(runs, 3)
            }, list, results);
        });
    }

    /**
     * Profile, contribution calendar, languages and the hour dial.
     *
     * Runs for every account that can serve them, not only the visible one:
     * switching the Profile tab's account picker should be instant, not a
     * fresh round trip.
     */
    function refreshProfile() {
        engine._fanOut("profile", "profile", function (acct, done) {
            return Forge.profile(acct, done);
        }, function (results, list) {
            results.forEach(function (res, i) {
                if (!res.ok || !res.data)
                    return;
                var acct = list[i];
                engine._mergeProfile(acct.id, {
                    profile: res.data.profile,
                    calendar: res.data.calendar,
                    languages: res.data.languages
                });

                var hint = {
                    repos: res.data.repos || [],
                    viewerId: res.data.viewerId
                };
                engine._track(Forge.activity(acct, hint, function (act) {
                    if (act.ok && act.data)
                        engine._mergeProfile(acct.id, {
                            clock: act.data.clock,
                            // Only GitHub answers the calendar in the profile
                            // call; the others answer it here.
                            calendar: act.data.calendar || undefined
                        });
                }));

                if (!(res.data.languages || []).length)
                    engine._track(Forge.languages(acct, hint, function (langs) {
                        if (langs.ok && langs.data && langs.data.length)
                            engine._mergeProfile(acct.id, {
                                languages: langs.data
                            });
                    }));
            });
        });
    }

    /** Patch one account's profile bundle without discarding the other keys. */
    function _mergeProfile(id, patch) {
        var next = {};
        for (var k in engine.profiles)
            next[k] = engine.profiles[k];
        var bundle = {};
        var prev = engine.profiles[id] || {};
        for (var p in prev)
            bundle[p] = prev[p];
        for (var q in patch) {
            if (patch[q] !== undefined)
                bundle[q] = patch[q];
        }
        next[id] = bundle;
        engine.profiles = next;
    }

    function refreshStatus() {
        if (!engine.statusEnabled || !engine.popupOpen)
            return;
        engine.lastStatus = Date.now();
        engine._track(GitHub.serviceSummary(function (res) {
            engine._setError("status", res.ok ? "" : res.error, res.message || "");
            if (!res.ok || !res.data)
                return;
            engine.statusSummary = res.data;
            engine.statusComponents = Contract.components(res.data, true);
            engine.copilotComponents = Contract.copilotComponents(res.data);
        }));
        engine._track(GitHub.serviceIncidents(function (res) {
            if (res.ok && res.data)
                engine.incidents = res.data.incidents || [];
        }));
    }

    /** Copilot is a GitHub concept; other forges simply do not offer the tab. */
    readonly property var _copilotAccount: {
        var list = engine.liveAccounts;
        for (var i = 0; i < list.length; i++) {
            if (Forge.capabilities(list[i]).copilot && list[i].login)
                return list[i];
        }
        return null;
    }

    function refreshCopilot() {
        var acct = engine._copilotAccount;
        if (!acct)
            return;
        var now = new Date();
        engine._track(GitHub.billingUsage(acct, now.getFullYear(), now.getMonth() + 1, function (res) {
            engine._setError("copilot", res.ok ? "" : res.error, res.message || "");
            if (!res.ok) {
                engine.copilot = null;
                return;
            }
            engine.copilot = engine._summariseUsage(res.data);
        }));
        if (engine.copilotOrg) {
            engine._track(GitHub.copilotOrgMetrics(acct, engine.copilotOrg, function (res) {
                if (!res.ok || !res.data || !res.data.length)
                    return;
                var latest = res.data[res.data.length - 1];
                var c = engine.copilot || {};
                c.org = engine.copilotOrg;
                c.orgActive = latest.total_active_users || 0;
                c.orgEngaged = latest.total_engaged_users || 0;
                c.orgDate = latest.date || "";
                engine.copilot = c;
            }));
        }
    }

    /**
     * The billing usage report is a flat list of line items. Only the Copilot
     * ones are interesting here, and they are identified by product, not by a
     * stable id, so match loosely and total what we find.
     */
    function _summariseUsage(payload) {
        var items = (payload && payload.usageItems) || [];
        var copilotItems = items.filter(function (u) {
            return String(u.product || "").toLowerCase().indexOf("copilot") >= 0;
        });
        if (!copilotItems.length)
            return null;
        var quantity = 0;
        var gross = 0;
        var net = 0;
        var discount = 0;
        var perSku = {};
        copilotItems.forEach(function (u) {
            quantity += u.quantity || 0;
            gross += u.grossAmount || 0;
            net += u.netAmount || 0;
            discount += u.discountAmount || 0;
            var sku = u.sku || u.product || "usage";
            perSku[sku] = (perSku[sku] || 0) + (u.quantity || 0);
        });
        return {
            quantity: quantity,
            grossAmount: gross,
            netAmount: net,
            discountAmount: discount,
            included: discount,
            perSku: perSku,
            skus: Object.keys(perSku).map(function (k) {
                return {
                    name: k,
                    quantity: perSku[k]
                };
            }).sort(function (a, b) {
                return b.quantity - a.quantity;
            })
        };
    }

    // ── mutations ───────────────────────────────────────────────────────────

    function markRead(item) {
        if (!item || item.kind !== Contract.KIND.NOTIFICATION || !item.unread)
            return;
        var acct = engine.accountFor(item.account);
        if (!acct)
            return;
        engine._setRead([item], true);
        engine._render(true);
        Forge.markRead(acct, item, function (res) {
            if (res.ok)
                return;
            engine._setRead([item], false); // put it back, honestly
            engine._render(true);
            engine._fail("mark-read", res, item);
        });
    }

    /** Remember, or forget, that these notifications were read here. */
    function _setRead(items, read) {
        var next = {};
        for (var k in engine._readHere)
            next[k] = engine._readHere[k];
        items.forEach(function (it) {
            if (read)
                next[it.id] = Triage.when(it.updatedAt);
            else
                delete next[it.id];
        });
        engine._readHere = next;
    }

    // ── undo ────────────────────────────────────────────────────────────────
    //
    // No forge has a "mark unread" endpoint, so undo cannot be a compensating
    // call. The only honest undo is one where the request has not been sent
    // yet. The window lives here rather than in a popup, so every way of
    // starting an action gets it and closing the popup does not lose it.

    /** Seconds an action waits before it is sent. Zero sends immediately. */
    property int undoWindowSec: 6
    /** The action still inside its window — { kind, title, count } — or null. */
    property var pendingAction: null
    property int undoLeft: 0
    property var _pendingCommit: null
    property var _pendingRevert: null

    readonly property Timer _undoTimer: Timer {
        interval: 1000
        repeat: true
        onTriggered: {
            engine.undoLeft -= 1;
            if (engine.undoLeft <= 0)
                engine.settle();
        }
    }

    /** Hold `commit` back for the undo window; `revert` runs if it is undone. */
    function _offerUndo(info, commit, revert) {
        engine.settle(); // the one before it is final now
        engine.failure = null;
        if (engine.undoWindowSec <= 0) {
            commit();
            return;
        }
        engine._pendingCommit = commit;
        engine._pendingRevert = revert;
        engine.pendingAction = info;
        engine.undoLeft = engine.undoWindowSec;
        engine._undoTimer.restart();
    }

    /** Send the waiting action now. */
    function settle() {
        var commit = engine._pendingCommit;
        engine._clearPending();
        if (commit)
            commit();
    }

    function undo() {
        var revert = engine._pendingRevert;
        engine._clearPending();
        if (revert)
            revert();
    }

    function _clearPending() {
        engine._undoTimer.stop();
        engine.pendingAction = null;
        engine._pendingCommit = null;
        engine._pendingRevert = null;
    }

    function _fail(what, res, item) {
        engine.failure = {
            what: what,
            error: res.error,
            message: res.message || "",
            item: item || null
        };
        engine.actionFailed(what, res.message || res.error);
    }

    /** Mark everything read, after the undo window. */
    function requestMarkAllRead() {
        if (!engine.badge.unread)
            return;
        // Read up to the moment of asking: whatever arrives while the window
        // is still open has not been seen by anyone.
        var stamp = new Date().toISOString();
        var items = engine._raw.inbox.filter(it => it.unread && !(engine._readHere[it.id] >= Triage.when(it.updatedAt)));
        engine._setRead(items, true);
        engine._render(true);
        var putBack = function () {
            engine._setRead(items, false);
            engine._render(true);
        };
        engine._offerUndo({
            kind: "read-all",
            title: "",
            count: items.length
        }, function () {
            engine.markAllRead(function (ok) {
                if (!ok)
                    putBack();
            }, stamp);
        }, putBack);
    }

    /** Marks everything read, on every account, immediately. */
    function markAllRead(cb, since) {
        var stamp = since || new Date().toISOString();
        var list = engine.liveAccounts.filter(function (a) {
            return Forge.capabilities(a).markAllRead;
        });
        if (!list.length) {
            if (cb)
                cb(false);
            return;
        }
        var left = list.length;
        var allOk = true;
        list.forEach(function (acct) {
            Forge.markAllRead(acct, stamp, function (res) {
                if (!res.ok) {
                    allOk = false;
                    engine._fail("mark-all-read", res, null);
                }
                if (--left > 0)
                    return;
                if (allOk)
                    engine.refreshInbox();
                if (cb)
                    cb(allOk);
            });
        });
    }

    /** Stop hearing about a thread, after the undo window. */
    function unsubscribe(item) {
        var acct = item ? engine.accountFor(item.account) : null;
        if (!acct || !item.threadId || !Forge.capabilities(acct).unsubscribe)
            return;
        engine._finish("unsubscribe", [item], function () {
            Forge.unsubscribe(acct, item, function (res) {
                if (res.ok)
                    engine._tellRead(engine._threadsOf(item));
                else
                    engine._takeBack(item, "unsubscribe", res);
            });
        });
    }

    /**
     * Run a pipeline again, after the undo window.
     *
     * It leaves the list straight away. The new attempt carries a later
     * timestamp, so if it fails as well the row comes back by itself.
     */
    function rerun(item) {
        var acct = item ? engine.accountFor(item.account) : null;
        if (!acct || item.kind !== Contract.KIND.RUN || !Forge.capabilities(acct).rerun)
            return;
        var queue = Contract.whole(item);
        var step = function () {
            var run = queue.shift();
            if (!run) {
                engine.refreshActions();
                return;
            }
            Forge.rerun(acct, run, function (res) {
                if (!res.ok)
                    engine._takeBack(run, "rerun", res);
                step();
            });
        };
        engine._finish("rerun", Contract.whole(item), step);
    }

    // ── for you ─────────────────────────────────────────────────────────────

    /**
     * The user opened `item` in the browser.
     *
     * Opening is not finishing: something that needs them stays listed, marked
     * as opened. Everything else has served its purpose once it was read.
     */
    function opened(item) {
        if (!item)
            return;
        if (!item.counts && !item.waiting) {
            engine.markRead(item);
            return;
        }
        var acct = engine.accountFor(item.account);
        var next = Triage.copy(engine._ledger);
        var key = Contract.itemKey(item);
        var before = next.opened[key];
        next.opened[key] = {
            at: before ? before.at : Date.now(),
            item: item.kind === Contract.KIND.NOTIFICATION && acct && Forge.capabilities(acct).readsOnOpen ? Triage.slim(item) : null
        };
        engine._saveLedger(next);
        engine._render(true);
    }

    /** Get rid of a row: finished if it needed the user, read if it did not. */
    function dismiss(item) {
        if (item && (item.counts || item.waiting))
            engine.done(item);
        else
            engine.markRead(item);
    }

    /** Finished with `item`, whether or not anything happened on the forge. */
    function done(item) {
        if (!item)
            return;
        var threads = engine._threadsOf(item);
        engine._finish("done", Contract.whole(item), () => engine._tellRead(threads));
    }

    /** Out of sight until tomorrow morning. */
    function later(item) {
        if (!item)
            return;
        var before = engine._ledger;
        var next = Triage.copy(before);
        Contract.whole(item).forEach(it => next.later[Contract.itemKey(it)] = Triage.tomorrow(Date.now()));
        engine._offerUndo({
            kind: "later",
            title: item.title,
            count: 1
        }, () => {}, () => engine._useLedger(before));
        engine._useLedger(next);
    }

    /** When `item` comes back, as epoch ms. */
    function laterUntil(item) {
        return engine._ledger.later[Contract.itemKey(item)] || 0;
    }

    function bringBack(item) {
        var next = Triage.copy(engine._ledger);
        Contract.whole(item).forEach(it => delete next.later[Contract.itemKey(it)]);
        engine._useLedger(next);
    }

    /** Mark the updates read. Never touches anything that needs the user. */
    function clearUpdates() {
        var items = engine.forYou.updates;
        if (!items.length)
            return;
        engine._offerUndo({
            kind: "clear",
            title: "",
            count: items.length
        }, () => engine._tellRead(items), function () {
            engine._setRead(items, false);
            engine._render(true);
        });
        engine._setRead(items, true);
        engine._render(true);
    }

    /** Finished with everything the bots sent, until they send more. */
    function clearBots() {
        var items = engine.forYou.bots;
        if (!items.length)
            return;
        var threads = items.reduce((all, it) => all.concat(engine._threadsOf(it)), []);
        engine._finish("clear-bots", items, () => engine._tellRead(threads));
    }

    /** Hide `items` as done now and run `commit` once it can no longer be undone. */
    function _finish(kind, items, commit) {
        var before = engine._ledger;
        var next = Triage.copy(before);
        items.forEach(function (item) {
            var key = Contract.itemKey(item);
            next.done[key] = {
                at: Date.now(),
                upTo: Triage.latest(key, engine.sections) || Triage.when(item.updatedAt),
                verdict: item.verdict || ""
            };
            delete next.later[key];
            delete next.opened[key];
        });
        engine._offerUndo({
            kind: kind,
            title: items[0].title,
            count: items.length
        }, commit, () => engine._useLedger(before));
        engine._useLedger(next);
    }

    /** The forge refused, so `item` is not finished after all. */
    function _takeBack(item, what, res) {
        var next = Triage.copy(engine._ledger);
        delete next.done[Contract.itemKey(item)];
        engine._useLedger(next);
        engine._fail(what, res, item);
    }

    /** Every unread thread about the same subject as `item`. */
    function _threadsOf(item) {
        var key = Contract.itemKey(item);
        return engine.sections.inbox.filter(it => it.unread && Contract.itemKey(it) === key);
    }

    /**
     * Mark threads read on their forge, one after the other: forges throttle a
     * burst of writes long before they object to the same number in a row.
     *
     * A refusal leaves them finished here. The user said so, and the ledger
     * remembers it; what they need to know is that the forge does not.
     */
    function _tellRead(items) {
        var queue = items.slice();
        var refused = null;
        engine._setRead(items, true);
        engine._render(true);
        var step = function () {
            var item = queue.shift();
            if (!item) {
                if (refused)
                    engine._fail("tell-read", refused.res, refused.item);
                return;
            }
            var acct = engine.accountFor(item.account);
            if (!acct) {
                step();
                return;
            }
            Forge.markRead(acct, item, function (res) {
                if (!res.ok && !refused)
                    refused = {
                        res: res,
                        item: item
                    };
                step();
            });
        };
        step();
    }

    /** Ask whether threads the user opened have their answer by now. */
    function _checkReplies() {
        var keys = Object.keys(engine._ledger.opened).filter(function (k) {
            var it = engine._ledger.opened[k].item;
            return it && Triage.groupOf(it) === "reply";
        });
        keys.slice(0, 10).forEach(function (key) {
            var item = engine._ledger.opened[key].item;
            var acct = engine.accountFor(item.account);
            if (!acct || !acct.login)
                return;
            engine._track(Forge.replied(acct, item, item.updatedAt, function (res) {
                if (res.ok && res.data)
                    engine._settleOpened([key]);
            }));
        });
    }

    /**
     * Drop opened reviews and assignments the forge no longer lists.
     *
     * Only for accounts that answered in full, and only for what was opened
     * before the question was asked: a search is slower than a click.
     */
    function _finishFromSearch(accts, pulls, issues, asked) {
        var open = {};
        pulls.forEach(function (it) {
            if (it.reviewRequested)
                open[Contract.itemKey(it)] = true;
        });
        issues.forEach(function (it) {
            if (it.assigned)
                open[Contract.itemKey(it)] = true;
        });
        engine._settleOpened(Object.keys(engine._ledger.opened).filter(function (key) {
            var entry = engine._ledger.opened[key];
            if (!entry.item || entry.at >= asked || open[key] || !accts.some(a => a.id === entry.item.account))
                return false;
            return (entry.item.reason === "review_requested" && engine.pullsEnabled) || (entry.item.reason === "assign" && engine.issuesEnabled);
        }));
    }

    function _settleOpened(keys) {
        if (!keys.length)
            return;
        var next = Triage.copy(engine._ledger);
        keys.forEach(function (key) {
            if (!next.opened[key])
                return;
            // Only as far as what was opened: a second question on the same
            // thread still wants an answer.
            next.done[key] = {
                at: Date.now(),
                upTo: Triage.when(next.opened[key].item.updatedAt)
            };
            delete next.opened[key];
        });
        engine._useLedger(next);
    }

    /** Bring back what was put off until before `now`, as news. */
    function _wake(now) {
        var due = Object.keys(engine._ledger.later).filter(k => engine._ledger.later[k] <= now);
        if (!due.length)
            return;
        var next = Triage.copy(engine._ledger);
        due.forEach(k => delete next.later[k]);
        engine._saveLedger(next);
        engine._render();
    }

    function _useLedger(next) {
        engine._saveLedger(next);
        engine._render(true);
    }

    function _saveLedger(next) {
        engine._ledger = next;
        engine._ledgerSaved = Triage.stringify(next, Date.now());
        engine.ledgerChanged(engine._ledgerSaved);
    }

    // ── plumbing ────────────────────────────────────────────────────────────

    function _track(handle) {
        if (!handle)
            return;
        // Drop the handles that already finished before adding another, so a
        // long session holds only what is genuinely in flight.
        engine._inflight = engine._inflight.filter(function (x) {
            return x && x.readyState !== undefined && x.readyState !== 4;
        });
        engine._inflight.push(handle);
    }

    /** Take in what `slot` just answered, and show it. */
    function _commit(slot, lists, list, results) {
        var next = {};
        for (var k in engine._raw)
            next[k] = lists[k] || engine._raw[k];
        engine._raw = next;
        engine.everLoaded = true;
        engine._render();
        engine._markSeeded(slot, list, results);
    }

    /**
     * Derive everything on screen from what the forges said.
     *
     * `silent` is for changes made here: an item the user just brought back
     * is not news to them.
     */
    function _render(silent) {
        var next = {};
        for (var slot in engine._raw)
            next[slot] = engine._filterRepos(engine._raw[slot]).map(engine._present);
        Contract.supersede(next.actions);
        Triage.apply(next, engine._ledger, Triage.parseAttention(engine.attention), Date.now());
        // Muting has to win over the copies the ledger puts back.
        next.inbox = engine._filterRepos(next.inbox).filter(it => engine.accountFor(it.account) !== null);
        engine.badge = Contract.badge(next); // also runs cross-tab dedupe
        engine.sections = next;
        engine._showForYou(Triage.forYou(next));
        engine._announce(next, silent);
    }

    /**
     * Only replaced when something in it differs, because replacing it rebuilds
     * the rows and drops the scroll position under someone who is reading.
     */
    function _showForYou(next) {
        var look = JSON.stringify([next, engine._ledger.later], (key, value) => key === "raw" ? undefined : value);
        if (look === engine._forYouLook)
            return;
        engine._forYouLook = look;
        engine.forYou = next;
    }

    property string _forYouLook: ""

    /** A copy of one raw item with what happened here applied to it. */
    function _present(raw) {
        var it = {};
        for (var k in raw)
            it[k] = raw[k];
        if (it.unread && engine._readHere[it.id] >= Triage.when(it.updatedAt)) {
            it.unread = false;
            it.tone = "muted";
        }
        return it;
    }

    function _touch() {
        engine.lastUpdateMs = Date.now();
    }

    function _markSeeded(slot, list, results) {
        var next = {};
        for (var k in engine._seeded)
            next[k] = true;
        list.forEach(function (acct, i) {
            if (engine._usable(results[i]))
                next[acct.id + "|" + slot] = true;
        });
        engine._seeded = next;
    }

    /** True once `slot` has answered, even if the answer was an error. */
    function answered(slot) {
        return engine._answered[slot] === true;
    }

    function _markAnswered(slot) {
        if (engine._answered[slot])
            return;
        var next = {};
        for (var k in engine._answered)
            next[k] = true;
        next[slot] = true;
        engine._answered = next;
    }

    /**
     * Fire `arrived` for needs-you items this session has not reported yet.
     *
     * The announced set is rebuilt from the live items on every publish rather
     * than appended to, which both bounds it — it used to grow for the life of
     * the session — and lets an item that genuinely comes back announce again.
     */
    function _announce(next, silent) {
        var fresh = [];
        var live = {};
        var source = {
            inbox: "inbox",
            actions: "actions",
            pulls: "search"
        };
        ["inbox", "actions", "pulls"].forEach(function (slot) {
            (next[slot] || []).forEach(function (item) {
                if (!item.counts)
                    return;
                // By subject, not by id: a review request is one piece of news
                // whether the notification or the pull request carries it.
                var key = Contract.newsKey(item);
                live[key] = true;
                if (!engine._announced[key] && item.attention === "notify" && engine._seeded[item.account + "|" + source[slot]])
                    fresh.push(item);
            });
        });
        engine._announced = live;
        if (fresh.length && !silent && !engine.quiet)
            engine.arrived(fresh);
    }

    /** Rate headers and the per-account error note. */
    function _absorbAccount(acct, slot, res) {
        if (res.rate && res.rate.limit > 0) {
            engine.rateLimit = res.rate.limit;
            engine.rateRemaining = res.rate.remaining;
            engine.rateResetMs = res.rate.reset > 0 ? res.rate.reset * 1000 : 0;
        }
        var next = {};
        for (var id in engine._accountSlots)
            next[id] = engine._accountSlots[id];
        var slots = {};
        for (var s in next[acct.id] || {}) {
            if (s !== slot)
                slots[s] = next[acct.id][s];
        }
        if (res.error)
            slots[slot] = {
                error: res.error,
                message: res.message || ""
            };
        next[acct.id] = slots;
        engine._accountSlots = next;
    }

    /** How much an error matters when several compete for one line of text. */
    function _rank(error) {
        return ({
                auth: 4,
                rate_limit: 3,
                offline: 3,
                server: 2,
                forbidden: 1,
                not_found: 1,
                parse: 1
            })[error] || 0;
    }

    /**
     * One error per source, across every account.
     *
     * A slot only reports failure when nothing came back at all: with two
     * accounts configured, one expired token must not blank a tab the other
     * account is still filling — it shows up as an account error instead, and
     * the banner names it.
     */
    function _absorbSlot(slot, accts, results) {
        var worst = "";
        var message = "";
        var anyOk = false;
        results.forEach(function (res) {
            if (!res) {
                return;
            }
            if (res.ok && !res.error) {
                anyOk = true;
                return;
            }
            if (engine._rank(res.error) > engine._rank(worst)) {
                worst = res.error;
                message = res.message || "";
            }
        });
        engine._setError(slot, anyOk ? "" : worst, anyOk ? "" : message);
        engine._markAnswered(slot);
    }

    function _setError(slot, code, message) {
        var next = {};
        for (var k in engine.errors)
            next[k] = engine.errors[k];
        if (code)
            next[slot] = code;
        else
            delete next[slot];
        next[slot + ":msg"] = message || "";
        engine.errors = next;
    }

    function errorFor(slot) {
        return engine.errors[slot] || "";
    }

    function messageFor(slot) {
        return engine.errors[slot + ":msg"] || "";
    }

    function _allowlist() {
        return String(engine.repoAllowlist || "").split(/[\s,]+/).map(function (s) {
            return s.trim();
        }).filter(function (s) {
            return s.indexOf("/") > 0;
        });
    }

    function _muted() {
        var set = {};
        String(engine.mutedRepos || "").split(/[\s,]+/).forEach(function (r) {
            var t = r.trim().toLowerCase();
            if (t.indexOf("/") > 0)
                set[t] = true;
        });
        return set;
    }

    /** Applies the allowlist and the mute list to already-normalised items. */
    function _filterRepos(items) {
        var allow = engine._allowlist();
        var muted = engine._muted();
        var set = {};
        allow.forEach(function (r) {
            set[r.toLowerCase()] = true;
        });
        return items.filter(function (i) {
            var name = String(i.repo).toLowerCase();
            if (muted[name])
                return false;
            return allow.length ? !!set[name] : true;
        });
    }

    // ── timers ──────────────────────────────────────────────────────────────
    //
    // One per source: the inbox is cheap and wants to be current, the search
    // API is expensive and does not, and the profile changes once a day.

    readonly property Timer _inboxTimer: Timer {
        interval: Math.max(30, engine.inboxIntervalSec) * 1000
        repeat: true
        running: engine.active && (!engine.panels || engine.panels.length > 0) && engine.configured && engine.primaryError !== Http.ERR.RATE_LIMIT
        onTriggered: engine._tick()
    }

    readonly property Timer _searchTimer: Timer {
        interval: Math.max(60, engine.searchIntervalSec) * 1000
        repeat: true
        running: engine._inboxTimer.running && (engine.pullsEnabled || engine.issuesEnabled)
        onTriggered: engine.refreshSearch()
    }

    readonly property Timer _actionsTimer: Timer {
        interval: Math.max(60, engine.actionsIntervalSec) * 1000
        repeat: true
        running: engine._inboxTimer.running && engine.actionsEnabled
        onTriggered: engine.refreshActions()
    }

    readonly property Timer _slowTimer: Timer {
        interval: Math.max(300, engine.profileIntervalSec) * 1000
        repeat: true
        running: engine.popupOpen && engine._inboxTimer.running && (engine.profileEnabled || engine.copilotEnabled)
        onTriggered: engine.refreshDetails()
    }

    readonly property Timer _statusTimer: Timer {
        interval: Math.max(60, engine.statusIntervalSec) * 1000
        repeat: true
        running: engine.active && engine.popupOpen && engine.statusEnabled
        onTriggered: engine.refreshStatus()
    }

    /**
     * Rate-limit recovery. Polling stops while the budget is exhausted; this
     * wakes it up a few seconds after the forge says the window rolls over.
     */
    readonly property Timer _resumeTimer: Timer {
        // A secondary limit names no reset time; a minute is what GitHub asks for.
        interval: engine.rateResetMs > 0 ? Math.max(5000, engine.rateResetMs - Date.now() + 5000) : 60000
        repeat: false
        running: engine.primaryError === Http.ERR.RATE_LIMIT
        onTriggered: {
            engine._setError("inbox", "", "");
            engine._setError("search", "", "");
            engine._setError("actions", "", "");
            engine.refreshAll(false);
        }
    }

    /**
     * Restart on any credential change.
     *
     * Debounced: a settings page binds a text field straight to this, so
     * without it every keystroke of a pasted token starts a fresh bootstrap.
     */
    readonly property Timer _restartTimer: Timer {
        interval: 400
        repeat: false
        onTriggered: engine.start()
    }

    onAccountsJsonChanged: engine._restartTimer.restart()
    onCliTokenChanged: engine._restartTimer.restart()
    /** Wakes whatever was put off until now. A tick, so suspend cannot skip it. */
    readonly property Timer _laterTimer: Timer {
        interval: 30000
        repeat: true
        running: engine.active && Object.keys(engine._ledger.later).length > 0
        onTriggered: engine._wake(Date.now())
    }

    onLedgerJsonChanged: {
        // The host handing back what it was just asked to save. Rendering that
        // would be a silent render, and swallow the news _wake() is about to
        // announce.
        if (engine.ledgerJson === engine._ledgerSaved)
            return;
        engine._ledger = Triage.parse(engine.ledgerJson);
        engine._render(true);
    }
    onAttentionChanged: engine._render(true)
    onMutedReposChanged: engine._render(true)
    onRepoAllowlistChanged: engine._render(true)
}
