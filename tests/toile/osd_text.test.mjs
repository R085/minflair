// Unit tests for config/quickshell/Core/Utils/osd_text.js: the OSD's words in the HUD's language.
// Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const O = loadQmlJs(join(root, "config/quickshell/Core/Utils/osd_text.js"));

test("the_osd_speaks_the_language", () => {
    assert.equal(O.word("fr", "Touchpad"), "Pavé tactile");
    assert.equal(O.word("fr", "Enabled"), "Activé");
    assert.equal(O.word("fr", "OFF"), "Désactivé");
    assert.equal(O.word("fr", "Charger Connected"), "Chargeur branché");
    assert.equal(O.word("en", "Charger Connected"), "Charger connected");
    assert.equal(O.word("en", "Touchpad"), "Touchpad");
});

test("unknown_texts_pass_through", () => {
    assert.equal(O.word("fr", "FR"), "FR", "a keyboard layout");
    assert.equal(O.word("fr", "42%"), "42\u00a0%", "a percentage, French typography");
    assert.equal(O.word("en", "42%"), "42%");
    assert.equal(O.word("fr", "42 %x"), "42 %x");
    assert.equal(O.word("fr", "Lieu 3 enregistré"), "Lieu 3 enregistré");
    assert.equal(O.word("fr", "toString"), "toString", "not the object's own keys");
    assert.equal(O.word("en", undefined), "");
});

test("every_script_word_is_known", async () => {
    // The words the scripts send over IPC (showMessage TITLE VALUE ICON) all have a French one.
    const { readFileSync } = await import("node:fs");
    const sent = [];
    for (const f of ["config/hypr/scripts/touchpad.sh", "config/quickshell/Modules/ScreenCapture/scripts/record.sh",
                     "config/quickshell/Modules/ScreenCapture/scripts/screenshot.sh"]) {
        for (const m of readFileSync(join(root, f), "utf8").matchAll(/showMessage "([^"$]+)" "([^"$]+)"/g))
            sent.push(m[1], m[2]);
    }
    assert.ok(sent.length >= 6);
    for (const w of sent)
        assert.notEqual(O.WORDS[w], undefined, w);
});
