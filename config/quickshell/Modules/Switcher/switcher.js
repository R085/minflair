.pragma library
// The pure half of the Alt + Tab switcher (SwitcherCore.qml): what each key, socket and reply does
// to its state, and the windows of a plain Hyprland session. No Qt and no QML type: tested by node
// (tests/toile/switcher.test.mjs).
//
// The switcher lists the session's windows most recently used first (toile's `windows`; without
// toile, Hyprland's clients by focus history) and preselects the next one, as the order of use
// (not SUPER + arrows, the directional focus). While ALT is held, Tab / SHIFT + Tab / the arrows
// move; releasing ALT shows the selection (toile's `show`); Escape cancels; a click shows the
// window clicked.
//
// Events, each returning {state, fetch, show}: `fetch` asks for the list (once per opening, tagged
// with state.seq), `show` is the address to show (the switcher has closed then).
// - open(dir): quickshell_switcher (dir 1) or ..._switcher_prev (dir -1). Closed: opens, the
//   selection one step from the most recent window (1: the next one; -1: the oldest). Open: moves.
// - release(): ALT released (the switcher's own key event, or ..._switcher_commit from a release
//   bind). Open: shows the selection. Closed: remembered for RACE_MS, because a quick tap's
//   release bind may be read before the press's: an open that follows within RACE_MS is that tap
//   (shown at once, nothing drawn).
// - listed(seq, list): the list came (an older opening's reply is ignored). A release that came
//   before it is applied then.
//
// Top-level declarations are `var` and `function` only: tests/toile/load_qmljs.mjs reads them as
// properties of a vm context.

var RACE_MS = 150;
var CLIENTS_TEXT_MAX = 262144;
var CLIENTS_MAX = 256;
var TEXT_MAX = 256;
var RE_ADDRESS = /^0x[0-9a-fA-F]{1,16}$/;

function initial() {
    return { phase: "closed", list: null, index: 0, delta: 0, pending: false, releasedAt: null, seq: 0 };
}

function _copy(s) {
    return { phase: s.phase, list: s.list, index: s.index, delta: s.delta, pending: s.pending,
             releasedAt: s.releasedAt, seq: s.seq };
}

function _mod(a, n) {
    return ((a % n) + n) % n;
}

function _result(state, fetch, show) {
    return { state: state, fetch: fetch === true, show: (typeof show === "string") ? show : null };
}

function _closed(s) {
    var c = initial();
    c.seq = s.seq;
    return c;
}

// Shows the selection and closes, or waits for the list.
function _commit(s) {
    if (s.list === null) {
        var w = _copy(s);
        w.pending = true;
        return _result(w, false, null);
    }
    var addr = s.list.length > 0 ? s.list[_mod(s.index, s.list.length)].address : null;
    return _result(_closed(s), false, addr);
}

function isOpen(s) {
    return s.phase === "open";
}

function open(s, dir, nowMs) {
    var d = dir < 0 ? -1 : 1;
    if (s.phase === "closed") {
        var quick = typeof s.releasedAt === "number" && typeof nowMs === "number"
            && nowMs - s.releasedAt >= 0 && nowMs - s.releasedAt <= RACE_MS;
        var o = initial();
        o.phase = quick ? "quick" : "open";
        o.delta = d;
        o.pending = quick;
        o.seq = s.seq + 1;
        return _result(o, true, null);
    }
    return move(s, d);
}

function move(s, dir) {
    if (s.phase === "closed")
        return _result(s, false, null);
    var m = _copy(s);
    var d = dir < 0 ? -1 : 1;
    if (m.list !== null && m.list.length > 0)
        m.index = _mod(m.index + d, m.list.length);
    else if (m.list === null)
        m.delta += d;
    return _result(m, false, null);
}

function release(s, nowMs) {
    if (s.phase === "closed") {
        var c = _copy(s);
        c.releasedAt = typeof nowMs === "number" ? nowMs : null;
        return _result(c, false, null);
    }
    return _commit(s);
}

