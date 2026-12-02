// Unit tests for config/quickshell/Core/Utils/HudLayer.js, the pure half of the split HUD's layers
// (Core/Components/HudLayer.qml). Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const H = loadQmlJs(join(root, "config/quickshell/Core/Utils/HudLayer.js"));

const plain = (v) => (v === null || v === undefined ? v : JSON.parse(JSON.stringify(v)));
const same = (actual, expected, msg) => assert.deepStrictEqual(plain(actual), expected, msg);
const screen = { w: 1920, h: 1080 };

test("ceil_to_the_step_and_cuts_to_four", () => {
    assert.equal(H.STEP, 16);
    same([0, -3, 1, 16, 17, 31.5, 32].map((v) => H.ceilTo(v)), [0, 0, 16, 16, 32, 32, 32]);
    assert.equal(H.ceilTo(5, 4), 8);
    assert.equal(H.ceilTo(NaN), 0);
    // Cut lines: multiples of 4, whole physical pixels at 1, 1.25, 1.5, 1.75 and 2.
    assert.equal(H.CUT, 4);
    for (const v of [0, 1, 2, 3, 5, 6, 401, 402, 1079]) {
        const c = H.snapCut(v);
        assert.equal(c % 4, 0, `${v} -> ${c}`);
        assert.ok(Math.abs(c - v) <= 2, `${v} -> ${c}`);
        for (const s of [1, 1.25, 1.5, 1.75, 2])
            assert.equal((c * s) % 1, 0, `${c} at ${s}`);
    }
});

test("union_and_envelope_with_margins", () => {
    same(H.union(null, null), null);
    same(H.union({ x: 10, y: 20, w: 0, h: 5 }, null), null, "an empty rect counts for nothing");
    same(H.union({ x: 10, y: 20, w: 30, h: 40 }, null), { x: 10, y: 20, w: 30, h: 40 });
    same(H.union({ x: 10, y: 20, w: 30, h: 40 }, { x: 0, y: 50, w: 5, h: 100 }), { x: 0, y: 20, w: 40, h: 130 });
    same(H.envelope([], 4), null);
    same(H.envelope([null, { x: 8, y: 100, w: 2, h: 2 }], 0), { x: 8, y: 100, w: 2, h: 2 });
    // A morph's start and end, and the edge's light shadow (4 px).
    same(H.envelope([{ x: 0, y: 500, w: 8, h: 80 }, { x: 0, y: 48, w: 560, h: 900 }], 4), { x: -4, y: 44, w: 568, h: 908 });
    same(H.envelope([{ x: 0, y: 0, w: 10, h: 10 }], -3), { x: 0, y: 0, w: 10, h: 10 }, "a negative margin is none");
});

test("size_for_each_anchor", () => {
    const env = { x: -4, y: 44, w: 568, h: 908 };
    // Left: across from the left edge to the envelope's right side, rounded up; full height.
    same(H.sizeFor("left", env, screen), { w: 576, h: 1080 });
    // Right: from the right edge to the envelope's left side.
    same(H.sizeFor("right", { x: 1400, y: 80, w: 520, h: 600 }, screen), { w: 528, h: 1080 });
    // Bottom: from the bottom edge up to the envelope's top.
    same(H.sizeFor("bottom", { x: 700, y: 700, w: 500, h: 372 }, screen), { w: 1920, h: 384 });
    // Top: from the top edge down to the envelope's bottom.
    same(H.sizeFor("top", { x: 600, y: 0, w: 700, h: 75 }, screen), { w: 1920, h: 80 });
    // The bottom-right corner (the minimap): both.
    same(H.sizeFor("bottom-right", { x: 1500, y: 800, w: 412, h: 272 }, screen), { w: 432, h: 288 });
    // Top-left (the catcher): the screen when its envelope is the screen.
    same(H.sizeFor("top-left", { x: 0, y: 0, w: 1920, h: 1080 }, screen), { w: 1920, h: 1080 });
    // Never past the screen.
    same(H.sizeFor("left", { x: 0, y: 0, w: 5000, h: 10 }, screen), { w: 1920, h: 1080 });
});

