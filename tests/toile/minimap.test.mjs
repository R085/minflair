// Unit tests for config/quickshell/Modules/Toile/minimap.js, the pure half of toile's minimap.
// Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const M = loadQmlJs(join(root, "config/quickshell/Modules/Toile/minimap.js"));

const plain = (v) => (v === null || v === undefined ? v : JSON.parse(JSON.stringify(v)));
const same = (actual, expected, msg) => assert.deepStrictEqual(plain(actual), expected, msg);
const near = (a, b, tol, msg) => assert.ok(Math.abs(a - b) <= tol, `${msg ?? ""} ${a} != ${b} (±${tol})`);
const finite = (r) => ["x", "y", "w", "h"].every((k) => Number.isFinite(r[k]));

const view = { x: 0, y: 0, zoom: 1, w: 1920, h: 1080 };

test("world_empty_is_the_view_alone", () => {
    const w = M.worldBounds(null, view, null, false);
    near(w.x, -0.08 * 1920, 1e-9, "x");
    near(w.y, -0.08 * 1080, 1e-9, "y");
    near(w.w, 1920 * 1.16, 1e-9, "w");
    near(w.h, 1080 * 1.16, 1e-9, "h");
    const empty = M.worldBounds({ windows: [], places: [] }, view, null, false);
    same(empty, plain(w), "an empty scene adds nothing");
    // No view yet, no scene: still a usable world, never null.
    const none = M.worldBounds(null, { x: 0, y: 0, zoom: 1, w: 0, h: 0 }, null, false);
    assert.ok(finite(none) && none.w >= 1 && none.h >= 1, JSON.stringify(none));
});

test("world_one_window", () => {
    const scene = { windows: [{ x: 3000, y: 0, w: 1000, h: 1080, f: false, m: false }], places: [] };
    const w = M.worldBounds(scene, view, null, false);
    // content: x 0..4000, y 0..1080
    near(w.x, -0.08 * 4000, 1e-9);
    near(w.w, 4000 * 1.16, 1e-9);
    near(w.y, -0.08 * 1080, 1e-9);
    near(w.h, 1080 * 1.16, 1e-9);
    // Broken boxes are left out.
    const bad = { windows: [{ x: NaN, y: 0, w: 10, h: 10 }, { x: 0, y: 0, w: -5, h: 10 }, { x: 0, y: 0, w: 0, h: 0 }] };
    same(M.worldBounds(bad, view, null, false), plain(M.worldBounds(null, view, null, false)));
});

test("world_window_far_away_stays_finite", () => {
    const scene = { windows: [{ x: 1e7, y: -1e7, w: 1e7, h: 1e7 }], places: [{ n: 1, x: -1e7, y: 1e7, zoom: 0.05 }] };
    const w = M.worldBounds(scene, view, null, false);
    assert.ok(finite(w), JSON.stringify(w));
    const f = M.fit(w, 288, 180, 12);
    assert.ok(Number.isFinite(f.s) && f.s > 0 && Number.isFinite(f.ox) && Number.isFinite(f.oy), JSON.stringify(f));
    const m = M.toMini({ x: 1e7, y: -1e7 }, f);
    assert.ok(Number.isFinite(m.x) && Number.isFinite(m.y));
    assert.ok(m.x >= 0 && m.x <= 288 && m.y >= 0 && m.y <= 180, JSON.stringify(m));
    // Even absurd values give a finite fit.
    const huge = M.worldBounds({ windows: [{ x: 1e308, y: 0, w: 1e308, h: 1 }] }, view, null, false);
    assert.ok(finite(huge));
    const hf = M.fit(huge, 288, 180, 12);
    assert.ok(Number.isFinite(hf.s) && hf.s > 0);
});

test("world_includes_the_pins", () => {
    const scene = { windows: [], places: [{ n: 2, x: 5000, y: 5000, zoom: 1 }] };
    const w = M.worldBounds(scene, view, null, false);
    // the pin is the centre of place 2's view: (5960, 5540)
    assert.ok(w.x + w.w >= 5960 && w.y + w.h >= 5540, JSON.stringify(w));
});

test("fit_centres_and_keeps_the_padding", () => {
    const world = { x: 0, y: 0, w: 1000, h: 100 };
    const f = M.fit(world, 288, 180, 12);
    near(f.s, 264 / 1000, 1e-12);
    const tl = M.toMini({ x: 0, y: 0 }, f);
    const br = M.toMini({ x: 1000, y: 100 }, f);
    near(tl.x, 12, 1e-9, "left at the padding");
    near(br.x, 276, 1e-9, "right at the padding");
    near((tl.y + br.y) / 2, 90, 1e-9, "centred vertically");
});

