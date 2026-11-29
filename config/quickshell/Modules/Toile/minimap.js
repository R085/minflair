.pragma library

// The pure half of toile's minimap (Minimap.qml / MinimapHost.qml): the world, its fit in the
// map, the conversions between the map and the canvas, the throttle and the open/close rules.
// No Qt, no QML type: tested by node (tests/toile/minimap.test.mjs).
//
// Coordinates: the canvas is toile's plane (window boxes, cameras' top-left corners), the map is
// the minimap's own pixels (0..288, 0..180). A camera is {x, y, zoom}: its top-left corner in the
// canvas and its zoom; with a view size {w, h} in screen pixels it shows w / zoom x h / zoom.

var MAP_W = 288;
var MAP_H = 180;
var MAP_PAD = 12;              // inner margin of the map, in map pixels
var WORLD_MARGIN = 0.08;       // the world is the content plus 8 % of its size on each side
var SEND_MS = 33;              // at most one camera command per 33 ms (toile's view rate)
var VIEW_MS = 33;              // toile sends `view` at most every 33 ms while the camera moves
var WINDOW_MIN_W = 3;
var WINDOW_MIN_H = 3;
var CAMERA_MIN_W = 10;
var CAMERA_MIN_H = 6;
var PIN_SIZE = 14;
var CORNER = 8;                // the active corner
var COORD_MAX = 1e7;           // toile refuses any coordinate beyond
var ZOOM_STEP = 1.1;           // one wheel notch
var WHEEL_NOTCH = 120;         // angleDelta of one notch
var ZOOM_FACTOR_MIN = 0.25;    // toile's bounds for the zoom verb's factor
var ZOOM_FACTOR_MAX = 4;
var SCROLL_ZOOM_PER_PX = 0.005;   // a two-finger scroll's zoom, as on toile's canvas (gesture.hpp)
var HELD_SETTLE_MS = 300;      // a dragged camera waits at most this long for toile's view
var LEAVE_MS = 400;            // pointer out of a peek -> it folds
var FLASH_MS = 1200;           // shown after a change of place

function _num(v) {
    return typeof v === "number" && isFinite(v);
}

// A usable rectangle: finite, its far edges too, and a size >= 0.
function _rect(r) {
    return r !== null && typeof r === "object" && _num(r.x) && _num(r.y) && _num(r.w) && _num(r.h)
        && r.w >= 0 && r.h >= 0 && _num(r.x + r.w) && _num(r.y + r.h);
}

function _union(a, b) {
    if (a === null)
        return { x: b.x, y: b.y, w: b.w, h: b.h };
    var x0 = Math.min(a.x, b.x);
    var y0 = Math.min(a.y, b.y);
    var x1 = Math.max(a.x + a.w, b.x + b.w);
    var y1 = Math.max(a.y + a.h, b.y + b.h);
    return { x: x0, y: y0, w: x1 - x0, h: y1 - y0 };
}

// The canvas rectangle a camera shows, or null (no view yet: size 0, or a bad zoom).
function viewRect(view) {
    if (view === null || typeof view !== "object" || !_num(view.zoom) || !(view.zoom > 0)
        || !_num(view.w) || !_num(view.h) || !(view.w > 0) || !(view.h > 0))
        return null;
    var r = { x: view.x, y: view.y, w: view.w / view.zoom, h: view.h / view.zoom };
    return _rect(r) ? r : null;
}

// The canvas point at the centre of a place's view, for a view of viewW x viewH screen pixels.
function placeCentre(place, viewW, viewH) {
    if (place === null || typeof place !== "object" || !_num(place.x) || !_num(place.y)
        || !_num(place.zoom) || !(place.zoom > 0))
        return null;
    var w = _num(viewW) && viewW > 0 ? viewW : 0;
    var h = _num(viewH) && viewH > 0 ? viewH : 0;
    var c = { x: place.x + w / (2 * place.zoom), y: place.y + h / (2 * place.zoom) };
    return _num(c.x) && _num(c.y) ? c : null;
}

function viewCentre(view) {
    var r = viewRect(view);
    return r === null ? null : { x: r.x + r.w / 2, y: r.y + r.h / 2 };
}

// The canvas point a wheel or pinch zoom is anchored on: the view's centre, so the camera's
// centre does not move while zooming (toile's `zoom` keeps the given point fixed on screen).
// null when the view is unknown.
function zoomAnchor(view) {
    var c = viewCentre(view);
    return c === null ? null : canvasPoint(c);
}

