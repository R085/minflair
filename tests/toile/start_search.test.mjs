// Unit tests for config/quickshell/Core/Utils/start_search.js: the start menu's search (ranking,
// filtering, the folders excluded, the index and settings files read back).
// Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const S = loadQmlJs(join(root, "config/quickshell/Core/Utils/start_search.js"));

const plain = (v) => (v === null || v === undefined ? v : JSON.parse(JSON.stringify(v)));
const same = (actual, expected, msg) => assert.deepStrictEqual(plain(actual), expected, msg === undefined ? "" : msg);

const H = "/home/u";
const ROOTS = [`${H}/Documents`, `${H}/Images`];
const index = (entries, extra = {}) => JSON.stringify({ version: 1, created: 1000, roots: ROOTS, truncated: false, entries, ...extra });
const names = (results) => results.map((r) => r.name);

test("fold_drops_case_and_accents", () => {
    assert.equal(S.fold("Télé Été"), "tele ete");
    assert.equal(S.fold("Œuvre Ærø straße"), "oeuvre aero strasse");
    assert.equal(S.fold("ÇA"), "ca");
    assert.equal(S.fold(null), "");
});

test("words_rank_whole_then_start_then_word_then_anywhere_then_letters", () => {
    const k = (s) => S.scoreWord(S.fold(s.q), S.fold(s.k));
    const exact = k({ q: "rapport", k: "rapport" });
    const start = k({ q: "rap", k: "rapport final" });
    const word = k({ q: "fin", k: "rapport final" });
    const inside = k({ q: "por", k: "rapport final" });
    const letters = k({ q: "rprt", k: "rapport" });
    assert.ok(exact > start && start > word && word > inside && inside > letters && letters > 0,
        JSON.stringify([exact, start, word, inside, letters]));
    assert.equal(k({ q: "zz", k: "rapport" }), 0);
    // Letters too far apart are not a match: "ra…t" over a long name.
    assert.equal(k({ q: "rt", k: "r-------------------t" }), 0);
    // One letter: no scattered match.
    assert.equal(k({ q: "x", k: "abc" }), 0);
});

test("every_word_of_the_query_must_match", () => {
    const ws = S.words("  Rapport   2024 ");
    same(ws, ["rapport", "2024"]);
    assert.ok(S.score(ws, S.fold("Rapport annuel 2024.pdf")) > 0);
    assert.equal(S.score(ws, S.fold("Rapport annuel 2023.pdf")), 0);
    // In one piece as typed beats the same words apart.
    assert.ok(S.score(S.words("note de"), "note de frais") > S.score(S.words("note de"), "de note"));
});

test("files_ranked_shorter_and_shallower_first_limited", () => {
    const idx = S.parseIndex(index([
        `${H}/Documents/projet/notes/rapport-final-v2.odt`,
        `${H}/Documents/rapport.pdf`,
        `${H}/Documents/Rapports/`,
        `${H}/Documents/a/b/rapport.pdf`,
        `${H}/Images/vacances.jpg`,
        `${H}/Documents/grand rapport annuel.md`
    ]));
    const p = S.prepare(idx, ROOTS);
    assert.equal(p.count, 6);
    const r = S.searchFiles(p, "rapport", 8);
    same(names(r), ["rapport.pdf", "rapport.pdf", "Rapports", "rapport-final-v2.odt", "grand rapport annuel.md"]);
    // The same name: the shallower path first.
    same(r.slice(0, 2).map((x) => x.path), [`${H}/Documents/rapport.pdf`, `${H}/Documents/a/b/rapport.pdf`]);
    same(r[2], { path: `${H}/Documents/Rapports`, name: "Rapports", dir: true, parent: `${H}/Documents`, kind: "folder" });
    assert.equal(r[0].kind, "file-text");
    assert.equal(S.searchFiles(p, "rapport", 2).length, 2);
    same(S.searchFiles(p, "", 8), []);
    same(S.searchFiles(p, "   ", 8), []);
    same(names(S.searchFiles(p, "vacances", 8)), ["vacances.jpg"]);
    same(names(S.searchFiles(p, "VACANCÉS", 8)), ["vacances.jpg"], "accents and case aside");
});

