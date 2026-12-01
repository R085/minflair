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
