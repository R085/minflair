.pragma library
// The convex HUD in several Top layers instead of one full-screen layer (perf audit n° 3): the
// pure half of the split HUD's layers (tests/toile/hud_layer.test.mjs).
//
// Their stacking is fixed by toile's session (lua/toile/session.lua, `order`: larger is lower),
// never by the order Quickshell creates them in: `orderVerdict` checks it at load
// (Core/Components/HudOrderCheck.qml).
//
// Top-level declarations are `var` and `function` only (tests/toile/load_qmljs.mjs).

// The split HUD's layer names and their `order` (toile's session rules; 0: Minflair's own
// `quickshell` layers, on top). Bottom to top: the outside catcher, the panels and the minimap,
// the frame's bands.
var ORDER = {
    "minflair-outside": 40,
    "minflair-panel-left": 30,
    "minflair-panel-right": 30,
    "minflair-panel-bottom": 30,
    "minflair-minimap": 30,
    "minflair-frame-left": 20,
    "minflair-frame-right": 20,
    "minflair-frame-bottom": 20,
    "quickshell": 0
};

// The outside catcher's name: toile takes a middle drag, the wheel and two fingers there.
var OUTSIDE = "minflair-outside";

// `hyprctl -j layers` (its text) against ORDER: on each monitor, the HUD's Top layers (level 2),
// listed bottom to top as Hyprland stacks them, must have their `order` never going up.
// known: the catcher and a `quickshell` layer were both found on one monitor (otherwise nothing
// can be said: not yet mapped, or not the convex HUD); ok: known and in order.
function orderVerdict(text) {
    var data;
    try {
        data = JSON.parse(text);
    } catch (e) {
        return { known: false, ok: false };
    }
    if (!data || typeof data !== "object")
        return { known: false, ok: false };
    var known = false, ok = true;
    for (var mon in data) {
        var levels = data[mon] && data[mon].levels;
        var top = levels ? levels["2"] : null;
        if (!top || typeof top.length !== "number")
            continue;
        var last = Infinity, outside = false, shell = false;
        for (var i = 0; i < top.length; i++) {
            var ns = top[i] && top[i].namespace;
            if (!Object.prototype.hasOwnProperty.call(ORDER, ns))
                continue;
            outside = outside || ns === OUTSIDE;
            shell = shell || ns === "quickshell";
            if (ORDER[ns] > last)
                ok = false;
            last = ORDER[ns];
        }
        known = known || (outside && shell);
    }
    return { known: known, ok: known && ok };
}

// The short notice when the order is wrong in toile's session (its rules missing).
function orderNotice(lang) {
    return lang === "fr" ? "Règles des couches absentes" : "Layer rules missing";
}
