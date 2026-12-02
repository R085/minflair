// Unit tests for config/quickshell/Modules/Switcher/switcher.js (the Alt + Tab switcher's state)
// and the `windows` / `show` half of toile_proto.js. Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const S = loadQmlJs(join(root, "config/quickshell/Modules/Switcher/switcher.js"));
const P = loadQmlJs(join(root, "config/quickshell/Core/Utils/toile_proto.js"));
// vm-context objects come from another realm: compare through JSON.
const same = (a, b, msg) => assert.deepEqual(JSON.parse(JSON.stringify(a)), b, msg);

const W = (n) => Array.from({ length: n }, (_, i) => ({ address: "0x" + (i + 10).toString(16), cls: "c" + i, title: "t" + i, canvas: true, place: 0 }));

test("open_preselects_the_next_window", () => {
    let r = S.open(S.initial(), 1, 1000);
    assert.equal(r.fetch, true, "asks for the list");
    assert.equal(r.state.phase, "open");
    r = S.listed(r.state, r.state.seq, W(4));
    assert.equal(r.state.index, 1, "the window used before this one");
    r = S.release(r.state, 1100);
    assert.equal(r.show, "0xb");
    assert.equal(r.state.phase, "closed");
});

test("prev_opens_on_the_oldest", () => {
    let r = S.open(S.initial(), -1, 0);
    r = S.listed(r.state, r.state.seq, W(4));
    assert.equal(r.state.index, 3);
});

test("moves_wrap_and_count_before_the_list", () => {
    let r = S.open(S.initial(), 1, 0);
    r = S.open(r.state, 1, 10);          // Tab again before the list came
    r = S.move(r.state, 1);
    assert.equal(r.fetch, false, "one fetch per opening");
    r = S.listed(r.state, r.state.seq, W(3));
    assert.equal(r.state.index, 0, "3 steps over 3 windows");
    r = S.move(r.state, -1);
    assert.equal(r.state.index, 2);
    r = S.move(r.state, 1);
    assert.equal(r.state.index, 0);
});

test("one_window_and_none", () => {
    let r = S.open(S.initial(), 1, 0);
    r = S.listed(r.state, r.state.seq, W(1));
    assert.equal(r.state.index, 0);
    assert.equal(S.release(r.state, 5).show, "0xa", "the only one");
    r = S.open(S.initial(), 1, 0);
    r = S.listed(r.state, r.state.seq, []);
    r = S.release(r.state, 5);
    assert.equal(r.show, null);
    assert.equal(r.state.phase, "closed");
});

test("release_before_the_list_waits_for_it", () => {
    let r = S.open(S.initial(), 1, 0);
    r = S.release(r.state, 20);
    assert.equal(r.show, null);
    assert.equal(r.state.pending, true);
    r = S.listed(r.state, r.state.seq, W(3));
    assert.equal(r.show, "0xb");
    assert.equal(r.state.phase, "closed");
});

test("a_quick_taps_release_read_first", () => {
    // The release bind's socket answered before the press's: the tap shows the next window.
    let r = S.release(S.initial(), 1000);
    assert.equal(r.state.phase, "closed");
    r = S.open(r.state, 1, 1000 + S.RACE_MS - 1);
    assert.equal(r.state.phase, "quick", "nothing drawn");
    assert.equal(r.fetch, true);
    r = S.listed(r.state, r.state.seq, W(3));
    assert.equal(r.show, "0xb");
    // Later than RACE_MS: an ordinary opening.
    r = S.release(S.initial(), 1000);
    r = S.open(r.state, 1, 1000 + S.RACE_MS + 1);
    assert.equal(r.state.phase, "open");
    assert.equal(r.state.pending, false);
});

test("escape_and_stale_replies", () => {
    let r = S.open(S.initial(), 1, 0);
    const seq = r.state.seq;
    r = S.cancel(r.state);
    assert.equal(r.state.phase, "closed");
    assert.equal(r.show, null);
    r = S.listed(r.state, seq, W(3));
    assert.equal(r.state.phase, "closed", "a reply after Escape does not reopen");
    r = S.open(r.state, 1, 100);
    const r2 = S.listed(r.state, seq, W(3));
    assert.equal(r2.state.list, null, "an older opening's reply is ignored");
    assert.equal(S.release(S.initial(), 0).show, null, "a release while closed shows nothing");
    assert.equal(S.commit(S.initial()).show, null);
});

test("click", () => {
    let r = S.open(S.initial(), 1, 0);
    r = S.listed(r.state, r.state.seq, W(4));
    assert.equal(S.choose(r.state, 3).show, "0xd");
    assert.equal(S.choose(r.state, 3).state.phase, "closed");
    assert.equal(S.choose(r.state, 9).show, null, "out of range");
});

