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
var HELD_EVENTS_MAX = 32;
var WATCH_RENEW_MS = 45000;      // toile's lease lasts 60 s
var WATCH_RETRY_MS = 5000;       // after a refused or timed-out renewal
var WATCH_STALE_MS = 30000;      // an event renews a watch older than this
var BACKOFF_FIRST_MS = 250;
var BACKOFF_MAX_MS = 16000;
var BACKOFF_TRIES = 8;
var STABLE_CONNECTION_MS = 5000;
var TRANSITION_MS_MAX = 10000;   // toile's HUD_TRANSITION_MS_MAX (hud_proto.hpp)

var RE_DIGITS = /^[0-9]+$/;
var RE_DECIMAL = /^-?[0-9]+(\.[0-9]+)?$/;
var RE_PRINTABLE = /^[\x20-\x7e]*$/;

// At most 8 digits: enough for the wire's largest whole number, 10000000 (view w and h).
function _int(token, min, max) {
    if (typeof token !== "string" || token.length === 0 || token.length > 8 || !RE_DIGITS.test(token))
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
    // "press": a pointer press that went to no layer surface, while leased (`presses 1`). No field.
    if (data === "press")
        return { kind: "press" };
    // "settings": one of toile's settings changed (retours-4); the HUD asks `settings` again if it
    // shows them. No field.
    if (data === "settings")
        return { kind: "settings" };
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
    case "fullscreen":
        // "fullscreen,<1|0>,<ms>": a canvas window entered (1) or left (0) Hyprland's real
        // fullscreen, its transition between its box and the screen lasting ms (0: instant). Fields
        // 1 and 2 are read; any later field is a newer toile's and is ignored.
        f = rest.split(",");
        if (f.length < 2)
            return null;
        on = _flag(f[0]);
        a = _int(f[1], 0, TRANSITION_MS_MAX);
        return (on === null || a === null) ? null : { kind: "fullscreen", on: on, ms: a };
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

// retours-5 patch: which toile answers. A session keeps the toile it loaded while toile's files and
// this HUD move on, so the HUD may talk to an older toile than it was written for. hello names
// toile's build ("0.0.1+<commit>[-dirty]", as `hyprctl plugin list` shows it) and the protocol's
// optional features it implements (toile's hud_proto.hpp HUD_FEATURES). A hello without
// "features" is an older toile's: the base of proto 1 only (hello, watch, scene, center, zoom,
// goto, place). A name this HUD does not know is kept and ignored; a malformed one is dropped.
var BUILD_MAX = 64;
var FEATURES_MAX = 32;
var RE_BUILD = /^[0-9A-Za-z.+-]*$/;
var RE_FEATURE = /^[a-z_]{1,32}$/;
// The capsule's line, once per session, when a HUD action needs what the toile loaded lacks.
var OUTDATED_TEXT = "toile n'est pas à jour : relancez la session bêta pour cette fonction.";
var OUTDATED_MS = 5000;

function _build(v) {
    return (typeof v === "string" && v.length <= BUILD_MAX && RE_BUILD.test(v)) ? v : "";
}

function _features(v) {
    if (!Array.isArray(v))
        return [];
    var out = [];
    for (var i = 0; i < v.length && out.length < FEATURES_MAX; i++) {
        if (typeof v[i] === "string" && RE_FEATURE.test(v[i]) && out.indexOf(v[i]) < 0)
            out.push(v[i]);
    }
    return out;
}

// Does the toile that said hello implement `name`? Never for a name that is not a string.
function hasFeature(features, name) {
    return Array.isArray(features) && typeof name === "string" && features.indexOf(name) >= 0;
}

// Same names in the same order (the service then keeps its list: no change signal per event).
function sameFeatures(a, b) {
    if (!Array.isArray(a) || !Array.isArray(b) || a.length !== b.length)
        return false;
    for (var i = 0; i < a.length; i++) {
        if (a[i] !== b[i])
            return false;
    }
    return true;
}

// The order ToileService copies a state into its properties (_setState), with only what changed.
// QML runs a change handler at once, inside the assignment: what a handler may read must already
// hold the new value. So build and features come first: a handler of `available` or `overview`
// may ask need() (OverviewPlaces, on a hello with overview 1), which must see the new toile's
// features, never the previous state's (none before the first hello, or after ready,0).
// fullscreenMs before fullscreen: a consumer reads the transition's time on fullscreen's change.
var SERVICE_FIELDS = ["build", "features", "available", "active", "maximized", "overview", "fullscreenMs",
                      "fullscreen", "currentPlace", "placesMask", "monitor", "view", "sceneSerial"];

function _sameView(a, b) {
    return _isObject(a) && _isObject(b) && a.x === b.x && a.y === b.y && a.zoom === b.zoom && a.w === b.w && a.h === b.h;
}

// -> [{name, value}] in SERVICE_FIELDS order: each field of `s` that differs from `current`'s
// (features by sameFeatures, view by its five numbers; a list or a view not shared with `s`).
function serviceUpdates(current, s) {
    var out = [];
    var cur = (current !== null && typeof current === "object") ? current : {};
    for (var i = 0; i < SERVICE_FIELDS.length; i++) {
        var name = SERVICE_FIELDS[i];
        var v = s[name];
        if (name === "features") {
            if (!sameFeatures(cur.features, v))
                out.push({ name: name, value: v.slice() });
        } else if (name === "view") {
            if (!_sameView(cur.view, v))
                out.push({ name: name, value: { x: v.x, y: v.y, zoom: v.zoom, w: v.w, h: v.h } });
        } else if (cur[name] !== v) {
            out.push({ name: name, value: v });
        }
    }
    return out;
}

// The optional feature a command needs ("" for the base, and for anything else): its verb's.
var VERB_FEATURES = {
    "forget": "forget",
    "save": "save",
    "presses": "presses",
    "settings": "settings",
    "set": "settings",
    "binds": "binds",
    "windows": "windows",
    "show": "show",
    "name": "names"
};

function commandFeature(cmd) {
    if (typeof cmd !== "string" || !cmd.startsWith("toile "))
        return "";
    var verb = cmd.slice(6).split(" ")[0];
    return Object.prototype.hasOwnProperty.call(VERB_FEATURES, verb) ? VERB_FEATURES[verb] : "";
}

// The reply to "toile hello 1". Anything else ("unknown request" without toile, an error) is null.
function parseHello(text) {
    var o = _json(text, HELLO_MAX);
    if (!_isObject(o) || o.proto !== PROTO)
        return null;
    // "fullscreen" (retours-3) is absent from an older toile's reply: not in a fullscreen then.
    if (o.fullscreen !== undefined && !_isBit(o.fullscreen))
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
        fullscreen: o.fullscreen === 1,
        place: o.place,
        places: o.places,
        monitor: o.monitor,
        build: _build(o.build),
        features: _features(o.features)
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

// r9: a scene window's "a", its Hyprland address exactly as toile prints it ("0x" and 1 to 16
// lowercase hex digits, as `hyprctl clients` does); "" (no address) for anything else, and for a
// toile older than r9, which sends none: the window is then matched by its order.
var RE_SCENE_ADDRESS = /^0x[0-9a-f]{1,16}$/;

function sceneAddress(v) {
    return typeof v === "string" && RE_SCENE_ADDRESS.test(v) ? v : "";
}

// The reply to "toile scene": a fresh object holding only the known keys, or null. Unknown keys
// are ignored (a newer toile may add some).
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
        // "name" (retours-7, feature `names`): absent from an older toile's scene, "" unnamed.
        places.push({ n: p.n, x: cam.x, y: cam.y, zoom: cam.zoom, name: nameText(p.name) });
    }
    var windows = [];
    for (var j = 0; j < o.windows.length; j++) {
        var w = o.windows[j];
        if (!_isObject(w) || !_isNum(w.x) || !_isNum(w.y) || !_isNum(w.w) || !_isNum(w.h)
            || !_isBit(w.f) || !_isBit(w.m))
            return null;
        windows.push({ x: w.x, y: w.y, w: w.w, h: w.h, f: w.f === 1, m: w.m === 1, a: sceneAddress(w.a) });
    }
    return { serial: o.serial, view: view, target: target, current: o.current, places: places, windows: windows };
}

