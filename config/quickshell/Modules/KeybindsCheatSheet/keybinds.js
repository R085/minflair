.pragma library
// The keybinds cheat sheet's Toile section and its sort (pure: tests/toile/keybinds.test.mjs).
//
// toile's `binds` reply ([{group, keys, action, gesture}], toile_prefs.js) becomes a section of the
// cheat sheet, in the shape KeybindsCheatSheet.processKeybindData gives Minflair's sections. toile
// replaces whatever the user's config bound on its keys (lua/toile/binds.lua): a Minflair entry
// whose every key combination toile binds is dead in a Toile session and is left out, so that no
// combination shows twice. The comparison works on normalized combinations ("ctrl+super+left"), from
// both spellings: Minflair's parsed keys (["Super", "Ctrl", "←"] and the description's "←→↑↓" or
// "1..0" suffix) and toile's text ("SUPER + CTRL + ←/→", "SUPER + 1..9"). A spelling not understood
// gives no combination, and the entry stays (never hidden on a guess).
//
// Top-level declarations are `var` and `function` only (tests/toile/load_qmljs.mjs).

var SECTION = "Toile";

var MODS = {
    // Not a bare "MOD": toile sends its real modifier, and MOD may be another key than SUPER.
    "super": "super", "mod4": "super", "win": "super", "logo": "super", "meta": "super", "mainmod": "super",
    "$mainmod": "super",
    "ctrl": "ctrl", "control": "ctrl", "ctl": "ctrl",
    "alt": "alt", "mod1": "alt",
    "shift": "shift", "maj": "shift"
};

var KEYS = {
    "←": "left", "left": "left", "gauche": "left",
    "→": "right", "right": "right", "droite": "right",
    "↑": "up", "up": "up", "haut": "up",
    "↓": "down", "down": "down", "bas": "down",
    "enter": "enter", "return": "enter", "entrée": "enter", "entree": "enter",
    "space": "space", "espace": "space",
    "tab": "tab", "tabulation": "tab",
    "esc": "escape", "escape": "escape", "échap": "escape", "echap": "escape",
    "lclick": "mouse:272", "mouse:272": "mouse:272", "clic gauche": "mouse:272",
    "rclick": "mouse:273", "mouse:273": "mouse:273", "clic droit": "mouse:273",
    "mouse:274": "mouse:274", "clic milieu": "mouse:274", "clic du milieu": "mouse:274", "middle click": "mouse:274",
    "scroll ↓": "wheel", "scroll ↑": "wheel", "mouse_down": "wheel", "mouse_up": "wheel", "molette": "wheel",
    "wheel": "wheel"
};

var ARROWS = ["left", "right", "up", "down"];
var ARROW_GROUPS = ["↕ ↔", "←→↑↓", "←↑→↓", "↑↓←→", "flèches", "fleches", "arrows", "les flèches"];

function _digits(a, b) {
    var out = [];
    // "1..0": the number row, 1 to 9 then 0.
    var last = (b === 0 && a > 0) ? 9 : b;
    for (var d = a; d <= last; d++)
        out.push(String(d));
    if (b === 0 && a > 0)
        out.push("0");
    return out;
}

// One token -> {mod} or {keys: [...]} or null (empty, a "+", a backward range).
function normToken(token) {
    if (typeof token !== "string")
        return null;
    var l = token.trim().toLowerCase().replace(/\s+/g, " ");
    if (l.length === 0)
        return null;
    if (MODS[l] !== undefined)
        return { mod: MODS[l] };
    if (KEYS[l] !== undefined)
        return { keys: [KEYS[l]] };
    if (ARROW_GROUPS.indexOf(l) !== -1)
        return { keys: ARROWS.slice() };
    var r = /^([0-9])\s*(?:\.\.|…|-|à)\s*([0-9])$/.exec(l);
    if (r !== null) {
        var a = Number(r[1]);
        var b = Number(r[2]);
        if (a <= b || (b === 0 && a > 0))
            return { keys: _digits(a, b) };
        return null;
    }
    var code = /^(?:digitcode\(([0-9])\)|code:(1[0-9]))$/.exec(l);
    if (code !== null) {
        if (code[1] !== undefined)
            return { keys: [code[1]] };
        var c = Number(code[2]);
        return { keys: [c === 19 ? "0" : String(c - 9)] };
    }
    // Any other key by its name (a character, F1, Print, "Vol ↑", "Play/Pause"…): it can only match
    // the same name.
    if (l.indexOf("+") === -1)
        return { keys: [l] };
    return null;
}