test("excluded_paths_are_never_shown", () => {
    const idx = S.parseIndex(index([
        `${H}/Documents/ok.txt`,
        `${H}/Documents/.cache/secret.txt`,
        `${H}/Documents/.hidden.txt`,
        `${H}/Documents/a/.git/ok.txt`,
        `${H}/Documents2/ok.txt`,
        `${H}/.ssh/id_ok`,
        `/etc/ok.conf`,
        `${H}/Documents/../.ssh/ok`,
        `${H}/Images/ok.png`,
        "relative/ok.txt",
        `${H}/Documents/new\nline-ok.txt`
    ]));
    // Images removed from the folders since the index was made: its files go at once.
    const p = S.prepare(idx, [`${H}/Documents`]);
    same(plain(p.paths), [`${H}/Documents/ok.txt`]);
    same(names(S.searchFiles(p, "ok", 8)), ["ok.txt"]);
    // A hidden folder chosen as a root itself is the user's choice; below it, hidden parts are not.
    const q = S.prepare(S.parseIndex(index([`${H}/.local/share/notes/ok.md`, `${H}/.local/share/notes/.x/ok.md`])),
        [`${H}/.local/share/notes`]);
    same(plain(q.paths), [`${H}/.local/share/notes/ok.md`]);
    assert.equal(S.allowed(`${H}/Documents`, [`${H}/Documents`]), false, "the root itself is not an entry");
    assert.equal(S.allowed(`${H}/Documents/x/`, [`${H}/Documents`]), true);
    assert.equal(S.allowed(`${H}/Documents//x`, [`${H}/Documents`]), false);
});

test("roots_are_checked", () => {
    same(S.cleanRoots(["/home/u/Documents/", "/home/u/Documents", "relative", "/", "", null, "/a/../b", "/a/./b",
        "/x\ny", "//srv//data", 7]), ["/home/u/Documents", "/srv/data"]);
    assert.equal(S.cleanRoots(Array.from({ length: 50 }, (_, i) => `/d${i}`)).length, S.MAX_ROOTS);
    assert.equal(S.cleanRoot("/" + "a".repeat(S.MAX_ROOT)), null, "too long a folder");
    // Every folder at its longest: the settings stay one argument far below 128 KiB.
    const longest = Array.from({ length: S.MAX_ROOTS }, (_, i) => `/${String(i).padStart(2, "0")}${"x".repeat(S.MAX_ROOT - 3)}`);
    assert.equal(S.cleanRoots(longest).length, S.MAX_ROOTS);
    assert.ok(Buffer.byteLength(S.configText(true, longest)) < 64 * 1024);
    assert.equal(S.expandRoot(" ~/Projets ", H), `${H}/Projets`);
    assert.equal(S.expandRoot("$HOME/Notes", H), `${H}/Notes`);
    assert.equal(S.expandRoot("~", H), H);
    assert.equal(S.expandRoot("~other/x", H), null);
    assert.equal(S.expandRoot("Documents", H), null);
    assert.equal(S.expandRoot("/", H), null);
    assert.ok(S.sameRoots(["/a", "/b"], ["/b", "/a"]));
    assert.ok(!S.sameRoots(["/a"], ["/a", "/b"]));
});

test("index_read_back_checked", () => {
    assert.equal(S.parseIndex(""), null);
    assert.equal(S.parseIndex("{"), null);
    assert.equal(S.parseIndex("[]"), null);
    assert.equal(S.parseIndex(JSON.stringify({ version: 2, created: 1, roots: [], entries: [] })), null);
    assert.equal(S.parseIndex(JSON.stringify({ version: 1, created: "1", roots: [], entries: [] })), null);
    const i = S.parseIndex(index([`${H}/Documents/a`, 5, "", "rel", `${H}/Documents/b\u0007`], { roots: ["/x", "rel"] }));
    same(plain(i), { created: 1000, roots: ["/x"], truncated: false, entries: [`${H}/Documents/a`] });
    const many = S.parseIndex(index(Array.from({ length: S.MAX_ENTRIES + 10 }, (_, n) => `${H}/Documents/f${n}`)));
    assert.equal(many.entries.length, S.MAX_ENTRIES);
});

