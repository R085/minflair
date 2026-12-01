// Unit tests for config/quickshell/Core/Utils/toile_prefs.js: toile's settings and binds as the HUD
// reads them, and the `set` commands it builds.
// Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const S = loadQmlJs(join(root, "config/quickshell/Core/Utils/toile_prefs.js"));

const plain = (v) => (v === null || v === undefined ? v : JSON.parse(JSON.stringify(v)));
const same = (actual, expected, msg) => assert.deepStrictEqual(plain(actual), expected, msg);

// The shape the contract gives (retours-4, "Protocole HUD").
const SETTINGS = [
    { key: "pan_inertia", type: "bool", value: true, default: true, label: "Inertie du glissement",
      help: "La vue continue sur sa lancée.", group: "Navigation" },
    { key: "pan_speed", type: "num", value: 1, default: 1, min: 0.25, max: 3, step: 0.05,
      label: "Vitesse du glissement", help: "Pavé tactile, trois doigts.", group: "Navigation" },
    { key: "swipe_direction", type: "enum", value: "natural", default: "natural",
      choices: [{ value: "natural", label: "Naturel" }, { value: "inverted", label: "Inversé" }],
      label: "Sens du balayage à 4 doigts", help: "", group: "Gestes" },
    { key: "follow_new", type: "bool", value: false, default: true, label: "Suivre les nouvelles fenêtres",
      help: "", group: "Navigation" },
];

test("settings_reply_parses_every_type", () => {
    const list = S.parseSettings(JSON.stringify(SETTINGS));
    assert.equal(list.length, 4);
    same(list[0], { key: "pan_inertia", type: "bool", label: "Inertie du glissement",
                    help: "La vue continue sur sa lancée.", group: "Navigation", value: true, def: true });
    same(list[1], { key: "pan_speed", type: "num", label: "Vitesse du glissement", help: "Pavé tactile, trois doigts.",
                    group: "Navigation", min: 0.25, max: 3, step: 0.05, decimals: 2, value: 1, def: 1 });
    same(list[2].choices, [{ value: "natural", label: "Naturel", sendable: true },
                           { value: "inverted", label: "Inversé", sendable: true }]);
    assert.equal(list[2].value, "natural");
    assert.equal(list[3].def, true);
    assert.equal(list[3].value, false);
});

test("settings_groups_keep_toile_order", () => {
    const groups = S.groupSettings(S.parseSettings(JSON.stringify(SETTINGS)));
    same(groups.map((g) => [g.group, g.items.map((s) => s.key)]),
         [["Navigation", ["pan_inertia", "pan_speed", "follow_new"]], ["Gestes", ["swipe_direction"]]]);
    same(S.groupSettings(null), []);
});

test("settings_reply_not_an_array_is_null", () => {
    for (const bad of ["", "unknown request", "{}", "{\"key\":\"a\"}", "null", "42", "[", "x".repeat(40000)])
        assert.equal(S.parseSettings(bad), null, bad.slice(0, 20));
    assert.equal(S.parseSettings(null), null);
    same(S.parseSettings("[]"), []);
});

test("malformed_entries_are_left_out_one_by_one", () => {
    const good = SETTINGS[0];
    const bad = [
        null, 3, "x", [],
        { ...good, key: "Pan" }, { ...good, key: "pan inertia" }, { ...good, key: "a;b" }, { ...good, key: "" },
        { ...good, key: "k".repeat(49) }, { ...good, key: 3 },
        { ...good, type: "string" }, { ...good, type: undefined },
        { ...good, value: "true" }, { ...good, value: 2 },
        { key: "n", type: "num", value: 1, min: 3, max: 1 }, { key: "n", type: "num", value: 1, min: 0 },
        { key: "n", type: "num", value: NaN, min: 0, max: 1 }, { key: "n", type: "num", value: "1", min: 0, max: 2 },
        { key: "n", type: "num", value: 1, min: 0, max: 1e7 },
        { key: "e", type: "enum", value: "c", choices: ["a", "b"] }, { key: "e", type: "enum", value: "a", choices: [] },
        { key: "e", type: "enum", value: "a", choices: "a" }, { key: "e", type: "enum", value: "a", choices: ["a", "a"] },
        { key: "e", type: "enum", value: "a", choices: ["a", 3] },
    ];
    const list = S.parseSettings(JSON.stringify([...bad, good]));
    same(list.map((s) => s.key), ["pan_inertia"]);
});