// Tokens of one combination -> its normalized combinations ("ctrl+super+left"), [] if a token is not
// understood or there is not exactly one key.
function combos(tokens) {
    var mods = [];
    var keyLists = [];
    for (var i = 0; i < tokens.length; i++) {
        var n = normToken(tokens[i]);
        if (n === null)
            return [];
        if (n.mod !== undefined) {
            if (mods.indexOf(n.mod) === -1)
                mods.push(n.mod);
        } else {
            keyLists.push(n.keys);
        }
    }
    if (keyLists.length !== 1)
        return [];
    mods.sort();
    var prefix = mods.length > 0 ? mods.join("+") + "+" : "";
    var out = [];
    for (var k = 0; k < keyLists[0].length; k++)
        out.push(prefix + keyLists[0][k]);
    return out;
}

// toile's text (lua/toile/binds.lua M.DOC, MOD made real), split into its alternatives:
// [{mods: [tokens], keys: [tokens], sep}]. Alternatives are separated by ", " (or " ou "), each a
// whole combination ("SUPER + CTRL + ↓, Échap": two); within one, "/" gives other keys with the
// same modifiers ("SUPER + CTRL + ← / →") or another whole combination ("SUPER + = / SUPER + )").
// `sep` is the separator before the alternative ("," or "/"; "" for the first).
function splitKeys(text) {
    if (typeof text !== "string" || text.trim().length === 0)
        return [];
    var groups = text.split(/\s*,\s*|\s+ou\s+/);
    var out = [];
    for (var g = 0; g < groups.length; g++) {
        var parts = groups[g].split(/\s*\/\s*/);
        var cur = null;
        for (var i = 0; i < parts.length; i++) {
            var tokens = parts[i].split(/\s*\+\s*/).map(function(t) { return t.trim(); }).filter(function(t) { return t.length > 0; });
            if (tokens.length === 0)
                continue;
            if (tokens.length === 1 && cur !== null) {
                cur.keys.push(tokens[0]);
            } else {
                cur = {
                    mods: tokens.slice(0, tokens.length - 1),
                    keys: [tokens[tokens.length - 1]],
                    sep: out.length === 0 ? "" : (cur === null ? "," : "/")
                };
                out.push(cur);
            }
        }
    }
    return out;
}

function toileCombos(text) {
    var out = [];
    var alts = splitKeys(text);
    for (var i = 0; i < alts.length; i++) {
        for (var k = 0; k < alts[i].keys.length; k++)
            out = out.concat(combos(alts[i].mods.concat([alts[i].keys[k]])));
    }
    return out;
}

// A Minflair entry as parse_keybinds.py gives it ({keys: [...], desc}), with the same reading of the
// description's suffixes as KeybindsCheatSheet.processKeybindData.
function minflairCombos(bind) {
    if (!bind || !Array.isArray(bind.keys) || bind.keys.length === 0 || typeof bind.desc !== "string")
        return [];
    var mods = bind.keys.slice(0, bind.keys.length - 1);
    var last = bind.keys[bind.keys.length - 1];
    var lasts = [last];
    if (/ ←→↑↓$/.test(bind.desc))
        lasts = ["←→↑↓"];
    else if (/ 1\.\.0$/.test(bind.desc))
        lasts = ["1..0"];
    else if (bind.desc === "Previous / Next Workspace")
        lasts = ["←", "→"];
    else if (bind.desc === "Scroll Through Workspaces")
        lasts = ["molette"];
    var out = [];
    for (var i = 0; i < lasts.length; i++)
        out = out.concat(combos(mods.concat([lasts[i]])));
    return out;
}

