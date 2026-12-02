.pragma library
// How the convex frame leaves the screen for a real fullscreen window and comes back (ConvexDesktop,
// ConvexFrameBezel): one movement for the bar, its capsules and the frame, on one progress, with no
// Qt and no QML type, so that node can test it (tests/toile/frame_motion.test.mjs).
// And how its top band fills between the capsules for a window maximized by toile (bandCeiling,
// notchScale: ConvexShape).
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

// The top band between the capsules for a window maximized by toile (ConvexBar, ConvexShape):
// `fill` 0 at rest (the band's `topBezel`, 8 px), 1 down to the bar's base (`baseHeight`, the
// height toile reserves at the top), where the frame's inner corners meet the window's top
// corners as on the other sides. Where the gaps between the capsules end at the top.
function bandCeiling(topBezel, baseHeight, fill) {
    return topBezel + Math.max(0, baseHeight - topBezel) * clamp01(fill);
}

// What is left of a capsule's flare and bottom corner as the band fills (1 whole, 0 gone): they
// melt into the band, never taller than the room under its ceiling (`depth`: from the ceiling to
// the capsule's bottom; `flareHeight` + `radius` is what they need), and whole with the band at
// rest (`fill` 0), whatever the room.
function notchScale(fill, depth, flareHeight, radius) {
    var need = Math.max(0, flareHeight) + Math.max(0, radius);
    var room = need > 0 ? clamp01(depth / need) : 1;
    var rest = 1 - clamp01(fill);
    return room > rest ? room : rest;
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
