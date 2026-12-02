.pragma library
// The OSD's words in the HUD's language. The OSD is told what to show in English, by the shell's
// own services and by the scripts that call it over IPC (`qs ipc call osd showMessage "Touchpad"
// "Enabled" "touchpad"`: hypr/scripts, Scripts, ScreenCapture/scripts); that English stays the
// protocol, and the OSD shows its word for it here. A text it does not know (a layout's name, a
// a notice already written in the language) is shown as it is. Pure
// (tests/toile/osd_text.test.mjs).
//
// Top-level declarations are `var` and `function` only (tests/toile/load_qmljs.mjs).

var WORDS = {
    "Volume": ["Volume", "Volume"],
    "Microphone": ["Micro", "Microphone"],
    "Brightness": ["Luminosité", "Brightness"],
    "Muted": ["Coupé", "Muted"],
    "Touchpad": ["Pavé tactile", "Touchpad"],
    "Enabled": ["Activé", "Enabled"],
    "Disabled": ["Désactivé", "Disabled"],
    "ON": ["Activé", "On"],
    "OFF": ["Désactivé", "Off"],
    "Keyboard": ["Clavier", "Keyboard"],
    "Num Lock": ["Verr. num.", "Num Lock"],
    "Caps Lock": ["Verr. maj.", "Caps Lock"],
    "Recording": ["Vidéo", "Recording"],
    "Saved": ["Enregistrée", "Saved"],
    "OCR": ["Texte", "Text"],
    "Copied": ["Copié", "Copied"],
    "Charger Connected": ["Chargeur branché", "Charger connected"],
    "Charger Disconnected": ["Chargeur débranché", "Charger disconnected"],
    "Battery Full": ["Batterie pleine", "Battery full"],
    "Low Battery": ["Batterie faible", "Low battery"]
};

// A percentage ("42%") takes French typography (« 42 % », no-break space).
function word(lang, text) {
    var s = String(text === undefined || text === null ? "" : text);
    if (lang === "fr" && /^-?\d+(?:[.,]\d+)?%$/.test(s))
        return s.slice(0, -1) + "\u00a0%";
    if (!Object.prototype.hasOwnProperty.call(WORDS, s))
        return s;
    return WORDS[s][lang === "fr" ? 0 : 1];
}

// The few one-line notices the HUD itself writes in French (toile_proto.js OUTDATED_TEXT, the beta's
// greeting in ToileService, HyprlandService.hyprConfigLockedText), in English on an English
// session. toile's own notices come already in the language and pass through.
var NOTICES = {
    "toile n'est pas à jour : relancez la session bêta pour cette fonction.": "toile is out of date: restart the beta session for this.",
    "Minflair bêta": "Minflair beta",
    "Réglage non enregistré dans la bêta": "Setting not saved in the beta"
};

function notice(lang, text) {
    var s = String(text === undefined || text === null ? "" : text);
    if (lang === "fr" || !Object.prototype.hasOwnProperty.call(NOTICES, s))
        return s;
    return NOTICES[s];
}
