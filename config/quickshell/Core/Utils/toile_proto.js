.pragma library
// The pure half of ToileService: toile's wire contract (proto 1), with no Qt and no QML type, so
// that node can test it (tests/toile/toile_proto.test.mjs).
//
// toile -> HUD: lines "toile>><kind>,<fields>" on Hyprland's event socket.
// HUD -> toile: "toile <verb> <args>" on Hyprland's request socket; one reply line ending in "\n".
//
// Everything read here comes from the compositor, but a notice's text may come from any local
// program (through hyprctl eval): it is only ever shown as plain text or escaped.
//
// Top-level declarations are `var` and `function` only: tests/toile/load_qmljs.mjs reads them as
// properties of a vm context.

var PROTO = 1;
var EVENT_PREFIX = "toile>>";
var LINE_MAX = 1024;          // Hyprland cuts event data at 1024 bytes; toile sends at most 400.
var HELLO_MAX = 512;
var SCENE_MAX = 65536;
var SCENE_WINDOWS_MAX = 256;
var PLACE_COUNT = 9;
var PLACES_MASK_MAX = 511;    // 0x1ff
var MONITOR_MAX = 64;
var COORD_MAX = 1e7;
var ZOOM_FACTOR_MIN = 0.25;
var ZOOM_FACTOR_MAX = 4;
var TOILE_MS_MIN = 1000;
var TOILE_MS_MAX = 600000;
var CAPSULE_MS_MIN = 1500;
var CAPSULE_MS_MAX = 8000;
var CAPSULE_MS_DEFAULT = 3000;
var NOTICE_QUEUE_MAX = 4;

var RE_DIGITS = /^[0-9]+$/;
var RE_DECIMAL = /^-?[0-9]+(\.[0-9]+)?$/;
var RE_PRINTABLE = /^[\x20-\x7e]*$/;

function _int(token, min, max) {
    if (typeof token !== "string" || token.length === 0 || token.length > 7 || !RE_DIGITS.test(token))
        return null;
    var v = Number(token);
    return (v >= min && v <= max) ? v : null;
}

function _decimal(token, min, max) {
    if (typeof token !== "string" || token.length > 24 || !RE_DECIMAL.test(token))
        return null;
    var v = Number(token);
    return (isFinite(v) && v >= min && v <= max) ? v : null;
}

function _flag(token) {
    return token === "1" ? true : (token === "0" ? false : null);
}

// The data after "toile>>". Returns {kind, ...} or null for anything unknown or malformed.
function parseEvent(data) {
    if (typeof data !== "string" || data.length === 0 || data.length > LINE_MAX)
        return null;
    var comma = data.indexOf(",");
    if (comma <= 0)
        return null;
    var kind = data.slice(0, comma);
    var rest = data.slice(comma + 1);
    var f, on, a, b;
    switch (kind) {
    case "ready":
    case "maximized":
    case "overview":
        on = _flag(rest);
        return on === null ? null : { kind: kind, on: on };
    case "place":
        f = rest.split(",");
        if (f.length !== 2)
            return null;
        a = _int(f[0], 0, PLACE_COUNT);
        b = _int(f[1], 0, PLACES_MASK_MAX);
        return (a === null || b === null) ? null : { kind: "place", current: a, mask: b };
    case "notice": {
        // The text is the 4th field and may hold commas: split on the first three commas only.
        var c2 = rest.indexOf(",");
        if (c2 < 0)
            return null;
        var c3 = rest.indexOf(",", c2 + 1);
        if (c3 < 0)
            return null;
        var level = rest.slice(0, c2);
        if (level !== "info" && level !== "warn" && level !== "error")
            return null;
        var ms = _int(rest.slice(c2 + 1, c3), 0, 9999999);
        var text = rest.slice(c3 + 1);
        if (ms === null || text.length === 0)
            return null;
        return { kind: "notice", level: level, ms: Math.max(TOILE_MS_MIN, Math.min(TOILE_MS_MAX, ms)), text: text };
    }
    case "view": {
        f = rest.split(",");
        if (f.length !== 6)
            return null;
        var x = _decimal(f[0], -COORD_MAX, COORD_MAX);
        var y = _decimal(f[1], -COORD_MAX, COORD_MAX);
        var zoom = _decimal(f[2], 0, COORD_MAX);
        var w = _int(f[3], 0, COORD_MAX);
        var h = _int(f[4], 0, COORD_MAX);
        var r = _flag(f[5]);
        if (x === null || y === null || zoom === null || w === null || h === null || r === null)
            return null;
        return { kind: "view", x: x, y: y, zoom: zoom, w: w, h: h, rest: r };
    }
    case "scene":
        // A uint64 on the wire; past 2^53 it only needs to differ from the last one.
        if (rest.length === 0 || rest.length > 20 || !RE_DIGITS.test(rest))
            return null;
        return { kind: "scene", serial: Number(rest) };
    case "hud":
        return rest === "minimap" ? { kind: "hud", what: rest } : null;
    default:
        return null;
    }
}

