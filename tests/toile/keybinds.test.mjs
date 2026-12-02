// Unit tests for config/quickshell/Modules/KeybindsCheatSheet/keybinds.js: the cheat sheet's Toile
// section, and Minflair's entries left out where toile binds the same keys.
// Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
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

// toile's real table (toile-beta lua/toile/binds.lua M.DOC) as `binds` sends it with MOD = SUPER,
// in French and in English: [group, keys, action, gesture].
const DOC = [
    ["Vue", "MOD + molette", "Zoomer au curseur", "2 doigts ↕ / pincer"],
    ["Vue", "MOD + = / MOD + )", "Zoomer / dézoomer", ""],
    ["Vue", "MOD + 0", "Fenêtre à 100 %", ""],
    ["Vue", "MOD + clic milieu, Clic milieu", "Glisser la vue", "3 doigts"],
    ["Vue", "MOD + CTRL + ALT + flèches", "Décaler d'une demi-vue", ""],
    ["Vue globale", "MOD + Z, MOD + CTRL + ↑", "Basculer la vue globale", "4 doigts ↑"],
    ["Vue globale", "MOD + CTRL + ↓, Échap", "Quitter la vue globale", "4 doigts ↓"],
    ["Vue globale", "Clic", "Rejoindre fenêtre ou lieu", "Toucher"],
    ["Vue globale", "Double-clic", "Renommer l'espace (numéro)", "Toucher deux fois"],
    ["Lieux", "MOD + 1…9", "Aller au lieu N", ""],
    ["Lieux", "MOD + CTRL + ← / →", "Lieu précédent / suivant", "4 doigts ← / →"],
    ["Lieux", "MOD + CTRL + 1…9", "Enregistrer le lieu N", ""],
    ["Lieux", "MOD + CTRL + SHIFT + 1…9", "Oublier le lieu N", ""],
    ["Lieux", "MOD + SHIFT + 1…9", "Envoyer au lieu N", ""],
    ["Lieux", "MOD + CTRL + SHIFT + ← / →", "Envoyer au lieu voisin", ""],
    ["Lieux", "MOD + X", "Afficher la mini-carte", ""],
    ["Fenêtres", "ALT + Tab, ALT + SHIFT + Tab", "Changer de fenêtre", ""],
    ["Fenêtres", "ALT + Échap", "Annuler le changement", ""],
    ["Fenêtres", "MOD + flèches", "Fenêtre voisine", ""],
    ["Fenêtres", "MOD + F", "Agrandir / rendre", ""],
    ["Fenêtres", "MOD + clic milieu", "Plein écran sous le curseur", "3 doigts, double toucher"],
    ["Hors toile", "MOD + W", "Basculer flottante", ""],
    ["Hors toile", "MOD + P", "Mettre en tuile", ""],
    ["Hors toile", "MOD + J", "Inverser le partage", ""],
    ["Hors toile", "MOD + SHIFT + 0", "Envoyer à l'espace Hyprland 10", ""],
];
const DOC_EN = [
    ["View", "MOD + wheel", "Zoom at cursor", "2 fingers ↕ / pinch"],
    ["View", "MOD + = / MOD + )", "Zoom in / out", ""],
    ["View", "MOD + 0", "Window at 100 %", ""],
    ["View", "MOD + middle click, Middle click", "Drag the view", "3 fingers"],
    ["View", "MOD + CTRL + ALT + arrows", "Pan half a view", ""],
    ["Overview", "MOD + Z, MOD + CTRL + ↑", "Toggle overview", "4 fingers ↑"],
    ["Overview", "MOD + CTRL + ↓, Esc", "Leave overview", "4 fingers ↓"],
    ["Overview", "Click", "Go to window or place", "Tap"],
    ["Overview", "Double-click", "Rename workspace (number)", "Double tap"],
    ["Places", "MOD + 1…9", "Go to place N", ""],
    ["Places", "MOD + CTRL + ← / →", "Previous / next place", "4 fingers ← / →"],
    ["Places", "MOD + CTRL + 1…9", "Save place N", ""],
    ["Places", "MOD + CTRL + SHIFT + 1…9", "Forget place N", ""],
    ["Places", "MOD + SHIFT + 1…9", "Send to place N", ""],
    ["Places", "MOD + CTRL + SHIFT + ← / →", "Send to neighbour place", ""],
    ["Places", "MOD + X", "Toggle minimap", ""],
    ["Windows", "ALT + Tab, ALT + SHIFT + Tab", "Switch windows", ""],
    ["Windows", "ALT + Esc", "Cancel switching", ""],
    ["Windows", "MOD + arrows", "Neighbour window", ""],
    ["Windows", "MOD + F", "Maximize / restore", ""],
    ["Windows", "MOD + middle click", "Fullscreen under cursor", "3 fingers, double tap"],
    ["Off canvas", "MOD + W", "Toggle floating", ""],
    ["Off canvas", "MOD + P", "Tile window", ""],
    ["Off canvas", "MOD + J", "Toggle split", ""],
    ["Off canvas", "MOD + SHIFT + 0", "Send to Hyprland workspace 10", ""],
];
const asBinds = (doc) => doc.map(([group, keys, action, gesture]) => ({ group, keys: keys.replace(/MOD/g, "SUPER"), action, gesture }));
const TOILE_EN = asBinds(DOC_EN);
const TOILE = asBinds(DOC);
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
        // toile binds SUPER + SHIFT + 1…9 and SUPER + SHIFT + 0 (nothing on the canvas, Hyprland's
        // workspace 10 off it, its « Hors toile » row): Minflair's « Send Window to Workspace » is gone.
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
         ["Move Focus ←→↑↓", "Previous / Next Workspace", "Scroll Through Workspaces", "Send Window to Workspace 1..0",
          "Switch to Workspace 1..0", "Tile Window", "Toggle Floating Mode", "Toggle Maximize Window",
          "Toggle Split Direction"]);
    // The same in English: toile's English words are understood as well.
    const keptEn = K.dropCovered(sections, TOILE_EN).flatMap((s) => s.binds.filter((b) => !b.is_subheader).map((b) => b.desc));
    same(keptEn, plain(kept));
    // Nothing partly toile's (audit M1: Hyprland's « send to workspace » never shows next to toile's
    // workspaces).
    const partial = K.dropCovered(sections, TOILE).flatMap((s) => s.binds).filter((b) => b.left);
    same(partial, []);
});

