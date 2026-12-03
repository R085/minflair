.pragma library
// The convex HUD in several Top layers instead of one full-screen layer (perf audit n° 3): the
// pure half of Core/Components/HudLayer.qml and HudLayerState.qml (tests/toile/hud_layer.test.mjs).
//
// Each layer is only as large as what it draws, so that Hyprland composites a few small surfaces
// on every frame of the camera instead of the whole screen. A layer's size follows an envelope (a
// rectangle of the screen, in logical pixels), rounded up to STEP so that small changes of content
// never resize it; it grows at once and shrinks only at rest, and a folded layer is 1 px.
//
// Two facts of Hyprland 0.57.2 measured in toile's bench (split T0) rule how sizes change:
//   - without the `no_anim` layer rule, a resize is animated: the buffer is stretched over the
//     new box for several frames (toile's session declares that rule for these names);
//   - even then, the frame that carries the new size still shows the previous buffer, stretched
//     or squeezed into the new box. A layer therefore draws nothing until it has the size it
//     asked for (`isSized`): it resizes only while its content is invisible (grow at the start of
//     a morph out of nothing, shrink at rest once folded), and a host whose content changes size
//     while it shows asks for its largest size for as long as it shows.
//
// Their stacking is fixed by toile's session (lua/toile/session.lua, `order`: larger is lower),
// never by the order Quickshell creates them in: `orderVerdict` checks it at load
// (HudOrderCheck.qml).
//
// Top-level declarations are `var` and `function` only (tests/toile/load_qmljs.mjs).

// The room the drawer's layer keeps while it shows (ConvexPanels, decision 13): the largest box any
// of its five panels takes ({w, h}, logical pixels, without the band and the edge's margin), as
// measured in the bench; one shown larger (another version of a panel) widens it for the session.
var DRAWER_ROOM = { w: 1072, h: 640 };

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

// Sizes are rounded up to this many logical pixels.
var STEP = 16;
// Cut lines between two layers that draw one shape (the frame's bands): a multiple of this many
// logical pixels, a whole number of physical pixels at the scales 1, 1.25, 1.5, 1.75 and 2.
var CUT = 4;

// The edges a layer is anchored to, and which of its sizes the envelope sets. "bottom-center" is
// anchored to the bottom edge alone: the compositor centres it across (layer-shell), so it is as
// wide as the envelope's farthest side from the screen's middle, twice.
var EDGES = {
    "left": { left: true, top: true, bottom: true },
    "right": { right: true, top: true, bottom: true },
    "bottom": { bottom: true, left: true, right: true },
    "bottom-center": { bottom: true },
    "top": { top: true, left: true, right: true },
    "bottom-right": { bottom: true, right: true },
    "top-left": { top: true, left: true }
};

function _num(v) {
    return typeof v === "number" && isFinite(v) ? v : 0;
}

function _rect(r) {
    if (!r || typeof r !== "object")
        return null;
    var w = _num(r.w), h = _num(r.h);
    if (w <= 0 || h <= 0)
        return null;
    return { x: _num(r.x), y: _num(r.y), w: w, h: h };
}

// The smallest multiple of `step` (default STEP) that is >= v; 0 for v <= 0.
function ceilTo(v, step) {
    var s = step > 0 ? step : STEP;
    var n = _num(v);
    return n <= 0 ? 0 : Math.ceil(n / s - 1e-9) * s;
}

// The cut line nearest to v (a multiple of CUT).
function snapCut(v) {
    return Math.round(_num(v) / CUT) * CUT;
}

// The union of two rectangles ({x, y, w, h}); null ones and empty ones count for nothing.
function union(a, b) {
    var p = _rect(a), q = _rect(b);
    if (!p)
        return q;
    if (!q)
        return p;
    var x = Math.min(p.x, q.x), y = Math.min(p.y, q.y);
    return { x: x, y: y, w: Math.max(p.x + p.w, q.x + q.w) - x, h: Math.max(p.y + p.h, q.y + q.h) - y };
}