test("a_folded_layer_is_one_pixel_across", () => {
    same(H.sizeFor("left", null, screen), { w: 1, h: 1080 });
    same(H.sizeFor("right", null, screen), { w: 1, h: 1080 });
    same(H.sizeFor("bottom", null, screen), { w: 1920, h: 1 });
    same(H.sizeFor("bottom-right", null, screen), { w: 1, h: 1 });
    same(H.sizeFor("top-left", null, screen), { w: 1, h: 1 });
    same(H.sizeFor("top-left", { x: 3, y: 3, w: 0, h: 9 }, screen), { w: 1, h: 1 }, "an empty envelope folds");
    same(H.sizeFor("left", null, { w: 0, h: NaN }), { w: 1, h: 1 }, "no screen yet: 1 x 1");
});

test("origin_follows_the_anchors", () => {
    same(H.origin("left", { w: 576, h: 1080 }, screen), { x: 0, y: 0 });
    same(H.origin("right", { w: 528, h: 1080 }, screen), { x: 1392, y: 0 });
    same(H.origin("bottom", { w: 1920, h: 384 }, screen), { x: 0, y: 696 });
    same(H.origin("bottom-right", { w: 432, h: 288 }, screen), { x: 1488, y: 792 });
    same(H.origin("top-left", { w: 1, h: 1 }, screen), { x: 0, y: 0 });
});

test("grows_at_once_shrinks_only_at_rest", () => {
    const small = { w: 16, h: 1080 }, big = { w: 576, h: 1080 };
    same(H.nextSize(small, big, false), big, "grows while moving");
    same(H.nextSize(small, big, true), big, "grows at rest");
    same(H.nextSize(big, small, false), big, "keeps its size while moving");
    same(H.nextSize(big, small, true), small, "shrinks at rest");
    same(H.nextSize({ w: 100, h: 20 }, { w: 50, h: 60 }, false), { w: 100, h: 60 }, "each size on its own");
    same(H.nextSize(null, null, true), { w: 1, h: 1 });
});

test("draws_only_at_the_size_asked", () => {
    assert.equal(H.isSized({ w: 576, h: 1080 }, 576, 1080), true);
    assert.equal(H.isSized({ w: 576, h: 1080 }, 1, 1080), false, "the configure not there yet");
    // A fractional scale may round a logical size the other way: within a pixel.
    assert.equal(H.isSized({ w: 1504, h: 1003 }, 1504, 1002), true, "1002.67 given as 1002");
    assert.equal(H.isSized({ w: 576, h: 1080 }, 574, 1080), false, "two pixels off");
    assert.equal(H.isSized({ w: 1, h: 1 }, 576, 1080), false, "shrinking");
    assert.equal(H.isSized(null, 1, 1), false);
});

test("local_region_whole_pixels_cut_to_the_layer", () => {
    // The right panel's open rect in a 528-wide layer at x = 1392.
    same(H.localRegion({ x: 1400.4, y: 80.6, w: 520, h: 600 }, { x: 1392, y: 0 }, { w: 528, h: 1080 }),
         { x: 8, y: 80, w: 520, h: 601 });
    same(H.localRegion(null, { x: 0, y: 0 }, { w: 10, h: 10 }), { x: 0, y: 0, w: 0, h: 0 });
    same(H.localRegion({ x: 0, y: 0, w: 5, h: 5 }, { x: 100, y: 0 }, { w: 10, h: 10 }), { x: 0, y: 0, w: 0, h: 0 }, "outside");
    same(H.localRegion({ x: -10, y: -10, w: 2000, h: 2000 }, { x: 0, y: 0 }, { w: 1920, h: 1080 }), { x: 0, y: 0, w: 1920, h: 1080 });
});

const layers = (...names) => JSON.stringify({ "DP-1": { levels: { "0": [], "1": [], "2": names.map((n) => ({ namespace: n })), "3": [] } } });

