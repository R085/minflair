// Unit tests for config/quickshell/Core/Utils/Morph.js, the pure half of MorphSurface.
// Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const M = loadQmlJs(join(root, "config/quickshell/Core/Utils/Morph.js"));

// Objects made inside the vm context have another Object.prototype: compare plain copies.
const plain = (v) => (v === null || v === undefined ? v : JSON.parse(JSON.stringify(v)));
const same = (actual, expected, msg) => assert.deepStrictEqual(plain(actual), expected, msg);
const near = (a, b, msg) => assert.ok(Math.abs(a - b) < 1e-4, `${msg ?? ""} ${a} != ${b}`);

// Qt.Corner values, as QML passes them.
const TOP_LEFT = 0, TOP_RIGHT = 1, BOTTOM_LEFT = 2, BOTTOM_RIGHT = 3;

const seed = { x: 1900, y: 1060, w: 20, h: 20, r: 20 };
const open = { x: 1600, y: 880, w: 320, h: 200, r: 24 };

test("lerp_and_phase", () => {
    assert.equal(M.lerp(10, 20, 0), 10);
    assert.equal(M.lerp(10, 20, 1), 20);
    assert.equal(M.lerp(10, 20, 0.5), 15);
    near(M.phase(0.5, 0.4, 1), 0.1667, "phase(0.5, 0.4, 1)");
    assert.equal(M.phase(0.2, 0.4, 1), 0, "before the window");
    assert.equal(M.phase(1.5, 0.4, 1), 1, "after the window");
    assert.equal(M.phase(-3, 0, 0.3), 0);
    assert.equal(M.phase(0.3, 0, 0.3), 1);
    assert.equal(M.phase(0.7, 0.7, 0.7), 1, "empty window: a step at its edge");
    assert.equal(M.phase(0.6, 0.7, 0.7), 0);
    assert.equal(M.phase(NaN, 0, 1), 0, "NaN never escapes");
});

test("mixRect_ends_and_middle", () => {
    const a = { x: 0, y: 10, w: 100, h: 50, r: 4 };
    const b = { x: 100, y: 30, w: 300, h: 150, r: 20 };
    same(M.mixRect(a, b, 0), a);
    same(M.mixRect(a, b, 1), b);
    same(M.mixRect(a, b, 0.5), { x: 50, y: 20, w: 200, h: 100, r: 12 });
    same(M.mixRect({ x: 1, y: 2, w: 3, h: 4 }, { x: 1, y: 2, w: 3, h: 4 }, 0.5), { x: 1, y: 2, w: 3, h: 4, r: 0 },
         "a missing radius is 0");
});

test("outgoing_and_incoming_phases", () => {
    same(M.outgoing(0), { opacity: 1, scale: 1 });
    assert.equal(M.outgoing(0.3).opacity, 0);
    near(M.outgoing(0.3).scale, 0.96);
    assert.equal(M.outgoing(1).opacity, 0);
    assert.equal(M.incoming(0.4).opacity, 0);
    near(M.incoming(0.4).scale, 0.94);
    assert.equal(M.incoming(0).opacity, 0);
    same(M.incoming(1), { opacity: 1, scale: 1 });
    // From a partial look (a retarget mid-course): continuous at p = 0, same end as the plain phases.
    const look = { opacity: 0.4, scale: 0.97 };
    same(M.outgoingFrom(0, look), look);
    assert.equal(M.outgoingFrom(0.3, look).opacity, 0);
    near(M.outgoingFrom(0.3, look).scale, 0.96);
    same(M.incomingFrom(0, look), look);
    same(M.incomingFrom(0.4, look), look);
    same(M.incomingFrom(1, look), { opacity: 1, scale: 1 });
    same(M.outgoingFrom(0.15, { opacity: 1, scale: 1 }), plain(M.outgoing(0.15)));
    same(M.incomingFrom(0.7, { opacity: 0, scale: 0.94 }), plain(M.incoming(0.7)));
});