// Return / Enter, or the release while open.
function commit(s) {
    if (s.phase === "closed")
        return _result(s, false, null);
    return _commit(s);
}

function cancel(s) {
    return _result(_closed(s), false, null);
}

function choose(s, i) {
    if (s.phase !== "open" || s.list === null || !(i >= 0 && i < s.list.length))
        return _result(s, false, null);
    return _result(_closed(s), false, s.list[Math.floor(i)].address);
}

function listed(s, seq, list) {
    if (s.phase === "closed" || seq !== s.seq || s.list !== null)
        return _result(s, false, null);
    var l = Array.isArray(list) ? list : [];
    var m = _copy(s);
    m.list = l;
    m.index = l.length > 1 ? _mod(m.delta, l.length) : 0;
    if (m.pending)
        return _commit(m);
    return _result(m, false, null);
}

function _plain(v) {
    if (typeof v !== "string")
        return "";
    return v.replace(/[\x00-\x1f\x7f]/g, " ").slice(0, TEXT_MAX);
}

// `hyprctl clients -j` (a plain Hyprland session): the mapped windows, most recently focused first
// (focusHistoryID 0 is the focused one; a window without one goes last), as toile's entries.
// null for a reply that is not a JSON array.
function fromHyprClients(text) {
    if (typeof text !== "string" || text.length === 0 || text.length > CLIENTS_TEXT_MAX)
        return null;
    var o;
    try {
        o = JSON.parse(text);
    } catch (e) {
        return null;
    }
    if (!Array.isArray(o))
        return null;
    var rows = [];
    var seen = {};
    for (var i = 0; i < o.length && rows.length < CLIENTS_MAX; i++) {
        var c = o[i];
        if (c === null || typeof c !== "object" || typeof c.address !== "string" || !RE_ADDRESS.test(c.address))
            continue;
        if (c.mapped === false || c.hidden === true)
            continue;
        var a = c.address.toLowerCase();
        if (seen[a] === true)
            continue;
        seen[a] = true;
        var h = (typeof c.focusHistoryID === "number" && c.focusHistoryID >= 0) ? c.focusHistoryID : Infinity;
        rows.push({ h: h, i: i, w: { address: a, cls: _plain(c["class"]), title: _plain(c.title), canvas: false, place: 0 } });
    }
    rows.sort(function(x, y) {
        return x.h !== y.h ? (x.h < y.h ? -1 : 1) : x.i - y.i;
    });
    return rows.map(function(r) {
        return r.w;
    });
}

// The message of a connection to quickshell_switcher (in Minflair's runtime folder,
// Core/Utils/runtime_dir.js): toile writes "next" (ALT + Tab) or "prev" (ALT + SHIFT + Tab), one line; while ALT is held each further Tab is a new connection
// that steps the selection. "commit" (ALT's release) and "cancel" are accepted too. A connection
// closed without a line is "" (a bare `socat` connect: next, or back while SHIFT is held). Anything
// else: null (ignored).
function socketVerb(line) {
    if (line === null || line === undefined)
        return "";
    if (typeof line !== "string" || line.length > 64)
        return null;
    var v = line.trim();
    return (v === "" || v === "next" || v === "prev" || v === "commit" || v === "cancel") ? v : null;
}

// What a row shows under the title: the class, and the toile workspace it is on (retours-7:
// « Espace 3 » / "Workspace 3", or its number and name, "3 · Mails"; lang: lang.js's "fr" or "en",
// French by default;
// names: ToileService.placeNames, index n - 1).
function subtitle(w, lang, names) {
    if (w === null || typeof w !== "object")
        return "";
    var parts = [];
    if (typeof w.cls === "string" && w.cls.length > 0)
        parts.push(w.cls);
    if (typeof w.place === "number" && w.place > 0) {
        var name = Array.isArray(names) && typeof names[w.place - 1] === "string" ? names[w.place - 1] : "";
        parts.push(name !== "" ? w.place + " · " + name : (lang === "en" ? "Workspace " : "Espace ") + w.place);
    }
    return parts.join(" · ");
}