// The camera a centre command leads to: the same zoom, `centre` in the middle of the view.
function cameraAt(centre, zoom, viewW, viewH) {
    if (centre === null || !_num(centre.x) || !_num(centre.y) || !_num(zoom) || !(zoom > 0))
        return null;
    var w = _num(viewW) && viewW > 0 ? viewW : 0;
    var h = _num(viewH) && viewH > 0 ? viewH : 0;
    return { x: centre.x - w / (2 * zoom), y: centre.y - h / (2 * zoom), zoom: zoom };
}

// The zoom of the camera toile is heading for: a `center` keeps it (cameraTarget().zoom). At rest
// it is the view's; while moving, the target of a scene read during the move, else the target
// of the glide we asked for, else (nothing better known) the view's.
function targetZoom(viewZoom, moving, sceneTarget, glideTarget) {
    if (moving === true) {
        if (sceneTarget && _num(sceneTarget.zoom) && sceneTarget.zoom > 0)
            return sceneTarget.zoom;
        if (glideTarget && _num(glideTarget.zoom) && glideTarget.zoom > 0)
            return glideTarget.zoom;
    }
    return viewZoom;
}

// The world shown by the map: the union of the windows, the view and the places' pins, plus
// WORLD_MARGIN of its size on each side. While `moving`, it never gets smaller than `prev` (else
// the whole map shakes); at rest it fits the content again. Never null, always finite and at
// least 1 x 1.
function worldBounds(scene, view, prev, moving) {
    var b = null;
    var windows = scene && Array.isArray(scene.windows) ? scene.windows : [];
    for (var i = 0; i < windows.length; i++) {
        var w = windows[i];
        if (_rect(w) && w.w > 0 && w.h > 0)
            b = _union(b, w);
    }
    var v = viewRect(view);
    if (v !== null)
        b = _union(b, v);
    var places = scene && Array.isArray(scene.places) ? scene.places : [];
    for (var j = 0; j < places.length; j++) {
        var c = placeCentre(places[j], view ? view.w : 0, view ? view.h : 0);
        if (c !== null)
            b = _union(b, { x: c.x, y: c.y, w: 0, h: 0 });
    }
    if (b === null)
        b = { x: 0, y: 0, w: 0, h: 0 };
    var bw = Math.max(1, b.w);
    var bh = Math.max(1, b.h);
    var cx = b.x + b.w / 2;
    var cy = b.y + b.h / 2;
    var ww = bw * (1 + 2 * WORLD_MARGIN);
    var wh = bh * (1 + 2 * WORLD_MARGIN);
    var out = { x: cx - ww / 2, y: cy - wh / 2, w: ww, h: wh };
    if (!_rect(out))
        out = { x: -0.5, y: -0.5, w: 1, h: 1 };
    if (moving === true && _rect(prev) && prev.w > 0 && prev.h > 0)
        out = _union(out, prev);
    return out;
}

// How the world fits in a map of w x h with `pad` pixels inside: the scale s (map pixels per
// canvas unit) and the offset, world centred. map = canvas * s + o.
function fit(world, w, h, pad) {
    var p = _num(pad) && pad > 0 ? pad : 0;
    var iw = Math.max(1, (_num(w) ? w : MAP_W) - 2 * p);
    var ih = Math.max(1, (_num(h) ? h : MAP_H) - 2 * p);
    var wd = _rect(world) && world.w > 0 && world.h > 0 ? world : { x: -0.5, y: -0.5, w: 1, h: 1 };
    var s = Math.min(iw / wd.w, ih / wd.h);
    if (!_num(s) || !(s > 0))
        s = 1;
    var ox = p + (iw - wd.w * s) / 2 - wd.x * s;
    var oy = p + (ih - wd.h * s) / 2 - wd.y * s;
    if (!_num(ox) || !_num(oy))
        return { s: 1, ox: p + iw / 2, oy: p + ih / 2 };
    return { s: s, ox: ox, oy: oy };
}

function toMini(p, f) {
    return { x: p.x * f.s + f.ox, y: p.y * f.s + f.oy };
}

function toCanvas(p, f) {
    return { x: (p.x - f.ox) / f.s, y: (p.y - f.oy) / f.s };
}

function miniRect(r, f) {
    return { x: r.x * f.s + f.ox, y: r.y * f.s + f.oy, w: r.w * f.s, h: r.h * f.s };
}

