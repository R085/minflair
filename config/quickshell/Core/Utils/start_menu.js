.pragma library
// The start menu's pure half (Modules/Dashboard/DashboardContent.qml; tests/toile/start_menu.test.mjs):
// the keyboard's way through its sections, and the pinned and recent applications it keeps
// (SettingsService.startPinned / startRecent).
//
// An application is {name, exec, icon, terminal}, as Modules/Launcher/scripts/get_apps.py gives it
// (from the .desktop files); it is identified by its exec. The lists are read back from Minflair's
// own preferences file: every entry is checked again, the rest dropped.
//
// Top-level declarations are `var` and `function` only (tests/toile/load_qmljs.mjs).

var PINNED_MAX = 12;
var RECENT_MAX = 8;
var NAME_MAX = 120;
var EXEC_MAX = 1024;
var ICON_MAX = 512;

// Suggestions while nothing is pinned: one application of each kind, the first installed in each list.
var SUGGESTED = [
    ["kitty", "alacritty", "foot", "wezterm", "ghostty", "konsole", "gnome-terminal"],
    ["firefox", "zen-browser", "brave", "chromium", "google-chrome-stable", "librewolf", "vivaldi-stable"],
    ["nautilus", "thunar", "dolphin", "nemo", "pcmanfm"],
    ["code", "zed", "codium", "kate", "gnome-text-editor", "obsidian"]
];

// ---- Applications ---------------------------------------------------------------------------

function _str(v, max) {
    return typeof v === "string" && v.length > 0 && v.length <= max && !/[\x00-\x1f\x7f]/.test(v);
}

// A checked copy {name, exec, icon, terminal}, or null.
function cleanApp(a) {
    if (a === null || typeof a !== "object" || !_str(a.name, NAME_MAX) || !_str(a.exec, EXEC_MAX))
        return null;
    return {
        name: a.name,
        exec: a.exec,
        icon: _str(a.icon, ICON_MAX) ? a.icon : "",
        terminal: a.terminal === true
    };
}

// A checked list without repeats (first wins), at most max entries.
function cleanApps(list, max) {
    var out = [];
    var seen = {};
    if (!Array.isArray(list))
        return out;
    for (var i = 0; i < list.length && out.length < max; i++) {
        var a = cleanApp(list[i]);
        if (a === null || seen[a.exec] === true)
            continue;
        seen[a.exec] = true;
        out.push(a);
    }
    return out;
}

function indexOfApp(list, exec) {
    if (!Array.isArray(list))
        return -1;
    for (var i = 0; i < list.length; i++) {
        if (list[i] && list[i].exec === exec)
            return i;
    }
    return -1;
}

function isPinned(pinned, app) {
    return !!app && indexOfApp(pinned, app.exec) !== -1;
}

// The app first, then the others; at most max.
function pushRecent(list, app, max) {
    var a = cleanApp(app);
    var rest = cleanApps(list, max === undefined ? RECENT_MAX : max);
    if (a === null)
        return rest;
    var out = [a];
    for (var i = 0; i < rest.length && out.length < (max === undefined ? RECENT_MAX : max); i++) {
        if (rest[i].exec !== a.exec)
            out.push(rest[i]);
    }
    return out;
}

// Pinned: unpinned; else pinned last (when there is room).
function togglePin(list, app, max) {
    var limit = max === undefined ? PINNED_MAX : max;
    var a = cleanApp(app);
    var cur = cleanApps(list, limit);
    if (a === null)
        return cur;
    var at = indexOfApp(cur, a.exec);
    if (at !== -1) {
        cur.splice(at, 1);
        return cur;
    }
    if (cur.length < limit)
        cur.push(a);
    return cur;
}

function _base(exec) {
    var first = String(exec).trim().split(/\s+/)[0] || "";
    var slash = first.lastIndexOf("/");
    return slash === -1 ? first : first.slice(slash + 1);
}

// The entries whose application is still installed (none while that list is not known yet), as
// that list shows them now: the name in the session's language (« Fichiers » for an entry kept as
// "Files"), the icon of today.
function present(list, allApps) {
    if (!Array.isArray(list) || !Array.isArray(allApps) || allApps.length === 0)
        return [];
    var known = {};
    for (var i = 0; i < allApps.length; i++) {
        if (allApps[i] && typeof allApps[i].exec === "string" && known[allApps[i].exec] === undefined)
            known[allApps[i].exec] = allApps[i];
    }
    var out = [];
    for (var k = 0; k < list.length; k++) {
        var a = list[k];
        if (!a || known[a.exec] === undefined)
            continue;
        out.push(cleanApp(known[a.exec]) || a);
    }
    return out;
}

// One terminal, browser, file manager and editor among the installed applications.
function suggestions(allApps, max) {
    var out = [];
    if (!Array.isArray(allApps))
        return out;
    var limit = max === undefined ? 4 : max;
    for (var k = 0; k < SUGGESTED.length && out.length < limit; k++) {
        var found = null;
        for (var p = 0; p < SUGGESTED[k].length && found === null; p++) {
            for (var i = 0; i < allApps.length; i++) {
                if (allApps[i] && _base(allApps[i].exec) === SUGGESTED[k][p]) {
                    found = cleanApp(allApps[i]);
                    break;
                }
            }
        }
        if (found !== null)
            out.push(found);
    }
    return out;
}