// A whole line from the event socket, "<name>>><data>" without its "\n".
function parseLine(line) {
    if (typeof line !== "string" || line.length > LINE_MAX + EVENT_PREFIX.length || !line.startsWith(EVENT_PREFIX))
        return null;
    return parseEvent(line.slice(EVENT_PREFIX.length));
}

function _isBit(v) {
    return v === 0 || v === 1;
}

function _isInt(v, min, max) {
    return typeof v === "number" && Number.isInteger(v) && v >= min && v <= max;
}

function _isNum(v) {
    return typeof v === "number" && isFinite(v);
}

function _isObject(v) {
    return v !== null && typeof v === "object" && !Array.isArray(v);
}

function _json(text, max) {
    if (typeof text !== "string" || text.length === 0 || text.length > max)
        return null;
    try {
        return JSON.parse(text);
    } catch (e) {
        return null;
    }
}

// The reply to "toile hello 1". Anything else ("unknown request" without toile, an error) is null.
function parseHello(text) {
    var o = _json(text, HELLO_MAX);
    if (!_isObject(o) || o.proto !== PROTO)
        return null;
    if (typeof o.active !== "boolean" || !_isBit(o.maximized) || !_isBit(o.overview)
        || !_isInt(o.place, 0, PLACE_COUNT) || !_isInt(o.places, 0, PLACES_MASK_MAX)
        || typeof o.monitor !== "string" || o.monitor.length > MONITOR_MAX || !RE_PRINTABLE.test(o.monitor))
        return null;
    return {
        proto: PROTO,
        active: o.active,
        maximized: o.maximized === 1,
        overview: o.overview === 1,
        place: o.place,
        places: o.places,
        monitor: o.monitor
    };
}

function _camera(o, withSize) {
    if (!_isObject(o) || !_isNum(o.x) || !_isNum(o.y) || !_isNum(o.zoom))
        return null;
    if (!withSize)
        return { x: o.x, y: o.y, zoom: o.zoom };
    if (!_isNum(o.w) || !_isNum(o.h))
        return null;
    return { x: o.x, y: o.y, zoom: o.zoom, w: o.w, h: o.h };
}

// The reply to "toile scene": a fresh object holding only the known keys, or null.
function parseScene(text) {
    var o = _json(text, SCENE_MAX);
    if (!_isObject(o) || !_isNum(o.serial) || o.serial < 0 || !_isInt(o.current, 0, PLACE_COUNT)
        || !Array.isArray(o.places) || o.places.length > PLACE_COUNT
        || !Array.isArray(o.windows) || o.windows.length > SCENE_WINDOWS_MAX)
        return null;
    var view = _camera(o.view, true);
    var target = _camera(o.target, false);
    if (view === null || target === null)
        return null;
    var places = [];
    for (var i = 0; i < o.places.length; i++) {
        var p = o.places[i];
        var cam = _camera(p, false);
        if (cam === null || !_isInt(p.n, 1, PLACE_COUNT))
            return null;
        places.push({ n: p.n, x: cam.x, y: cam.y, zoom: cam.zoom });
    }
    var windows = [];
    for (var j = 0; j < o.windows.length; j++) {
        var w = o.windows[j];
        if (!_isObject(w) || !_isNum(w.x) || !_isNum(w.y) || !_isNum(w.w) || !_isNum(w.h)
            || !_isBit(w.f) || !_isBit(w.m))
            return null;
        windows.push({ x: w.x, y: w.y, w: w.w, h: w.h, f: w.f === 1, m: w.m === 1 });
    }
    return { serial: o.serial, view: view, target: target, current: o.current, places: places, windows: windows };
}

// For a body that the notification card may render as rich text.
function escapeMarkup(s) {
    if (s === null || s === undefined)
        return "";
    return String(s).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
}

function isCoord(v) {
    return typeof v === "number" && isFinite(v) && Math.abs(v) <= COORD_MAX;
}

// Returns a new queue with `item` last; the oldest items fall off past `max`.
function pushNotice(queue, item, max) {
    var limit = (typeof max === "number" && max >= 1) ? Math.floor(max) : NOTICE_QUEUE_MAX;
    var q = Array.isArray(queue) ? queue.slice() : [];
    q.push(item);
    while (q.length > limit)
        q.shift();
    return q;
}

