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

const Slots = loadQmlJs(join(qs, "Core/Utils/widget_slots.js"));
// AppState's windows of their own, read from AppState.qml itself.
const appStateQml = readFileSync(join(qs, "Core/Services/AppState.qml"), "utf8");
const STANDALONE = JSON.parse(appStateQml.match(/standaloneWindows: (\[[^\]]*\])/)[1]);

// A stand-in for AppState with ITS slot rule (widget_slots.js, which AppState.openWidgetInternal
// runs; a window of its own folds the row, AppState.foldCapsuleRow), and the order of the calls.
function fakeApp(open) {
    return {
        open: open.slice(),
        calls: [],
        isWidgetOpen(id) {
            return this.open.includes(id);
        },
        openWidget(id) {
            this.calls.push("open " + id);
            this.open = STANDALONE.includes(id) ? Array.from(Slots.withoutCapsule(this.open))
                : Array.from(Slots.nextOpen(this.open, id, "convex"));
        },
        closeWidget(id) {
            this.calls.push("close " + id);
            this.open = this.open.filter((w) => w !== id);
        },
    };
}

test("the_row_is_minflairs_widgets_that_open_on_their_own", () => {
    const ids = Array.from(C.items("fr"), (it) => it.id);
    assert.deepEqual(ids, ["dashboard", "calendar", "music", "systemUsage", "notificationsCenter", "controlCenter", "clipboard",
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
    assert.equal(fr[0].label, "Ouvrir le menu démarrer");
    assert.equal(en[0].label, "Open the start menu");
    assert.equal(fr[1].label, "Ouvrir l'agenda");
    assert.equal(C.items("de")[1].label, "Open calendar", "anything but fr: English");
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

test("a_choice_opens_the_widget_and_the_row_folds", () => {
    // Any widget opened from the row folds it as it opens (AppState's slot rule): the widget
    // has the keyboard before the row lets it go.
    for (const id of Array.from(C.items("en"), (it) => it.id)) {
        const app = fakeApp(["capsule"]);
        assert.equal(C.launch(app, id), true, id);
        assert.deepEqual(app.calls, ["open " + id], id);
        assert.ok(!app.open.includes("capsule"), id);
    }
    // The row shown by the pointer only (not open in AppState): the widget opens, nothing closes.
    let app = fakeApp([]);
    C.launch(app, "pomodoro");
    assert.deepEqual(app.calls, ["open pomodoro"]);
    // An AppState that left the row open: the launch closes it, after the widget.
    app = fakeApp(["capsule"]);
    app.openWidget = function (id) {
        this.calls.push("open " + id);
        this.open.push(id);
    };
    C.launch(app, "notificationsCenter");
    assert.deepEqual(app.calls, ["open notificationsCenter", "close capsule"]);
    // Not in the row: nothing.
    app = fakeApp(["capsule"]);
    assert.equal(C.launch(app, "powerMenu"), false);
    assert.equal(C.launch(app, "rm -rf /"), false);
    assert.equal(C.launch(null, "calendar"), false);
    assert.deepEqual(app.calls, []);
});