// The command Hyprland runs for the app (as the launcher does), or null.
function launchCommand(app) {
    var a = cleanApp(app);
    if (a === null)
        return null;
    var cmd = a.exec.trim();
    if (cmd.length === 0)
        return null;
    return a.terminal ? "kitty -e " + cmd : cmd;
}

// The lists' own file (~/.cache/quickshell/start_menu.json): {"version": 1, "pinned": [...],
// "recent": [...]}. Read back checked; null when it is not that shape.
var STORE_VERSION = 1;
var STORE_MAX = 65536;

function parseStore(text) {
    if (typeof text !== "string" || text.length === 0 || text.length > STORE_MAX)
        return null;
    var o;
    try {
        o = JSON.parse(text);
    } catch (e) {
        return null;
    }
    if (o === null || typeof o !== "object" || Array.isArray(o) || o.version !== STORE_VERSION)
        return null;
    return { pinned: cleanApps(o.pinned, PINNED_MAX), recent: cleanApps(o.recent, RECENT_MAX) };
}

function storeText(pinned, recent) {
    return JSON.stringify({ version: STORE_VERSION, pinned: cleanApps(pinned, PINNED_MAX), recent: cleanApps(recent, RECENT_MAX) });
}

// ---- Keyboard ---------------------------------------------------------------------------------
// sections: [{count, cols}] in the menu's order (an empty one is skipped). A cursor is {s, i}:
// section s, item i; s = -1 is the search field above them all.

function _valid(sections, s) {
    return s >= 0 && s < sections.length && sections[s] && sections[s].count > 0;
}

function _next(sections, s, dir) {
    for (var t = s + dir; t >= 0 && t < sections.length; t += dir) {
        if (_valid(sections, t))
            return t;
    }
    return -1;
}

function _cols(sec) {
    return Math.max(1, Math.min(sec.cols || 1, sec.count));
}

// A cursor that may point at a section that emptied: the nearest valid one, else the search field.
function clamp(sections, cursor) {
    if (!Array.isArray(sections) || !cursor || cursor.s < 0)
        return { s: -1, i: 0 };
    if (_valid(sections, cursor.s))
        return { s: cursor.s, i: Math.max(0, Math.min(cursor.i, sections[cursor.s].count - 1)) };
    var after = _next(sections, cursor.s, 1);
    if (after !== -1)
        return { s: after, i: 0 };
    var before = _next(sections, cursor.s, -1);
    return before !== -1 ? { s: before, i: 0 } : { s: -1, i: 0 };
}

// key: "up" | "down" | "left" | "right" | "tab" | "backtab" | "home" | "end".
function move(sections, cursor, key) {
    var c = clamp(sections, cursor);
    var first = _next(sections, -1, 1);
    if (c.s === -1) {
        if (key === "down" || key === "tab")
            return first === -1 ? c : { s: first, i: 0 };
        if (key === "backtab") {
            var last = _next(sections, sections.length, -1);
            return last === -1 ? c : { s: last, i: 0 };
        }
        return c;
    }
    var sec = sections[c.s];
    var cols = _cols(sec);
    var col = c.i % cols;
    var t;
    switch (key) {
    case "left":
        return { s: c.s, i: Math.max(0, c.i - 1) };
    case "right":
        return { s: c.s, i: Math.min(sec.count - 1, c.i + 1) };
    case "home":
        return { s: c.s, i: 0 };
    case "end":
        return { s: c.s, i: sec.count - 1 };
    case "down":
        if (c.i + cols < sec.count)
            return { s: c.s, i: c.i + cols };
        // A last row shorter than the others: down from above its end goes to its last item.
        if (Math.floor(c.i / cols) < Math.floor((sec.count - 1) / cols))
            return { s: c.s, i: sec.count - 1 };
        t = _next(sections, c.s, 1);
        return t === -1 ? c : { s: t, i: Math.min(col, _cols(sections[t]) - 1) };
    case "up":
        if (c.i - cols >= 0)
            return { s: c.s, i: c.i - cols };
        t = _next(sections, c.s, -1);
        if (t === -1)
            return { s: -1, i: 0 };
        var tc = _cols(sections[t]);
        var lastRow = Math.floor((sections[t].count - 1) / tc) * tc;
        return { s: t, i: Math.min(lastRow + Math.min(col, tc - 1), sections[t].count - 1) };
    case "tab":
        t = _next(sections, c.s, 1);
        return t === -1 ? { s: -1, i: 0 } : { s: t, i: 0 };
    case "backtab":
        t = _next(sections, c.s, -1);
        return t === -1 ? { s: -1, i: 0 } : { s: t, i: 0 };
    default:
        return c;
    }
}

// ---- Header -----------------------------------------------------------------------------------

// French greets "Bonjour" all day, "Bonsoir" from the evening; English "Hello", "Good evening"
// (lang: lang.js's "fr" or "en"; French when not given).
function greeting(hour, lang) {
    var day = hour >= 5 && hour < 18;
    if (lang === "en")
        return day ? "Hello" : "Good evening";
    return day ? "Bonjour" : "Bonsoir";
}

// "r" -> "R", "" -> "".
function capitalize(s) {
    return typeof s === "string" && s.length > 0 ? s.charAt(0).toUpperCase() + s.slice(1) : "";
}
