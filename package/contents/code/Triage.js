// Gitpulse — what is waiting for you, and what you did about it.
//
// Forges know whether a thread was *read*. They do not know whether it was
// *dealt with*, and they have no idea at all about a failed pipeline you chose
// to live with. This file holds the difference: a small ledger of what the
// user opened, finished or put off, and the rules for applying it.
//
//   { done:   { key: { at, upTo } },     finished here, up to that activity
//     later:  { key: epoch ms },         out of sight until then
//     opened: { key: { at, item } },     opened but not finished yet
//     looked: epoch ms }                 when the popup was last closed
//
// Keys come from Contract.itemKey(), so a notification and the pull request it
// is about are one entry. The host persists the ledger as a JSON string.
.pragma library

.import "Contract.js" as Contract

/** Forgejo writes local offsets, so timestamps cannot be compared as text. */
function when(iso) {
    return Date.parse(iso) || 0;
}

/** The groups, in the order people are blocked: others first, then yourself. */
var GROUPS = ["review", "reply", "fix", "yours", "assigned", "bots"];

/** What each group does when nothing else was configured. */
var DEFAULT_ATTENTION = "review:notify,reply:notify,fix:notify,yours:notify,assigned:notify,bots:off";

var DAY = 86400000;
/** Entries older than this describe something nobody is waiting on any more. */
var MAX_AGE = 90 * DAY;

function groupOf(it) {
    switch (it.kind) {
    case Contract.KIND.RUN:
        return "fix";
    case Contract.KIND.PULL:
        return it.yours && it.verdict && !it.reviewRequested ? "yours" : it.bot ? "bots" : "review";
    case Contract.KIND.ISSUE:
        return "assigned";
    }
    switch (it.reason) {
    case "mention":
    case "team_mention":
        return "reply";
    case "assign":
        return "assigned";
    case "security_alert":
        return "fix";
    default:
        return it.bot ? "bots" : "review";
    }
}

/**
 * Tells review requests from bots apart from those by people.
 *
 * Only the pull request says who opened it, so a notification asks there
 * first and goes by its title while the pull request is not known yet.
 */
function spotBots(sections) {
    var byBot = {};
    (sections.pulls || []).forEach(function (it) {
        byBot[Contract.itemKey(it)] = it.bot;
    });
    (sections.inbox || []).forEach(function (it) {
        if (it.reason !== "review_requested")
            return;
        var known = byBot[Contract.itemKey(it)];
        it.bot = known === undefined ? it.bot || Contract.botTitle(it.title) : known;
    });
}

// ── attention ───────────────────────────────────────────────────────────────

/** "review:notify,fix:off" → { review: "notify", fix: "off", … }. */
function parseAttention(text) {
    var out = {};
    (DEFAULT_ATTENTION + "," + String(text || "")).split(",").forEach(function (pair) {
        var p = pair.split(":");
        var mode = (p[1] || "").trim();
        if (GROUPS.indexOf(p[0].trim()) >= 0 && ["notify", "count", "off"].indexOf(mode) >= 0)
            out[p[0].trim()] = mode;
    });
    return out;
}

function setAttention(text, group, mode) {
    var all = parseAttention(text);
    all[group] = mode;
    return GROUPS.map(function (g) {
        return g + ":" + all[g];
    }).join(",");
}

// ── the ledger ──────────────────────────────────────────────────────────────

function blank() {
    return {
        done: {},
        later: {},
        opened: {},
        looked: 0
    };
}

function parse(json) {
    var raw = null;
    try {
        raw = JSON.parse(json || "null");
    } catch (e) {}
    var out = blank();
    if (!raw || typeof raw !== "object")
        return out;
    ["done", "later", "opened"].forEach(function (part) {
        if (raw[part] && typeof raw[part] === "object")
            out[part] = raw[part];
    });
    out.looked = Number(raw.looked) || 0;
    return out;
}

function copy(ledger) {
    return parse(JSON.stringify(ledger));
}

/** The ledger as it should be saved, without entries that have run out. */
function stringify(ledger, now) {
    var out = copy(ledger);
    var old = now - MAX_AGE;
    Object.keys(out.done).forEach(function (k) {
        if (!(out.done[k].at >= old))
            delete out.done[k];
    });
    Object.keys(out.later).forEach(function (k) {
        if (out.later[k] < old)
            delete out.later[k];
    });
    Object.keys(out.opened).forEach(function (k) {
        if (out.opened[k].at < old)
            delete out.opened[k];
    });
    return JSON.stringify(out);
}

/** Nine in the morning on the next day, in local time. */
function tomorrow(now) {
    var d = new Date(now);
    return new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1, 9).getTime();
}

/** The latest activity on `key` in any list — what "done" covers. */
function latest(key, sections) {
    var stamp = 0;
    for (var slot in sections) {
        sections[slot].forEach(function (it) {
            if (Contract.itemKey(it) === key)
                stamp = Math.max(stamp, when(it.updatedAt));
        });
    }
    return stamp;
}