test("hyprland_clients_by_focus_history", () => {
    const text = JSON.stringify([
        { address: "0xA1", class: "kitty", title: "shell", focusHistoryID: 2, mapped: true },
        { address: "0xb2", class: "firefox", title: "web\u0007", focusHistoryID: 0, mapped: true },
        { address: "0xc3", class: "x", title: "unmapped", focusHistoryID: 1, mapped: false },
        { address: "bad", class: "y", title: "z", focusHistoryID: 1 },
        { address: "0xd4", class: "code", title: "no history" },
        { address: "0xe5", class: "mpv", title: "video", focusHistoryID: 1 },
    ]);
    same(S.fromHyprClients(text).map((w) => w.address), ["0xb2", "0xe5", "0xa1", "0xd4"]);
    assert.equal(S.fromHyprClients(text)[0].title, "web ", "control characters dropped");
    assert.equal(S.fromHyprClients("nope"), null);
    assert.equal(S.fromHyprClients("{}"), null);
    assert.equal(S.fromHyprClients(""), null);
});

test("subtitle", () => {
    assert.equal(S.subtitle({ cls: "kitty", place: 3 }), "kitty · Espace 3");
    assert.equal(S.subtitle({ cls: "kitty", place: 3 }, "en"), "kitty · Workspace 3");
    assert.equal(S.subtitle({ cls: "kitty", place: 3 }, "fr", ["", "", "Mails"]), "kitty · 3 · Mails", "its number and name");
    assert.equal(S.subtitle({ cls: "kitty", place: 0 }), "kitty");
    assert.equal(S.subtitle(null), "");
});

test("proto_windows_and_show", () => {
    assert.equal(P.cmdWindows(), "toile windows");
    assert.equal(P.cmdShow("0x55D1c2"), "toile show 0x55d1c2");
    for (const bad of ["", "0x", "55d1", "0x55d1 ; rm", "0x12345678901234567", null, 7])
        assert.equal(P.cmdShow(bad), null, String(bad));
    const reply = JSON.stringify([
        { address: "0xAB", class: "kitty", title: "a\nb", canvas: true, place: 3 },
        { address: "0xab", class: "dup", title: "dup", canvas: true, place: 0 },
        { address: "nope", class: "x", title: "x" },
        { address: "0xcd", title: 5, canvas: false, place: 12 },
        "junk",
    ]);
    same(P.parseWindows(reply), [
        { address: "0xab", cls: "kitty", title: "a b", canvas: true, place: 3 },
        { address: "0xcd", cls: "", title: "", canvas: false, place: 0 },
    ]);
    assert.equal(P.parseWindows("error: unknown request"), null);
    assert.equal(P.parseWindows('{"address":"0x1"}'), null);
    assert.equal(P.parseWindows("[" + " ".repeat(262144) + "]"), null, "bounded");
    same(P.parseWindows("[]"), []);
    const many = JSON.stringify(Array.from({ length: 300 }, (_, i) => ({ address: "0x" + (i + 1).toString(16) })));
    assert.equal(P.parseWindows(many).length, 256);
    assert.equal(P.parseWindows(JSON.stringify([{ address: "0x1", title: "x".repeat(1000) }]))[0].title.length, 256);
});

// toile's binds (task J3, final): `printf 'next\n' | socat ...` / `prev`, each Tab a new connection.
test("socket_verbs", () => {
    assert.equal(S.socketVerb("next"), "next");
    assert.equal(S.socketVerb("prev\r"), "prev");
    assert.equal(S.socketVerb(" commit "), "commit");
    assert.equal(S.socketVerb("cancel"), "cancel");
    assert.equal(S.socketVerb(""), "", "a bare connect");
    assert.equal(S.socketVerb(null), "", "closed without a line");
    assert.equal(S.socketVerb("toggle"), null);
    assert.equal(S.socketVerb("next".repeat(20)), null, "bounded");
});

test("each_further_tab_steps_never_closes", () => {
    let r = S.open(S.initial(), 1, 0);            // next: opens
    r = S.listed(r.state, r.state.seq, W(4));
    for (const [dir, want] of [[1, 2], [1, 3], [1, 0], [-1, 3], [-1, 2]]) {
        r = S.open(r.state, dir, 10);             // a new connection while open
        assert.equal(r.state.phase, "open", "still open");
        assert.equal(r.fetch, false, "no new list");
        assert.equal(r.state.index, want);
    }
    assert.equal(S.release(r.state, 20).show, "0xc");
});