test("toMini_toCanvas_round_trip_within_one_pixel", () => {
    const worlds = [
        { x: -500, y: -300, w: 4000, h: 2500 },
        { x: -1e7, y: -1e7, w: 2e7, h: 2e7 },
        { x: 0.25, y: 0.5, w: 1, h: 1 },
    ];
    for (const world of worlds) {
        const f = M.fit(world, 288, 180, 12);
        for (let mx = 0; mx <= 288; mx += 37) {
            for (let my = 0; my <= 180; my += 23) {
                const c = M.toCanvas({ x: mx, y: my }, f);
                const back = M.toMini(c, f);
                near(back.x, mx, 1, "map x");
                near(back.y, my, 1, "map y");
            }
        }
        const p = { x: world.x + world.w / 3, y: world.y + world.h / 5 };
        const again = M.toCanvas(M.toMini(p, f), f);
        near(again.x, p.x, 1, "canvas x");
        near(again.y, p.y, 1, "canvas y");
    }
});

test("world_only_grows_while_moving", () => {
    const prev = M.worldBounds({ windows: [{ x: -5000, y: -5000, w: 10000, h: 10000 }] }, view, null, false);
    // The window is gone and the view is small: at rest the world shrinks ...
    const rest = M.worldBounds(null, view, prev, false);
    assert.ok(rest.w < prev.w && rest.h < prev.h);
    // ... while moving it keeps at least prev ...
    const moving = M.worldBounds(null, view, prev, true);
    same(moving, plain(prev));
    // ... and still grows to what is new.
    const far = { x: 20000, y: 0, zoom: 1, w: 1920, h: 1080 };
    const grown = M.worldBounds(null, far, prev, true);
    assert.ok(grown.x <= prev.x && grown.y <= prev.y);
    assert.ok(grown.x + grown.w >= 20000 + 1920 && grown.x + grown.w > prev.x + prev.w);
    // A broken prev is ignored.
    same(M.worldBounds(null, view, { x: NaN, y: 0, w: 1, h: 1 }, true), plain(M.worldBounds(null, view, null, false)));
});

test("placeCentre_at_zoom_half", () => {
    same(M.placeCentre({ x: 100, y: 200, zoom: 0.5 }, 1920, 1080), { x: 100 + 1920, y: 200 + 1080 });
    same(M.placeCentre({ x: 0, y: 0, zoom: 1 }, 1920, 1080), { x: 960, y: 540 });
    assert.equal(M.placeCentre({ x: 0, y: 0, zoom: 0 }, 1920, 1080), null);
    assert.equal(M.placeCentre(null, 1920, 1080), null);
});

test("due_at_32_and_34_ms", () => {
    assert.equal(M.due(0, 32, 33), false);
    assert.equal(M.due(0, 34, 33), true);
    assert.equal(M.due(1000, 1033, 33), true, "exactly 33 ms");
    assert.equal(M.due(NaN, 5, 33), true, "never sent");
    assert.equal(M.due(0, 20), false, "default 33");
});

test("minRect_keeps_the_centre", () => {
    same(M.minRect({ x: 10, y: 10, w: 1, h: 1 }, 3, 3), { x: 9, y: 9, w: 3, h: 3 });
    same(M.minRect({ x: 10, y: 10, w: 2, h: 40 }, 10, 6), { x: 6, y: 10, w: 10, h: 40 });
    same(M.minRect({ x: 0, y: 0, w: 50, h: 20 }, 10, 6), { x: 0, y: 0, w: 50, h: 20 });
});

test("viewRect_and_cameraAt", () => {
    same(M.viewRect({ x: 10, y: 20, zoom: 0.5, w: 1920, h: 1080 }), { x: 10, y: 20, w: 3840, h: 2160 });
    assert.equal(M.viewRect({ x: 0, y: 0, zoom: 1, w: 0, h: 0 }), null);
    assert.equal(M.viewRect({ x: 0, y: 0, zoom: -1, w: 10, h: 10 }), null);
    same(M.viewCentre({ x: 0, y: 0, zoom: 2, w: 1920, h: 1080 }), { x: 480, y: 270 });
    same(M.cameraAt({ x: 480, y: 270 }, 2, 1920, 1080), { x: 0, y: 0, zoom: 2 });
});

test("zoomAnchor_keeps_the_camera_centre_through_a_zoom", () => {
    // toile's zoom keeps the anchor fixed on screen: x' = a - (a - x) / f, the zoom times f.
    const zoomAround = (v, f, a) => ({ x: a.x - (a.x - v.x) / f, y: a.y - (a.y - v.y) / f, zoom: v.zoom * f, w: v.w, h: v.h });
    for (const v of [{ x: 0, y: 0, zoom: 1, w: 1920, h: 1080 }, { x: -4000.5, y: 730, zoom: 0.4, w: 2560, h: 1440 }]) {
        const a = M.zoomAnchor(v);
        const c0 = M.viewCentre(v);
        same(a, { x: c0.x, y: c0.y });
        for (const f of [1.1, 1 / 1.1, 4, 0.25]) {
            const c1 = M.viewCentre(zoomAround(v, f, a));
            near(c1.x, c0.x, 1e-6);
            near(c1.y, c0.y, 1e-6);
        }
    }
    assert.equal(M.zoomAnchor({ x: 0, y: 0, zoom: 1, w: 0, h: 0 }), null, "unknown view");
});