// `r` grown about its centre to at least w x h (windows 3 x 3, the camera 10 x 6).
function minRect(r, w, h) {
    var nw = Math.max(w, r.w);
    var nh = Math.max(h, r.h);
    return { x: r.x - (nw - r.w) / 2, y: r.y - (nh - r.h) / 2, w: nw, h: nh };
}

// May a command go out now? At most one per `interval` ms (33 by default). A clock that is not
// a number never blocks.
function due(lastMs, nowMs, interval) {
    var iv = _num(interval) ? interval : SEND_MS;
    return !(nowMs - lastMs < iv);
}

function clampCoord(v) {
    if (!_num(v))
        return 0;
    return Math.max(-COORD_MAX, Math.min(COORD_MAX, v));
}

// A canvas point toile accepts (each coordinate within +-1e7).
function canvasPoint(p) {
    return { x: clampCoord(p.x), y: clampCoord(p.y) };
}

// The zoom factor of `steps` wheel notches (positive: closer), within toile's bounds.
function zoomFactor(steps) {
    if (!_num(steps))
        return 1;
    return Math.max(ZOOM_FACTOR_MIN, Math.min(ZOOM_FACTOR_MAX, Math.pow(ZOOM_STEP, steps)));
}

// A pinch's accumulated scale, within toile's bounds.
function clampFactor(f) {
    if (!_num(f) || !(f > 0))
        return 1;
    return Math.max(ZOOM_FACTOR_MIN, Math.min(ZOOM_FACTOR_MAX, f));
}

// Wheel notches out of an accumulated angleDelta: whole notches only (a high-resolution wheel
// sends 1/8 notches), the rest is kept.
function wheelSteps(acc, delta) {
    var a = (_num(acc) ? acc : 0) + (_num(delta) ? delta : 0);
    var steps = a >= 0 ? Math.floor(a / WHEEL_NOTCH) : -Math.floor(-a / WHEEL_NOTCH);
    return { steps: steps, acc: a - steps * WHEEL_NOTCH };
}

// A delta in the direction the hand moved: up (a wheel turned away, fingers moving up) is
// positive, whatever the system's natural scrolling (Qt's WheelEvent.inverted).
function handDelta(delta, inverted) {
    if (!_num(delta))
        return 0;
    return inverted === true ? -delta : delta;
}

// The zoom factor of a two-finger scroll step, from the fingers' motion UP in pixels (negative:
// down): exp(SCROLL_ZOOM_PER_PX * px), as toile zooms its canvas, within toile's bounds.
function scrollZoomFactor(fingersUpPx) {
    if (!_num(fingersUpPx))
        return 1;
    // Bounded before exp: a huge step would overflow to Infinity, not to the bound.
    var e = Math.max(-10, Math.min(10, SCROLL_ZOOM_PER_PX * fingersUpPx));
    return clampFactor(Math.exp(e));
}

// The camera centre (canvas) while dragging the map: the centre at the press, moved by the
// pointer's travel since the press, read in the fit `f`, the centre kept on the map (w x h). The
// view follows the pointer from wherever the press was: no jump at the first move.
function dragCentre(startCentre, from, to, f, w, h) {
    if (startCentre === null || !_num(startCentre.x) || !_num(startCentre.y) || !f || !_num(f.s) || !(f.s > 0))
        return null;
    var c = toMini(startCentre, f);
    var x = c.x + ((_num(to.x) ? to.x : 0) - (_num(from.x) ? from.x : 0));
    var y = c.y + ((_num(to.y) ? to.y : 0) - (_num(from.y) ? from.y : 0));
    var mw = _num(w) ? w : MAP_W;
    var mh = _num(h) ? h : MAP_H;
    x = Math.max(0, Math.min(mw, x));
    y = Math.max(0, Math.min(mh, y));
    return canvasPoint(toCanvas({ x: x, y: y }, f));
}

// The view a dragged camera is drawn with until toile shows it: the view's size, its centre at
// `centre`. null when the view is unknown.
function heldView(view, centre) {
    var r = viewRect(view);
    if (r === null || centre === null || !_num(centre.x) || !_num(centre.y))
        return null;
    return { x: centre.x - r.w / 2, y: centre.y - r.h / 2, zoom: view.zoom, w: view.w, h: view.h };
}