// retours-7: the workspaces' names (feature `names`; « lieux » before: the canvas' saved places).
// `toile name <n> <text>` -> "ok" | "error: empty place" | "error: bad name": the text is the rest
// of the line, 1 to NAME_MAX characters once cleaned; no text clears the name. toile keeps it with
// its state, `forget` drops it, `scene` gives each place's "name" and a change posts `scene`.
// A name comes from the user (here or through hyprctl): it is cleaned the same way both ways, kept
// as plain text only, never markup.
var NAME_MAX = 32;               // characters (code points)

// toile's cleaning of a name (plugin/src/hud_proto.hpp cleanPlaceName), code point by code point:
// C0, DEL, C1 and the Unicode space separators become a space; line separators, direction marks,
// invisible characters and noncharacters go; a variation selector stays only right after a kept
// character.
function _nameSpace(cp) {
    return cp < 0x20 || (cp >= 0x7f && cp <= 0x9f) || cp === 0xa0 || cp === 0x1680 || (cp >= 0x2000 && cp <= 0x200a)
        || cp === 0x202f || cp === 0x205f || cp === 0x3000;
}

function _nameDrop(cp) {
    return cp === 0x2028 || cp === 0x2029 || cp === 0x200e || cp === 0x200f || cp === 0x061c
        || (cp >= 0x202a && cp <= 0x202e) || (cp >= 0x2066 && cp <= 0x2069)
        || cp === 0x00ad || cp === 0x034f || cp === 0x115f || cp === 0x1160 || cp === 0x17b4 || cp === 0x17b5
        || (cp >= 0x180b && cp <= 0x180f) || (cp >= 0x200b && cp <= 0x200d) || (cp >= 0x2060 && cp <= 0x2064)
        || (cp >= 0x206a && cp <= 0x206f) || cp === 0x3164 || cp === 0xfeff || cp === 0xffa0
        || (cp >= 0xfff9 && cp <= 0xfffb) || (cp >= 0x1d173 && cp <= 0x1d17a) || (cp >= 0xe0000 && cp <= 0xe007f)
        || (cp >= 0xfdd0 && cp <= 0xfdef) || (cp & 0xfffe) === 0xfffe;
}

