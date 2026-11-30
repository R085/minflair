.pragma library
// How the convex frame leaves the screen for a real fullscreen window and comes back (ConvexDesktop,
// ConvexFrameBezel): one movement for the bar, its capsules and the frame, on one progress, with no
// Qt and no QML type, so that node can test it (tests/toile/frame_motion.test.mjs).
//
// `p` is the frame's presence: 1 shown, 0 gone. Every inner edge of the frame slides outward, past
// the screen's edge by the inner corner's radius (so that the rounded corners leave the screen too),
// and the bar slides up by its own height plus that radius, its bottom glued to the frame's top
// edge: the bands fold away into the screen's edges as the window grows to cover it. Nothing fades:
// the movement is the animation.
//
// Top-level declarations are `var` and `function` only: tests/toile/load_qmljs.mjs reads them as
// properties of a vm context.

// toile's curve for a window's way into the real fullscreen and back (toile's FULLSCREEN_BEZIER,
// plugin/src/hypr/frame_hooks.cpp: cubic-bezier(0.25, 1, 0.5, 1), an ease-out that never
// overshoots), as QML's Easing.BezierSpline control points.
var CURVE = [0.25, 1, 0.5, 1, 1, 1];

function clamp01(v) {
    return v > 0 ? (v < 1 ? v : 1) : 0;     // NaN -> 0
}

// Where an inner edge of the frame is, from the screen's edge (negative: past it): its place at
// rest (`rest`, the band's thickness) shown, `radius` past the screen's edge gone.
function inset(rest, radius, p) {
    var q = clamp01(p);
    return rest * q - radius * (1 - q);
}

// How far up the bar is moved (<= 0): by its height (`barHeight`, or the capsule's when that is
// taller) plus the inner corner's radius when gone, so that nothing of it is left on screen.
function barShift(barHeight, radius, p) {
    return -(Math.max(0, barHeight) + Math.max(0, radius)) * (1 - clamp01(p));
}

// The frame's top edge (where the bar's base meets it): the base bar's bottom, moved with the bar.
function frameTop(baseHeight, travelHeight, radius, p) {
    return baseHeight + barShift(travelHeight, radius, p);
}

// The hole the frame leaves open, in screen coordinates: {x, y, w, h}. `top` is the frame's top edge
// (frameTop), `band` the side and bottom bands' thickness at rest.
function hole(width, height, top, band, radius, p) {
    var side = inset(band, radius, p);
    return { x: side, y: top, w: width - 2 * side, h: height - top - side };
}

// Whether anything of the frame is still to draw.
function shown(p) {
    return clamp01(p) > 0;
}