test("stale_when_old_or_for_other_folders", () => {
    const i = { created: 1000, roots: ROOTS, entries: [] };
    assert.equal(S.isStale(i, ROOTS, 1000 + S.MAX_AGE_MS - 1), false);
    assert.equal(S.isStale(i, ROOTS, 1000 + S.MAX_AGE_MS + 1), true);
    assert.equal(S.isStale(i, [ROOTS[0]], 2000), true);
    assert.equal(S.isStale(i, ROOTS, 500), true, "a clock gone back");
    assert.equal(S.isStale(null, ROOTS, 2000), true);
});

test("apps_by_name_then_command", () => {
    const apps = [
        { name: "Visual Studio Code", exec: "/usr/bin/code --unity", icon: "code" },
        { name: "Firefox", exec: "firefox %u", icon: "firefox" },
        { name: "Fichiers", exec: "nautilus", icon: "nautilus", keywords: ["Files", "File Manager", "folder"] },
        { name: "Minflair Settings", exec: "sh open_minflair_settings.sh", icon: "x" },
        { name: "Calculatrice", exec: "gnome-calculator", icon: "c" },
        null,
        { name: 3 }
    ];
    same(S.searchApps(apps, "fi").map((a) => a.name), ["Firefox", "Fichiers"], "the shorter name first");
    same(S.searchApps(apps, "code").map((a) => a.name), ["Visual Studio Code"]);
    same(S.searchApps(apps, "minflair").map((a) => a.name), [], "Minflair's own shortcuts are left out");
    same(S.searchApps(apps, "").map((a) => a.name), []);
    assert.equal(S.searchApps(apps, "i", 1).length, 1);
    same(S.searchApps(apps, "files").map((a) => a.name), ["Fichiers"], "found by its English name");
    same(S.searchApps(apps, "folder").map((a) => a.name), ["Fichiers"], "and by a keyword");
    same(S.searchApps(apps, "fi").map((a) => a.name), ["Firefox", "Fichiers"], "a name match still comes first");
});

test("actions_in_the_os_language_both_found_launcher_last", () => {
    const fr = S.actionList("fr", [{ n: 2 }, { n: 5 }]);
    const en = S.actionList("en", []);
    assert.equal(fr.find((a) => a.id === "settings").label, "Ouvrir les réglages");
    assert.equal(en.find((a) => a.id === "settings").label, "Open settings");
    same(fr.filter((a) => a.id === "place").map((a) => a.label), ["Aller à l'espace 2", "Aller à l'espace 5"]);
    same(en.filter((a) => a.id === "place").map((a) => a.label), []);
    same(S.actionList("en", [{ n: 3 }]).filter((a) => a.id === "place").map((a) => a.label), ["Go to workspace 3"]);
    // Labels: two to five words, a verb first.
    for (const a of fr.concat(en)) {
        const n = a.label.split(/\s+/).length;
        assert.ok(n >= 2 && n <= 5, a.label);
    }
    // An English word finds the French action, and the other way round.
    same(S.searchActions(fr, "settings", "fr").map((a) => a.id), ["settings", "launcher"]);
    same(S.searchActions(en, "réglages", "en").map((a) => a.id), ["settings", "launcher"]);
    same(S.searchActions(fr, "lieu 5", "fr").map((a) => a.id + (a.n || "")), ["place5", "launcher"]);
    same(S.searchActions(fr, "espace 5", "fr").map((a) => a.id + (a.n || "")), ["place5", "launcher"]);
    same(S.searchActions(fr, "workspace 2", "fr").map((a) => a.id + (a.n || "")), ["place2", "launcher"]);
    // retours-7: a named workspace, found by its name too.
    const named = S.actionList("fr", [{ n: 2, name: "Mails" }, { n: 4, name: "Jeux\u202e" }]);
    same(named.filter((a) => a.id === "place").map((a) => a.label), ["Aller à 2 · Mails", "Aller à 4 · Jeux"]);
    same(S.searchActions(named, "mails", "fr").map((a) => a.id + (a.n || "")), ["place2", "launcher"]);
    same(S.searchActions(fr, "xyzzy", "fr").map((a) => a.id), ["launcher"], "the launcher whatever was typed");
    assert.equal(S.searchActions(fr, "xyzzy", "fr")[0].label, "Chercher dans le lanceur");
    same(S.searchActions(fr, "", "fr"), []);
});

