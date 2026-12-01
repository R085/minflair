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
const same = (actual, expected, msg) => assert.deepStrictEqual(plain(actual), expected, msg === undefined ? "" : msg);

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
    same(K.normToken("MOD"), { keys: ["mod"] }, "not a modifier on a guess");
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

// toile's real table (toile-beta lua/toile/binds.lua M.DOC, c8dc464) as `binds` sends it with MOD =
// SUPER: [group, keys, action, gesture].
const DOC = [
    ["Vue", "MOD + molette", "Zoomer au curseur", "Deux doigts vers le haut ou le bas, ou pincer"],
    ["Vue", "MOD + = / MOD + )", "Zoomer / dézoomer au centre de l'écran", ""],
    ["Vue", "MOD + 0", "Zoom 100 % sur la fenêtre active", ""],
    ["Vue", "Clic du milieu glissé sur le vide, MOD + clic du milieu glissé", "Déplacer la vue", "Trois doigts"],
    ["Vue", "MOD + CTRL + ALT + flèches", "Déplacer la vue d'une demi-vue", ""],
    ["Vue globale", "MOD + Z, MOD + CTRL + ↑", "Vue globale : toutes les fenêtres et tous les lieux", "Quatre doigts vers le haut"],
    ["Vue globale", "MOD + CTRL + ↓, Échap", "Revenir de la vue globale", "Quatre doigts vers le bas"],
    ["Vue globale", "Clic", "Dans la vue globale : aller à la fenêtre ou au lieu cliqué, revenir sur le vide", "Toucher"],
    ["Lieux", "MOD + 1…9", "Aller au lieu N", ""],
    ["Lieux", "MOD + CTRL + ← / →", "Lieu précédent / suivant", "Quatre doigts vers la gauche / la droite"],
    ["Lieux", "MOD + CTRL + 1…9", "Enregistrer la vue comme lieu N", ""],
    ["Lieux", "MOD + CTRL + SHIFT + 1…9", "Oublier le lieu N", ""],
    ["Lieux", "MOD + SHIFT + 1…9", "Envoyer la fenêtre active au lieu N", ""],
    ["Lieux", "MOD + CTRL + SHIFT + ← / →", "Envoyer la fenêtre active au lieu précédent / suivant, la vue suit", ""],
    ["Lieux", "MOD + X", "Mini-carte des lieux", ""],
    ["Fenêtres", "ALT + Tab, ALT + SHIFT + Tab", "Changer de fenêtre, dans l'ordre d'usage", ""],
    ["Fenêtres", "MOD + flèches", "Fenêtre voisine dans cette direction (la vue suit)", ""],
    ["Fenêtres", "MOD + F", "Agrandir la fenêtre active dans le cadre, ou la rendre", ""],
    ["Fenêtres", "MOD + clic du milieu", "Plein écran de la fenêtre sous le curseur, ou en sortir", "Toucher deux fois à trois doigts"],
];
const TOILE = DOC.map(([group, keys, action, gesture]) => ({ group, keys: keys.replace(/MOD/g, "SUPER"), action, gesture }));
const digits = (prefix) => ["1", "2", "3", "4", "5", "6", "7", "8", "9"].map((d) => prefix + d);

