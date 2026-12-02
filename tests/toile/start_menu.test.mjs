// Unit tests for config/quickshell/Core/Utils/start_menu.js: the start menu's keyboard and its pinned
// and recent applications.
// Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const M = loadQmlJs(join(root, "config/quickshell/Core/Utils/start_menu.js"));

const plain = (v) => (v === null || v === undefined ? v : JSON.parse(JSON.stringify(v)));
const same = (actual, expected, msg) => assert.deepStrictEqual(plain(actual), expected, msg === undefined ? "" : msg);

const app = (exec, extra = {}) => ({ name: exec.toUpperCase(), exec, icon: exec, terminal: false, ...extra });

test("apps_are_checked", () => {
    same(M.cleanApp(app("kitty")), { name: "KITTY", exec: "kitty", icon: "kitty", terminal: false });
    same(M.cleanApp({ name: "Htop", exec: "htop", terminal: true, actions: [1] }),
         { name: "Htop", exec: "htop", icon: "", terminal: true }, "unknown fields dropped, no icon");
    for (const bad of [null, 3, "kitty", {}, { name: "a" }, { name: "", exec: "a" }, { name: "a", exec: "" },
                       { name: "a", exec: "x\ny" }, { name: "a\u0000", exec: "a" }, { name: "a", exec: 3 },
                       { name: "a", exec: "x".repeat(2000) }])
        assert.equal(M.cleanApp(bad), null, JSON.stringify(bad));
    same(M.cleanApps([app("a"), null, app("a", { name: "Again" }), app("b")], 12).map((a) => a.name), ["A", "B"]);
    same(M.cleanApps("x", 12), []);
    assert.equal(M.cleanApps(Array.from({ length: 30 }, (_, i) => app("a" + i)), 12).length, 12);
});

test("recent_newest_first_without_repeats", () => {
    let r = [];
    r = M.pushRecent(r, app("a"));
    r = M.pushRecent(r, app("b"));
    r = M.pushRecent(r, app("a"));
    same(r.map((a) => a.exec), ["a", "b"]);
    for (let i = 0; i < 20; i++)
        r = M.pushRecent(r, app("x" + i));
    assert.equal(r.length, M.RECENT_MAX);
    assert.equal(r[0].exec, "x19");
    same(M.pushRecent([app("a")], null).map((a) => a.exec), ["a"], "a bad app changes nothing");
});

test("pin_toggles_and_is_bounded", () => {
    let p = M.togglePin([], app("a"));
    p = M.togglePin(p, app("b"));
    same(p.map((a) => a.exec), ["a", "b"]);
    assert.equal(M.isPinned(p, app("b")), true);
    p = M.togglePin(p, app("a"));
    same(p.map((a) => a.exec), ["b"]);
    assert.equal(M.isPinned(p, app("a")), false);
    assert.equal(M.isPinned(p, null), false);
    let full = [];
    for (let i = 0; i < 20; i++)
        full = M.togglePin(full, app("p" + i));
    assert.equal(full.length, M.PINNED_MAX, "no room: not pinned");
});

test("present_and_suggestions", () => {
    const all = [app("kitty"), app("alacritty"), app("/usr/bin/firefox --new-window"), app("nautilus --new-window"),
                 app("gimp")];
    same(M.present([app("kitty"), app("gone")], all).map((a) => a.exec), ["kitty"]);
    same(M.present([app("kitty")], []), [], "installed list not known yet: nothing shown unchecked");
    same(M.present(null, all), []);
    const now = [{ name: "Fichiers", exec: "nautilus --new-window", icon: "org.gnome.Nautilus", terminal: false }];
    same(M.present([{ name: "Files", exec: "nautilus --new-window", icon: "old", terminal: false }], now),
         now, "kept as the list shows it now: the session's name, today's icon");
    same(M.suggestions(all).map((a) => a.exec), ["kitty", "/usr/bin/firefox --new-window", "nautilus --new-window"],
         "one of each kind, the first installed");
    same(M.suggestions(all, 1).map((a) => a.exec), ["kitty"]);
    same(M.suggestions(null), []);
});

test("launch_command", () => {
    assert.equal(M.launchCommand(app("firefox")), "firefox");
    assert.equal(M.launchCommand(app("htop", { terminal: true })), "kitty -e htop");
    assert.equal(M.launchCommand({ name: "x", exec: "   " }), null);
    assert.equal(M.launchCommand(null), null);
});

// Pinned 4 per row (6 apps), recent 1 per row (3), places 5 per row (0: none saved), actions 5, GitHub 1.
const SECTIONS = [{ count: 6, cols: 4 }, { count: 3, cols: 1 }, { count: 0, cols: 5 }, { count: 5, cols: 5 },
                  { count: 1, cols: 1 }];
const mv = (c, k) => plain(M.move(SECTIONS, c, k));