const caps = (b) => b.uiElements.map((e) => (e.isKey ? "[" + (e.icon ? "<" + e.icon + ">" : "") + e.label + "]" : e.label)).join(" ");

test("toile_section_in_the_cheat_sheet_shape", () => {
    const s = K.toileSection(TOILE, "fr");
    assert.equal(s.section, "Toile");
    assert.equal(s.bindCount, DOC.length);
    same(s.binds.filter((b) => b.is_subheader).map((b) => b.name), ["Vue", "Vue globale", "Lieux", "Fenêtres", "Hors toile"]);
    const row = (action) => s.binds.find((b) => b.desc === action);
    assert.equal(caps(row("Basculer la vue globale")), "[Super] + [Z] , [Super] + [Ctrl] + [↑]");
    assert.equal(caps(row("Quitter la vue globale")), "[Super] + [Ctrl] + [↓] , [Échap]");
    assert.equal(caps(row("Changer de fenêtre")), "[Alt] + [Tab] , [Alt] + [Shift] + [Tab]");
    assert.equal(caps(row("Glisser la vue")), "[Super] + [<mouse-middle>] , [<mouse-middle>]");
    assert.equal(caps(row("Zoomer au curseur")), "[Super] + [<mouse-middle>↕]");
    assert.equal(caps(row("Rejoindre fenêtre ou lieu")), "[<mouse-left>]");
    // Minflair's rename in the overview (toile lists it): the left button, twice.
    assert.equal(caps(row("Renommer l'espace (numéro)")), "[<mouse-left>×2]");
    assert.equal(row("Renommer l'espace (numéro)").uiElements[0].text, "double-clic");
    assert.equal(caps(row("Décaler d'une demi-vue")), "[Super] + [Ctrl] + [Alt] + [↕ ↔]");
    assert.equal(caps(row("Lieu précédent / suivant")), "[Super] + [Ctrl] + [←] / [→]");
    assert.equal(caps(row("Zoomer / dézoomer")), "[Super] + [=] / [Super] + [)]");
    assert.equal(row("Quitter la vue globale").gesture, "4 doigts ↓");
    assert.equal(row("Quitter la vue globale").gestureLabel, "4 ↓", "the touchpad icon says the fingers");
    assert.equal(row("Zoomer au curseur").gestureLabel, "2 ↕ / pincer");
    assert.equal(row("Plein écran sous le curseur").gestureLabel, "3, double toucher");
    assert.equal(row("Glisser la vue").gestureLabel, "3 doigts", "never a bare number");
    // An icon keeps its words: searched, read aloud.
    same(row("Glisser la vue").uiElements.filter((e) => e.icon).map((e) => e.text), ["clic milieu", "clic milieu"]);
    same(K.toileSection([{ group: "Vue", keys: "", action: "Zoomer", gesture: "Pincer" }], "fr").binds[1],
         { uiElements: [], desc: "Zoomer", gesture: "Pincer", gestureLabel: "Pincer" });
    assert.equal(K.toileSection([], "fr"), null);
    assert.equal(K.toileSection(null, "fr"), null);
    // English: the same caps, English words.
    const en = K.toileSection(TOILE_EN, "en");
    const rowEn = (action) => en.binds.find((b) => b.desc === action);
    assert.equal(caps(rowEn("Leave overview")), "[Super] + [Ctrl] + [↓] , [Esc]");
    assert.equal(caps(rowEn("Rename workspace (number)")), "[<mouse-left>×2]");
    assert.equal(rowEn("Rename workspace (number)").uiElements[0].text, "double-click");
    assert.equal(caps(rowEn("Zoom at cursor")), "[Super] + [<mouse-middle>↕]");
    same(rowEn("Drag the view").uiElements.filter((e) => e.icon).map((e) => e.text), ["middle click", "middle click"]);
    assert.equal(rowEn("Zoom at cursor").gestureLabel, "2 ↕ / pinch");
});