test("wheel_notches_and_zoom_factor", () => {
    same(M.wheelSteps(0, 120), { steps: 1, acc: 0 });
    same(M.wheelSteps(0, -120), { steps: -1, acc: 0 });
    // A high-resolution wheel: 1/8 notches add up to one.
    let acc = 0;
    let total = 0;
    for (let i = 0; i < 8; i++) {
        const r = M.wheelSteps(acc, 15);
        acc = r.acc;
        total += r.steps;
    }
    assert.equal(total, 1);
    assert.equal(acc, 0);
    same(M.wheelSteps(100, -15), { steps: 0, acc: 85 });
    near(M.zoomFactor(1), 1.1, 1e-12);
    near(M.zoomFactor(-1), 1 / 1.1, 1e-12);
    assert.equal(M.zoomFactor(100), 4, "toile's upper bound");
    assert.equal(M.zoomFactor(-100), 0.25, "toile's lower bound");
    assert.equal(M.zoomFactor(NaN), 1);
    assert.equal(M.clampFactor(10), 4);
    assert.equal(M.clampFactor(0), 1);
    assert.equal(M.clampFactor(0.9), 0.9);
});

test("scroll_zoom_follows_the_hand_as_on_toile_canvas", () => {
    // The hand's direction: natural scrolling (inverted) undone.
    assert.equal(M.handDelta(12, false), 12);
    assert.equal(M.handDelta(-12, true), 12);
    assert.equal(M.handDelta(12, undefined), 12);
    assert.equal(M.handDelta(NaN, false), 0);
    // exp(0.005 * px), up = closer, within toile's verb bounds.
    near(M.scrollZoomFactor(100), Math.exp(0.5), 1e-12);
    near(M.scrollZoomFactor(-100), Math.exp(-0.5), 1e-12);
    assert.equal(M.scrollZoomFactor(0), 1);
    assert.equal(M.scrollZoomFactor(1e6), 4);
    assert.equal(M.scrollZoomFactor(-1e6), 0.25);
    assert.equal(M.scrollZoomFactor(NaN), 1);
    // Up then the same down: back where it was.
    near(M.scrollZoomFactor(37) * M.scrollZoomFactor(-37), 1, 1e-12);
});

test("dragCentre_follows_the_pointer_from_the_press", () => {
    const f = { s: 0.1, ox: 10, oy: 20 };
    const start = { x: 1000, y: 500 };          // at map (110, 70)
    // No travel: no jump, wherever the press was.
    same(M.dragCentre(start, { x: 30, y: 40 }, { x: 30, y: 40 }, f, 288, 180), { x: 1000, y: 500 });
    // 10 map pixels right, 5 up: 100 and -50 canvas units.
    same(M.dragCentre(start, { x: 30, y: 40 }, { x: 40, y: 35 }, f, 288, 180), { x: 1100, y: 450 });
    // The centre stays on the map.
    const far = M.dragCentre(start, { x: 0, y: 0 }, { x: 1000, y: -1000 }, f, 288, 180);
    same(far, { x: (288 - 10) / 0.1, y: (0 - 20) / 0.1 });
    assert.equal(M.dragCentre(null, { x: 0, y: 0 }, { x: 1, y: 1 }, f, 288, 180), null);
    assert.equal(M.dragCentre(start, { x: 0, y: 0 }, { x: 1, y: 1 }, { s: 0, ox: 0, oy: 0 }, 288, 180), null);
});

test("held_view_and_when_toile_reaches_it", () => {
    const v = { x: 0, y: 0, zoom: 0.5, w: 1920, h: 1080 };
    const h = M.heldView(v, { x: 5000, y: 3000 });
    same(M.viewCentre(h), { x: 5000, y: 3000 });
    same(M.viewRect(h), { x: 5000 - 1920, y: 3000 - 1080, w: 3840, h: 2160 });
    assert.equal(M.heldView({ x: 0, y: 0, zoom: 1, w: 0, h: 0 }, { x: 1, y: 1 }), null);
    assert.equal(M.heldView(v, null), null);
    // Within one map pixel (s = 0.1: 10 canvas units).
    assert.equal(M.heldReached(v, { x: 1920, y: 1080 }, 0.1), true);
    assert.equal(M.heldReached(v, { x: 1925, y: 1084 }, 0.1), true);
    assert.equal(M.heldReached(v, { x: 1940, y: 1080 }, 0.1), false);
    assert.equal(M.heldReached(null, { x: 0, y: 0 }, 0.1), true, "no view: nothing to wait for");
});

test("canvasPoint_stays_within_toile_bounds", () => {
    same(M.canvasPoint({ x: 2e7, y: -3e7 }), { x: 1e7, y: -1e7 });
    same(M.canvasPoint({ x: NaN, y: 5 }), { x: 0, y: 5 });
});