test("kinds_paths_and_ages", () => {
    assert.equal(S.kindOf("a.JPG"), "picture");
    assert.equal(S.kindOf("a.flac"), "music");
    assert.equal(S.kindOf("a.mkv"), "movie");
    assert.equal(S.kindOf("a.pdf"), "file-text");
    assert.equal(S.kindOf("a.rs"), "code");
    assert.equal(S.kindOf("a.tar"), "box");
    assert.equal(S.kindOf(".bashrc"), "file");
    assert.equal(S.kindOf("Makefile"), "file");
    assert.equal(S.kindOf("a."), "file");
    assert.equal(S.parentDir("/a/b/c.txt"), "/a/b");
    assert.equal(S.parentDir("/a/b/"), "/a");
    assert.equal(S.parentDir("/c"), "/");
    assert.equal(S.baseName("/a/b/"), "b");
    assert.equal(S.tildePath(`${H}/Documents`, H), "~/Documents");
    assert.equal(S.tildePath(`${H}2/x`, H), `${H}2/x`);
    assert.equal(S.ageText(0, 1, "fr"), "");
    assert.equal(S.ageText(1000, 1000 + 30e3, "fr"), "à l'instant");
    assert.equal(S.ageText(1000, 1000 + 5 * 60e3, "fr"), "il y a 5 min");
    assert.equal(S.ageText(1000, 1000 + 3 * 3600e3, "en"), "3 h ago");
});

test("settings_file_read_back_checked", () => {
    same(plain(S.parseConfig("")), { files: true, roots: null });
    same(plain(S.parseConfig("nope")), { files: true, roots: null });
    same(plain(S.parseConfig(JSON.stringify({ version: 1, files: false, roots: ["/a", "rel", "/a/"] }))), { files: false, roots: ["/a"] });
    same(plain(S.parseConfig(JSON.stringify({ version: 1, roots: null }))), { files: true, roots: null });
    same(JSON.parse(S.configText(true, ["/b", "x"])), { version: 1, files: true, roots: ["/b"] });
    same(JSON.parse(S.configText(false, null)), { version: 1, files: false, roots: null });
});

test("twenty_thousand_files_searched_quickly", () => {
    const entries = [];
    for (let i = 0; i < S.MAX_ENTRIES; i++)
        entries.push(`${H}/Documents/dossier${i % 300}/fichier numéro ${i} rapport.txt`);
    const p = S.prepare(S.parseIndex(index(entries)), ROOTS);
    const t0 = performance.now();
    for (const q of ["r", "ra", "rap", "rapp", "rapport", "num 19999", "zzz"])
        S.searchFiles(p, q, 8);
    const ms = (performance.now() - t0) / 7;
    console.log(`# ${ms.toFixed(2)} ms per query over ${p.count} files`);
    assert.ok(ms < 50, `${ms.toFixed(1)} ms per query`);
    same(names(S.searchFiles(p, "numero 19999", 8)), ["fichier numéro 19999 rapport.txt"]);
});

test("names_a_display_could_misread", () => {
    // Refused in the index (as start_search.py refuses them), whatever wrote it.
    const idx = S.parseIndex(index([`${H}/Documents/facture‮fdp.exe`, `${H}/Documents/a⁦b`, `${H}/Documents/a\u0085b`,
        `${H}/Documents/a b`, `${H}/Documents/a﻿b`, `${H}/Documents/ok ‍.txt`]));
    same(plain(idx.entries), [`${H}/Documents/ok ‍.txt`], "a joiner (emoji, scripts) is kept");
    assert.equal(S.cleanRoot("/home/u/‮evil"), null);
    // Shown: taken out, in their order.
    assert.equal(S.displayText("facture‮fdp.exe"), "facturefdp.exe");
    assert.equal(S.displayText("Fire​fox‎"), "Firefox");
    assert.equal(S.displayText("Été 🙂"), "Été 🙂");
    assert.equal(S.displayText(null), "");
});

test("paths_handed_to_xdg_open", () => {
    assert.ok(S.isCleanPath(`${H}/Documents/a.txt`));
    assert.ok(S.isCleanPath(`${H}/${"d".repeat(2000)}/a.txt`), "longer than a folder may be, as the index allows");
    assert.ok(!S.isCleanPath(`/${"d".repeat(S.MAX_PATH)}`));
    for (const bad of ["rel/a", "/a/../b", "/a/./b", "/a//b", "/a/", "", "/a\nb", "/a‮b", null])
        assert.ok(!S.isCleanPath(bad), String(bad));
});
