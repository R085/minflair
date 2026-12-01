.pragma library
// The one curve of the frame (retours-4 L4): the corner Hyprland draws for a window, for the
// frame's inner corners and the corners born from it. No Qt and no QML type, so that node can test
// it (tests/toile/frame_curve.test.mjs).
//
// What Hyprland 0.57 draws (src/render/shaders/rounding.glsl, border.glsl,
// CWindowPresentation::rounding()):
// - the window's content is clipped, at each corner, to the superellipse |x|^p + |y|^p = R^p
//   centred R inside the corner of its box, where p is decoration:rounding_power (clamped to
//   1..10) and R = decoration:rounding * p / 2 (rounding() scales it so that every power looks as
//   round); p = 2 is a circle. Its edge is antialiased over +-0.59 device pixels around R
//   (SMOOTHING_CONSTANT = pi / 5.3467);
// - the border is drawn outside the box, concentric: from R to R + border_size (minus a
//   correction for p < 2), around the same centre.
// toile's anchored box (maximize.hpp anchorBox) is the frame's hole exactly, the border outside it
// lies under the bands: what meets the frame's inner corner is the content's edge, radius R about
// the same centre. The frame's corner is that superellipse.
//
// Two edges antialiased on the same curve never cover a pixel together: where the window covers c
// of a pixel and the frame the rest, the canvas behind shows through by c * (1 - c) (up to a
// quarter), a thin line of the canvas' colour along the arc. The frame's corner therefore reaches
// OVERLAP pixels past the window's edge along its middle (none at the tangent points, where the
// straight edges meet on whole pixels): there the frame is opaque over the window's antialiased
// rim, and the only edge left is the frame's own, over the opaque window.
//
// Top-level declarations are `var` and `function` only: tests/toile/load_qmljs.mjs reads them as
// properties of a vm context.

var POWER_MIN = 1;          // Hyprland's clamp of decoration:rounding_power
var POWER_MAX = 10;
var POWER_DEFAULT = 2;
var OVERLAP = 1;            // logical pixels past the window's antialiased edge, mid-arc
var TAPER_DEG = 6;           // the overlap grows from 0 at the tangent points to full by 6 degrees

function _finite(v) {
    return typeof v === "number" && isFinite(v);
}

// decoration:rounding_power as Hyprland uses it.
function power(p) {
    if (!_finite(p))
        return POWER_DEFAULT;
    return Math.max(POWER_MIN, Math.min(POWER_MAX, p));
}

// The radius Hyprland clips a window's corners to (CWindowPresentation::rounding()), in logical
// pixels, from decoration:rounding and decoration:rounding_power.
function radius(rounding, p) {
    if (!_finite(rounding) || rounding <= 0)
        return 0;
    return rounding * power(p) / 2;
}

// The handle of the one cubic that best stands in for a quarter of that superellipse: as a
// fraction of the radius, the control points' distance from the tangent points, chosen so that
// the cubic passes through the curve's 45 degree point (R * 2^(-1/p) on each axis). 0.552285 for
// a circle (p = 2), 0 for p = 1 (a chamfer).
function kappa(p) {
    var q = power(p);
    return (Math.pow(2, -1 / q) - 0.5) / 0.375;
}

// The overlap's weight at angle t (radians, 0..pi/2 from one tangent point to the other).
function _taper(t) {
    var s = Math.sin(2 * t) / Math.sin(2 * TAPER_DEG * Math.PI / 180);
    return Math.max(0, Math.min(1, s));
}

// The points of one corner, from the tangent point on the vertical edge (t = 0) to the one on the
// horizontal edge (t = pi/2). (cx, cy): the centre of the curve; (sx, sy): the corner's direction
// from it (+-1 each: -1, -1 for the top-left corner); r: the radius; overlap: how far the frame
// reaches past the curve towards its centre, mid-arc. Returns [[x, y], ...], n + 1 points.
function cornerPoints(cx, cy, sx, sy, r, p, overlap, n) {
    var q = power(p);
    var pts = [];
    var steps = Math.max(2, Math.floor(n));
    var ov = _finite(overlap) && overlap > 0 ? Math.min(overlap, r / 4) : 0;
    for (var i = 0; i <= steps; i++) {
        var t = (Math.PI / 2) * i / steps;
        var c = Math.cos(t), s = Math.sin(t);
        if (i === steps)
            c = 0;
        var x = r * Math.pow(Math.max(0, c), 2 / q);
        var y = r * Math.pow(Math.max(0, s), 2 / q);
        // The outward normal of x^q + y^q = r^q: (x^(q-1), y^(q-1)), normalised.
        var nx = Math.pow(x, q - 1), ny = Math.pow(y, q - 1);
        var nl = Math.sqrt(nx * nx + ny * ny);
        var d = ov * _taper(t);
        if (nl > 0 && d > 0) {
            x -= d * nx / nl;
            y -= d * ny / nl;
        }
        pts.push([cx + sx * x, cy + sy * y]);
    }
    return pts;
}

// How many segments a corner of radius r is drawn with: about one per 2 pixels of radius, at
// least 8, at most 48 (a 32 px circle's chord then strays from the arc by 0.04 px).
function segments(r) {
    return Math.max(8, Math.min(48, Math.ceil(r / 2)));
}

function _f(v) {
    return Math.round(v * 1000) / 1000;
}

function _lines(pts, reverse) {
    var s = "";
    for (var i = 0; i < pts.length; i++) {
        var q = pts[reverse ? pts.length - 1 - i : i];
        s += "L " + _f(q[0]) + " " + _f(q[1]) + " ";
    }
    return s;
}

// The closed SVG path of a hole x, y, w, h whose corners are the window's curve (radius r, power
// p), reaching `overlap` past it mid-arc; counterclockwise from the top of its left edge, as the
// frame's outer path is clockwise (an even-odd fill either way). "" for an empty hole.
function holePath(x, y, w, h, r, p, overlap) {
    if (![x, y, w, h, r].every(_finite) || w <= 0 || h <= 0)
        return "";
    var R = Math.max(0, Math.min(r, w / 2, h / 2));
    if (R <= 0)
        return "M " + _f(x) + " " + _f(y) + " L " + _f(x) + " " + _f(y + h) + " L " + _f(x + w) + " "
            + _f(y + h) + " L " + _f(x + w) + " " + _f(y) + " Z";
    var n = segments(R);
    var bl = cornerPoints(x + R, y + h - R, -1, 1, R, p, overlap, n);
    var br = cornerPoints(x + w - R, y + h - R, 1, 1, R, p, overlap, n);
    var tr = cornerPoints(x + w - R, y + R, 1, -1, R, p, overlap, n);
    var tl = cornerPoints(x + R, y + R, -1, -1, R, p, overlap, n);
    // Each corner runs from its vertical edge (t = 0) to its horizontal one (t = pi/2).
    var s = "M " + _f(x) + " " + _f(y + R) + " ";
    s += _lines(bl, false);          // left edge down, then the bottom-left corner
    s += _lines(br, true);           // bottom edge, then the bottom-right corner up to the right edge
    s += _lines(tr, false);          // right edge up, then the top-right corner
    s += _lines(tl, true);           // top edge, then the top-left corner down to the left edge
    return s + "Z";
}
