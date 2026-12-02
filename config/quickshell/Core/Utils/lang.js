.pragma library
// The language of the texts the keybinds cheat sheet shows: the OS's, French or English, by the
// rule toile follows for its own texts (toile-beta lua/toile/lang.lua, plugin/src/lang.cpp): the
// first set of LC_ALL, LC_MESSAGES, LANG (POSIX's order for messages); French when it is "fr" or
// starts with "fr_", "fr." or "fr@" (any case); English otherwise. The shell reads the variables
// from its environment (Quickshell.env), the one Hyprland gives it: toile's and the sheet's texts
// therefore agree. Pure (tests/toile/lang.test.mjs).
//
// Top-level declarations are `var` and `function` only (tests/toile/load_qmljs.mjs).

function fromLocale(lcAll, lcMessages, lang) {
    var vars = [lcAll, lcMessages, lang];
    for (var i = 0; i < vars.length; i++) {
        var v = vars[i];
        if (typeof v !== "string" || v.length === 0)
            continue;
        return /^fr(?:$|[_.@])/i.test(v) ? "fr" : "en";
    }
    return "en";
}

// The French or the English text.
function pick(lang, fr, en) {
    return lang === "fr" ? fr : en;
}

// The Qt locale name for a language: the dates of the HUD are written in it
// (Qt.locale(localeName(lang)).toString(date, dateFormat(lang, kind))).
function localeName(lang) {
    return lang === "fr" ? "fr_FR" : "en_US";
}

// The date formats of the HUD: "short" for the bar (« mer. 2 déc. », "Wed, 2 Dec"), "long" for the
// start menu (« mercredi 2 décembre », "Wednesday, December 2").
function dateFormat(lang, kind) {
    if (kind === "long")
        return lang === "fr" ? "dddd d MMMM" : "dddd, MMMM d";
    return lang === "fr" ? "ddd d MMM" : "ddd, d MMM";
}

// How long ago, for a notification: « À l'instant », « il y a 5 min », « il y a 2 h »,
// « il y a 3 j »; "Just now", "5m ago", "2h ago", "3d ago". seconds: the age (below 0: now). The
// French number keeps its unit on its line (no-break space).
function timeAgo(lang, seconds) {
    var s = Math.max(0, Math.floor(Number(seconds) || 0));
    var fr = lang === "fr";
    if (s < 60)
        return fr ? "À l'instant" : "Just now";
    var n, frUnit, enUnit;
    if (s < 3600) {
        n = Math.floor(s / 60); frUnit = "min"; enUnit = "m";
    } else if (s < 86400) {
        n = Math.floor(s / 3600); frUnit = "h"; enUnit = "h";
    } else {
        n = Math.floor(s / 86400); frUnit = "j"; enUnit = "d";
    }
    return fr ? ("il y a " + n + "\u00a0" + frUnit) : (n + enUnit + " ago");
}

// A count and its noun: « 1 notification », « 2 notifications », "0 files". French takes the
// singular for 0 and 1, English for 1 only; the number keeps its noun on its line in French.
function count(lang, n, frOne, frMany, enOne, enMany) {
    var k = Number(n) || 0;
    if (lang === "fr")
        return k + "\u00a0" + (Math.abs(k) < 2 ? frOne : frMany);
    return k + " " + (k === 1 ? enOne : enMany);
}

// A percentage: « 42 % » (no-break space), "42%".
function percent(lang, n) {
    return lang === "fr" ? (n + "\u00a0%") : (n + "%");
}

// A measure as the system scripts write it ("3.92 GHz", "60Hz", "69°C", "23.2 GB", "6 Cores, 12 Threads",
// "GPU Active", "N/A", "Loading..."), in the language: French takes a decimal comma, a no-break space before the
// unit, octets (« 23,2 Go », « 69 °C », « 6 cœurs, 12 threads »). English is left as it comes. A
// text it does not recognise passes through.
var _FR_UNITS = { "B": "o", "KB": "Ko", "MB": "Mo", "GB": "Go", "TB": "To", "KiB": "Kio", "MiB": "Mio",
                  "GiB": "Gio", "TiB": "Tio", "GHz": "GHz", "MHz": "MHz", "Hz": "Hz", "°C": "°C", "W": "W" };

function measure(lang, text) {
    var s = String(text === undefined || text === null ? "" : text);
    if (lang !== "fr")
        return s;
    if (s === "GPU Active")
        return "GPU actif";
    if (s === "N/A")
        return "n.d.";
    if (s === "Loading...")
        return "Chargement…";
    s = s.replace(/(\d+) Cores?\b/g, function(m, n) { return n + "\u00a0" + (n === "1" ? "cœur" : "cœurs"); })
         .replace(/(\d+) Threads?\b/g, function(m, n) { return n + "\u00a0" + "thread" + (n === "1" ? "" : "s"); });
    return s.replace(/(-?\d+)(?:\.(\d+))?\s?(KiB|MiB|GiB|TiB|KB|MB|GB|TB|GHz|MHz|Hz|°C|B|W)\b/g, function(m, i, d, u) {
        return i + (d !== undefined ? "," + d : "") + "\u00a0" + _FR_UNITS[u];
    });
}
