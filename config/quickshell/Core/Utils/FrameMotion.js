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

// When the frame leaves and for how long (ConvexFullscreenMotion). Two sources:
// - toile (`toileHere`: its canvas is on this screen): `toile>>fullscreen,<1|0>,<ms>` for a canvas
//   window, posted in the same dispatch as Hyprland's own event, with the window's own transition
//   time: the frame leaves at that instant, for that time;
// - Hyprland's `fullscreen` event and the mode query (`hyprFs`): any other window, and the fallback
//   without toile, for `fallbackMs`.
// The frame is gone while either says so.
function fullscreenOf(toileHere, toileFs, hyprFs) {
    return (toileHere === true && toileFs === true) || hyprFs === true;
}

// The time of the movement that starts now. toile's when the change is toile's: its claim is on,
// or Hyprland's is off too (the way back from a canvas window). 0 with the animations off.
function transitionMs(toileHere, toileFs, toileMs, hyprFs, fallbackMs, animationsOn) {
    if (animationsOn !== true)
        return 0;
    var byToile = toileHere === true && (toileFs === true || hyprFs !== true);
    var ms = byToile ? toileMs : fallbackMs;
    return isFinite(ms) && ms > 0 ? ms : 0;
}

// Whether anything of the frame is still to draw.
function shown(p) {
    return clamp01(p) > 0;
}