test("hitWindow_finds_the_topmost", () => {
    const f = { s: 0.1, ox: 0, oy: 0 };
    const windows = [
        { x: 0, y: 0, w: 1000, h: 1000 },   // large, drawn first
        { x: 200, y: 200, w: 100, h: 100 }, // small, on top
        { x: 5000, y: 5000, w: 1, h: 1 },   // tiny: grown to 3 x 3 map pixels
    ];
    assert.equal(M.hitWindow(windows, f, { x: 25, y: 25 }), 1);
    assert.equal(M.hitWindow(windows, f, { x: 5, y: 5 }), 0);
    assert.equal(M.hitWindow(windows, f, { x: 501, y: 501 }), 2, "the 3 x 3 minimum takes clicks");
    assert.equal(M.hitWindow(windows, f, { x: 200, y: 5 }), -1);
    assert.equal(M.hitWindow(null, f, { x: 0, y: 0 }), -1);
});

test("corner_seed_and_mask_region", () => {
    same(M.cornerRect(1920, 1080), { x: 1912, y: 1072, w: 8, h: 8 });
    same(M.seedRect(1920, 1080, 8, 8, 24), { x: 1904, y: 1064, w: 8, h: 8, r: 24 });
    same(M.seedRect(1920, 1080, 0, 8, 24), { x: 1912, y: 1072, w: 8, h: 8, r: 24 });
    // Outward rounding: every touched pixel, never one more.
    same(M.maskRegion({ x: 1624, y: 892, w: 288, h: 180 }), { x: 1624, y: 892, w: 288, h: 180 });
    same(M.maskRegion({ x: 10.4, y: 20.6, w: 5.2, h: 0.2 }), { x: 10, y: 20, w: 6, h: 1 });
    assert.equal(M.maskRegion(null), null);
    assert.equal(M.maskRegion({ x: 0, y: 0, w: 0, h: 10 }), null);
    assert.equal(M.maskRegion({ x: NaN, y: 0, w: 1, h: 1 }), null);
});

test("modes_peek_pin_overview_flash", () => {
    const out = { hovered: false, blocked: false };
    const over = { hovered: true, blocked: false };
    const busy = { hovered: false, blocked: true };
    // Peek: a dwell opens it, a leave closes it unless the pointer came back.
    assert.equal(M.nextMode("closed", "dwell", out), "peek");
    assert.equal(M.nextMode("peek", "leave", out), "closed");
    assert.equal(M.nextMode("peek", "leave", over), "peek");
    assert.equal(M.nextMode("closed", "dwell", busy), "closed", "a sidebar is open");
    // MOD + X toggles pinned / closed, from any state.
    for (const m of ["closed", "peek", "overview", "flash"])
        assert.equal(M.nextMode(m, "toggle", out), "pinned", m);
    assert.equal(M.nextMode("pinned", "toggle", over), "closed");
    assert.equal(M.nextMode("pinned", "leave", out), "pinned");
    assert.equal(M.nextMode("pinned", "dwell", out), "pinned");
    // Overview: opens, closes when it ends unless hovered or pinned.
    assert.equal(M.nextMode("closed", "overview1", out), "overview");
    assert.equal(M.nextMode("peek", "overview1", out), "overview");
    assert.equal(M.nextMode("pinned", "overview1", out), "pinned");
    assert.equal(M.nextMode("overview", "overview0", out), "closed");
    assert.equal(M.nextMode("overview", "overview0", over), "peek");
    assert.equal(M.nextMode("pinned", "overview0", out), "pinned");
    assert.equal(M.nextMode("overview", "leave", out), "overview", "no leave timer in overview");
    // A change of place flashes a closed map only.
    assert.equal(M.nextMode("closed", "place", out), "flash");
    assert.equal(M.nextMode("peek", "place", out), "peek");
    assert.equal(M.nextMode("pinned", "place", out), "pinned");
    assert.equal(M.nextMode("closed", "place", busy), "closed");
    assert.equal(M.nextMode("flash", "flashEnd", out), "closed");
    assert.equal(M.nextMode("flash", "flashEnd", over), "peek");
    assert.equal(M.nextMode("flash", "dwell", out), "peek");
    assert.equal(M.nextMode("peek", "flashEnd", out), "peek", "a late flash end changes nothing");
    // Fail closed.
    for (const m of ["peek", "overview", "flash", "pinned"])
        assert.equal(M.nextMode(m, "deny", over), "closed", m);
    // A sidebar or drawer takes the screen; a pinned map stays.
    assert.equal(M.nextMode("peek", "block", over), "closed");
    assert.equal(M.nextMode("pinned", "block", out), "pinned");
    assert.equal(M.nextMode("closed", "nonsense", out), "closed");
});

test("denied_map_folds_at_once_and_drops_its_mask", () => {
    assert.equal(M.morphAnimates(1, true), true);
    assert.equal(M.morphAnimates(1, false), false, "denied: no morph");
    assert.equal(M.morphAnimates(0, true), false, "animations off");
    assert.equal(M.morphAnimates(NaN, true), false);
    const open = { x: 1624, y: 892, w: 288, h: 180 };
    same(M.liveRegion(open, true), { x: 1624, y: 892, w: 288, h: 180 });
    assert.equal(M.liveRegion(open, false), null, "denied: no region, at once");
    assert.equal(M.liveRegion(null, true), null);
});