test("first_entry_wins_on_a_repeated_key_and_count_is_bounded", () => {
    const twice = [SETTINGS[0], { ...SETTINGS[0], value: false }];
    assert.equal(S.parseSettings(JSON.stringify(twice))[0].value, true);
    const many = Array.from({ length: 100 }, (_, i) => ({ key: "k" + i, type: "bool", value: true }));
    assert.equal(S.parseSettings(JSON.stringify(many)).length, S.SETTINGS_COUNT_MAX);
});

test("texts_are_plain_and_bounded_with_fallbacks", () => {
    const s = S.parseSettings(JSON.stringify([{ key: "a_b", type: "bool", value: 1, label: "", help: "x\ny\u0007z",
                                                group: "  " }]))[0];
    assert.equal(s.label, "a_b", "no label: the key");
    assert.equal(s.help, "x y z");
    assert.equal(s.group, S.DEFAULT_GROUP);
    assert.equal(s.value, true, "1 is true");
    assert.equal(s.def, true, "no default: the value");
    const long = S.parseSettings(JSON.stringify([{ key: "a", type: "bool", value: false, label: "é".repeat(200),
                                                   help: "h".repeat(1000) }]))[0];
    assert.equal(long.label.length, S.LABEL_MAX);
    assert.equal(long.help.length, S.HELP_MAX);
    assert.equal(S.text("<b>gras</b>", 80), "<b>gras</b>", "kept as is: shown as plain text");
});

test("num_step_defaults_and_decimals", () => {
    const s = S.parseSettings(JSON.stringify([{ key: "z", type: "num", value: 50, min: 0, max: 200 }]))[0];
    assert.equal(s.step, 2);
    assert.equal(s.decimals, 0);
    assert.equal(S.stepDecimals(0.05), 2);
    assert.equal(S.stepDecimals(0.25), 2);
    assert.equal(S.stepDecimals(0.1), 1);
    assert.equal(S.stepDecimals(1), 0);
    assert.equal(S.stepDecimals(1 / 3), 4);
    assert.equal(S.stepDecimals(0), 0);
});

test("enum_choices_as_strings_or_objects_unsendable_shown_not_sent", () => {
    const s = S.parseSettings(JSON.stringify([{ key: "e", type: "enum", value: "Aussi",
                                                choices: ["off", "Aussi", { value: "x y", label: "" }] }]))[0];
    same(s.choices, [{ value: "off", label: "off", sendable: true }, { value: "Aussi", label: "Aussi", sendable: false },
                     { value: "x y", label: "x y", sendable: false }]);
    assert.equal(S.cmdSet(s, "Aussi"), null);
    assert.equal(S.cmdSet(s, "x y"), null);
    assert.equal(S.cmdSet(s, "off"), "toile set e off");
});