test("keyboard_from_the_search_field", () => {
    same(mv({ s: -1, i: 0 }, "down"), { s: 0, i: 0 });
    same(mv({ s: -1, i: 0 }, "tab"), { s: 0, i: 0 });
    same(mv({ s: -1, i: 0 }, "backtab"), { s: 4, i: 0 });
    same(mv({ s: -1, i: 0 }, "up"), { s: -1, i: 0 });
    same(mv({ s: -1, i: 0 }, "left"), { s: -1, i: 0 });
    same(plain(M.move([{ count: 0, cols: 1 }], { s: -1, i: 0 }, "down")), { s: -1, i: 0 }, "nothing to go to");
});

test("keyboard_in_a_grid", () => {
    same(mv({ s: 0, i: 0 }, "right"), { s: 0, i: 1 });
    same(mv({ s: 0, i: 3 }, "right"), { s: 0, i: 4 }, "on to the next row");
    same(mv({ s: 0, i: 5 }, "right"), { s: 0, i: 5 });
    same(mv({ s: 0, i: 0 }, "left"), { s: 0, i: 0 });
    same(mv({ s: 0, i: 1 }, "down"), { s: 0, i: 5 });
    same(mv({ s: 0, i: 3 }, "down"), { s: 0, i: 5 }, "short last row: its last item");
    same(mv({ s: 0, i: 5 }, "down"), { s: 1, i: 0 });
    same(mv({ s: 0, i: 4 }, "up"), { s: 0, i: 0 });
    same(mv({ s: 0, i: 2 }, "up"), { s: -1, i: 0 }, "first row: the search field");
    same(mv({ s: 0, i: 2 }, "home"), { s: 0, i: 0 });
    same(mv({ s: 0, i: 2 }, "end"), { s: 0, i: 5 });
});

test("keyboard_across_sections", () => {
    same(mv({ s: 1, i: 2 }, "down"), { s: 3, i: 0 }, "the empty places are skipped");
    same(mv({ s: 3, i: 3 }, "up"), { s: 1, i: 2 }, "a one-column list: its last item");
    same(mv({ s: 1, i: 0 }, "up"), { s: 0, i: 4 }, "the grid's last row, same column");
    same(mv({ s: 3, i: 4 }, "down"), { s: 4, i: 0 });
    same(mv({ s: 4, i: 0 }, "down"), { s: 4, i: 0 }, "the end");
    same(mv({ s: 0, i: 3 }, "tab"), { s: 1, i: 0 });
    same(mv({ s: 1, i: 1 }, "tab"), { s: 3, i: 0 });
    same(mv({ s: 4, i: 0 }, "tab"), { s: -1, i: 0 }, "round to the search field");
    same(mv({ s: 3, i: 2 }, "backtab"), { s: 1, i: 0 });
    same(mv({ s: 0, i: 2 }, "backtab"), { s: -1, i: 0 });
});

test("cursor_survives_a_section_emptying", () => {
    same(plain(M.clamp(SECTIONS, { s: 2, i: 3 })), { s: 3, i: 0 });
    same(plain(M.clamp(SECTIONS, { s: 0, i: 9 })), { s: 0, i: 5 });
    same(plain(M.clamp([{ count: 2, cols: 1 }, { count: 0, cols: 1 }], { s: 1, i: 0 })), { s: 0, i: 0 });
    same(plain(M.clamp([{ count: 0, cols: 1 }], { s: 0, i: 0 })), { s: -1, i: 0 });
    same(plain(M.clamp(SECTIONS, null)), { s: -1, i: 0 });
});

test("header", () => {
    assert.equal(M.greeting(9), "Bonjour");
    assert.equal(M.greeting(17), "Bonjour");
    assert.equal(M.greeting(19), "Bonsoir");
    assert.equal(M.greeting(2), "Bonsoir");
    assert.equal(M.greeting(9, "en"), "Hello");
    assert.equal(M.greeting(19, "en"), "Good evening");
    assert.equal(M.greeting(9, "fr"), "Bonjour");
    assert.equal(M.capitalize("lundi 1 décembre"), "Lundi 1 décembre");
    assert.equal(M.capitalize(""), "");
    assert.equal(M.capitalize(null), "");
});

test("own_file_round_trip_and_checks", () => {
    const text = M.storeText([app("a"), app("a"), { name: "bad" }], [app("b")]);
    same(JSON.parse(text), { version: 1, pinned: [{ name: "A", exec: "a", icon: "a", terminal: false }],
                             recent: [{ name: "B", exec: "b", icon: "b", terminal: false }] });
    same(M.parseStore(text), { pinned: [{ name: "A", exec: "a", icon: "a", terminal: false }],
                               recent: [{ name: "B", exec: "b", icon: "b", terminal: false }] });
    assert.ok(!text.includes("\n"), "one line");
    for (const bad of ["", "{", "[]", "null", "{\"version\":2,\"pinned\":[]}", "{\"pinned\":[]}", null, "x".repeat(70000)])
        assert.equal(M.parseStore(bad), null, String(bad).slice(0, 20));
    same(M.parseStore('{"version":1}'), { pinned: [], recent: [] });
    same(M.parseStore('{"version":1,"pinned":[{"name":"x\\ny","exec":"x"}],"recent":"z"}'), { pinned: [], recent: [] });
});