test("anchoredRect_keeps_its_corner", () => {
    const size = { w: 320, h: 200, r: 24 };
    const r = M.anchoredRect(size, BOTTOM_RIGHT, seed);
    same(r, open);
    assert.equal(r.x + r.w, seed.x + seed.w, "right edge fixed");
    assert.equal(r.y + r.h, seed.y + seed.h, "bottom edge fixed");
    same(M.anchoredRect(size, TOP_LEFT, seed), { x: 1900, y: 1060, w: 320, h: 200, r: 24 });
    same(M.anchoredRect(size, TOP_RIGHT, seed), { x: 1600, y: 1060, w: 320, h: 200, r: 24 });
    same(M.anchoredRect(size, BOTTOM_LEFT, seed), { x: 1900, y: 880, w: 320, h: 200, r: 24 });
    same(M.anchoredRect({ w: 10, h: 10 }, TOP_LEFT, seed), { x: 1900, y: 1060, w: 10, h: 10, r: 20 },
         "no radius in the size: the outer one");
});

test("maskRect_follows_key_and_busy", () => {
    assert.equal(M.maskRect(open, "", false), null);
    assert.equal(M.maskRect(open, "", true), open);
    assert.equal(M.maskRect(open, "minimap", false), open);
    assert.equal(M.maskRect(open, "minimap", true), open);
    assert.equal(M.maskRect(null, "minimap", true), null);
});

test("unionRect", () => {
    same(M.unionRect(seed, open), { x: 1600, y: 880, w: 320, h: 200, r: 24 }, "seed inside: the open rect");
    same(M.unionRect({ x: 0, y: 0, w: 10, h: 10, r: 2 }, { x: 20, y: 5, w: 10, h: 10, r: 4 }),
         { x: 0, y: 0, w: 30, h: 15, r: 4 });
    same(M.unionRect(null, open), open);
    same(M.unionRect(open, null), open);
    assert.equal(M.unionRect(null, null), null);
});

test("ease_matches_qt_curves", () => {
    for (const opening of [true, false]) {
        assert.equal(M.ease(0, opening), 0);
        assert.equal(M.ease(1, opening), 1);
    }
    near(M.ease(0.5, true), 1 - Math.pow(0.5, 5), "OutQuint");
    near(M.ease(0.5, false), 1 - Math.pow(0.5, 3), "OutCubic");
    assert.equal(M.ease(2, true), 1);
    assert.equal(M.ease(-1, false), 0);
});

test("timeline_factor_zero", () => {
    // Review Focus 5: animations off -> the final state at once, exact mask, busy never stuck.
    const s0 = M.initialState(seed);
    same(s0.rect, seed);
    assert.equal(s0.busy, false);
    const s1 = M.stepState(s0, "minimap", false, open);
    assert.equal(s1.busy, false);
    assert.equal(s1.settledKey, "minimap");
    assert.equal(s1.progress, 1);
    same(s1.rect, open);
    same(M.maskRect(s1.rect, s1.key, s1.busy), open);
    const s2 = M.stepState(s1, "", false);
    assert.equal(s2.busy, false);
    assert.equal(s2.settledKey, "");
    same(s2.rect, seed);
    assert.equal(M.maskRect(s2.rect, s2.key, s2.busy), null);
    // Turned off mid-course: still final at once.
    const mid = M.advance(M.stepState(s0, "minimap", true, open), 0.5);
    assert.equal(mid.busy, true);
    const off = M.stepState(mid, "", false);
    assert.equal(off.busy, false);
    same(off.rect, seed);
});

