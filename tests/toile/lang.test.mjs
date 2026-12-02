// Unit tests for config/quickshell/Core/Utils/lang.js: the OS's language, by toile's rule (the same
// cases as toile-beta tests/lua/binds_test.lua and tests/unit/lang_test.cpp).
// Run: node --test tests/toile/
import { test } from "node:test";
import assert from "node:assert/strict";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { loadQmlJs } from "./load_qmljs.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..", "..");
const L = loadQmlJs(join(root, "config/quickshell/Core/Utils/lang.js"));

test("lang_follows_the_locale", () => {
    assert.equal(L.fromLocale(undefined, undefined, "fr_FR.UTF-8"), "fr");
    assert.equal(L.fromLocale(null, null, "fr"), "fr");
    assert.equal(L.fromLocale("", "", "fr_CA.UTF-8"), "fr", "empty is unset");
    assert.equal(L.fromLocale(null, null, "fr.UTF-8"), "fr");
    assert.equal(L.fromLocale(null, null, "fr@euro"), "fr");
    assert.equal(L.fromLocale(null, null, "FR_fr"), "fr");
    assert.equal(L.fromLocale(null, null, "en_US.UTF-8"), "en");
    assert.equal(L.fromLocale(null, null, "fy_NL.UTF-8"), "en");
    assert.equal(L.fromLocale(null, null, "fra"), "en");
    assert.equal(L.fromLocale(null, null, "C"), "en");
    assert.equal(L.fromLocale(null, null, null), "en", "unset");
    assert.equal(L.fromLocale("C.UTF-8", null, "fr_FR.UTF-8"), "en", "LC_ALL first");
    assert.equal(L.fromLocale(null, "de_DE.UTF-8", "fr_FR.UTF-8"), "en", "then LC_MESSAGES");
    assert.equal(L.fromLocale(null, "fr_BE.UTF-8", "en_GB.UTF-8"), "fr");
    assert.equal(L.fromLocale(1, {}, "fr_FR"), "fr", "not a string: unset");
    assert.equal(L.pick("fr", "oui", "yes"), "oui");
    assert.equal(L.pick("en", "oui", "yes"), "yes");
});

test("dates_follow_the_language", () => {
    assert.equal(L.localeName("fr"), "fr_FR");
    assert.equal(L.localeName("en"), "en_US");
    assert.equal(L.dateFormat("fr", "short"), "ddd d MMM", "the bar: « mer. 2 déc. »");
    assert.equal(L.dateFormat("en", "short"), "ddd, d MMM", "the bar: Wed, 2 Dec");
    assert.equal(L.dateFormat("fr", "long"), "dddd d MMMM");
    assert.equal(L.dateFormat("en", "long"), "dddd, MMMM d");
    assert.equal(L.dateFormat("en"), "ddd, d MMM", "short by default");
});
