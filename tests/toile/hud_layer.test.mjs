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