// What a layer must hold: the union of `rects` (an array; null entries are skipped), grown by
// `margin` on every side (an edge's light shadow, a shadow's blur), or null when nothing shows.
function envelope(rects, margin) {
    var u = null;
    for (var i = 0; rects && i < rects.length; i++)
        u = union(u, rects[i]);
    if (!u)
        return null;
    var m = Math.max(0, _num(margin));
    return { x: u.x - m, y: u.y - m, w: u.w + 2 * m, h: u.h + 2 * m };
}

// The size a layer anchored to `edge` asks for to hold `env` on a screen of `screen` ({w, h}):
// along an anchored pair of edges the screen's size; across, from its anchor to the envelope's far
// side, rounded up to STEP, never past the screen. Folded (no envelope): 1 px across.
function sizeFor(edge, env, screen) {
    var e = EDGES[edge] || EDGES["top-left"];
    var sw = Math.max(1, Math.round(_num(screen && screen.w)));
    var sh = Math.max(1, Math.round(_num(screen && screen.h)));
    var r = _rect(env);
    var w, h;
    if (e.left && e.right)
        w = sw;
    else if (!r)
        w = 1;
    else if (e.right)
        w = ceilTo(sw - r.x);
    else if (!e.left)
        w = _centred(r, sw);
    else
        w = ceilTo(r.x + r.w);
    if (e.top && e.bottom)
        h = sh;
    else if (!r)
        h = 1;
    else if (e.bottom)
        h = ceilTo(sh - r.y);
    else
        h = ceilTo(r.y + r.h);
    return { w: Math.max(1, Math.min(sw, w)), h: Math.max(1, Math.min(sh, h)) };
}

// The width of a layer centred across a screen sw wide that holds r: twice r's farthest side from
// the middle, rounded up to STEP, then one more pixel if needed so that the screen's width and the
// layer's have the same parity (its place, (sw - w) / 2, a whole pixel).
function _centred(r, sw) {
    var half = Math.max(sw / 2 - r.x, r.x + r.w - sw / 2, 0);
    var w = ceilTo(2 * half);
    if (w >= sw)
        return sw;
    return (sw - w) % 2 === 0 ? w : w + 1;
}

// The convex frame in four Top layers (split T6), its one path (ConvexFrameBezel) drawn in each and
// cut by each one's box, edge to edge (an overlap would draw the frame's alpha, or its shadow,
// twice): the top band (Minflair's `quickshell` layer, with the bar and its capsule: from the top
// edge down to `top`, more while the capsule or the bubbles need it), the side bands
// (`minflair-frame-left` / `-right`: `side` wide, from `top` down to `bottom` above the screen's
// bottom edge) and the bottom band (`minflair-frame-bottom`: `bottom` high, the whole width).
// o: {bezel, bar (the frame's top edge at rest: the bar's height), radius (the inner corners'),
// overlap (FrameCurve.OVERLAP), shadow (the room a shadow takes past what casts it: 0 without
// Hyprland's)}. The inner corners lie whole in the top and the bottom bands, as do the shadows they
// cast; the side bands hold their band and its shadow. Each cut is a multiple of CUT (whole
// physical pixels at the usual scales); the top one a multiple of STEP too, the top band's height
// at rest (the size it asks for is rounded up to STEP: it then meets the side bands exactly).
// Returns {top, bottom, side}.
function frameCuts(o) {
    var b = Math.max(0, _num(o && o.bezel)), bar = Math.max(0, _num(o && o.bar));
    var corner = Math.max(0, _num(o && o.radius)) + Math.max(0, _num(o && o.overlap));
    var shadow = Math.max(0, _num(o && o.shadow));
    var down = Math.max(corner, shadow);
    return {
        top: ceilTo(ceilTo(bar + down, CUT), STEP),
        bottom: ceilTo(b + down, CUT),
        side: ceilTo(b + shadow, CUT)
    };
}

// The layer's top-left corner on the screen, for its size and its anchors.
function origin(edge, size, screen) {
    var e = EDGES[edge] || EDGES["top-left"];
    var sw = _num(screen && screen.w), sh = _num(screen && screen.h);
    var w = _num(size && size.w);
    return {
        x: (e.right && !e.left) ? sw - w : ((!e.left && !e.right) ? (sw - w) / 2 : 0),
        y: (e.bottom && !e.top) ? sh - _num(size && size.h) : 0
    };
}