function _nameSelector(cp) {
    return (cp >= 0xfe00 && cp <= 0xfe0f) || (cp >= 0xe0100 && cp <= 0xe01ef);
}

// A name as the user typed it, cleaned as toile cleans it (above); lone surrogates (invalid in
// UTF-8) go too; runs of spaces become one, ends trimmed. Not cut: a caller checks the length.
// Anything but a string is "".
function cleanName(v) {
    if (typeof v !== "string")
        return "";
    var out = "";
    for (var i = 0; i < v.length; i++) {
        var c = v.charCodeAt(i);
        var cp = c;
        var ch = v.charAt(i);
        if (c >= 0xd800 && c <= 0xdbff) {
            var d = i + 1 < v.length ? v.charCodeAt(i + 1) : 0;
            if (!(d >= 0xdc00 && d <= 0xdfff))
                continue;
            cp = 0x10000 + ((c - 0xd800) << 10) + (d - 0xdc00);
            ch = v.charAt(i) + v.charAt(i + 1);
            i++;
        } else if (c >= 0xdc00 && c <= 0xdfff) {
            continue;
        }
        if (_nameSpace(cp))
            out += " ";
        else if (_nameSelector(cp)) {
            if (out.length > 0 && out.charAt(out.length - 1) !== " ")
                out += ch;
        } else if (!_nameDrop(cp))
            out += ch;
    }
    return out.replace(/ {2,}/g, " ").replace(/^ | $/g, "");
}