test("set_commands", () => {
    const [b, n, e] = S.parseSettings(JSON.stringify(SETTINGS));
    assert.equal(S.cmdSettings(), "toile settings");
    assert.equal(S.cmdBinds(), "toile binds");
    assert.equal(S.cmdSet(b, true), "toile set pan_inertia 1");
    assert.equal(S.cmdSet(b, false), "toile set pan_inertia 0");
    assert.equal(S.cmdSet(n, 1.5), "toile set pan_speed 1.50");
    assert.equal(S.cmdSet(n, 1.234), "toile set pan_speed 1.25", "snapped to the step");
    assert.equal(S.cmdSet(n, 99), "toile set pan_speed 3.00", "clamped");
    assert.equal(S.cmdSet(n, -5), "toile set pan_speed 0.25");
    assert.equal(S.cmdSet(e, "inverted"), "toile set swipe_direction inverted");
    for (const bad of [S.cmdSet(b, 1), S.cmdSet(b, "1"), S.cmdSet(n, NaN), S.cmdSet(n, "1"), S.cmdSet(n, Infinity),
                       S.cmdSet(e, "other"), S.cmdSet(e, "natural; rm"), S.cmdSet(null, true),
                       S.cmdSet({ ...b, key: "a b" }, true), S.cmdSet({ ...b, type: "x" }, true)])
        assert.equal(bad, null);
    const neg = S.parseSettings(JSON.stringify([{ key: "o", type: "num", value: 0, min: -1, max: 1, step: 0.1 }]))[0];
    assert.equal(S.cmdSet(neg, -0.04), "toile set o 0.0", "no -0");
    assert.equal(S.cmdSet(neg, -0.66), "toile set o -0.7");
    // What ToileIpc lets through, within toile's 128 bytes.
    for (const c of [S.cmdSet(n, 2.75), S.cmdSet(neg, -1), S.cmdSet(e, "natural"), S.cmdSet(b, true)]) {
        assert.match(c, /^toile( [a-z0-9._-]+)+$/, c);
        assert.ok(c.length <= 128);
    }
});

test("with_value_and_is_default", () => {
    const list = S.parseSettings(JSON.stringify(SETTINGS));
    const next = S.withValue(list, "pan_speed", 2);
    assert.notEqual(next, list, "a new array");
    assert.equal(S.findSetting(next, "pan_speed").value, 2);
    assert.equal(S.findSetting(list, "pan_speed").value, 1, "the old list is left alone");
    assert.equal(S.withValue(list, "nope", 1), list);
    assert.equal(S.isDefault(S.findSetting(list, "pan_speed")), true);
    assert.equal(S.isDefault(S.findSetting(next, "pan_speed")), false);
    assert.equal(S.isDefault(S.findSetting(list, "follow_new")), false);
    assert.equal(S.isDefault(S.findSetting(list, "swipe_direction")), true);
    assert.equal(S.findSetting(null, "x"), null);
});

test("binds_reply", () => {
    const reply = JSON.stringify([
        { group: "Navigation", keys: "SUPER + CTRL + ←/→", action: "Lieu précédent / suivant", gesture: "4 doigts ←/→" },
        { group: "Zoom", keys: "", action: "Zoomer", gesture: "Pincer" },
        { group: "", keys: "SUPER + Z", action: "Vue globale", gesture: "" },
        { group: "x", keys: "", action: "rien", gesture: "" },
        { group: "x", keys: "SUPER + A", action: "", gesture: "" },
        "x", null,
    ]);
    same(S.parseBinds(reply), [
        { group: "Navigation", keys: "SUPER + CTRL + ←/→", action: "Lieu précédent / suivant", gesture: "4 doigts ←/→" },
        { group: "Zoom", keys: "", action: "Zoomer", gesture: "Pincer" },
        { group: "Toile", keys: "SUPER + Z", action: "Vue globale", gesture: "" },
    ]);
    for (const bad of ["", "unknown request", "{}", null])
        assert.equal(S.parseBinds(bad), null);
});

test("layout_changes_with_the_list_not_the_values", () => {
    const list = S.parseSettings(JSON.stringify(SETTINGS));
    const l = S.layout(list);
    same(JSON.parse(l), [{ group: "Navigation", keys: ["pan_inertia", "pan_speed", "follow_new"], types: ["bool", "num", "bool"] },
                         { group: "Gestes", keys: ["swipe_direction"], types: ["enum"] }]);
    assert.equal(S.layout(S.withValue(list, "pan_speed", 2)), l);
    assert.notEqual(S.layout(list.slice(1)), l);
    assert.equal(S.layout(null), "[]");
});
