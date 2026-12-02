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

test("time_ago_in_both_languages", () => {
    const nb = "\u00a0";
    assert.equal(L.timeAgo("fr", 0), "À l'instant");
    assert.equal(L.timeAgo("fr", 59), "À l'instant");
    assert.equal(L.timeAgo("fr", -5), "À l'instant", "a clock behind: now");
    assert.equal(L.timeAgo("fr", 60), "il y a 1" + nb + "min");
    assert.equal(L.timeAgo("fr", 3599), "il y a 59" + nb + "min");
    assert.equal(L.timeAgo("fr", 7200), "il y a 2" + nb + "h");
    assert.equal(L.timeAgo("fr", 3 * 86400 + 5), "il y a 3" + nb + "j");
    assert.equal(L.timeAgo("en", 30), "Just now");
    assert.equal(L.timeAgo("en", 300), "5m ago");
    assert.equal(L.timeAgo("en", 7200), "2h ago");
    assert.equal(L.timeAgo("en", 86400), "1d ago");
    assert.equal(L.timeAgo("en", "nope"), "Just now", "not a number: now");
});

test("counts_take_the_right_number", () => {
    const nb = "\u00a0";
    assert.equal(L.count("fr", 0, "notification", "notifications", "notification", "notifications"), "0" + nb + "notification");
    assert.equal(L.count("fr", 1, "fichier", "fichiers", "file", "files"), "1" + nb + "fichier");
    assert.equal(L.count("fr", 2, "fichier", "fichiers", "file", "files"), "2" + nb + "fichiers");
    assert.equal(L.count("en", 0, "fichier", "fichiers", "file", "files"), "0 files");
    assert.equal(L.count("en", 1, "fichier", "fichiers", "file", "files"), "1 file");
    assert.equal(L.count("en", 2, "fichier", "fichiers", "file", "files"), "2 files");
});

test("percentages_follow_the_typography", () => {
    assert.equal(L.percent("fr", 42), "42\u00a0%");
    assert.equal(L.percent("en", 42), "42%");
});

test("measures_in_french", () => {
    const nb = "\u00a0";
    assert.equal(L.measure("fr", "3.92 GHz"), "3,92" + nb + "GHz");
    assert.equal(L.measure("fr", "69°C"), "69" + nb + "°C");
    assert.equal(L.measure("fr", "HP 2211 (1920x1080 @ 60Hz)"), "HP 2211 (1920x1080 @ 60" + nb + "Hz)");
    assert.equal(L.measure("fr", "143.99Hz"), "143,99" + nb + "Hz");
    assert.equal(L.measure("fr", "23.2 GB"), "23,2" + nb + "Go");
    assert.equal(L.measure("fr", "512 MiB"), "512" + nb + "Mio");
    assert.equal(L.measure("fr", "6 Cores, 12 Threads"), "6" + nb + "cœurs, 12" + nb + "threads");
    assert.equal(L.measure("fr", "1 Core"), "1" + nb + "cœur");
    assert.equal(L.measure("fr", "GPU Active"), "GPU actif");
    assert.equal(L.measure("fr", "N/A"), "n.d.");
    assert.equal(L.measure("fr", "Loading..."), "Chargement…");
    assert.equal(L.measure("fr", "nvme0n1p2"), "nvme0n1p2", "not a measure: as it comes");
    assert.equal(L.measure("fr", "4 GB / 8 GB"), "4" + nb + "Go / 8" + nb + "Go");
    assert.equal(L.measure("en", "3.92 GHz"), "3.92 GHz");
    assert.equal(L.measure("fr", undefined), "");
});