// Does toile's canvas monitor name this screen? Never when either is unknown.
function appliesToScreen(screenName, monitor) {
    return typeof screenName === "string" && typeof monitor === "string"
        && screenName.length > 0 && monitor.length > 0 && screenName === monitor;
}

// How long an info notice stays in the capsule.
function noticeMs(ms) {
    if (typeof ms !== "number" || !isFinite(ms))
        return CAPSULE_MS_DEFAULT;
    return Math.round(Math.max(CAPSULE_MS_MIN, Math.min(CAPSULE_MS_MAX, ms)));
}

function _stripSlash(p) {
    return p.length > 1 && p.endsWith("/") ? p.slice(0, -1) : p;
}

// The beta runs from its worktree; the installed shell from ~/.config/quickshell.
function isBetaShell(shellDir, home) {
    if (typeof shellDir !== "string" || typeof home !== "string" || shellDir.length === 0 || home.length === 0)
        return false;
    return _stripSlash(shellDir) !== _stripSlash(home) + "/.config/quickshell";
}

// State, reduced from the hello reply and the events.
function initialState() {
    return {
        available: false,
        active: false,
        maximized: false,
        overview: false,
        currentPlace: 0,
        placesMask: 0,
        monitor: "",
        view: { x: 0, y: 0, zoom: 1, w: 0, h: 0 },
        sceneSerial: 0
    };
}

function _copy(s) {
    return {
        available: s.available,
        active: s.active,
        maximized: s.maximized,
        overview: s.overview,
        currentPlace: s.currentPlace,
        placesMask: s.placesMask,
        monitor: s.monitor,
        view: { x: s.view.x, y: s.view.y, zoom: s.view.zoom, w: s.view.w, h: s.view.h },
        sceneSerial: s.sceneSerial
    };
}

function applyHello(state, hello) {
    var s = _copy(state);
    if (hello === null || hello === undefined) {
        s.available = false;
        return s;
    }
    s.available = true;
    s.active = hello.active;
    s.maximized = hello.maximized;
    s.overview = hello.overview;
    s.currentPlace = hello.place;
    s.placesMask = hello.places;
    s.monitor = hello.monitor;
    return s;
}

// Pure: returns a new state. `ready,1` changes nothing by itself: the service then says hello, and
// the reply makes toile available. `ready,0` (plugin unloaded) resets everything.
function applyEvent(state, ev) {
    var s = _copy(state);
    if (ev === null || ev === undefined)
        return s;
    switch (ev.kind) {
    case "ready":
        return ev.on ? s : initialState();
    case "maximized":
        s.maximized = ev.on;
        break;
    case "overview":
        s.overview = ev.on;
        break;
    case "place":
        s.currentPlace = ev.current;
        s.placesMask = ev.mask;
        break;
    case "view":
        s.view = { x: ev.x, y: ev.y, zoom: ev.zoom, w: ev.w, h: ev.h };
        break;
    case "scene":
        s.sceneSerial = ev.serial;
        break;
    default:
        break;
    }
    return s;
}

// Commands. Each is built from fixed words and validated numbers only, printed as plain decimals
// (no exponent, no '+', '.' as the separator); null when an argument is refused.
function _fixed(v, digits) {
    var t = v.toFixed(digits);
    return /^-0(\.0+)?$/.test(t) ? t.slice(1) : t;
}

function _place(n) {
    return typeof n === "number" && Number.isInteger(n) && n >= 1 && n <= PLACE_COUNT;
}

function cmdHello() {
    return "toile hello " + PROTO;
}

function cmdWatch(on) {
    return "toile watch " + (on ? "1" : "0");
}

function cmdScene() {
    return "toile scene";
}

function cmdCenter(cx, cy, glide) {
    if (!isCoord(cx) || !isCoord(cy) || typeof glide !== "boolean")
        return null;
    return "toile center " + _fixed(cx, 3) + " " + _fixed(cy, 3) + " " + (glide ? "1" : "0");
}

function cmdZoom(f, cx, cy) {
    if (typeof f !== "number" || !(f >= ZOOM_FACTOR_MIN && f <= ZOOM_FACTOR_MAX) || !isCoord(cx) || !isCoord(cy))
        return null;
    return "toile zoom " + _fixed(f, 4) + " " + _fixed(cx, 3) + " " + _fixed(cy, 3);
}

function cmdGoto(n) {
    return _place(n) ? "toile goto " + n : null;
}

function cmdPlace(n, cx, cy) {
    if (!_place(n) || !isCoord(cx) || !isCoord(cy))
        return null;
    return "toile place " + n + " " + _fixed(cx, 3) + " " + _fixed(cy, 3);
}