test("every_visible_row_is_short", () => {
    // Every row the sheet shows, in both languages: a short label, short caps.
    const out = execFileSync("python3", [join(root, "config/quickshell/Modules/KeybindsCheatSheet/scripts/parse_keybinds.py"),
                                         join(root, "config/hypr/keybinds.lua")], { encoding: "utf8" });
    for (const [lang, toile] of [["fr", TOILE], ["en", TOILE_EN]]) {
        const sections = [K.toileSection(toile, lang)].concat(K.processSections(K.dropCovered(JSON.parse(out), toile), lang));
        for (const sec of sections) {
            assert.ok(sec.title.length > 0 && sec.title.length <= 20, sec.title);
            for (const b of sec.binds) {
                if (b.is_subheader) {
                    assert.ok(b.name.length <= 24, b.name);
                    continue;
                }
                const words = b.desc.split(/\s+/).length;
                assert.ok(words >= 1 && words <= 5, lang + ": " + b.desc);
                assert.ok(b.desc.length <= 30, lang + ": " + b.desc);
                for (const e of b.uiElements)
                    assert.ok(e.label.length <= 8, lang + ": cap " + JSON.stringify(e));
                assert.ok((b.gestureLabel || "").length <= 20, b.gestureLabel);
            }
        }
    }
});

