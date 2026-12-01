.pragma library
// toile's own settings and binds, as the HUD reads them (retours-4 protocol, plugin/src/hud_proto.hpp):
//   "toile settings"           -> one JSON line: [{"key","type":"bool|num|enum","value","default","min","max",
//                                 "step","choices":[…],"label","help","group"}…]
//   "toile set <key> <value>"  -> "ok" | "error: unknown key" | "error: bad value"
//   "toile binds"              -> one JSON line: [{"group","keys","action","gesture"}…]
// and the event `toile>>settings` (no field) when a value changes (toile_proto.js parses it).
//
// Pure (no Qt, no QML type): node tests it (tests/toile/toile_prefs.test.mjs). The labels, helps and
// groups are toile's, in French: the HUD shows them as they come, as plain text, without knowing
// the keys. Everything is checked here, entry by entry: a malformed entry is left out, the rest
// shows. A command is built only from a key and a value that pass these checks, so that nothing
// else can ever reach the request socket (ToileIpc checks the charset again).
//
// Top-level declarations are `var` and `function` only: tests/toile/load_qmljs.mjs reads them as
// properties of a vm context.

var SETTINGS_MAX = 32768;        // bytes of the `settings` reply
var SETTINGS_COUNT_MAX = 64;
var BINDS_MAX = 65536;           // bytes of the `binds` reply
var BINDS_COUNT_MAX = 256;
var LABEL_MAX = 80;
var HELP_MAX = 280;
var GROUP_MAX = 48;
var CHOICES_MAX = 16;
var KEYS_MAX = 120;
var ACTION_MAX = 160;
var DECIMALS_MAX = 4;
var NUM_ABS_MAX = 1e6;
var DEFAULT_GROUP = "Général";
var BINDS_GROUP = "Toile";

// A key or an enum value goes on the request socket as one word: lowercase ASCII, digits, '_', '.',
// '-' (ToileIpc accepts no other byte).
var RE_KEY = /^[a-z][a-z0-9_.-]{0,47}$/;
var RE_WORD = /^[a-z0-9][a-z0-9_.-]{0,31}$/;
var RE_CONTROL = /[\x00-\x1f\x7f]/g;

function _json(text, max) {
    if (typeof text !== "string" || text.length === 0 || text.length > max)
        return null;
    try {
        return JSON.parse(text);
    } catch (e) {
        return null;
    }
}

function _isObject(v) {
    return v !== null && typeof v === "object" && !Array.isArray(v);
}

function _num(v) {
    return typeof v === "number" && isFinite(v) && Math.abs(v) <= NUM_ABS_MAX;
}

// Plain text for the UI: control characters become spaces, then trimmed and cut.
function text(v, max) {
    if (typeof v !== "string")
        return "";
    var s = v.replace(RE_CONTROL, " ").trim();
    return s.length > max ? s.slice(0, max) : s;
}

function _bool(v) {
    if (v === true || v === 1)
        return true;
    if (v === false || v === 0)
        return false;
    return null;
}

// The digits a step needs (0.05 -> 2, 1 -> 0, 0.25 -> 2), at most DECIMALS_MAX.
function stepDecimals(step) {
    if (!_num(step) || step <= 0)
        return 0;
    for (var d = 0; d < DECIMALS_MAX; d++) {
        var scaled = step * Math.pow(10, d);
        if (Math.abs(scaled - Math.round(scaled)) < 1e-9)
            return d;
    }
    return DECIMALS_MAX;
}

function _choice(c) {
    var value, label;
    if (typeof c === "string") {
        value = c;
        label = c;
    } else if (_isObject(c) && typeof c.value === "string") {
        value = c.value;
        label = typeof c.label === "string" && c.label.length > 0 ? c.label : c.value;
    } else {
        return null;
    }
    if (value.length === 0 || value.length > 64)
        return null;
    var shown = text(label, LABEL_MAX);
    // A value the socket cannot carry is shown, never sent.
    return { value: value, label: shown.length > 0 ? shown : value, sendable: RE_WORD.test(value) };
}

// One entry of the `settings` reply, or null when it is malformed.
function parseSetting(o) {
    if (!_isObject(o) || typeof o.key !== "string" || !RE_KEY.test(o.key))
        return null;
    var s = {
        key: o.key,
        type: o.type,
        label: text(o.label, LABEL_MAX),
        help: text(o.help, HELP_MAX),
        group: text(o.group, GROUP_MAX)
    };
    if (s.label.length === 0)
        s.label = o.key;
    if (s.group.length === 0)
        s.group = DEFAULT_GROUP;
    switch (o.type) {
    case "bool": {
        var v = _bool(o.value);
        var d = _bool(o["default"]);
        if (v === null)
            return null;
        s.value = v;
        s.def = d === null ? v : d;
        return s;
    }
    case "num": {
        if (!_num(o.value) || !_num(o.min) || !_num(o.max) || !(o.min < o.max))
            return null;
        var step = (_num(o.step) && o.step > 0) ? o.step : (o.max - o.min) / 100;
        s.min = o.min;
        s.max = o.max;
        s.step = step;
        s.decimals = stepDecimals(step);
        s.value = o.value;
        s.def = _num(o["default"]) ? o["default"] : o.value;
        return s;
    }
    case "enum": {
        if (!Array.isArray(o.choices) || o.choices.length < 1 || o.choices.length > CHOICES_MAX || typeof o.value !== "string")
            return null;
        var choices = [];
        var seen = {};
        for (var i = 0; i < o.choices.length; i++) {
            var c = _choice(o.choices[i]);
            if (c === null || seen[c.value] === true)
                return null;
            seen[c.value] = true;
            choices.push(c);
        }
        if (seen[o.value] !== true)
            return null;
        s.choices = choices;
        s.value = o.value;
        s.def = (typeof o["default"] === "string" && seen[o["default"]] === true) ? o["default"] : o.value;
        return s;
    }
    default:
        return null;
    }
}