test("order_verdict", () => {
    // The session's order: catcher, panels and minimap, bands, then Minflair's own on top.
    same(H.orderVerdict(layers("minflair-outside", "minflair-panel-left", "minflair-minimap", "minflair-frame-left",
                               "quickshell", "minflair-switcher", "quickshell")), { known: true, ok: true });
    same(H.orderVerdict(layers("minflair-outside", "quickshell")), { known: true, ok: true });
    // Without the rules a child window is created before its parent, or a reload puts a new one on top.
    same(H.orderVerdict(layers("quickshell", "minflair-outside")), { known: true, ok: false });
    same(H.orderVerdict(layers("minflair-outside", "minflair-frame-left", "minflair-panel-left", "quickshell")), { known: true, ok: false });
    // Other clients' layers do not count.
    same(H.orderVerdict(layers("waybar", "minflair-outside", "notify", "quickshell", "wofi")), { known: true, ok: true });
    // Nothing to say yet: no catcher, or no HUD.
    same(H.orderVerdict(layers("quickshell")), { known: false, ok: false });
    same(H.orderVerdict(layers("minflair-outside")), { known: false, ok: false });
    same(H.orderVerdict("not json"), { known: false, ok: false });
    same(H.orderVerdict("null"), { known: false, ok: false });
    same(H.orderVerdict("{}"), { known: false, ok: false });
    // One monitor wrong is wrong.
    const two = JSON.stringify({
        "A": { levels: { "2": [{ namespace: "minflair-outside" }, { namespace: "quickshell" }] } },
        "B": { levels: { "2": [{ namespace: "quickshell" }, { namespace: "minflair-outside" }] } }
    });
    same(H.orderVerdict(two), { known: true, ok: false });
});

test("order_notice_in_the_os_language", () => {
    assert.equal(H.orderNotice("fr"), "Règles des couches absentes");
    assert.equal(H.orderNotice("en"), "Layer rules missing");
    for (const lang of ["fr", "en"]) {
        const words = H.orderNotice(lang).split(" ").length;
        assert.ok(words >= 2 && words <= 5, `${lang}: ${words} words`);
    }
});

// The drawer's layer (split T4): anchored to the bottom edge alone, centred by the compositor; as
// wide as twice the envelope's farthest side from the screen's middle, rounded up, at the screen's
// parity so that its place is a whole pixel.
test("bottom_centre_is_centred_at_a_whole_pixel", () => {
    same(H.EDGES["bottom-center"], { bottom: true });
    // The launcher: 704 wide centred, 4 px of margin each side, 648 tall from the bottom.
    const env = { x: 1920 / 2 - 356, y: 1080 - 652, w: 712, h: 652 };
    same(H.sizeFor("bottom-center", env, screen), { w: 720, h: 656 });
    same(H.origin("bottom-center", { w: 720, h: 656 }, screen), { x: 600, y: 424 });
    // Off centre: its farthest side sets the width.
    same(H.sizeFor("bottom-center", { x: 900, y: 1000, w: 400, h: 80 }, screen), { w: 688, h: 80 }, "twice 340, rounded up");
    // An odd screen width: one more pixel, so (sw - w) / 2 stays whole.
    const odd = { w: 1365, h: 768 };
    const w = H.sizeFor("bottom-center", { x: 500, y: 700, w: 365, h: 68 }, odd).w;
    assert.equal((odd.w - w) % 2, 0, `${w}`);
    assert.equal(H.origin("bottom-center", { w, h: 80 }, odd).x % 1, 0);
    // Folded: 1 px; never past the screen.
    same(H.sizeFor("bottom-center", null, screen), { w: 1, h: 1 });
    same(H.sizeFor("bottom-center", { x: -50, y: 0, w: 3000, h: 2000 }, screen), { w: 1920, h: 1080 });
});

