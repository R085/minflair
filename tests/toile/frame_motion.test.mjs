// Unit tests for config/quickshell/Core/Utils/FrameMotion.js: how the convex frame and its bar
// leave the screen for a real fullscreen window and come back. Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const F = loadQmlJs(join(root, "config/quickshell/Core/Utils/FrameMotion.js"));
const near = (a, b, msg) => assert.ok(Math.abs(a - b) < 1e-9, `${msg ?? ""} ${a} != ${b}`);

test("curve_is_toile_s_fullscreen_curve", () => {
    // toile's FULLSCREEN_BEZIER: cubic-bezier(0.25, 1, 0.5, 1), ending at (1, 1).
    assert.deepEqual([...F.CURVE], [0.25, 1, 0.5, 1, 1, 1]);
});

test("inset_shown_and_gone", () => {
    near(F.inset(8, 32, 1), 8, "shown: the band's thickness");
    near(F.inset(8, 32, 0), -32, "gone: past the screen's edge by the radius");
    near(F.inset(8, 32, 0.5), -12);
    near(F.inset(8, 32, 2), 8, "bounded");
    near(F.inset(8, 32, NaN), -32, "NaN never escapes");
});

test("inset_moves_one_way", () => {
    let last = Infinity;
    for (let i = 0; i <= 100; i++) {
        const v = F.inset(8, 32, 1 - i / 100);
        assert.ok(v <= last, "always outward while leaving");
        last = v;
    }
});

test("bar_leaves_with_its_height_and_the_corner", () => {
    near(F.barShift(48, 32, 1), 0, "shown: in place");
    near(F.barShift(48, 32, 0), -80, "gone: its height plus the radius above the screen");
    near(F.barShift(48, 32, 0.25), -60);
    near(F.barShift(-5, -5, 0), 0, "never a negative size");
});

test("frame_top_is_glued_to_the_bar_s_base", () => {
    for (const p of [0, 0.1, 0.5, 0.9, 1]) {
        // The base bar's bottom (48 + shift) is the frame's top edge, also when the capsule is
        // taller (the travel is the capsule's height then).
        near(F.frameTop(48, 48, 32, p), 48 + F.barShift(48, 32, p), `at ${p}`);
        near(F.frameTop(48, 120, 32, p), 48 + F.barShift(120, 32, p), `tall capsule at ${p}`);
    }
    near(F.frameTop(48, 48, 32, 1), 48, "shown: under the bar");
    near(F.frameTop(48, 48, 32, 0), -32, "gone: the top corners are past the screen's edge");
    assert.ok(F.frameTop(48, 120, 32, 0) <= -32, "a tall capsule leaves whole too");
});

test("hole_covers_the_screen_once_gone", () => {
    const gone = F.hole(1920, 1080, F.frameTop(48, 48, 32, 0), 8, 32, 0);
    // The rounded corners (radius 32) lie wholly past the screen: the hole reaches 32 px beyond
    // every edge.
    near(gone.x, -32);
    near(gone.y, -32);
    near(gone.x + gone.w, 1920 + 32);
    near(gone.y + gone.h, 1080 + 32);
    const shown = F.hole(1920, 1080, F.frameTop(48, 48, 32, 1), 8, 32, 1);
    assert.deepEqual({ ...shown }, { x: 8, y: 48, w: 1904, h: 1024 });
});

test("shown_until_gone", () => {
    assert.equal(F.shown(1), true);
    assert.equal(F.shown(0.001), true);
    assert.equal(F.shown(0), false);
    assert.equal(F.shown(NaN), false);
});