// The next size of a layer that is `current` and wants `wanted`: it grows at once (the same pass
// as the start of its content's motion), and shrinks only `atRest` (its content folded or still).
function nextSize(current, wanted, atRest) {
    var c = current || { w: 1, h: 1 }, t = wanted || { w: 1, h: 1 };
    if (atRest)
        return { w: t.w, h: t.h };
    return { w: Math.max(c.w, t.w), h: Math.max(c.h, t.h) };
}

// The window has the size it asked for: only then does it draw (the frame that carries a new size
// shows the previous buffer stretched into it). Within a pixel: on a fractional scale the
// compositor may round a logical size the other way (1002.67 asked as 1003, given as 1002).
function isSized(asked, width, height) {
    return !!asked && Math.abs(_num(width) - asked.w) <= 1 && Math.abs(_num(height) - asked.h) <= 1;
}

// A rectangle of the screen in the layer's own pixels, whole and rounded outwards, cut to the
// layer: {x, y, w, h}, all 0 when nothing is left (an input mask's region).
function localRegion(rect, layerOrigin, size) {
    var r = _rect(rect);
    var none = { x: 0, y: 0, w: 0, h: 0 };
    if (!r || !size)
        return none;
    var ox = _num(layerOrigin && layerOrigin.x), oy = _num(layerOrigin && layerOrigin.y);
    var x0 = Math.max(0, Math.floor(r.x - ox)), y0 = Math.max(0, Math.floor(r.y - oy));
    var x1 = Math.min(_num(size.w), Math.ceil(r.x + r.w - ox)), y1 = Math.min(_num(size.h), Math.ceil(r.y + r.h - oy));
    if (x1 <= x0 || y1 <= y0)
        return none;
    return { x: x0, y: y0, w: x1 - x0, h: y1 - y0 };
}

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

// A panel's morph held by its layer's gate (ConvexBottomHost, the drawer; SidebarWindow does the same
// in place): s = {open (the panel is wanted), gate (its layer has its size), morphOpen (the morph is
// asked open), shown (the morph shows something), visible (the panel is held up)}. Returns the next
// {morphOpen, visible, folded (fold done now: hand back once)}. Opening waits for the gate; closing
// never waits; a gate that drops while it shows changes nothing; closed while the gate still held
// it, nothing ever showed: folded at once, handed back once.
function gateStep(s) {
    var st = s || {};
    var out = { morphOpen: st.morphOpen === true, visible: st.visible === true, folded: false };
    if (st.open === true) {
        if (st.gate === true)
            out.morphOpen = true;
    } else if (st.morphOpen === true || st.shown === true) {
        out.morphOpen = false;
    } else if (st.visible === true) {
        out.visible = false;
        out.folded = true;
    }
    return out;
}

// Which of the HUD's layers owns the keyboard (HudFocus.owner): the one whose panel opened last
// among those that take it. `open` lists the open widgets, the last opened last
// (AppState.activeWidgetsList); s: {focus: the drawer's widgets (AppState.focusWidgets), drawer:
// the drawer shows, minimap: the minimap wants the keyboard on demand}. "menu" (the start menu),
// "drawer" (its widget's field), "capsule" (the capsule's mini launcher), "minimap", or "".
function keyboardOwner(open, s) {
    var list = Array.isArray(open) ? open : [];
    var st = s || {};
    var focus = Array.isArray(st.focus) ? st.focus : [];
    for (var i = list.length - 1; i >= 0; i--) {
        var id = list[i];
        if (id === "dashboard")
            return "menu";
        if (id === "capsule")
            return "capsule";
        if (st.drawer && focus.indexOf(id) !== -1)
            return "drawer";
    }
    return st.minimap ? "minimap" : "";
}

// The short notice when the order is wrong in toile's session (its rules missing).
function orderNotice(lang) {
    return lang === "fr" ? "Règles des couches absentes" : "Layer rules missing";
}