test("targetZoom_is_toile_target_not_the_glide_frame", () => {
    assert.equal(M.targetZoom(0.7, false, { zoom: 0.5 }, { zoom: 0.25 }), 0.7, "at rest: the view's");
    assert.equal(M.targetZoom(0.7, true, { zoom: 0.5 }, { zoom: 0.25 }), 0.5, "a scene read while moving");
    assert.equal(M.targetZoom(0.7, true, null, { zoom: 0.25 }), 0.25, "our own glide");
    assert.equal(M.targetZoom(0.7, true, { zoom: 0 }, null), 0.7, "nothing better known");
});

test("held_mode_after_using_the_map", () => {
    const out = { hovered: false, blocked: false };
    const over = { hovered: true, blocked: false };
    // Used from a peek or a flash: held; the other modes keep their own rule.
    assert.equal(M.nextMode("peek", "used", out), "held");
    assert.equal(M.nextMode("flash", "used", out), "held");
    assert.equal(M.nextMode("overview", "used", out), "overview", "opened by the overview: as before");
    assert.equal(M.nextMode("pinned", "used", out), "pinned");
    assert.equal(M.nextMode("closed", "used", out), "closed");
    // Held: no leave, no flash end, the overview neither opens nor folds it.
    for (const ev of ["leave", "flashEnd", "dwell", "place", "overview1", "overview0"])
        assert.equal(M.nextMode("held", ev, out), "held", ev);
    // A click elsewhere, Escape, MOD + X, a sidebar, a denial fold it.
    for (const ev of ["dismiss", "toggle", "block", "deny"])
        assert.equal(M.nextMode("held", ev, over), "closed", ev);
    // dismiss touches a held map only.
    for (const m of ["closed", "peek", "overview", "flash", "pinned"])
        assert.equal(M.nextMode(m, "dismiss", out), m, m);
    // The menu's pin and unpin.
    for (const m of ["peek", "held", "overview", "flash"])
        assert.equal(M.nextMode(m, "pin", out), "pinned", m);
    assert.equal(M.nextMode("closed", "pin", out), "closed");
    assert.equal(M.nextMode("pinned", "unpin", out), "held");
    assert.equal(M.nextMode("peek", "unpin", out), "peek");
});

test("grid_level_steps_by_powers_of_two_and_never_pops", () => {
    for (const s of [1e-4, 0.003, 0.0125, 0.1, 0.5, 1, 3, 17]) {
        const g = M.gridLevel(s, 24);
        const p = g.step * s;
        assert.ok(p >= 24 - 1e-9 && p < 48 + 1e-9, `${s}: ${p}`);
        near(Math.log2(g.step), Math.round(Math.log2(g.step)), 1e-9, "a power of two");
        assert.ok(g.fade >= 0 && g.fade <= 1);
    }
    // Across a level change the drawn lines are continuous: just above the threshold the odd lines
    // are gone (fade ~0), just below, the new odd lines (the old lines 2 mod 4) are whole (fade ~1).
    const above = M.gridLevel(24.001 / 256, 24);
    const below = M.gridLevel(23.999 / 256, 24);
    assert.equal(above.step, 256);
    assert.equal(below.step, 512);
    near(above.fade, 0, 1e-3);
    near(below.fade, 1, 1e-3);
    // Exact power: never under the bound.
    const exact = M.gridLevel(24 / 64, 24);
    assert.equal(exact.step * (24 / 64), 24);
    // Garbage: a usable level.
    for (const bad of [0, -1, NaN, Infinity, null])
        same(M.gridLevel(bad, 24), { step: 1, fade: 0 });
});

test("grid_range_covers_the_panel_and_is_bounded", () => {
    // Lines every 32 map pixels from o = 5: 5, 37, 69, ... within [0, 100] -> m 0..2 (5, 37, 69, 101 out).
    same(M.gridRange(5, 1, 32, 0, 100), { first: 0, count: 3 });
    same(M.gridRange(-60, 0.5, 64, 8, 288), { first: 3, count: 8 });   // m 3 (36) .. m 10 (260); m 11 (292) is out
    const r = M.gridRange(-60, 0.5, 64, 8, 288);
    for (let i = 0; i < r.count; i++) {
        const x = (r.first + i) * 64 * 0.5 - 60;
        assert.ok(x >= 8 && x <= 288, String(x));
    }
    assert.equal(M.gridRange(0, 1e12, 1, 0, 1e9).count, 1, "one line at 0, the next beyond");
    assert.equal(M.gridRange(0, 1, 1e-9, 0, 1e9).count, 256, "bounded");
    for (const bad of [[NaN, 1, 1, 0, 10], [0, 0, 1, 0, 10], [0, 1, 1, 10, 0], [0, 1, -1, 0, 10]])
        same(M.gridRange(...bad), { first: 0, count: 0 });
});