// Has toile's view caught up with a dragged camera: its centre within one map pixel of `centre`?
function heldReached(view, centre, s) {
    var c = viewCentre(view);
    if (c === null || centre === null || !_num(s) || !(s > 0))
        return true;
    return Math.abs(c.x - centre.x) * s < 1 && Math.abs(c.y - centre.y) * s < 1;
}

// The topmost window under the map point `p` (the scene lists the largest first, the map draws
// them in that order, so the smaller ones lie on top), or -1.
function hitWindow(windows, f, p) {
    if (!Array.isArray(windows))
        return -1;
    for (var i = windows.length - 1; i >= 0; i--) {
        var w = windows[i];
        if (!_rect(w) || !(w.w > 0) || !(w.h > 0))
            continue;
        var r = minRect(miniRect(w, f), WINDOW_MIN_W, WINDOW_MIN_H);
        if (p.x >= r.x && p.x < r.x + r.w && p.y >= r.y && p.y < r.y + r.h)
            return i;
    }
    return -1;
}

function inside(r, p) {
    return r !== null && p.x >= r.x && p.x < r.x + r.w && p.y >= r.y && p.y < r.y + r.h;
}

// The active corner of a screen of w x h: 8 x 8 (the frame is always shown).
function cornerRect(w, h) {
    return { x: w - CORNER, y: h - CORNER, w: CORNER, h: CORNER };
}

// The seed of the morph: the frame's inner bottom-right corner, a `size` x `size` square
// `inset` pixels from the screen's edges (the band's live thickness).
function seedRect(w, h, inset, size, r) {
    var e = _num(inset) && inset > 0 ? inset : 0;
    return { x: w - e - size, y: h - e - size, w: size, h: size, r: _num(r) ? r : 0 };
}

// The morph animates only while the map is allowed: denied, it folds at once.
function morphAnimates(durationFactor, allowed) {
    return allowed === true && _num(durationFactor) && durationFactor > 0;
}

// The mask region of a live surface: nothing at once when it is not allowed any more.
function liveRegion(r, allowed) {
    return allowed === true ? maskRegion(r) : null;
}

// An input-mask region from a rectangle: whole pixels, rounded outwards (every pixel the
// surface touches takes the input, never one more), or null.
function maskRegion(r) {
    if (!_rect(r) || !(r.w > 0) || !(r.h > 0))
        return null;
    var x0 = Math.floor(r.x);
    var y0 = Math.floor(r.y);
    return { x: x0, y: y0, w: Math.ceil(r.x + r.w) - x0, h: Math.ceil(r.y + r.h) - y0 };
}

// When the map shows. Modes:
//   "closed";
//   "peek"     shown by resting in the corner: folds LEAVE_MS after the pointer left it (never
//              during a drag: the host holds the timer);
//   "overview" shown by toile's overview: folds when the overview ends, unless hovered;
//   "flash"    shown FLASH_MS after a change of place, when it was closed;
//   "pinned"   MOD + X: stays until MOD + X.
// Events: "dwell", "leave" (the leave timer fired), "overview1", "overview0", "place" (to n > 0),
// "flashEnd", "toggle" (hud,minimap), "block" (a sidebar or drawer opened: it takes the screen,
// a pinned map stays), "deny" (toile gone, another screen, fullscreen, the shell not in convex
// mode). ctx: {hovered, blocked (a sidebar or drawer is open)}.
function nextMode(mode, ev, ctx) {
    var hovered = !!(ctx && ctx.hovered);
    var blocked = !!(ctx && ctx.blocked);
    switch (ev) {
    case "deny":
        return "closed";
    case "toggle":
        return mode === "pinned" ? "closed" : "pinned";
    case "dwell":
        if (blocked)
            return mode;
        return mode === "closed" || mode === "flash" ? "peek" : mode;
    case "leave":
        return mode === "peek" && !hovered ? "closed" : mode;
    case "overview1":
        if (blocked && mode === "closed")
            return mode;
        return mode === "pinned" ? mode : "overview";
    case "overview0":
        if (mode === "pinned" || mode === "closed")
            return mode;
        return hovered ? "peek" : "closed";
    case "place":
        return mode === "closed" && !blocked ? "flash" : mode;
    case "flashEnd":
        if (mode !== "flash")
            return mode;
        return hovered ? "peek" : "closed";
    case "block":
        return mode === "pinned" ? mode : "closed";
    default:
        return mode;
    }
}