/**
 * "done", "later" or "" for one item.
 *
 * New activity brings a finished notification or pipeline back. A pull request
 * is different: its timestamp moves for every comment by anyone, so once it is
 * done it stays done until something addressed to you arrives as a
 * notification, which carries the same key. The exception is a pull request of
 * your own that has moved on: being done with "changes requested" says nothing
 * about "approved".
 */
function held(it, ledger, now) {
    var key = Contract.itemKey(it);
    if (ledger.later[key] > now)
        return "later";
    var entry = ledger.done[key];
    if (!entry)
        return "";
    if (it.kind === Contract.KIND.PULL)
        return (entry.verdict || "") === (it.verdict || "") ? "done" : "";
    return it.kind === Contract.KIND.ISSUE || when(it.updatedAt) <= entry.upTo ? "done" : "";
}

/** The fields of a notification worth writing to disk. */
function slim(it) {
    var out = {};
    ["id", "kind", "repo", "title", "url", "subjectKey", "label", "icon", "reason", "avatarUrl", "updatedAt", "number", "detail", "threadId", "bot", "account", "provider", "host"].forEach(function (k) {
        out[k] = it[k];
    });
    return out;
}

/**
 * Applies the ledger to freshly normalised lists, in place.
 *
 * Opening a thread in the browser marks it read on GitHub and Forgejo, and a
 * read thread disappears from their answer. It has not been answered yet,
 * though, so the copy taken when it was opened fills the gap.
 */
function apply(sections, ledger, attention, now) {
    var present = {};
    sections.inbox.forEach(function (it) {
        present[Contract.itemKey(it)] = true;
    });
    for (var key in ledger.opened) {
        if (ledger.opened[key].item && !present[key]) {
            var back = Contract.item(ledger.opened[key].item);
            back.tone = Contract.reasonTone(back.reason);
            sections.inbox.push(back);
        }
    }
    spotBots(sections);
    for (var slot in sections) {
        sections[slot].forEach(function (it) {
            var entry = ledger.opened[Contract.itemKey(it)];
            it.group = groupOf(it);
            // Opened since anything last happened to it: a branch that breaks
            // again is not one you have already looked at.
            it.opened = !!entry && entry.at >= when(it.updatedAt);
            it.waiting = !!(entry && entry.item);
            it.held = held(it, ledger, now);
            it.attention = attention[it.group];
        });
    }
    return sections;
}

// ── the view ────────────────────────────────────────────────────────────────

/** Everything the For you tab shows. Call after Contract.badge(). */
function forYou(sections) {
    var needs = [];
    var later = [];
    var bots = [];
    var updates = [];
    var seen = {};
    var once = function (list, it) {
        var key = Contract.itemKey(it);
        if (!seen[key])
            list.push(it);
        seen[key] = true;
    };
    ["inbox", "pulls", "issues", "actions"].forEach(function (slot) {
        (sections[slot] || []).forEach(function (it) {
            if (it.counts) {
                once(needs, it);
            } else if (it.held === "later" && Contract.wouldNeedYou(it)) {
                once(later, it);
            } else if (it.group === "bots" && !it.held && !it.duplicate && Contract.asksYou(it)) {
                once(bots, it);
            } else if (slot === "inbox" && it.unread && !it.held && !it.duplicate) {
                updates.push(it);
            }
        });
    });
    return {
        count: needs.length,
        groups: GROUPS.map(function (id) {
            return {
                id: id,
                items: needs.filter(function (it) {
                    return it.group === id;
                }).sort(Contract.byUpdatedDesc)
            };
        }).filter(function (g) {
            return g.items.length > 0;
        }),
        // Set aside by default: they never stop, and rarely mind waiting.
        bots: bots.sort(Contract.byUpdatedDesc),
        // GitHub also sends a notification about a review of your own pull
        // request. The row above says the same, and says what to do.
        updates: updates.filter(function (it) {
            return !seen[Contract.itemKey(it)];
        }).sort(Contract.byUpdatedDesc),
        later: Contract.rollUp(later)
    };
}

/** Everything, once each, for browsing: the pull request rather than its notification. */
function everything(sections) {
    var work = (sections.pulls || []).concat(sections.issues || []);
    var known = {};
    work.forEach(function (it) {
        known[Contract.itemKey(it)] = true;
    });
    return work.concat((sections.inbox || []).filter(function (it) {
        return !known[Contract.itemKey(it)];
    }), sections.actions || []);
}

/** A saved tab id, including the ones from before For you, → where it is now. */
function place(id) {
    switch (id) {
    case "actions":
    case "pulls":
    case "issues":
        return {
            tab: "browse",
            kind: id
        };
    case "browse":
        return {
            tab: "browse",
            kind: "all"
        };
    case "profile":
    case "copilot":
        return {
            tab: "profile",
            pane: id
        };
    case "status":
        return {
            tab: "status"
        };
    default:
        return {
            tab: "you"
        };
    }
}