test("minflair_sections_in_both_languages", () => {
    const out = execFileSync("python3", [join(root, "config/quickshell/Modules/KeybindsCheatSheet/scripts/parse_keybinds.py"),
                                         join(root, "config/hypr/keybinds.lua")], { encoding: "utf8" });
    const raw = K.dropCovered(JSON.parse(out), TOILE);
    const fr = K.processSections(raw, "fr");
    const en = K.processSections(raw, "en");
    same(fr.map((s) => s.section), plain(en.map((s) => s.section)), "kept by their source name");
    // Minflair's own workspaces (Hyprland's) are all toile's keys: no section of that name beside
    // toile's « Espaces de travail » (audit M1).
    same(fr.map((s) => s.title), ["Applications", "Gestion des fenêtres", "Système", "Quickshell"]);
    same(en.map((s) => s.title), ["Applications", "Window management", "System", "Quickshell"]);
    // No name twice: toile's groups (its "Fenêtres" / "Windows") against Minflair's categories.
    for (const [secs, toile, lang] of [[fr, TOILE, "fr"], [en, TOILE_EN, "en"]]) {
        const groups = K.toileSection(toile, lang).binds.filter((b) => b.is_subheader).map((b) => b.name);
        for (const s of secs)
            assert.ok(groups.indexOf(s.title) === -1, lang + ": " + s.title + " twice");
    }
    const all = (secs) => secs.flatMap((s) => s.binds.filter((b) => !b.is_subheader));
    // Every entry of Minflair's keybinds.lua has its French (none shown in English by default).
    for (const b of all(fr))
        assert.ok(Object.values(K.LABELS).some((p) => p[0] === b.desc), "French for: " + b.desc);
    for (const b of all(en))
        assert.ok(Object.values(K.LABELS).some((p) => p[1] === b.desc), "English for: " + b.desc);
    const row = (secs, desc) => all(secs).find((b) => b.desc === desc);
    assert.equal(caps(row(fr, "Menu démarrer")), "[Ctrl] + [Alt] + [D]");
    assert.equal(caps(row(fr, "Glisser pour déplacer")), "[Super] + [<mouse-left>]");
    assert.equal(caps(row(fr, "Monter le son")), "[<volume>+]");
    assert.equal(row(fr, "Monter le son").uiElements[0].text, "volume +");
    assert.equal(caps(row(fr, "Ouvrir un terminal")), "[Super] + [Entrée]");
    assert.equal(caps(row(en, "Open terminal")), "[Super] + [Enter]");
    // SUPER + SHIFT + 0 is toile's « Hors toile » row only.
    assert.equal(row(fr, "Envoyer à l'espace"), undefined);
    // Both binds of "Toggle Touchpad" (keybinds.lua puts four under one comment).
    same(all(fr).filter((b) => b.desc === "Activer / couper le pavé").map(caps), ["[<touchpad>]", "[Super] + [Ctrl] + [T]"]);
    // The subheaders too.
    assert.ok(fr[1].binds.some((b) => b.is_subheader && b.name === "Général"));
    assert.equal(K.label("Something Unknown", "fr"), "Something Unknown", "unknown: as it is");
    assert.equal(K.ui("count", "fr", 3), "3 raccourcis");
    assert.equal(K.ui("count", "en", 3), "3 shortcuts");
    // One: the singular.
    assert.equal(K.ui("count", "fr", 1), "1 raccourci");
    assert.equal(K.ui("count", "en", 1), "1 shortcut");
    assert.equal(K.ui("found", "fr", 1), "1 trouvé");
    assert.equal(K.ui("found", "en", 1), "1 found");
    assert.equal(K.ui("count", "fr", 0), "0 raccourcis");
    assert.equal(K.ui("search", "fr", 1), "Rechercher (/)", "no singular: the word as it is");
    assert.equal(fr.find((s) => s.section === "Workspaces"), undefined, "no Workspaces category with toile");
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

test("wait_for_toile_only_while_a_request_is_out", () => {
    assert.equal(K.waitForToile(true, 0, "loading"), true);
    // A toile that came back while the sheet was open: nothing asks it until the next opening.
    assert.equal(K.waitForToile(true, 0, "idle"), false);
    for (const status of ["ready", "error", "unsupported", "outdated", "absent"])
        assert.equal(K.waitForToile(true, 0, status), false, status);
    assert.equal(K.waitForToile(true, 23, "loading"), false, "rows already in (a reopening)");
    assert.equal(K.waitForToile(false, 0, "loading"), false, "no toile");
});

test("a_blank_line_ends_a_comment_group", () => {
    // A bind with no comment of its own, after a blank line, is not shown under the label above.
    const dir = mkdtempSync(join(tmpdir(), "kb-"));
    const file = join(dir, "keybinds.lua");
    writeFileSync(file, [
        "local mainMod = \"SUPER\"",
        "-- ## Tools",
        "-- # Toggle Touchpad",
        "hl.bind(\"XF86TouchpadToggle\", hl.dsp.exec_cmd(\"t\"))",
        "hl.bind(\"XF86TouchpadOn\", hl.dsp.exec_cmd(\"t\"))",
        "hl.bind(mainMod .. \" + CTRL + T\", hl.dsp.exec_cmd(\"t\"))",
        "",
        "hl.bind(mainMod .. \" + ALT + T\", hl.dsp.exec_cmd(\"x\"))",
        "",
    ].join("\n"));
    try {
        const out = JSON.parse(execFileSync("python3", [join(root, "config/quickshell/Modules/KeybindsCheatSheet/scripts/parse_keybinds.py"), file],
                                            { encoding: "utf8" }));
        const tools = out.find((s) => s.section === "System").binds.filter((b) => !b.is_subheader);
        same(tools.map((b) => [b.keys.join(" + "), b.desc]),
             [["Touchpad", "Toggle Touchpad"], ["Super + Ctrl + T", "Toggle Touchpad"]]);
    } finally {
        rmSync(dir, { recursive: true, force: true });
    }
});
