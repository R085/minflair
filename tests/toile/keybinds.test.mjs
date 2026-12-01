// Unit tests for config/quickshell/Modules/KeybindsCheatSheet/keybinds.js: the cheat sheet's Toile
// section, and Minflair's entries left out where toile binds the same keys.
// Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const K = loadQmlJs(join(root, "config/quickshell/Modules/KeybindsCheatSheet/keybinds.js"));

const plain = (v) => (v === null || v === undefined ? v : JSON.parse(JSON.stringify(v)));
const same = (actual, expected, msg) => assert.deepStrictEqual(plain(actual), expected, msg);

test("tokens_both_spellings", () => {
    same(K.normToken("SUPER"), { mod: "super" });
    same(K.normToken("Super"), { mod: "super" });
    same(K.normToken("CTRL"), { mod: "ctrl" });
    same(K.normToken("Maj"), { mod: "shift" });
    same(K.normToken("←"), { keys: ["left"] });
    same(K.normToken("gauche"), { keys: ["left"] });
    same(K.normToken("↕ ↔"), { keys: ["left", "right", "up", "down"] });
    same(K.normToken("flèches"), { keys: ["left", "right", "up", "down"] });
    same(K.normToken("1..9"), { keys: ["1", "2", "3", "4", "5", "6", "7", "8", "9"] });
    same(K.normToken("1…9"), { keys: ["1", "2", "3", "4", "5", "6", "7", "8", "9"] });
    same(K.normToken("1..0"), { keys: ["1", "2", "3", "4", "5", "6", "7", "8", "9", "0"] });
    same(K.normToken("digitCode(1)"), { keys: ["1"] });
    same(K.normToken("code:19"), { keys: ["0"] });
    same(K.normToken("Scroll ↓"), { keys: ["wheel"] });
    same(K.normToken("molette"), { keys: ["wheel"] });
    same(K.normToken("LClick"), { keys: ["mouse:272"] });
    same(K.normToken("Clic milieu"), { keys: ["mouse:274"] });
    same(K.normToken("Z"), { keys: ["z"] });
    same(K.normToken("="), { keys: ["="] });
    assert.equal(K.normToken(""), null);
    same(K.normToken("Vol ↑"), { keys: ["vol ↑"] }, "a named key matches only itself");
    assert.equal(K.normToken("a+b"), null);
    assert.equal(K.normToken("9..1"), null);
});

test("combos_sort_modifiers_and_expand", () => {
    same(K.combos(["Ctrl", "Super", "←"]), ["ctrl+super+left"]);
    same(K.combos(["SUPER", "CTRL", "←"]), ["ctrl+super+left"]);
    same(K.combos(["Super", "Super", "a"]), ["super+a"]);
    same(K.combos(["Super", "↕ ↔"]), ["super+left", "super+right", "super+up", "super+down"]);
    same(K.combos(["Super"]), [], "no key");
    same(K.combos(["Super", "a", "b"]), [], "two keys");
    same(K.combos(["Super", "9..1"]), [], "not understood");
});

test("toile_text_alternatives", () => {
    same(K.toileCombos("SUPER + CTRL + ←/→"), ["ctrl+super+left", "ctrl+super+right"]);
    same(K.toileCombos("SUPER + CTRL + ← / →"), ["ctrl+super+left", "ctrl+super+right"]);
    same(K.toileCombos("SUPER + = / SUPER + )"), ["super+=", "super+)"]);
    same(K.toileCombos("SUPER + = ou )"), ["super+=", "super+)"]);
    same(K.toileCombos("SUPER + 1..9"), ["super+1", "super+2", "super+3", "super+4", "super+5", "super+6", "super+7",
                                         "super+8", "super+9"]);
    same(K.toileCombos(""), []);
    same(K.toileCombos(null), []);
});

test("minflair_entries_read_like_the_cheat_sheet", () => {
    same(K.minflairCombos({ keys: ["Super", "←"], desc: "Move Focus ←→↑↓" }),
         ["super+left", "super+right", "super+up", "super+down"]);
    same(K.minflairCombos({ keys: ["Super", "digitCode(1)"], desc: "Switch to Workspace 1..0" }).length, 10);
    same(K.minflairCombos({ keys: ["Super", "Ctrl", "←"], desc: "Previous / Next Workspace" }),
         ["ctrl+super+left", "ctrl+super+right"]);
    same(K.minflairCombos({ keys: ["Super", "Scroll ↓"], desc: "Scroll Through Workspaces" }), ["super+wheel"]);
    same(K.minflairCombos({ keys: ["Super", "F"], desc: "Toggle Maximize Window" }), ["super+f"]);
    same(K.minflairCombos({ keys: [], desc: "x" }), []);
    same(K.minflairCombos(null), []);
});