test("large_size_keeps_the_aspect_within_the_screen", () => {
    same(M.largeSize(1920, 1080), { w: 778, h: 486 });
    same(M.largeSize(2560, 1440), { w: 1037, h: 648 });
    const tall = M.largeSize(1080, 1920);
    assert.ok(tall.w <= 1080 * 0.45 + 0.5 && tall.h <= 1920 * 0.45, JSON.stringify(tall));
    near(tall.w / tall.h, 1.6, 0.01);
    // A small screen or none: never smaller than the normal map.
    same(M.largeSize(800, 600), { w: 360, h: 225 });
    same(M.largeSize(600, 400), { w: 288, h: 180 });
    same(M.largeSize(0, 0), { w: 288, h: 180 });
    same(M.largeSize(NaN, 1080), { w: 288, h: 180 });
});

test("flare_growth_and_resize_mask", () => {
    assert.equal(M.flareGrowth(8, 8, 8, 8), 0, "on the seed");
    near(M.flareGrowth(32, 200, 8, 8), 0.5, 1e-9);
    assert.equal(M.flareGrowth(288, 180, 8, 8), 1);
    assert.equal(M.flareGrowth(NaN, 180, 8, 8), 0);
    // Anchored at the bottom-right corner (1912, 1072): the larger size of both.
    same(M.resizeMask(null, 1912, 1072, 288, 180, 778, 486), { x: 1134, y: 586, w: 778, h: 486 });
    same(M.resizeMask(null, 1912, 1072, 778, 486, 288, 180), { x: 1134, y: 586, w: 778, h: 486 });
    // The surface's own mask stays inside.
    same(M.resizeMask({ x: 1000, y: 900, w: 10, h: 10 }, 1912, 1072, 288, 180, 288, 180), { x: 1000, y: 892, w: 912, h: 180 });
    same(M.resizeMask({ x: 1, y: 2, w: 3, h: 4 }, NaN, 0, 0, 0, 0, 0), { x: 1, y: 2, w: 3, h: 4 });
    assert.equal(M.resizeMask(null, 0, 0, 0, 0, 0, 0), null);
});

test("menu_lies_inside_the_panel", () => {
    same(M.menuAt(100, 50, 120, 60, 288, 180, 8, 4), { x: 100, y: 50 });
    same(M.menuAt(250, 170, 120, 60, 288, 180, 8, 4), { x: 164, y: 116 });
    same(M.menuAt(0, 0, 120, 60, 288, 180, 8, 4), { x: 12, y: 12 });
    // Larger than the panel: its corner.
    same(M.menuAt(100, 100, 400, 400, 288, 180, 8, 4), { x: 12, y: 12 });
});

test("shift_fit_moves_the_offset_only", () => {
    same(M.shiftFit({ s: 0.5, ox: 10, oy: 20 }, 8, 8), { s: 0.5, ox: 18, oy: 28 });
    same(M.shiftFit({ s: 0.5, ox: 10, oy: 20 }, NaN, 0), { s: 0.5, ox: 10, oy: 20 });
});

test("held_map_dismiss_signals", () => {
    // Keyboard lost: a click elsewhere, unless the menu's grab just ended.
    assert.equal(M.dismissOn("windowInactive", { sinceMenuMs: Infinity }), true);
    assert.equal(M.dismissOn("windowInactive", { sinceMenuMs: 5000 }), true);
    assert.equal(M.dismissOn("windowInactive", { sinceMenuMs: 50 }), false);
    assert.equal(M.dismissOn("windowInactive", {}), true);
    // A window focused: unless the map's own glide is under way.
    assert.equal(M.dismissOn("windowActivated", { ownMotion: false }), true);
    assert.equal(M.dismissOn("windowActivated", { ownMotion: true }), false);
    // Never with the pointer on the map or a drag on it.
    for (const ev of ["windowInactive", "windowActivated", "viewMoved", "press"]) {
        assert.equal(M.dismissOn(ev, { sinceMenuMs: Infinity, hovered: true }), false, ev);
        assert.equal(M.dismissOn(ev, { sinceMenuMs: Infinity, dragging: true }), false, ev);
    }
    // toile's press: a click anywhere but a layer, unless the map's own glide runs.
    assert.equal(M.dismissOn("press", { ownMotion: false }), true);
    assert.equal(M.dismissOn("press", { ownMotion: true }), false);
    // The camera moved by something else, the pointer off the map.
    assert.equal(M.dismissOn("viewMoved", { ownMotion: false, hovered: false, dragging: false }), true);
    assert.equal(M.dismissOn("viewMoved", { ownMotion: true }), false);
    assert.equal(M.dismissOn("viewMoved", { ownMotion: false, hovered: true }), false);
    assert.equal(M.dismissOn("viewMoved", { ownMotion: false, dragging: true }), false);
    assert.equal(M.dismissOn("nonsense", {}), false);
    // A rest right after a request is not the end of the map's motion.
    assert.equal(M.ownMotionAfterRest(10), true);
    assert.equal(M.ownMotionAfterRest(500), false);
    assert.equal(M.ownMotionAfterRest(NaN), false);
});

