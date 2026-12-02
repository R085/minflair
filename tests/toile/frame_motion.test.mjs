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

test("gone_frame_leaves_its_corners_past_the_screen", () => {
    // The rounded corners (radius 32) lie wholly past the screen: every inner edge 32 px beyond.
    near(F.inset(8, 32, 0), -32);
    near(F.frameTop(48, 48, 32, 0), -32);
    near(F.inset(8, 32, 1), 8);
    near(F.frameTop(48, 48, 32, 1), 48);
});

test("shown_until_gone", () => {
    assert.equal(F.shown(1), true);
    assert.equal(F.shown(0.001), true);
    assert.equal(F.shown(0), false);
    assert.equal(F.shown(NaN), false);
});

test("fullscreen_from_toile_or_hyprland", () => {
    assert.equal(F.fullscreenOf(true, true, false), true, "toile's canvas window, before Hyprland's query");
    assert.equal(F.fullscreenOf(true, false, true), true, "any other window");
    assert.equal(F.fullscreenOf(false, true, false), false, "toile not on this screen: its claim is not ours");
    assert.equal(F.fullscreenOf(false, false, true), true, "no toile: Hyprland's path");
    assert.equal(F.fullscreenOf(true, false, false), false);
});

test("transition_time_is_the_window_s", () => {
    // In: toile's event first, its time.
    assert.equal(F.transitionMs(true, true, 320, false, 400, true), 320);
    assert.equal(F.transitionMs(true, true, 320, true, 400, true), 320);
    // Out of a canvas window: toile off, then Hyprland off (either order ends on toile's time).
    assert.equal(F.transitionMs(true, false, 280, false, 400, true), 280);
    // A window toile does not own, or no toile: the fallback.
    assert.equal(F.transitionMs(true, false, 280, true, 400, true), 400);
    assert.equal(F.transitionMs(false, false, 0, true, 400, true), 400);
    assert.equal(F.transitionMs(false, false, 0, false, 400, true), 400);
    // Instant: toile's 0 (Hyprland's animations off), or the animations off.
    assert.equal(F.transitionMs(true, true, 0, false, 400, true), 0);
    assert.equal(F.transitionMs(true, true, 320, false, 400, false), 0);
    assert.equal(F.transitionMs(false, false, 0, true, NaN, true), 0, "never NaN");
});

// retours-6 audit D n° 2: a window maximized by toile gets the band between the capsules filled down
// to the bar's base (40), where the frame's inner corners meet its top corners.
test("band_ceiling_goes_from_the_band_to_the_bar_s_base", () => {
    near(F.bandCeiling(8, 40, 0), 8, "at rest: the 8 px band");
    near(F.bandCeiling(8, 40, 1), 40, "filled: the bar's base");
    near(F.bandCeiling(8, 40, 0.5), 24);
    near(F.bandCeiling(8, 40, 2), 40, "bounded");
    near(F.bandCeiling(8, 40, NaN), 8, "NaN never escapes");
    near(F.bandCeiling(8, 4, 1), 8, "never above the band");
});

test("notches_are_whole_at_rest_and_melt_into_the_band", () => {
    // Side notches (40 high, flare 16 + corner 16 under an 8 px band): exactly the room left.
    for (const f of [0, 0.25, 0.5, 0.75, 1]) {
        const tb = F.bandCeiling(8, 40, f);
        near(F.notchScale(f, 40 - tb, 16, 16), 1 - f, `side notch at ${f}`);
    }
    near(F.notchScale(0, 2, 16, 16), 1, "at rest whole, whatever the room");
    // The centre hanging lower (a notification, a panel): its flares stay whole under the band.
    near(F.notchScale(1, 120 - 40, 16, 32), 1, "room enough");
    near(F.notchScale(1, 64 - 40, 16, 32), 0.5, "as much as the room");
    near(F.notchScale(1, 0, 16, 16), 0, "gone at the base");
    near(F.notchScale(1, -3, 16, 16), 0, "never negative");
    near(F.notchScale(0.5, 5, 0, 0), 1, "nothing to shrink");
});