// The `settings` reply: the well-formed entries in toile's order (a repeated key keeps its first
// entry), or null when the reply is not a JSON array at all (an older toile: "unknown request").
function parseSettings(reply) {
    var a = _json(reply, SETTINGS_MAX);
    if (!Array.isArray(a))
        return null;
    var out = [];
    var keys = {};
    for (var i = 0; i < a.length && out.length < SETTINGS_COUNT_MAX; i++) {
        var s = parseSetting(a[i]);
        if (s === null || keys[s.key] === true)
            continue;
        keys[s.key] = true;
        out.push(s);
    }
    return out;
}

// The settings by group, groups in the order of their first entry: [{group, items}].
function groupSettings(list) {
    var groups = [];
    var at = {};
    if (!Array.isArray(list))
        return groups;
    for (var i = 0; i < list.length; i++) {
        var s = list[i];
        if (!s || typeof s.group !== "string")
            continue;
        if (at[s.group] === undefined) {
            at[s.group] = groups.length;
            groups.push({ group: s.group, items: [] });
        }
        groups[at[s.group]].items.push(s);
    }
    return groups;
}

// The groups' layout alone, as a string: [{group, keys:[…]}] with each key's type. It changes only
// when toile's list of settings does, not when a value does, so that a view built from it is not
// rebuilt at each value (a string binding notifies only when it differs).
function layout(list) {
    var groups = groupSettings(list);
    var out = [];
    for (var i = 0; i < groups.length; i++) {
        var keys = [];
        var types = [];
        for (var j = 0; j < groups[i].items.length; j++) {
            keys.push(groups[i].items[j].key);
            types.push(groups[i].items[j].type);
        }
        out.push({ group: groups[i].group, keys: keys, types: types });
    }
    return JSON.stringify(out);
}

function _fixed(v, digits) {
    var t = v.toFixed(digits);
    return /^-0(\.0+)?$/.test(t) ? t.slice(1) : t;
}

// A num value on the setting's grid: clamped to [min, max], snapped to min + k * step.
function snap(setting, v) {
    if (!setting || setting.type !== "num" || typeof v !== "number" || !isFinite(v))
        return null;
    var x = Math.max(setting.min, Math.min(setting.max, v));
    var k = Math.round((x - setting.min) / setting.step);
    x = Math.max(setting.min, Math.min(setting.max, setting.min + k * setting.step));
    return Number(_fixed(x, setting.decimals));
}

// The wire form of a value for this setting, or null when it is refused: a bool is 1 or 0 (as every
// flag of the protocol), a num a plain decimal on the setting's grid, an enum one of its choices.
function encodeValue(setting, v) {
    if (!setting || typeof setting.key !== "string" || !RE_KEY.test(setting.key))
        return null;
    switch (setting.type) {
    case "bool":
        return v === true ? "1" : (v === false ? "0" : null);
    case "num": {
        var x = snap(setting, v);
        return x === null ? null : _fixed(x, setting.decimals);
    }
    case "enum": {
        if (typeof v !== "string" || !RE_WORD.test(v) || !Array.isArray(setting.choices))
            return null;
        for (var i = 0; i < setting.choices.length; i++) {
            if (setting.choices[i].value === v)
                return v;
        }
        return null;
    }
    default:
        return null;
    }
}

function cmdSettings() {
    return "toile settings";
}

function cmdBinds() {
    return "toile binds";
}

// "toile set <key> <value>", or null when the value is refused.
function cmdSet(setting, v) {
    var w = encodeValue(setting, v);
    return w === null ? null : "toile set " + setting.key + " " + w;
}

// The list with one setting's value replaced (a new array: QML sees the change), or the same list
// when the key is not in it.
function withValue(list, key, v) {
    if (!Array.isArray(list))
        return list;
    var out = [];
    var found = false;
    for (var i = 0; i < list.length; i++) {
        var s = list[i];
        if (s && s.key === key) {
            var c = {};
            for (var k in s)
                c[k] = s[k];
            c.value = v;
            out.push(c);
            found = true;
        } else {
            out.push(s);
        }
    }
    return found ? out : list;
}

function findSetting(list, key) {
    if (!Array.isArray(list))
        return null;
    for (var i = 0; i < list.length; i++) {
        if (list[i] && list[i].key === key)
            return list[i];
    }
    return null;
}

// The value equals the default (a num within half a step).
function isDefault(setting) {
    if (!setting)
        return true;
    if (setting.type === "num")
        return Math.abs(setting.value - setting.def) < setting.step / 2;
    return setting.value === setting.def;
}

// The `binds` reply: [{group, keys, action, gesture}] in toile's order, the entries with an action
// and keys or a gesture; null when the reply is not a JSON array.
function parseBinds(reply) {
    var a = _json(reply, BINDS_MAX);
    if (!Array.isArray(a))
        return null;
    var out = [];
    for (var i = 0; i < a.length && out.length < BINDS_COUNT_MAX; i++) {
        var o = a[i];
        if (!_isObject(o))
            continue;
        var b = {
            group: text(o.group, GROUP_MAX),
            keys: text(o.keys, KEYS_MAX),
            action: text(o.action, ACTION_MAX),
            gesture: text(o.gesture, KEYS_MAX)
        };
        if (b.action.length === 0 || (b.keys.length === 0 && b.gesture.length === 0))
            continue;
        if (b.group.length === 0)
            b.group = BINDS_GROUP;
        out.push(b);
    }
    return out;
}