test("timeline_open_advance_settle", () => {
    const s0 = M.initialState(seed);
    const s1 = M.stepState(s0, "minimap", true, open);
    assert.equal(s1.busy, true);
    assert.equal(s1.opening, true);
    assert.equal(s1.settledKey, "", "settled only at the end");
    same(s1.rect, seed, "starts at the seed");
    same(s1.to, open);
    const s2 = M.advance(s1, 0.5);
    same(s2.rect, plain(M.mixRect(seed, open, M.ease(0.5, true))));
    assert.equal(s2.busy, true);
    const s3 = M.advance(s2, 1);
    assert.equal(s3.busy, false);
    assert.equal(s3.settledKey, "minimap");
    same(s3.rect, open);
    assert.equal(M.advance(s3, 0.2), s3, "advance at rest changes nothing");
    assert.equal(M.stepState(s3, "minimap", true, open), s3, "same key: no restart");
    const s4 = M.stepState(s3, "", true);
    assert.equal(s4.opening, false);
    same(s4.to, seed);
    same(s4.rect, open);
});

test("timeline_retarget_starts_from_current_geometry", () => {
    const other = { x: 1700, y: 980, w: 220, h: 100, r: 24 };
    let s = M.advance(M.stepState(M.initialState(seed), "minimap", true, open), 0.37);
    const before = plain(s.rect);
    s = M.stepState(s, "other", true, other);
    same(s.rect, before, "no jump at the retarget");
    same(s.from, before);
    same(s.to, other);
    // Every step of the new timeline moves less than 1 px when frames are 1/1000 of it.
    let prev = s.rect;
    for (let i = 1; i <= 1000; i++) {
        const next = M.advance(s, i / 1000).rect;
        for (const k of ["x", "y", "w", "h", "r"])
            assert.ok(Math.abs(next[k] - prev[k]) <= 1, `frame ${i} ${k}: ${prev[k]} -> ${next[k]}`);
        prev = next;
    }
    same(prev, other);
    // Back to the seed mid-course.
    s = M.stepState(M.advance(s, 0.2), "", true);
    assert.equal(s.opening, false);
    same(s.to, seed);
});

test("rectAt_is_the_one_geometry", () => {
    const s = M.stepState(M.initialState(seed), "minimap", true, open);
    same(M.rectAt(s, 0), seed);
    same(M.rectAt(s, 0.5), plain(M.mixRect(seed, open, M.ease(0.5, true))));
    same(M.rectAt(s, 0.5), plain(M.advance(s, 0.5).rect), "advance uses rectAt");
    same(M.rectAt(s, 1), open);
    // A live target (content resized mid-morph) replaces state.to.
    const bigger = { x: 1500, y: 880, w: 420, h: 200, r: 24 };
    same(M.rectAt(s, 1, bigger), bigger);
    same(M.settle(s, bigger).rect, bigger);
    same(M.settle(s).rect, open);
    same(M.rectAt(M.settle(s), 0.3, bigger), bigger, "at rest: the live target");
});

test("maskOf_covers_every_frame", () => {
    // A seed wider than the content: it sticks out of the open rect on the anchored corner's side.
    const wide = { x: 1600, y: 1060, w: 320, h: 20, r: 10 };
    const narrow = M.anchoredRect({ w: 120, h: 260, r: 24 }, BOTTOM_RIGHT, wide);
    let s = M.stepState(M.initialState(wide), "c", true, narrow);
    const mask = M.maskOf(s);
    same(mask, plain(M.unionRect(wide, narrow)), "the union from the first frame");
    for (let i = 0; i <= 100; i++) {
        const r = M.rectAt(s, i / 100);
        assert.ok(r.x >= mask.x - 1e-9 && r.y >= mask.y - 1e-9 && r.x + r.w <= mask.x + mask.w + 1e-9
                  && r.y + r.h <= mask.y + mask.h + 1e-9, `frame ${i} outside the mask`);
    }
    s = M.settle(s);
    same(M.maskOf(s), plain(narrow), "settled: the open rect");
    s = M.stepState(s, "", true);
    same(M.maskOf(s), plain(M.unionRect(narrow, wide)), "closing: open rect and seed");
    assert.equal(M.maskOf(M.settle(s)), null, "folded at rest");
    // The corner seed inside the open rect: exactly the final rect.
    same(M.maskOf(M.stepState(M.initialState(seed), "minimap", true, open)), open);
});