// Every combination toile binds, as a set ({combo: true}). Not the bare keys: toile names them for a
// context of its own (Échap, a click: in the overview), never in place of a bind of the config.
function toileSet(binds) {
    var set = {};
    if (!Array.isArray(binds))
        return set;
    for (var i = 0; i < binds.length; i++) {
        var c = toileCombos(binds[i] ? binds[i].keys : "");
        for (var k = 0; k < c.length; k++) {
            if (c[k].indexOf("+") !== -1)
                set[c[k]] = true;
        }
    }
    return set;
}

function _covered(bind, set) {
    var c = minflairCombos(bind);
    if (c.length === 0)
        return false;
    for (var i = 0; i < c.length; i++) {
        if (set[c[i]] !== true)
            return false;
    }
    return true;
}

// parse_keybinds.py's sections without the entries toile replaces; a subheader left with no entry
// and a section left empty go too. A new list; the input is left alone.
function dropCovered(sections, binds) {
    if (!Array.isArray(sections))
        return [];
    var set = toileSet(binds);
    var out = [];
    for (var i = 0; i < sections.length; i++) {
        var sec = sections[i];
        if (!sec || !Array.isArray(sec.binds))
            continue;
        var kept = [];
        for (var j = 0; j < sec.binds.length; j++) {
            var b = sec.binds[j];
            if (b && b.is_subheader) {
                kept.push(b);
                continue;
            }
            if (!_covered(b, set))
                kept.push(b);
        }
        // Subheaders with nothing under them.
        var tidy = [];
        for (var k = 0; k < kept.length; k++) {
            if (kept[k].is_subheader && (k + 1 >= kept.length || kept[k + 1].is_subheader))
                continue;
            tidy.push(kept[k]);
        }
        if (tidy.some(function(x) { return !x.is_subheader; }))
            out.push({ section: sec.section, binds: tidy });
    }
    return out;
}

// toile's text as the cheat sheet's key caps: [{text, isKey}].
function elements(text) {
    var alts = splitKeys(text);
    var out = [];
    for (var i = 0; i < alts.length; i++) {
        if (i > 0)
            out.push({ text: alts[i].sep, isKey: false });
        for (var m = 0; m < alts[i].mods.length; m++) {
            out.push({ text: alts[i].mods[m], isKey: true });
            out.push({ text: "+", isKey: false });
        }
        for (var k = 0; k < alts[i].keys.length; k++) {
            if (k > 0)
                out.push({ text: "/", isKey: false });
            out.push({ text: alts[i].keys[k], isKey: true });
        }
    }
    return out;
}

// toile's binds as one cheat-sheet section (processKeybindData's shape), by toile's groups in the
// order of their first entry; null when there is none.
function toileSection(binds) {
    if (!Array.isArray(binds) || binds.length === 0)
        return null;
    var groups = [];
    var at = {};
    for (var i = 0; i < binds.length; i++) {
        var b = binds[i];
        if (!b || typeof b.action !== "string")
            continue;
        var g = typeof b.group === "string" && b.group.length > 0 ? b.group : SECTION;
        if (at[g] === undefined) {
            at[g] = groups.length;
            groups.push({ name: g, items: [] });
        }
        groups[at[g]].items.push({
            uiElements: elements(b.keys),
            desc: b.action,
            gesture: typeof b.gesture === "string" ? b.gesture : ""
        });
    }
    var out = [];
    var count = 0;
    for (var j = 0; j < groups.length; j++) {
        out.push({ is_subheader: true, name: groups[j].name, uiElements: [], desc: "" });
        for (var k = 0; k < groups[j].items.length; k++) {
            out.push(groups[j].items[k]);
            count++;
        }
    }
    return count > 0 ? { section: SECTION, binds: out, bindCount: count } : null;
}
