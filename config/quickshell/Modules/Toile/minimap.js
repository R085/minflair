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
var LONG_PRESS_MS = 500;       // a press held still this long opens the context menu
var GRID_PX = 24;              // the grid's lines are 24 to 48 map pixels apart
var GRID_LINES_MAX = 256;      // per direction: a bound, never reached by a sane map
var LARGE_FRACTION = 0.45;     // the enlarged map: at most 45 % of the screen's width and height
var FLARE_GROW = 48;           // the flares grow over the morph's first 48 px past the seed
var OWN_REST_GUARD_MS = 150;   // a rest this soon after a camera request from the map: not its end
var GRAB_SETTLE_MS = 300;      // the keyboard handed back this soon after the menu's grab: not a click
var OWN_START_MS = 250;        // a camera request from the map that moved nothing by then: no motion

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

// retours-4 L2: where a place's view is on the screen while toile's camera is `view` (the overview
// zooms out on the canvas): the canvas rectangle the place shows (its camera at its zoom, over a
// view of the same size), through the current camera, in screen pixels. null when either is not
// usable.
function placeOnScreen(place, view) {
    var v = viewRect(view);
    if (v === null || place === null || typeof place !== "object" || !_num(place.x) || !_num(place.y)
        || !_num(place.zoom) || !(place.zoom > 0))
        return null;
    var z = view.zoom;
    var r = { x: (place.x - view.x) * z, y: (place.y - view.y) * z,
              w: view.w * z / place.zoom, h: view.h * z / place.zoom };
    return _rect(r) ? r : null;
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

// The fit `f` moved by (dx, dy) map pixels: a map whose content lies `dx`, `dy` from its origin.
function shiftFit(f, dx, dy) {
    var x = _num(dx) ? dx : 0;
    var y = _num(dy) ? dy : 0;
    return { s: f.s, ox: f.ox + x, oy: f.oy + y };
}

// The grid's level for a fit of scale s (map pixels per canvas unit): lines every `step` canvas
// units (a power of two), `step * s` in [px, 2 px) map pixels apart. Every other line (odd
// multiples of step) is drawn at `fade`, 0 just before those lines merge into the next level
// (zooming out) and 1 just after they split from it (zooming in): no line ever pops.
function gridLevel(s, px) {
    var g = _num(px) && px > 0 ? px : GRID_PX;
    if (!_num(s) || !(s > 0))
        return { step: 1, fade: 0 };
    var k = Math.ceil(Math.log(g / s) / Math.LN2);
    if (!_num(k))
        return { step: 1, fade: 0 };
    var step = Math.pow(2, k);
    var p = step * s;
    if (p < g) {            // a rounding of log2 at an exact power
        step *= 2;
        p *= 2;
    }
    return { step: step, fade: Math.max(0, Math.min(1, (p - g) / g)) };
}

// The grid lines of one direction between the map pixels lo and hi: line m lies at map pixel
// m * step * s + o; {first: the first m, count}. At most GRID_LINES_MAX.
function gridRange(o, s, step, lo, hi) {
    var d = s * step;
    if (!_num(o) || !_num(d) || !(d > 0) || !_num(lo) || !_num(hi) || hi < lo)
        return { first: 0, count: 0 };
    var first = Math.ceil((lo - o) / d);
    var last = Math.floor((hi - o) / d);
    if (!_num(first) || !_num(last) || last < first)
        return { first: 0, count: 0 };
    return { first: first, count: Math.min(GRID_LINES_MAX, last - first + 1) };
}

// The enlarged map on a screen of w x h: the map's aspect, at most LARGE_FRACTION of the
// screen's width and height, never smaller than the normal map. Whole pixels.
function largeSize(w, h) {
    var sw = _num(w) && w > 0 ? w : 0;
    var sh = _num(h) && h > 0 ? h : 0;
    var aspect = MAP_W / MAP_H;
    var mw = Math.min(sw * LARGE_FRACTION, sh * LARGE_FRACTION * aspect);
    if (!(mw > MAP_W))
        return { w: MAP_W, h: MAP_H };
    return { w: Math.round(mw), h: Math.round(mw / aspect) };
}

// How grown the concave flares are for a surface of w x h born from a seed of seedW x seedH:
// 0 on the seed, 1 once FLARE_GROW pixels larger in both directions.
function flareGrowth(w, h, seedW, seedH) {
    if (!_num(w) || !_num(h))
        return 0;
    var g = Math.min(w - (_num(seedW) ? seedW : 0), h - (_num(seedH) ? seedH : 0)) / FLARE_GROW;
    return Math.max(0, Math.min(1, g));
}

// While the map changes size, anchored at its bottom-right corner (bx, by): the rectangle both
// sizes fit in (the larger of each), so every frame lies inside it; `r` (the surface's own mask,
// or null) is kept inside too. null when nothing.
function resizeMask(r, bx, by, fromW, fromH, toW, toH) {
    var w = Math.max(_num(fromW) ? fromW : 0, _num(toW) ? toW : 0);
    var h = Math.max(_num(fromH) ? fromH : 0, _num(toH) ? toH : 0);
    var box = _num(bx) && _num(by) && w > 0 && h > 0 ? { x: bx - w, y: by - h, w: w, h: h } : null;
    if (box === null)
        return _rect(r) ? { x: r.x, y: r.y, w: r.w, h: r.h } : null;
    return _rect(r) && r.w > 0 && r.h > 0 ? _union(box, r) : box;
}

// The context menu's top-left corner: at the pointer (x, y), moved to lie whole inside the map's
// panel [lo, w - m] x [lo, h - m] (m a margin) when it can; the panel's corner when it cannot.
function menuAt(x, y, menuW, menuH, w, h, lo, m) {
    var a = _num(lo) ? lo : 0;
    var g = _num(m) ? m : 0;
    var px = _num(x) ? x : 0;
    var py = _num(y) ? y : 0;
    var x0 = a + g;
    var y0 = a + g;
    var x1 = (_num(w) ? w : 0) - g - (_num(menuW) ? menuW : 0);
    var y1 = (_num(h) ? h : 0) - g - (_num(menuH) ? menuH : 0);
    return { x: Math.max(x0, Math.min(x1, px)), y: Math.max(y0, Math.min(y1, py)) };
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

// The saved places' mask (bit n-1 for place n) from a scene's places, 0 when none.
function placesMask(places) {
    var m = 0;
    if (!Array.isArray(places))
        return 0;
    for (var i = 0; i < places.length; i++) {
        var n = places[i] ? places[i].n : 0;
        if (typeof n === "number" && n >= 1 && n <= 9 && Math.floor(n) === n)
            m |= 1 << (n - 1);
    }
    return m;
}

// The lowest free place number (1 to 9) in a saved places' mask, 0 when all nine are taken (or
// the mask is not a usable number).
function freePlace(mask) {
    if (typeof mask !== "number" || !isFinite(mask) || mask < 0 || Math.floor(mask) !== mask)
        return 0;
    for (var n = 1; n <= 9; n++) {
        if ((mask & (1 << (n - 1))) === 0)
            return n;
    }
    return 0;
}

// A held map has no grab (toile routes every gesture natively under a seat grab): it learns of a
// "click elsewhere" from what such a click causes, and folds (dismiss) on:
//   "windowInactive"  the shell's window lost the keyboard (it takes it on demand, by a click on
//                     the map): a click on a window. Not within GRAB_SETTLE_MS after the menu's
//                     grab ended, when Hyprland hands the keyboard back by itself;
//   "windowActivated" Hyprland focused a window (a click on one, even when the shell never had
//                     the keyboard). Not while a camera motion the map started is under way
//                     (toile may focus on its way);
//   "viewMoved"       the camera moves and the map did not ask (a pan, a swipe, a pinch on the
//                     canvas);
//   "press"           toile saw a pointer press go to no layer surface (a window, the active one
//                     included, the empty canvas, the frame's band): `toile>>press`, leased only
//                     while the map is held. The one sign that never misses a click elsewhere.
// None counts with the pointer on the map or a drag on it, nor ("windowActivated", "viewMoved",
// "press") during a camera motion the map started.
// ctx: {sinceMenuMs (since the menu closed; Infinity if never), ownMotion, hovered, dragging}.
function dismissOn(ev, ctx) {
    var c = ctx || {};
    if (c.hovered === true || c.dragging === true)
        return false;
    switch (ev) {
    case "windowInactive":
        return !(_num(c.sinceMenuMs) && c.sinceMenuMs >= 0 && c.sinceMenuMs < GRAB_SETTLE_MS);
    case "windowActivated":
    case "viewMoved":
    case "press":
        return c.ownMotion !== true;
    default:
        return false;
    }
}

// Is a camera motion the map started still under way? `flag` is set by its request and cleared at
// a rest; `moved` says a moving `view` came since. A request that moved nothing within
// OWN_START_MS (a centre where the camera is, a zoom at its bound, a refusal) never rests: it no
// longer counts then. Read when needed, no timer.
function ownMotionNow(flag, moved, sinceRequestMs) {
    if (flag !== true)
        return false;
    if (moved === true)
        return true;
    return _num(sinceRequestMs) && sinceRequestMs >= 0 && sinceRequestMs < OWN_START_MS;
}

// Is the camera's motion still the map's at a rest, `sinceRequestMs` after the map's last camera
// request? A rest that close may be the previous command's, arriving after the next was sent.
function ownMotionAfterRest(sinceRequestMs) {
    return _num(sinceRequestMs) && sinceRequestMs >= 0 && sinceRequestMs < OWN_REST_GUARD_MS;
}

// A grid line's inset at both ends, inside a panel with rounded corners of radius r: the line lies
// `d` from the nearest edge across it; within r of that edge it stops at the corner's arc.
function gridInset(d, r) {
    if (!_num(d) || !_num(r) || !(r > 0) || d >= r)
        return 0;
    var dd = Math.max(0, d);
    var k = r - dd;
    return r - Math.sqrt(Math.max(0, r * r - k * k));
}

// When the map shows. Modes:
//   "closed";
//   "peek"     shown by resting in the corner: folds LEAVE_MS after the pointer left it (never
//              during a drag: the host holds the timer);
//   "held"     a peek or a flash the map was used in (it moved the camera, moved a pin, opened
//              its menu, changed size): stays until a click elsewhere or Escape ("dismiss"), MOD +
//              X, or a sidebar or drawer;
//   "overview" shown by toile's overview: folds when the overview ends, unless hovered (using
//              the map does not change that);
//   "flash"    shown FLASH_MS after a change of place, when it was closed;
//   "pinned"   MOD + X: stays until MOD + X.
// Events: "dwell", "leave" (the leave timer fired), "overview1", "overview0", "place" (to n > 0),
// "flashEnd", "toggle" (hud,minimap), "used" (a request from the map), "dismiss" (a click
// elsewhere, Escape), "pin" / "unpin" (its menu), "block" (a sidebar or drawer opened: it takes
// the screen, a pinned map stays), "deny" (toile gone, another screen, fullscreen, the shell not
// in convex mode). ctx: {hovered, blocked (a sidebar or drawer is open)}.
function nextMode(mode, ev, ctx) {
    var hovered = !!(ctx && ctx.hovered);
    var blocked = !!(ctx && ctx.blocked);
    switch (ev) {
    case "deny":
        return "closed";
    case "toggle":
        // A held map is already kept: MOD + X puts it away, as it does a pinned one.
        return mode === "pinned" || mode === "held" ? "closed" : "pinned";
    case "used":
        return mode === "peek" || mode === "flash" ? "held" : mode;
    case "dismiss":
        return mode === "held" ? "closed" : mode;
    case "pin":
        return mode === "closed" ? mode : "pinned";
    case "unpin":
        return mode === "pinned" ? "held" : mode;
    case "dwell":
        if (blocked)
            return mode;
        return mode === "closed" || mode === "flash" ? "peek" : mode;
    case "leave":
        return mode === "peek" && !hovered ? "closed" : mode;
    case "overview1":
        if (blocked && mode === "closed")
            return mode;
        return mode === "pinned" || mode === "held" ? mode : "overview";
    case "overview0":
        if (mode === "pinned" || mode === "closed" || mode === "held")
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

// Two rectangles {x, y, w, h} / two fits {s, ox, oy} with the same numbers (null: never the same).
function sameRect(a, b) {
    return a !== null && a !== undefined && b !== null && b !== undefined
        && a.x === b.x && a.y === b.y && a.w === b.w && a.h === b.h;
}

function sameFit(a, b) {
    return a !== null && a !== undefined && b !== null && b !== undefined
        && a.s === b.s && a.ox === b.ox && a.oy === b.oy;
}

// ---- r9: the scene's windows keyed by their address
// toile (r9) gives each scene window its Hyprland address ("a", checked by toile_proto.js
// parseScene; "" without). A window's row in the map is kept by that key, so its rectangle keeps
// its identity whatever the order: it glides from its own last box, a new window appears, a
// closed one goes. A window without an address (a toile older than r9) is keyed by its place in
// the list ("#<index>"), which is the order matching of before: rows by order, never a glide.
var RE_KEY_ADDRESS = /^0x[0-9a-f]{1,16}$/;

function keyIsAddress(key) {
    return typeof key === "string" && RE_KEY_ADDRESS.test(key);
}

// One key per window, in order, all distinct: its address, else (none, or one already taken)
// "#<index>".
function windowKeys(windows) {
    var keys = [];
    var seen = Object.create(null);
    var list = Array.isArray(windows) ? windows : [];
    for (var i = 0; i < list.length; i++) {
        var a = list[i] ? list[i].a : undefined;
        var key = keyIsAddress(a) && !seen[a] ? a : "#" + i;
        seen[key] = true;
        keys.push(key);
    }
    return keys;
}

// The steps that turn the rows keyed `from` into the rows keyed `to` (both lists of distinct
// keys), keeping every row whose key stays: {op: "remove", at}, then {op: "move", from, to} and
// {op: "insert", at} (the row of to[at]), each read on the rows as the steps before left them
// (ListModel.remove, move and insert, which keep the delegates of the rows they move). Rows by
// order ("#<index>" keys) give what order matching gave: the rows past the new count removed,
// the new ones added at the end, no move. O(n²) at worst for n <= 256 rows, once per scene.
function syncPlan(from, to) {
    var ops = [];
    var wanted = Object.create(null);
    for (var i = 0; i < to.length; i++)
        wanted[to[i]] = true;
    var rows = [];
    for (var j = from.length - 1; j >= 0; j--) {
        if (wanted[from[j]] !== true)
            ops.push({ op: "remove", at: j });
    }
    for (var k = 0; k < from.length; k++) {
        if (wanted[from[k]] === true)
            rows.push(from[k]);
    }
    for (var n = 0; n < to.length; n++) {
        if (rows[n] === to[n])
            continue;
        var at = rows.indexOf(to[n], n + 1);
        if (at >= 0) {
            ops.push({ op: "move", from: at, to: n });
            rows.splice(at, 1);
        } else {
            ops.push({ op: "insert", at: n });
        }
        rows.splice(n, 0, to[n]);
    }
    return ops;
}

// The box at t (0..1) of a glide from box a to box b.
function lerpRect(a, b, t) {
    return { x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t, w: a.w + (b.w - a.w) * t, h: a.h + (b.h - a.h) * t };
}

// The map's texts in the OS's language (lang.js: "fr" or "en"; French by default), short and verb
// first. The workspaces (« espaces de travail », retours-7) were « lieux » before.
var TEXTS = {
    "goto": ["Aller ici", "Go here"],
    "rename": ["Renommer", "Rename"],
    "forget": ["Supprimer l'espace", "Delete workspace"],
    "forgetConfirm": ["Confirmer la suppression", "Confirm delete"],
    "save": ["Enregistrer un espace ici", "Save a workspace here"],
    "full": ["9 espaces déjà pris", "all 9 in use"],
    "enlarge": ["Agrandir la carte", "Enlarge map"],
    "shrink": ["Réduire la carte", "Shrink map"],
    "pin": ["Épingler la carte", "Pin map"],
    "unpin": ["Détacher la carte", "Unpin map"],
    "outdated": ["demande un toile plus récent", "needs a newer toile"],
    "nameHint": ["↵ valider · Échap annuler", "↵ save · Esc cancel"]
};

function text(key, lang) {
    var t = TEXTS[key];
    if (t === undefined)
        return "";
    return lang === "en" ? t[1] : t[0];
}
