// Unit tests for config/quickshell/Core/Utils/capsule_launcher.js: the capsule's mini launcher (its
// row, its texts in the OS's language, the keyboard's way along it, what a choice opens).
// Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const qs = join(root, "config/quickshell");
const C = loadQmlJs(join(qs, "Core/Utils/capsule_launcher.js"));

// A stand-in for AppState: the slot rule of AppState.openWidgetInternal for the capsule's slot
// (opening a capsule panel closes the row), and the order of the calls.
function fakeApp(open) {
    const center = ["music", "calendar", "systemUsage", "capsule"];
    return {
        open: open.slice(),
        calls: [],
        isWidgetOpen(id) {
            return this.open.includes(id);
        },
        openWidget(id) {
            this.calls.push("open " + id);
            if (center.includes(id))
                this.open = this.open.filter((w) => !center.includes(w));
            if (!this.open.includes(id))
                this.open.push(id);
        },
        closeWidget(id) {
            this.calls.push("close " + id);
            this.open = this.open.filter((w) => w !== id);
        },
    };
}

test("the_row_is_minflairs_widgets_that_open_on_their_own", () => {
    const ids = Array.from(C.items("fr"), (it) => it.id);
    assert.deepEqual(ids, ["calendar", "music", "systemUsage", "notificationsCenter", "controlCenter", "clipboard",
        "wallpaper", "screenshot", "pomodoro", "minflair_keybinds", "minflair_settings"]);
    // Each one has a socket of its own (a WidgetLoader of the shell), and an icon that exists.
    const modules = readFileSync(join(qs, "Core/Windows/ShellModules.qml"), "utf8");
    for (const it of C.items("en")) {
        assert.ok(modules.includes(`widgetId: "${it.id}"`), it.id + ": no WidgetLoader");
        assert.ok(existsSync(join(qs, "assets", it.icon + ".svg")), it.icon + ".svg");
    }
    assert.ok(modules.includes(`widgetId: "${C.WIDGET_ID}"`), "the capsule's own socket");
});

test("labels_are_short_verb_first_in_the_os_language", () => {
    const fr = C.items("fr");
    const en = C.items("en");
    assert.equal(fr[0].label, "Ouvrir l'agenda");
    assert.equal(en[0].label, "Open calendar");
    assert.equal(C.items("de")[0].label, "Open calendar", "anything but fr: English");
    const verbsFr = ["Ouvrir", "Contrôler", "Voir", "Changer", "Capturer", "Lancer"];
    const verbsEn = ["Open", "Control", "View", "Change", "Capture", "Start"];
    for (const [list, verbs] of [[fr, verbsFr], [en, verbsEn]]) {
        for (const it of list) {
            const words = it.label.split(/\s+/);
            assert.ok(words.length >= 2 && words.length <= 5, it.label);
            assert.ok(verbs.includes(words[0]), it.label);
        }
    }
    for (const lang of ["fr", "en"]) {
        const t = C.texts(lang);
        for (const s of [t.name, t.open])
            assert.ok(s.split(/\s+/).length >= 2 && s.split(/\s+/).length <= 5, s);
    }
    assert.equal(C.texts("fr").open, "Afficher les widgets");
    assert.equal(C.texts("en").open, "Show the widgets");
});

test("arrows_wrap_home_end_jump", () => {
    assert.equal(C.step(0, 5, "right"), 1);
    assert.equal(C.step(4, 5, "right"), 0, "wraps");
    assert.equal(C.step(0, 5, "left"), 4, "wraps");
    assert.equal(C.step(2, 5, "prev"), 1);
    assert.equal(C.step(2, 5, "next"), 3);
    assert.equal(C.step(3, 5, "home"), 0);
    assert.equal(C.step(1, 5, "end"), 4);
    assert.equal(C.step(2, 5, "up"), 2, "unknown key: stays");
    assert.equal(C.step(-1, 5, "right"), 0, "no current: the first");
    assert.equal(C.step(-1, 5, "left"), 4, "no current, left: the last");
    assert.equal(C.step(9, 5, "up"), 0, "outside the row: the first");
    assert.equal(C.step(0, 0, "right"), -1, "empty row");
    assert.equal(C.step(0, undefined, "right"), -1);
});

test("a_choice_opens_the_widget_then_folds_the_row", () => {
    // A sidebar: opened first, then the row closes (the keyboard never goes away in between).
    let app = fakeApp(["capsule"]);
    assert.equal(C.launch(app, "notificationsCenter"), true);
    assert.deepEqual(app.calls, ["open notificationsCenter", "close capsule"]);
    assert.deepEqual(app.open, ["notificationsCenter"]);
    // A capsule panel shares the row's slot: opening it folded the row already.
    app = fakeApp(["capsule"]);
    C.launch(app, "calendar");
    assert.deepEqual(app.calls, ["open calendar"]);
    assert.deepEqual(app.open, ["calendar"]);
    // The row shown by the pointer only (not open in AppState): the widget opens, nothing closes.
    app = fakeApp([]);
    C.launch(app, "pomodoro");
    assert.deepEqual(app.calls, ["open pomodoro"]);
    // Not in the row: nothing.
    app = fakeApp(["capsule"]);
    assert.equal(C.launch(app, "powerMenu"), false);
    assert.equal(C.launch(app, "rm -rf /"), false);
    assert.equal(C.launch(null, "calendar"), false);
    assert.deepEqual(app.calls, []);
});