// Which layer owns the keyboard (split T4): the panel opened last among those that take it.
test("keyboard_owner_is_the_last_panel_opened", () => {
    const focus = ["launcher", "clipboard", "wallpaper", "screenshot", "powerMenu"];
    const own = (open, s) => H.keyboardOwner(open, Object.assign({ focus }, s));
    assert.equal(own([], {}), "");
    assert.equal(own(["dashboard"], {}), "menu");
    assert.equal(own(["controlCenter"], {}), "", "the right sidebar takes no keyboard");
    assert.equal(own(["launcher"], { drawer: true }), "drawer");
    assert.equal(own(["launcher"], { drawer: false }), "", "a focus widget without the drawer showing");
    assert.equal(own(["dashboard", "launcher"], { drawer: true }), "drawer", "the drawer opened last");
    assert.equal(own(["launcher", "dashboard"], { drawer: true }), "menu", "the menu opened last");
    assert.equal(own(["calendar", "capsule"], {}), "capsule");
    assert.equal(own(["dashboard", "controlCenter"], {}), "menu", "a panel without keyboard opened after it");
    assert.equal(own([], { minimap: true }), "minimap");
    assert.equal(own(["dashboard"], { minimap: true }), "menu", "a panel before the minimap");
    assert.equal(H.keyboardOwner(null, null), "");
});

// Split T6: the frame's four layers, edge to edge on cut lines.
test("frame_cuts_hold_the_corners_and_the_shadows", () => {
    // Minflair's defaults: an 8 px band, a 40 px bar, the windows' 32 px corner, 1 px overlap.
    const plain_ = H.frameCuts({ bezel: 8, bar: 40, radius: 32, overlap: 1, shadow: 0 });
    same(plain_, { top: 80, bottom: 44, side: 8 });
    // Hyprland's shadows (range 8, and the light edge's 4): the side bands hold the shadow they cast.
    same(H.frameCuts({ bezel: 8, bar: 40, radius: 32, overlap: 1, shadow: 12 }), { top: 80, bottom: 44, side: 20 });
    // A wide shadow passes the corners: the cuts hold it.
    same(H.frameCuts({ bezel: 8, bar: 40, radius: 8, overlap: 1, shadow: 30 }), { top: 80, bottom: 40, side: 40 });
    for (const o of [{ bezel: 8, bar: 40, radius: 13, overlap: 1, shadow: 0 }, { bezel: 6, bar: 33, radius: 21, overlap: 1, shadow: 9 },
                     { bezel: 0, bar: 0, radius: 0, overlap: 0, shadow: 0 }]) {
        const c = H.frameCuts(o);
        for (const v of [c.top, c.bottom, c.side])
            assert.equal(v % H.CUT, 0, JSON.stringify([o, c]));
        assert.equal(c.top % H.STEP, 0, "the top band's height at rest");
        assert.ok(c.top >= o.bar + o.radius + o.overlap && c.top >= o.bar + o.shadow, "the top corners and their shadow");
        assert.ok(c.bottom >= o.bezel + o.radius + o.overlap && c.bottom >= o.bezel + o.shadow, "the bottom corners");
        assert.ok(c.side >= o.bezel + o.shadow, "a side band and its shadow");
        // The top band at rest asks for exactly its cut: it meets the side bands.
        assert.equal(H.sizeFor("top", { x: 0, y: 0, w: 1920, h: c.top }, screen).h, Math.max(1, c.top));
    }
    same(H.frameCuts(null), { top: 0, bottom: 0, side: 0 });
});

// Review M7: the drawer's gate (ConvexBottomHost._syncMorph).
test("gate_step_holds_the_opening_never_the_closing", () => {
    const step = (s) => plain(H.gateStep(s));
    same(step({ open: true, gate: false, morphOpen: false, shown: false, visible: true }), { morphOpen: false, visible: true, folded: false }, "waits for its layer");
    same(step({ open: true, gate: true, morphOpen: false, shown: false, visible: true }), { morphOpen: true, visible: true, folded: false }, "opens once sized");
    same(step({ open: true, gate: false, morphOpen: true, shown: true, visible: true }), { morphOpen: true, visible: true, folded: false }, "a gate that drops while it shows changes nothing");
    same(step({ open: false, gate: true, morphOpen: true, shown: true, visible: true }), { morphOpen: false, visible: true, folded: false }, "closing never waits: the fold hands back");
    same(step({ open: false, gate: false, morphOpen: false, shown: false, visible: true }), { morphOpen: false, visible: false, folded: true }, "closed while held: folded at once, handed back");
    same(step({ open: false, gate: false, morphOpen: false, shown: false, visible: false }), { morphOpen: false, visible: false, folded: false }, "once only");
    same(step(null), { morphOpen: false, visible: false, folded: false });
});
