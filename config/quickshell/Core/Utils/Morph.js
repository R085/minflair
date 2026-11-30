.pragma library
// The pure half of MorphSurface and EdgeMorph: interpolation, the three overlapping phases of a
// morph, its timeline as a small reducer, and where a panel born from the frame's edge starts, with
// no Qt and no QML type, so that node can test it (tests/toile/morph.test.mjs).
//
// A rectangle is {x, y, w, h, r} (r: corner radius). A corner is a Qt.Corner value: 0 top left,
// 1 top right, 2 bottom left, 3 bottom right (bit 0: right, bit 1: bottom).
//
// Top-level declarations are `var` and `function` only: tests/toile/load_qmljs.mjs reads them as
// properties of a vm context.

// The content's phases are points of the CONTAINER'S COURSE (its eased progress, `course`), not of
// the clock: the content and its surface follow the same timeline on the same curve, so that the
// content never trails its container (a phase on the linear clock under an OutQuint geometry showed
// the content only once the surface had done 92 % of its way).
var OUT_END = 0.3;          // the outgoing content is gone once the container has done 30 % of its way
var OUT_SCALE = 0.96;
var IN_START = 0.4;         // the incoming content shows over the last 60 % of the container's way
var IN_SCALE = 0.94;

function clamp01(v) {
    return v > 0 ? (v < 1 ? v : 1) : 0;     // NaN -> 0
}

function lerp(a, b, t) {
    return a + (b - a) * t;
}

// Where p is inside [from, to], as a fraction bounded to [0, 1]. An empty window is a step.
function phase(p, from, to) {
    if (!(to > from))
        return p >= to ? 1 : 0;
    return clamp01((p - from) / (to - from));
}

function rect(x, y, w, h, r) {
    return { x: x, y: y, w: w, h: h, r: r || 0 };
}

function copyRect(a) {
    return a ? rect(a.x, a.y, a.w, a.h, a.r) : null;
}

function mixRect(a, b, t) {
    return rect(lerp(a.x, b.x, t), lerp(a.y, b.y, t), lerp(a.w, b.w, t), lerp(a.h, b.h, t),
                lerp(a.r || 0, b.r || 0, t));
}

// The smallest rectangle holding both (either may be null); the larger radius.
function unionRect(a, b) {
    if (!a)
        return copyRect(b);
    if (!b)
        return copyRect(a);
    var x = Math.min(a.x, b.x);
    var y = Math.min(a.y, b.y);
    return rect(x, y, Math.max(a.x + a.w, b.x + b.w) - x, Math.max(a.y + a.h, b.y + b.h) - y,
                Math.max(a.r || 0, b.r || 0));
}

// The look of the content leaving at `course` (0..1, the container's eased progress): faded and
// shrunk to 0.96 over the first 30 % of the container's way.
function outgoing(course) {
    var q = phase(course, 0, OUT_END);
    return { opacity: 1 - q, scale: 1 - (1 - OUT_SCALE) * q };
}

// The look of the content arriving at `course`: from nothing at 0.94 to full size over the last
// 60 % of the container's way.
function incoming(course) {
    var q = phase(course, IN_START, 1);
    return { opacity: q, scale: IN_SCALE + (1 - IN_SCALE) * q };
}

// The same phases, starting from the look a slot had when the target changed mid-course (so a
// retarget never makes a content flash). With {1, 1} and {0, 0.94} they equal outgoing / incoming.
function outgoingFrom(course, start) {
    var q = phase(course, 0, OUT_END);
    return { opacity: start.opacity * (1 - q), scale: lerp(start.scale, OUT_SCALE, q) };
}

function incomingFrom(course, start) {
    var q = phase(course, IN_START, 1);
    return { opacity: lerp(start.opacity, 1, q), scale: lerp(start.scale, 1, q) };
}

// The rectangle of this size ({w, h[, r]}) whose corner `corner` stays where outer's is.
function anchoredRect(size, corner, outer) {
    var right = (corner & 1) !== 0;
    var bottom = (corner & 2) !== 0;
    return rect(right ? outer.x + outer.w - size.w : outer.x,
                bottom ? outer.y + outer.h - size.h : outer.y,
                size.w, size.h, size.r !== undefined ? size.r : outer.r);
}

// What the host puts in its window mask: the open rectangle from the start of an opening to the
// end of a closing, nothing when folded at rest.
function maskRect(openRect, key, busy) {
    return key !== "" || busy ? openRect : null;
}

// Qt's Easing.OutQuint (opening, switching) and Easing.OutCubic (closing into the seed).
function ease(p, opening) {
    var t = 1 - clamp01(p);
    return opening ? 1 - t * t * t * t * t : 1 - t * t * t;
}

// The container's course at linear progress p: the eased fraction of its way, the one value the
// geometry (rectAt) and the content's look (edgeLook, MorphSurface's slots) both read. At rest: 1.
function courseAt(state, p) {
    return state.busy ? ease(clamp01(p), state.opening) : 1;
}

// ---- The timeline, as a reducer. State: {seed, key, settledKey, busy, opening, progress (linear,
// 0..1), from, to, rect}. MorphSurface keeps one and feeds it the live geometry.

function initialState(seed) {
    var s = copyRect(seed);
    return { seed: s, key: "", settledKey: "", busy: false, opening: false, progress: 1,
             from: s, to: s, rect: s };
}

// The target becomes `targetKey`, whose open geometry is `openRect` (ignored for "", which folds
// into the seed). The new timeline starts from the current geometry; with animations off the final
// state comes at once, never busy.
function stepState(state, targetKey, animationsOn, openRect) {
    if (targetKey === state.key)
        return state;
    var to = copyRect(targetKey === "" ? state.seed : openRect);
    var opening = targetKey !== "";
    if (!animationsOn)
        return { seed: state.seed, key: targetKey, settledKey: targetKey, busy: false, opening: opening,
                 progress: 1, from: to, to: to, rect: to };
    var now = copyRect(state.rect);
    return { seed: state.seed, key: targetKey, settledKey: state.settledKey, busy: true, opening: opening,
             progress: 0, from: now, to: to, rect: now };
}