// Its length in characters (code points; a clean string has no lone surrogate).
function nameLength(s) {
    if (typeof s !== "string")
        return 0;
    var n = 0;
    for (var i = 0; i < s.length; i++) {
        var c = s.charCodeAt(i);
        if (!(c >= 0xdc00 && c <= 0xdfff))
            n++;
    }
    return n;
}

// A name to show (from toile's scene): cleaned, cut to NAME_MAX characters; "" for none.
function nameText(v) {
    var s = cleanName(v);
    if (nameLength(s) <= NAME_MAX)
        return s;
    var out = "";
    var n = 0;
    for (var i = 0; i < s.length && n < NAME_MAX; i++) {
        var c = s.charCodeAt(i);
        out += s.charAt(i);
        if (c >= 0xd800 && c <= 0xdbff && i + 1 < s.length) {
            out += s.charAt(i + 1);
            i++;
        }
        n++;
    }
    return out.trim();
}

// A field's text cut to `max` characters (NAME_MAX by default; code points, as toile counts them;
// a pair is never split), not cleaned: what a name field holds as it is typed.
function cutName(v, max) {
    if (typeof v !== "string")
        return "";
    var limit = (typeof max === "number" && max >= 0) ? max : NAME_MAX;
    var out = "";
    var n = 0;
    for (var i = 0; i < v.length && n < limit; i++) {
        var c = v.charCodeAt(i);
        out += v.charAt(i);
        if (c >= 0xd800 && c <= 0xdbff && i + 1 < v.length) {
            var d = v.charCodeAt(i + 1);
            if (d >= 0xdc00 && d <= 0xdfff) {
                out += v.charAt(i + 1);
                i++;
            }
        }
        n++;
    }
    return out;
}

// What the capsule says when toile refuses a name (its reply; null: no answer), short, in the
// OS's language.
var NAME_REFUSAL_MS = 3000;

function nameRefusal(reply, lang) {
    var fr = lang !== "en";
    if (reply === "error: empty place")
        return fr ? "Espace vide : rien à nommer" : "Empty workspace: nothing to name";
    if (reply === "error: bad name")
        return fr ? "Nom refusé" : "Name refused";
    return fr ? "Renommage impossible" : "Could not rename";
}

// Name workspace n (toile's `name <n> <text>`); a text empty once cleaned clears the name. null for
// a bad number, or a text longer than NAME_MAX once cleaned.
function cmdName(n, text) {
    if (!_place(n) || (text !== undefined && text !== null && typeof text !== "string"))
        return null;
    var s = cleanName(typeof text === "string" ? text : "");
    if (s === "")
        return "toile name " + n;
    if (nameLength(s) > NAME_MAX)
        return null;
    return "toile name " + n + " " + s;
}

// Is cmd one cmdName builds (ToileIpc lets only these through with a text outside its charset)?
function isNameCommand(cmd) {
    if (typeof cmd !== "string")
        return false;
    var m = /^toile name ([1-9])(?: ([\s\S]*))?$/.exec(cmd);
    if (m === null)
        return false;
    if (m[2] === undefined)
        return true;
    return m[2] !== "" && m[2] === cleanName(m[2]) && nameLength(m[2]) <= NAME_MAX;
}

// The scene's names, by place: index n - 1, "" unnamed (PLACE_COUNT entries).
function placeNames(scene) {
    var out = [];
    for (var i = 0; i < PLACE_COUNT; i++)
        out.push("");
    if (scene && Array.isArray(scene.places)) {
        for (var j = 0; j < scene.places.length; j++) {
            var p = scene.places[j];
            if (p && _place(p.n) && typeof p.name === "string")
                out[p.n - 1] = p.name;
        }
    }
    return out;
}

