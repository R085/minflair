// Unit tests for config/quickshell/Core/Utils/widget_slots.js: AppState's slot rule (which widgets
// stay open when another opens), the capsule's mini launcher folding when any other widget opens.
// Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const qs = join(root, "config/quickshell");
const S = loadQmlJs(join(qs, "Core/Utils/widget_slots.js"));
const next = (list, id, style = "convex") => Array.from(S.nextOpen(list, id, style));

test("appstate_runs_this_rule", () => {
    const app = readFileSync(join(qs, "Core/Services/AppState.qml"), "utf8");
    assert.match(app, /import "\.\.\/Utils\/widget_slots\.js" as Slots/);
    assert.match(app, /activeWidgetsList = Slots\.nextOpen\(activeWidgetsList, widgetId, SettingsService\.barStyle\)/);
    assert.match(app, /return Slots\.slotOf\(widgetId, barStyle \|\| SettingsService\.barStyle\)/);
    // A window of its own folds the row too, whether opened or toggled.
    assert.equal((app.match(/foldCapsuleRow\(\);/g) || []).length, 2);
});

test("slots", () => {
    assert.equal(S.slotOf("clipboard", "convex"), "focus");
    assert.equal(S.slotOf("powerMenu", "island"), "focus");
    assert.equal(S.slotOf("dashboard", "convex"), "left");
    for (const id of ["music", "calendar", "systemUsage", "capsule"])
        assert.equal(S.slotOf(id, "convex"), "center", id);
    assert.equal(S.slotOf("controlCenter", "convex"), "right");
    assert.equal(S.slotOf("notificationsCenter", "convex"), "right");
    assert.equal(S.slotOf("systemTray_2", "convex"), "right");
    assert.equal(S.slotOf("dashboard", "island"), "center", "island: one slot");
    assert.equal(S.slotOf("other", "convex"), "other");
});

test("rules_unchanged_for_the_other_widgets", () => {
    // Focus widgets close each other and keep the bar's.
    assert.deepEqual(next(["dashboard", "launcher"], "clipboard"), ["dashboard", "clipboard"]);
    // A bar widget closes its slot and keeps focus widgets and the other slots.
    assert.deepEqual(next(["launcher", "controlCenter", "calendar"], "notificationsCenter"), ["launcher", "calendar", "notificationsCenter"]);
    assert.deepEqual(next(["music"], "calendar"), ["calendar"]);
    assert.deepEqual(next(["dashboard"], "dashboard"), ["dashboard"]);
    assert.deepEqual(next(["dashboard", "clipboard"], "music", "island"), ["clipboard", "music"]);
});

test("any_other_widget_folds_the_capsule_row", () => {
    // A sidebar (bar button, socket), the start menu, a drawer's widget, a capsule panel, a tray menu.
    for (const id of ["notificationsCenter", "controlCenter", "dashboard", "launcher", "clipboard", "powerMenu",
        "calendar", "music", "systemUsage", "systemTray_0"])
        assert.ok(!next(["capsule"], id).includes("capsule"), id);
    assert.deepEqual(next(["dashboard", "capsule"], "clipboard"), ["dashboard", "clipboard"]);
    // Opening the row folds a capsule panel and keeps the rest.
    assert.deepEqual(next(["dashboard", "calendar", "clipboard"], "capsule"), ["dashboard", "clipboard", "capsule"]);
    assert.deepEqual(next(["capsule"], "capsule"), ["capsule"]);
    // A window of its own.
    assert.deepEqual(Array.from(S.withoutCapsule(["dashboard", "capsule"])), ["dashboard"]);
    assert.deepEqual(Array.from(S.withoutCapsule(null)), []);
});