// The single geometry of a timeline: at linear progress p, toward `to` (default state.to; the
// surface passes its live target, which may move while the morph runs). At rest: `to` itself.
function rectAt(state, p, to) {
    var target = to || state.to;
    if (!state.busy)
        return copyRect(target);
    return mixRect(state.from, target, courseAt(state, p));
}

// The window mask of a timeline: while busy, the union of where it started and where it goes (so
// every frame lies inside it); settled, the target; folded at rest, null.
function maskOf(state, to) {
    var target = to || state.to;
    return maskRect(state.busy ? unionRect(state.from, target) : copyRect(target), state.key, state.busy);
}

// The state at linear progress p (0..1); at 1 the morph settles.
function advance(state, p, to) {
    if (!state.busy)
        return state;
    var q = clamp01(p);
    if (q >= 1)
        return settle(state, to);
    return { seed: state.seed, key: state.key, settledKey: state.settledKey, busy: true, opening: state.opening,
             progress: q, from: state.from, to: copyRect(to || state.to), rect: rectAt(state, q, to) };
}

// The end of a timeline, on `to` (default state.to).
function settle(state, to) {
    var target = copyRect(to || state.to);
    return { seed: state.seed, key: state.key, settledKey: state.key, busy: false, opening: state.opening,
             progress: 1, from: target, to: target, rect: copyRect(target) };
}

// ---- Edge morphs: a panel born from the frame's edge (EdgeMorph). An edge is a Qt.Edge value:
// 1 top, 2 left, 4 right, 8 bottom.

var TOP_EDGE = 1;
var LEFT_EDGE = 2;
var RIGHT_EDGE = 4;
var BOTTOM_EDGE = 8;

// The edge of `bounds` (the frame) nearest to `rect`: the smallest gap between a side of the rect
// and the same side of the bounds. On a tie (a panel that spans the screen touches three sides),
// the edge along which the rect is the most centred, then bottom, top, left, right.
function nearestEdge(rect, bounds) {
    if (!rect || !bounds)
        return BOTTOM_EDGE;
    var cx = rect.x + rect.w / 2 - (bounds.x + bounds.w / 2);
    var cy = rect.y + rect.h / 2 - (bounds.y + bounds.h / 2);
    var spanX = bounds.w > 0 ? Math.abs(cx) / bounds.w : 0;
    var spanY = bounds.h > 0 ? Math.abs(cy) / bounds.h : 0;
    var candidates = [
        { edge: BOTTOM_EDGE, gap: bounds.y + bounds.h - (rect.y + rect.h), off: spanX },
        { edge: TOP_EDGE, gap: rect.y - bounds.y, off: spanX },
        { edge: LEFT_EDGE, gap: rect.x - bounds.x, off: spanY },
        { edge: RIGHT_EDGE, gap: bounds.x + bounds.w - (rect.x + rect.w), off: spanY }
    ];
    var best = candidates[0];
    for (var i = 1; i < candidates.length; i++) {
        var c = candidates[i];
        if (c.gap < best.gap - 0.5 || (Math.abs(c.gap - best.gap) <= 0.5 && c.off < best.off - 1e-9))
            best = c;
    }
    return best.edge;
}

function isHorizontalEdge(edge) {
    return edge === TOP_EDGE || edge === BOTTOM_EDGE;
}

// The point of `rect` that an edge morph keeps fixed, in the rect's coordinates: on its side that
// faces `edge`, at fraction `along` of that side (0 its left / top end, 1 its right / bottom end).
function edgeAnchor(rect, edge, along) {
    var a = clamp01(along);
    if (isHorizontalEdge(edge))
        return { x: rect.w * a, y: edge === BOTTOM_EDGE ? rect.h : 0 };
    return { x: edge === RIGHT_EDGE ? rect.w : 0, y: rect.h * a };
}

// Where a panel whose open geometry is `open` is born from and folds into: a sliver of the frame
// on the side of `open` that faces `edge`, `depth` across (the frame's band that the panel's
// shape starts from) and `length` along, centred on the anchor point at fraction `along` of that
// side and kept inside it. Both sizes are bounded by the open rect; the radius is `r`.
function edgeSeed(open, edge, depth, length, along, r) {
    var horizontal = isHorizontalEdge(edge);
    var side = horizontal ? open.w : open.h;
    var across = horizontal ? open.h : open.w;
    var len = Math.max(0, Math.min(length, side));
    var dep = Math.max(0, Math.min(depth, across));
    var start = side * clamp01(along) - len / 2;
    start = Math.max(0, Math.min(side - len, start));
    if (horizontal)
        return rect(open.x + start, edge === BOTTOM_EDGE ? open.y + open.h - dep : open.y, len, dep, r);
    return rect(edge === RIGHT_EDGE ? open.x + open.w - dep : open.x, open.y + start, dep, len, r);
}

// The look of a single content during an edge morph's timeline (linear progress p): at rest,
// shown when open and gone when folded; opening, it grows in over the last 60 % of the container's
// way; folding, it fades out over the first 30 % of it, each from the look it had when the target
// changed (`start`). The same course as the geometry: content and container move together.
function edgeLook(state, p, start) {
    if (!state.busy)
        return state.key === "" ? { opacity: 0, scale: IN_SCALE } : { opacity: 1, scale: 1 };
    var c = courseAt(state, p);
    return state.opening ? incomingFrom(c, start) : outgoingFrom(c, start);
}