// The names of the places still saved in `mask` (bit n - 1); the others "" (forgotten: toile drops
// the name with the place). A malformed mask keeps none.
function namesInMask(names, mask) {
    var m = (typeof mask === "number" && Number.isInteger(mask) && mask >= 0 && mask <= PLACES_MASK_MAX) ? mask : 0;
    var out = [];
    for (var i = 0; i < PLACE_COUNT; i++) {
        var v = Array.isArray(names) && typeof names[i] === "string" ? names[i] : "";
        out.push((m & (1 << i)) !== 0 ? v : "");
    }
    return out;
}

// Same names in the same order (the service then keeps its list: no change signal).
function sameNames(a, b) {
    return sameFeatures(a, b);
}

// What a workspace is called on screen, in the OS's language (lang.js: "fr" or "en"): its name
// after its number ("3 · Mails"), else « Espace 3 » / "Workspace 3".
function placeTitle(n, lang) {
    return (lang === "fr" ? "Espace " : "Workspace ") + n;
}

function placeLabel(n, name, lang) {
    return (typeof name === "string" && name !== "") ? n + " · " + name : placeTitle(n, lang);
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

// retours-4 (task L): the session's windows for the Alt + Tab switcher, and showing one.
// `toile windows` -> one JSON line, most recently used first:
//   [{"address":"0x...","class":"...","title":"...","canvas":true|false,"place":n|0}...]
// `toile show <address>` -> "ok" | "error: unknown window": focus it and, on the canvas, glide the
// camera to it.
// Titles and classes come from any client: kept as plain text only (control characters dropped,
// bounded), never markup.
var WINDOWS_TEXT_MAX = 262144;
var WINDOWS_MAX = 256;
var WINDOW_TEXT_MAX = 256;
var RE_ADDRESS = /^0x[0-9a-fA-F]{1,16}$/;

// A Hyprland window address ("0x" and 1 to 16 hex digits), lowercased; null for anything else.
function windowAddress(a) {
    return (typeof a === "string" && RE_ADDRESS.test(a)) ? a.toLowerCase() : null;
}

function _plain(v) {
    if (typeof v !== "string")
        return "";
    return v.replace(/[\x00-\x1f\x7f]/g, " ").slice(0, WINDOW_TEXT_MAX);
}

function cmdWindows() {
    return "toile windows";
}

function cmdShow(address) {
    var a = windowAddress(address);
    return a === null ? null : "toile show " + a;
}

// The reply to "toile windows": [{address, cls, title, canvas, place}], in toile's order, or null
// for a reply that is not a JSON array (an error, no toile). An entry without a valid address, or
// one seen already, is dropped; at most WINDOWS_MAX are kept.
function parseWindows(text) {
    var o = _json(text, WINDOWS_TEXT_MAX);
    if (!Array.isArray(o))
        return null;
    var out = [];
    var seen = {};
    for (var i = 0; i < o.length && out.length < WINDOWS_MAX; i++) {
        var w = o[i];
        if (!_isObject(w))
            continue;
        var a = windowAddress(w.address);
        if (a === null || seen[a] === true)
            continue;
        seen[a] = true;
        out.push({
            address: a,
            cls: _plain(w["class"]),
            title: _plain(w.title),
            canvas: w.canvas === true || w.canvas === 1,
            place: _isInt(w.place, 0, PLACE_COUNT) ? w.place : 0
        });
    }
    return out;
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
        fullscreen: false,      // a canvas window in Hyprland's real fullscreen
        fullscreenMs: 0,        // the last change's transition time (0: instant)
        currentPlace: 0,
        placesMask: 0,
        monitor: "",
        view: { x: 0, y: 0, zoom: 1, w: 0, h: 0 },
        sceneSerial: 0,
        build: "",              // hello's "build" ("" unknown)
        features: []            // hello's "features" ([] an older toile's: the base only)
    };
}