test("grid_lines_stop_at_the_rounded_corners", () => {
    assert.equal(M.gridInset(16, 16), 0, "past the radius: whole");
    assert.equal(M.gridInset(40, 16), 0);
    near(M.gridInset(0, 16), 16, 1e-9, "on the edge: the whole radius");
    near(M.gridInset(8, 16), 16 - Math.sqrt(256 - 64), 1e-9);
    assert.equal(M.gridInset(5, 0), 0, "square corners");
    near(M.gridInset(-3, 16), 16, 1e-9);
    assert.equal(M.gridInset(NaN, 16), 0);
});

test("own_motion_ends_without_a_view", () => {
    assert.equal(M.ownMotionNow(false, true, 0), false);
    assert.equal(M.ownMotionNow(true, true, 99999), true, "moving: until its rest");
    assert.equal(M.ownMotionNow(true, false, 10), true, "just asked: its first view is on its way");
    assert.equal(M.ownMotionNow(true, false, 1000), false, "asked long ago, nothing moved: no motion");
    assert.equal(M.ownMotionNow(true, false, NaN), false);
});

test("lowest_free_place", () => {
    assert.equal(M.freePlace(0), 1);
    assert.equal(M.freePlace(0b1), 2);
    assert.equal(M.freePlace(0b10010), 1);
    assert.equal(M.freePlace(0b011111111), 9);
    assert.equal(M.freePlace(0b111111111), 0, "all nine taken");
    assert.equal(M.freePlace(0x3ff), 0);
    for (const bad of [-1, 1.5, NaN, "0", null])
        assert.equal(M.freePlace(bad), 0);
    assert.equal(M.placesMask([{ n: 2 }, { n: 5 }]), 0b10010);
    assert.equal(M.placesMask([{ n: 0 }, { n: 10 }, { n: 1.5 }, null]), 0);
    assert.equal(M.placesMask(null), 0);
});

// retours-4 L2: a place's view on the screen through the current camera (the overview).
test("placeOnScreen_maps_a_place_through_the_camera", () => {
    const view = { x: -1000, y: -500, zoom: 0.25, w: 1920, h: 1080 };
    const r = M.placeOnScreen({ n: 1, x: 0, y: 0, zoom: 1 }, view);
    assert.deepEqual(JSON.parse(JSON.stringify(r)), { x: 250, y: 125, w: 480, h: 270 });
    const half = M.placeOnScreen({ n: 2, x: -1000, y: -500, zoom: 0.5 }, view);
    assert.deepEqual(JSON.parse(JSON.stringify(half)), { x: 0, y: 0, w: 960, h: 540 }, "a place at zoom 0.5 shows twice the canvas");
    const same = M.placeOnScreen({ n: 3, x: 40, y: 60, zoom: 2 }, { x: 40, y: 60, zoom: 2, w: 1920, h: 1080 });
    assert.deepEqual(JSON.parse(JSON.stringify(same)), { x: 0, y: 0, w: 1920, h: 1080 }, "the camera on the place: the whole screen");
    assert.equal(M.placeOnScreen(null, view), null);
    assert.equal(M.placeOnScreen({ n: 1, x: 0, y: 0, zoom: 0 }, view), null);
    assert.equal(M.placeOnScreen({ n: 1, x: 0, y: 0, zoom: 1 }, { x: 0, y: 0, zoom: 1, w: 0, h: 0 }), null, "no view yet");
});

test("sameRect_and_sameFit_compare_the_numbers", () => {
    assert.equal(M.sameRect({ x: 1, y: 2, w: 3, h: 4 }, { x: 1, y: 2, w: 3, h: 4 }), true);
    assert.equal(M.sameRect({ x: 1, y: 2, w: 3, h: 4 }, { x: 1, y: 2, w: 3, h: 5 }), false);
    assert.equal(M.sameRect(null, { x: 1, y: 2, w: 3, h: 4 }), false);
    assert.equal(M.sameFit({ s: 0.5, ox: 1, oy: 2 }, { s: 0.5, ox: 1, oy: 2 }), true);
    assert.equal(M.sameFit({ s: 0.5, ox: 1, oy: 2 }, { s: 0.5, ox: 1, oy: 3 }), false);
    assert.equal(M.sameFit(undefined, null), false);
});

// retours-7: the map's texts follow the OS's language; workspaces, not places.
test("texts_in_the_os_language", () => {
    assert.equal(M.text("rename", "fr"), "Renommer");
    assert.equal(M.text("rename", "en"), "Rename");
    assert.equal(M.text("forget", "fr"), "Supprimer l'espace");
    assert.equal(M.text("save", "en"), "Save a workspace here");
    assert.equal(M.text("goto", undefined), "Aller ici", "French by default");
    assert.equal(M.text("nope", "fr"), "");
    for (const k of Object.keys(M.TEXTS))
        for (const lang of ["fr", "en"])
            assert.ok(!/\blieux?\b|\bplaces?\b/i.test(M.text(k, lang)), k + " " + lang);
});

