// Unit tests for config/quickshell/Core/Utils/FrameCurve.js: the frame's inner corner is the curve
// Hyprland clips a window to, and reaches past its antialiased rim so that the canvas never shows
// between the two. Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const C = loadQmlJs(join(root, "config/quickshell/Core/Utils/FrameCurve.js"));
const near = (a, b, eps, msg) => assert.ok(Math.abs(a - b) < eps, `${msg ?? ""} ${a} != ${b}`);

test("radius_is_hyprlands_rounding", () => {
    near(C.radius(32, 2), 32, 1e-9, "rounding_power 2: the rounding itself");
    near(C.radius(32, 4), 64, 1e-9, "rounding() scales by power / 2");
    near(C.radius(32, 20), 160, 1e-9, "the power is clamped to 10");
    near(C.radius(32, 0.2), 16, 1e-9, "and to 1");
    near(C.radius(32, NaN), 32, 1e-9, "no power: Hyprland's default, 2");
    assert.equal(C.radius(0, 2), 0);
    assert.equal(C.radius(-4, 2), 0);
    assert.equal(C.radius(NaN, 2), 0);
});

test("kappa_matches_the_circle_and_the_superellipse", () => {
    near(C.kappa(2), 0.552285, 1e-5, "the classic circle handle");
    near(C.kappa(1), 0, 1e-9, "a chamfer");
    // The cubic passes through the superellipse's 45 degree point for any power.
    for (const p of [1.5, 2, 3, 4, 7]) {
        const k = C.kappa(p);
        const mid = 0.5 + 0.375 * k;      // B(1/2) of (1,0) (1,k) (k,1) (0,1), on each axis
        near(mid, Math.pow(2, -1 / p), 1e-9, `p ${p}`);
    }
});

test("corner_points_lie_on_the_curve_without_overlap", () => {
    for (const p of [2, 3]) {
        const pts = C.cornerPoints(100, 100, -1, -1, 32, p, 0, 16);
        assert.equal(pts.length, 17);
        near(pts[0][0], 68, 1e-9, "t = 0: the tangent point on the vertical edge");
        near(pts[0][1], 100, 1e-9);
        near(pts[16][0], 100, 1e-9, "t = pi/2: the tangent point on the horizontal edge");
        near(pts[16][1], 68, 1e-9);
        for (const [x, y] of pts) {
            const d = Math.pow(Math.pow(Math.abs(x - 100), p) + Math.pow(Math.abs(y - 100), p), 1 / p);
            near(d, 32, 1e-6, `on the superellipse, p ${p}`);
        }
    }
});

test("overlap_is_full_mid_arc_and_none_at_the_tangent_points", () => {
    const pts = C.cornerPoints(0, 0, 1, 1, 32, 2, 1, 16);
    near(Math.hypot(...pts[0]), 32, 1e-9, "the vertical edge is met exactly");
    near(Math.hypot(...pts[16]), 32, 1e-9, "the horizontal edge too");
    near(Math.hypot(...pts[8]), 31, 1e-9, "one pixel towards the centre mid-arc");
    for (const q of pts)
        assert.ok(Math.hypot(...q) <= 32 + 1e-9, "never outside the window's curve");
});

test("hole_path_is_closed_and_follows_the_hole", () => {
    const s = C.holePath(8, 48, 784, 544, 32, 2, 1);
    assert.ok(s.startsWith("M 8 80 "), s.slice(0, 20));
    assert.ok(s.endsWith("Z"));
    const pts = [...s.matchAll(/L (-?[\d.]+) (-?[\d.]+)/g)].map((m) => [Number(m[1]), Number(m[2])]);
    for (const [x, y] of pts) {
        assert.ok(x >= 8 - 1e-9 && x <= 792 + 1e-9 && y >= 48 - 1e-9 && y <= 592 + 1e-9, `${x} ${y} in the hole`);
    }
    assert.equal(C.holePath(0, 0, 0, 10, 4, 2, 1), "", "an empty hole");
    assert.ok(C.holePath(0, 0, 10, 10, 0, 2, 1).startsWith("M 0 0"), "square corners");
    assert.ok(C.holePath(0, 0, 20, 10, 32, 2, 1).length > 0, "the radius bounded by the hole");
});

// Pixel model of the bottom-left corner of a window maximized into the frame (retours-4 L4): the
// window's content as Hyprland's rounding shader covers it, the frame's hole polygon on top,
// supersampled. The canvas shows through by (1 - frame) * (1 - window).
function canvasLeak(overlap) {
    const R = 32;
    const SMOOTH = Math.PI / 5.34665792551;
    const cx = R, cy = -R;          // the curve's centre: hole's corner at (0, 0), hole above-right
    const smoothstep = (a, b, x) => {
        const t = Math.max(0, Math.min(1, (x - a) / (b - a)));
        return t * t * (3 - 2 * t);
    };
    const windowCover = (px, py) => {
        const x = cx - px, y = py - cy;            // towards the corner, positive
        if (x <= 0 || y <= 0 || x + y <= R)
            return (px >= 0 && py <= 0) ? 1 : 0;
        const d = Math.hypot(x, y);
        if (d > R + SMOOTH)
            return 0;
        return 1 - smoothstep(0, 1, (d - R + SMOOTH) / (SMOOTH * 2));
    };
    const poly = C.cornerPoints(cx, cy, -1, 1, R, 2, overlap, C.segments(R));
    // The hole: the corner's curve closed through its centre (enough for points near the arc).
    const ring = [...poly, [cx, cy]];
    const inside = (x, y) => {
        let c = false;
        for (let i = 0, j = ring.length - 1; i < ring.length; j = i++) {
            const [xi, yi] = ring[i], [xj, yj] = ring[j];
            if ((yi > y) !== (yj > y) && x < (xj - xi) * (y - yi) / (yj - yi) + xi)
                c = !c;
        }
        return c;
    };
    let worst = 0;
    for (let py = -R; py < 0; py++) {
        for (let px = 0; px < R; px++) {
            let hole = 0;
            const S = 8;
            for (let i = 0; i < S; i++)
                for (let j = 0; j < S; j++)
                    hole += inside(px + (i + 0.5) / S, py + (j + 0.5) / S) ? 1 : 0;
            const frame = 1 - hole / (S * S);
            const leak = (1 - frame) * (1 - windowCover(px + 0.5, py + 0.5));
            worst = Math.max(worst, leak);
        }
    }
    return worst;
}

test("the_canvas_shows_along_the_arc_without_overlap", () => {
    // The retours-4 capture: the same radius on both sides, a line of the canvas between them.
    assert.ok(canvasLeak(0) > 0.15, `leak ${canvasLeak(0)}`);
});

test("the_overlap_hides_the_canvas_along_the_arc", () => {
    const leak = canvasLeak(C.OVERLAP);
    assert.ok(leak < 0.08, `leak ${leak}`);
});