function _copy(s) {
    return {
        available: s.available,
        active: s.active,
        maximized: s.maximized,
        overview: s.overview,
        fullscreen: s.fullscreen,
        fullscreenMs: s.fullscreenMs,
        currentPlace: s.currentPlace,
        placesMask: s.placesMask,
        monitor: s.monitor,
        view: { x: s.view.x, y: s.view.y, zoom: s.view.zoom, w: s.view.w, h: s.view.h },
        sceneSerial: s.sceneSerial,
        build: s.build,
        features: s.features.slice()
    };
}

function applyHello(state, hello) {
    var s = _copy(state);
    if (hello === null || hello === undefined) {
        // toile gone: no canvas window can hold the screen any more.
        s.available = false;
        s.fullscreen = false;
        s.fullscreenMs = 0;
        s.build = "";
        s.features = [];
        return s;
    }
    s.available = true;
    s.build = typeof hello.build === "string" ? hello.build : "";
    s.features = Array.isArray(hello.features) ? hello.features.slice() : [];
    s.active = hello.active;
    s.maximized = hello.maximized;
    s.overview = hello.overview;
    // A snapshot, not a transition: what it changes lands at once.
    if (s.fullscreen !== (hello.fullscreen === true))
        s.fullscreenMs = 0;
    s.fullscreen = hello.fullscreen === true;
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
    case "fullscreen":
        s.fullscreen = ev.on;
        s.fullscreenMs = ev.ms;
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

// The event socket was lost: events may be missed, among them the end of a fullscreen. The HUD
// must never stay hidden on a stale claim: fullscreen off, at once (the next hello restores it).
function clearFullscreen(state) {
    var s = _copy(state);
    s.fullscreen = false;
    s.fullscreenMs = 0;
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

// The bar's place pills: 9 entries, `saved` from the mask's bit n-1, `current` for place `current`.
// A malformed mask or current gives no saved and no current place (fail closed).
function placesPills(mask, current) {
    var m = (typeof mask === "number" && Number.isInteger(mask) && mask >= 0 && mask <= PLACES_MASK_MAX) ? mask : 0;
    var c = _place(current) ? current : 0;
    var out = [];
    for (var n = 1; n <= PLACE_COUNT; n++)
        out.push({ n: n, saved: (m & (1 << (n - 1))) !== 0, current: n === c });
    return out;
}

// The bar's place dots: one per saved place in the order of their numbers, then a "here" dot
// (n 0) when the view is on no saved place. `shown` says which dots are present; the absent ones
// stay in the list (all PLACE_COUNT + 1 slots, so their delegates live on and can morph out).
// `current` marks the accented dot: the saved current place, else "here". A malformed mask or
// current gives no place and the "here" dot (fail closed).
// During toile's overview (`overview` true) the view is on no place and is not one either: the
// saved places' dots only, none accented, no "here".
function placeDots(mask, current, overview) {
    var inOverview = overview === true;
    var pills = placesPills(mask, current);
    var onPlace = false;
    var out = [];
    for (var i = 0; i < pills.length; i++) {
        var q = pills[i];
        var cur = !inOverview && q.saved && q.current;
        onPlace = onPlace || cur;
        out.push({ n: q.n, here: false, saved: q.saved, shown: q.saved, current: cur });
    }
    var here = !inOverview && !onPlace;
    out.push({ n: 0, here: true, saved: false, shown: here, current: here });
    return out;
}

function cmdGoto(n) {
    return _place(n) ? "toile goto " + n : null;
}

function cmdPlace(n, cx, cy) {
    if (!_place(n) || !isCoord(cx) || !isCoord(cy))
        return null;
    return "toile place " + n + " " + _fixed(cx, 3) + " " + _fixed(cy, 3);
}

// Save place n (toile's `save <n> <cx> <cy>`): created or replaced, the view at the zoom aimed at
// centred on the canvas point (cx, cy). toile answers "ok" and posts `place` with the new mask.
function cmdSave(n, cx, cy) {
    if (!_place(n) || !isCoord(cx) || !isCoord(cy))
        return null;
    return "toile save " + n + " " + _fixed(cx, 3) + " " + _fixed(cy, 3);
}

// Ask toile for `press` events (on) for its 60 s lease, renewed by asking again, or stop them.
function cmdPresses(on) {
    return "toile presses " + (on === true ? "1" : "0");
}

// Forget saved place n (toile's `forget <n>`): toile drops it from its saved state and sends
// `place` with the new mask.
function cmdForget(n) {
    return _place(n) ? "toile forget " + n : null;
}

// Service logic, kept pure so that node can test it. The QML only does the I/O and the timers.

// Events read while a hello reply is on its way, bounded (the oldest drops).
function holdEvent(held, ev) {
    return pushNotice(held, ev, HELD_EVENTS_MAX);
}

// The hello reply, then the held events in order: a newer event wins over the reply, and an older
// one ends on the value the reply already holds (the reply includes every event before it).
function replayHello(state, hello, held) {
    var s = applyHello(state, hello);
    if (Array.isArray(held)) {
        for (var i = 0; i < held.length; i++)
            s = applyEvent(s, held[i]);
    }
    return s;
}

// Info notices: queued with the capsule's duration, shown one at a time while the OSD is free.
function queueInfo(queue, text, ms) {
    return pushNotice(queue, { text: String(text), ms: noticeMs(ms) }, NOTICE_QUEUE_MAX);
}

// -> {queue, item}: item is the notice to show now, or null (OSD busy, or nothing waiting).
function drainInfo(queue, osdBusy) {
    var q = Array.isArray(queue) ? queue.slice() : [];
    if (osdBusy || q.length === 0)
        return { queue: q, item: null };
    var item = q.shift();
    return { queue: q, item: item };
}

// Scene refresh, single-flight: at most one request in flight and one more afterwards.
// flight = {busy, dirty}. sceneAsk -> {flight, send}; sceneDone -> {flight, again}.
function sceneIdle() {
    return { busy: false, dirty: false };
}

function sceneAsk(flight) {
    if (flight.busy)
        return { flight: { busy: true, dirty: true }, send: false };
    return { flight: { busy: true, dirty: false }, send: true };
}

function sceneDone(flight) {
    return { flight: sceneIdle(), again: flight.dirty === true };
}

// Watch lease. A renewal is "done" only once toile answered ok.
function watchNeedsRenew(watchers, nowMs, lastOkMs, pending) {
    return watchers > 0 && !pending && !(nowMs - lastOkMs <= WATCH_STALE_MS);
}

// The delay of the next one-shot renewal: null when nobody watches (no timer at all).
function watchRenewDelay(watchers, ok) {
    if (!(watchers > 0))
        return null;
    return ok ? WATCH_RENEW_MS : WATCH_RETRY_MS;
}

// Bounded retry delays (reconnect, hello): 0.25 s doubling to 16 s, 8 tries, then null.
function backoffMs(tries) {
    if (typeof tries !== "number" || !(tries >= 0) || tries >= BACKOFF_TRIES)
        return null;
    return Math.min(BACKOFF_MAX_MS, BACKOFF_FIRST_MS * Math.pow(2, Math.floor(tries)));
}

// A connection that stayed up this long earns a fresh set of tries; one that accepts and closes
// at once does not, so the cap still holds.
function reconnectTries(tries, upMs) {
    return (upMs >= STABLE_CONNECTION_MS) ? 0 : tries;
}

// ToileIpc's failure reasons: only these are worth a retry. "closed" (Hyprland closed without a
// line, e.g. "unknown request": no toile) is not.
function isTransient(reason) {
    return reason === "busy" || reason === "timeout" || reason === "error";
}