// ---- r9: windows keyed by their address

// The rows a plan leaves, as a ListModel would: each row an object that a move keeps.
function applyPlan(rows, ops, keys) {
    const out = rows.slice();
    for (const o of ops) {
        if (o.op === "remove")
            out.splice(o.at, 1);
        else if (o.op === "move")
            out.splice(o.to, 0, out.splice(o.from, 1)[0]);
        else if (o.op === "insert")
            out.splice(o.at, 0, { key: keys[o.at], fresh: true });
        else
            throw new Error("unknown op " + o.op);
    }
    return out;
}

function checkPlan(fromKeys, toKeys) {
    const rows = fromKeys.map((key) => ({ key: key, fresh: false }));
    const ops = M.syncPlan(fromKeys, toKeys);
    const out = applyPlan(rows, ops, toKeys);
    same(out.map((r) => r.key), plain(toKeys), "the rows end in the new order");
    for (const r of rows) { // a row whose key stays is the same object, never made again
        if (toKeys.includes(r.key))
            assert.ok(out.includes(r), "kept: " + r.key);
    }
    for (const r of out)
        assert.equal(r.fresh, !fromKeys.includes(r.key), "made only for a new key: " + r.key);
    return ops;
}

test("windowKeys_address_else_order", () => {
    same(M.windowKeys([{ a: "0xa" }, { a: "0x5f" }]), ["0xa", "0x5f"]);
    same(M.windowKeys([{}, { a: "" }]), ["#0", "#1"], "an older toile: by order");
    same(M.windowKeys([{ a: "0xa" }, { a: "0xa" }, { a: "0xB" }, { a: 12 }, null]), ["0xa", "#1", "#2", "#3", "#4"],
        "a repeated or bad address: by order");
    same(M.windowKeys(null), []);
    assert.ok(M.keyIsAddress("0x55d3c0a1b2c0") && !M.keyIsAddress("#0") && !M.keyIsAddress("0x") && !M.keyIsAddress(undefined));
});

test("syncPlan_reorder_open_close", () => {
    same(checkPlan(["0xa", "0xb", "0xc"], ["0xa", "0xb", "0xc"]), [], "the same scene: nothing");
    same(checkPlan(["0xa", "0xb"], ["0xb", "0xa"]), [{ op: "move", from: 1, to: 0 }], "a swap: one move, no row made");
    same(checkPlan(["0xa", "0xc"], ["0xa", "0xb", "0xc"]), [{ op: "insert", at: 1 }], "a window opens in the middle");
    same(checkPlan(["0xa", "0xb", "0xc"], ["0xa", "0xc"]), [{ op: "remove", at: 1 }], "a window closes");
    checkPlan(["0xa", "0xb", "0xc", "0xd"], ["0xe", "0xd", "0xb", "0xf"]);
    checkPlan([], ["0x1", "0x2"]);
    same(checkPlan(["0x1", "0x2"], []), [{ op: "remove", at: 1 }, { op: "remove", at: 0 }]);
    // A larger shuffle with opens and closes: every kept row survives.
    const from = Array.from({ length: 40 }, (_, i) => "0x" + (i + 1).toString(16));
    const to = from.filter((_, i) => i % 3 !== 0).reverse();
    to.splice(5, 0, "0xabc", "0xdef");
    checkPlan(from, to);
    // 256 rows reversed: at most one step per row.
    const big = Array.from({ length: 256 }, (_, i) => "0x" + (i + 1).toString(16));
    assert.ok(checkPlan(big, big.slice().reverse()).length <= 256);
});

// Without addresses (a toile older than r9), the rows go by order as before: no move.
test("syncPlan_by_order_without_addresses", () => {
    const keys = (n) => M.windowKeys(Array.from({ length: n }, () => ({ a: "" })));
    same(checkPlan(keys(3), keys(3)), []);
    same(checkPlan(keys(3), keys(1)), [{ op: "remove", at: 2 }, { op: "remove", at: 1 }], "the last rows go");
    same(checkPlan(keys(1), keys(3)), [{ op: "insert", at: 1 }, { op: "insert", at: 2 }], "added at the end");
    // From the order to the addresses (a toile reloaded): the rows are made again.
    same(checkPlan(keys(2), ["0xa", "0xb"]).map((o) => o.op), ["remove", "remove", "insert", "insert"]);
});

test("lerpRect", () => {
    same(M.lerpRect({ x: 0, y: 10, w: 100, h: 50 }, { x: 100, y: -10, w: 200, h: 50 }, 0.5), { x: 50, y: 0, w: 150, h: 50 });
    same(M.lerpRect({ x: 1, y: 2, w: 3, h: 4 }, { x: 5, y: 6, w: 7, h: 8 }, 0), { x: 1, y: 2, w: 3, h: 4 });
    same(M.lerpRect({ x: 1, y: 2, w: 3, h: 4 }, { x: 5, y: 6, w: 7, h: 8 }, 1), { x: 5, y: 6, w: 7, h: 8 });
});