const TOILE = [
    { group: "Navigation", keys: "SUPER + ←/→/↑/↓", action: "Fenêtre voisine", gesture: "" },
    { group: "Navigation", keys: "SUPER + CTRL + ←/→", action: "Lieu précédent / suivant", gesture: "4 doigts ←/→" },
    { group: "Lieux", keys: "SUPER + 1..9", action: "Aller au lieu N", gesture: "" },
    { group: "Fenêtres", keys: "SUPER + F", action: "Maximiser", gesture: "" },
    { group: "Zoom", keys: "", action: "Zoomer", gesture: "Pincer" },
];

test("entries_toile_replaces_are_left_out", () => {
    const sections = [
        { section: "Windows", binds: [
            { is_subheader: true, name: "Window Management" },
            { keys: ["Super", "Q"], desc: "Close Active Window" },
            { keys: ["Super", "F"], desc: "Toggle Maximize Window" },
            { is_subheader: true, name: "Navigation" },
            { keys: ["Super", "←"], desc: "Move Focus ←→↑↓" },
        ] },
        { section: "Workspaces", binds: [
            { is_subheader: true, name: "Workspaces" },
            // 0 is not toile's here: kept.
            { keys: ["Super", "digitCode(1)"], desc: "Switch to Workspace 1..0" },
            { keys: ["Super", "Ctrl", "←"], desc: "Previous / Next Workspace" },
        ] },
        { section: "Gone", binds: [{ is_subheader: true, name: "x" }, { keys: ["Super", "F"], desc: "Again" }] },
    ];
    const before = JSON.stringify(sections);
    same(K.dropCovered(sections, TOILE), [
        { section: "Windows", binds: [{ is_subheader: true, name: "Window Management" },
                                      { keys: ["Super", "Q"], desc: "Close Active Window" }] },
        { section: "Workspaces", binds: [{ is_subheader: true, name: "Workspaces" },
                                         { keys: ["Super", "digitCode(1)"], desc: "Switch to Workspace 1..0" }] },
    ]);
    assert.equal(JSON.stringify(sections), before, "the input is left alone");
    same(K.dropCovered(sections, []).length, 3, "no toile: nothing left out");
    same(K.dropCovered(null, TOILE), []);
    // Not understood on toile's side: nothing hidden on a guess.
    same(K.dropCovered(sections, [{ keys: "SUPER plus F", action: "x" }, { keys: "SUPER + 9..1", action: "y" }]).length, 3);
});

test("toile_section_in_the_cheat_sheet_shape", () => {
    const s = K.toileSection(TOILE);
    assert.equal(s.section, "Toile");
    assert.equal(s.bindCount, 5);
    same(s.binds.filter((b) => b.is_subheader).map((b) => b.name), ["Navigation", "Lieux", "Fenêtres", "Zoom"]);
    same(s.binds[2], { uiElements: [{ text: "SUPER", isKey: true }, { text: "+", isKey: false },
                                     { text: "CTRL", isKey: true }, { text: "+", isKey: false },
                                     { text: "←", isKey: true }, { text: "/", isKey: false }, { text: "→", isKey: true }],
                       desc: "Lieu précédent / suivant", gesture: "4 doigts ←/→" });
    same(s.binds[s.binds.length - 1], { uiElements: [], desc: "Zoomer", gesture: "Pincer" });
    same(K.elements("SUPER + = / SUPER + )"), [{ text: "SUPER", isKey: true }, { text: "+", isKey: false },
                                               { text: "=", isKey: true }, { text: "/", isKey: false },
                                               { text: "SUPER", isKey: true }, { text: "+", isKey: false },
                                               { text: ")", isKey: true }]);
    assert.equal(K.toileSection([]), null);
    assert.equal(K.toileSection(null), null);
});

test("minflair_keybinds_have_no_duplicate_combination", () => {
    // The cheat sheet of Minflair's own keybinds.lua: no combination twice, every entry understood, no
    // lock key (Caps Lock's bind only shows its state).
    const out = execFileSync("python3", [join(root, "config/quickshell/Modules/KeybindsCheatSheet/scripts/parse_keybinds.py"),
                                         join(root, "config/hypr/keybinds.lua")], { encoding: "utf8" });
    const seen = new Map();
    for (const sec of JSON.parse(out)) {
        for (const b of sec.binds) {
            if (b.is_subheader)
                continue;
            assert.ok(!/_Lock$/.test(b.keys[b.keys.length - 1]), "a lock key's OSD is no shortcut: " + b.desc);
            const c = K.minflairCombos(b);
            assert.ok(c.length > 0, "understood: " + JSON.stringify(b));
            for (const x of c) {
                assert.ok(!seen.has(x), x + " twice: " + seen.get(x) + " / " + b.desc);
                seen.set(x, b.desc);
            }
        }
    }
});