test("toile_text_alternatives", () => {
    same(K.toileCombos("SUPER + Z, SUPER + CTRL + ↑"), ["super+z", "ctrl+super+up"]);
    same(K.toileCombos("SUPER + CTRL + ↓, Échap"), ["ctrl+super+down", "escape"]);
    same(K.toileCombos("ALT + Tab, ALT + SHIFT + Tab"), ["alt+tab", "alt+shift+tab"]);
    same(K.toileCombos("Clic du milieu glissé sur le vide, SUPER + clic du milieu glissé"),
         ["clic du milieu glissé sur le vide", "super+clic du milieu glissé"], "named, matching nothing of Minflair's");
    same(K.toileCombos("SUPER + CTRL + ← / →"), ["ctrl+super+left", "ctrl+super+right"]);
    same(K.toileCombos("SUPER + = / SUPER + )"), ["super+=", "super+)"]);
    same(K.toileCombos("SUPER + 1…9"), digits("super+"));
    same(K.toileCombos("SUPER + CTRL + SHIFT + 1…9"), digits("ctrl+shift+super+"));
    same(K.toileCombos("SUPER + CTRL + ALT + flèches"),
         ["alt+ctrl+super+left", "alt+ctrl+super+right", "alt+ctrl+super+up", "alt+ctrl+super+down"]);
    same(K.toileCombos("SUPER + molette"), ["super+wheel"]);
    same(K.toileCombos("SUPER + clic du milieu"), ["super+mouse:274"]);
    same(K.toileCombos("Clic"), ["clic"], "a bare click is no left button on a guess");
    same(K.toileCombos("MOD + F"), [], "a literal MOD is not taken for SUPER");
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
            { keys: ["Super", "Shift", "digitCode(1)"], desc: "Send Window to Workspace 1..0" },
            { keys: ["Super", "Ctrl", "←"], desc: "Previous / Next Workspace" },
        ] },
        { section: "Gone", binds: [{ is_subheader: true, name: "x" }, { keys: ["Super", "F"], desc: "Again" }] },
    ];
    const before = JSON.stringify(sections);
    same(K.dropCovered(sections, TOILE), [
        { section: "Windows", binds: [{ is_subheader: true, name: "Window Management" },
                                      { keys: ["Super", "Q"], desc: "Close Active Window" }] },
        // SUPER + SHIFT + 0 is not toile's: kept.
        { section: "Workspaces", binds: [{ is_subheader: true, name: "Workspaces" },
                                         { keys: ["Super", "Shift", "digitCode(1)"], desc: "Send Window to Workspace 1..0" }] },
    ]);
    assert.equal(JSON.stringify(sections), before, "the input is left alone");
    same(K.dropCovered(sections, []).length, 3, "no toile: nothing left out");
    same(K.dropCovered(null, TOILE), []);
    // Not understood on toile's side: nothing hidden on a guess.
    same(K.dropCovered(sections, [{ keys: "SUPER plus F", action: "x" }, { keys: "SUPER + 9..1", action: "y" },
                                  { keys: "MOD + F", action: "z" }]).length, 3);
});

test("real_table_against_minflair_keybinds", () => {
    // What toile's real table hides from Minflair's own keybinds.lua: each one bound by toile on every
    // combination (off the canvas toile falls back to the workspace / focus action).
    const out = execFileSync("python3", [join(root, "config/quickshell/Modules/KeybindsCheatSheet/scripts/parse_keybinds.py"),
                                         join(root, "config/hypr/keybinds.lua")], { encoding: "utf8" });
    const sections = JSON.parse(out);
    const all = sections.flatMap((s) => s.binds.filter((b) => !b.is_subheader).map((b) => b.desc));
    const kept = K.dropCovered(sections, TOILE).flatMap((s) => s.binds.filter((b) => !b.is_subheader).map((b) => b.desc));
    same(all.filter((d) => kept.indexOf(d) === -1).sort(),
         ["Move Focus ←→↑↓", "Previous / Next Workspace", "Scroll Through Workspaces", "Switch to Workspace 1..0",
          "Toggle Maximize Window"]);
});

test("toile_section_in_the_cheat_sheet_shape", () => {
    const s = K.toileSection(TOILE);
    assert.equal(s.section, "Toile");
    assert.equal(s.bindCount, DOC.length);
    same(s.binds.filter((b) => b.is_subheader).map((b) => b.name), ["Vue", "Vue globale", "Lieux", "Fenêtres"]);
    const row = (action) => s.binds.find((b) => b.desc === action);
    const caps = (b) => b.uiElements.map((e) => (e.isKey ? "[" + e.text + "]" : e.text)).join(" ");
    assert.equal(caps(row("Vue globale : toutes les fenêtres et tous les lieux")), "[SUPER] + [Z] , [SUPER] + [CTRL] + [↑]");
    assert.equal(caps(row("Revenir de la vue globale")), "[SUPER] + [CTRL] + [↓] , [Échap]");
    assert.equal(caps(row("Changer de fenêtre, dans l'ordre d'usage")), "[ALT] + [Tab] , [ALT] + [SHIFT] + [Tab]");
    assert.equal(caps(row("Déplacer la vue")), "[Clic du milieu glissé sur le vide] , [SUPER] + [clic du milieu glissé]");
    assert.equal(caps(row("Lieu précédent / suivant")), "[SUPER] + [CTRL] + [←] / [→]");
    assert.equal(caps(row("Zoomer / dézoomer au centre de l'écran")), "[SUPER] + [=] / [SUPER] + [)]");
    assert.equal(row("Revenir de la vue globale").gesture, "Quatre doigts vers le bas");
    same(K.toileSection([{ group: "Vue", keys: "", action: "Zoomer", gesture: "Pincer" }]).binds[1],
         { uiElements: [], desc: "Zoomer", gesture: "Pincer" });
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
