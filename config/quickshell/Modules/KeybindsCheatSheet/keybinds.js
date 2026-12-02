.pragma library
// The keybinds cheat sheet's Toile section and its sort (pure: tests/toile/keybinds.test.mjs).
//
// toile's `binds` reply ([{group, keys, action, gesture}], toile_prefs.js) becomes a section of the
// cheat sheet, in the shape KeybindsCheatSheet.processKeybindData gives Minflair's sections. toile
// replaces whatever the user's config bound on its keys (lua/toile/binds.lua): a Minflair entry
// whose every key combination toile binds is dead in a Toile session and is left out, so that no
// combination shows twice. The comparison works on normalized combinations ("ctrl+super+left"), from
// both spellings: Minflair's parsed keys (["Super", "Ctrl", "←"] and the description's "←→↑↓" or
// "1..0" suffix) and toile's text ("SUPER + CTRL + ←/→", "SUPER + 1..9"). A spelling not understood
// gives no combination, and the entry stays (never hidden on a guess).
//
// The sheet speaks the OS's language (Core/Utils/lang.js: "fr" or "en"), as toile does for its own
// rows: Minflair's entries keep their English source (keybinds.lua's comments) and are shown through
// LABELS, the sections and subheaders through NAMES, the sheet's own words through UI. A text not in
// a table is shown as it is. Mouse buttons, the wheel, media and volume keys, the touchpad are
// icons (SvgIcon names of assets/), each chip keeping its words as `text` (search, accessible name,
// tooltip).
//
// Top-level declarations are `var` and `function` only (tests/toile/load_qmljs.mjs).

var SECTION = "Toile";

var MODS = {
    // Not a bare "MOD": toile sends its real modifier, and MOD may be another key than SUPER.
    "super": "super", "mod4": "super", "win": "super", "logo": "super", "meta": "super", "mainmod": "super",
    "$mainmod": "super",
    "ctrl": "ctrl", "control": "ctrl", "ctl": "ctrl",
    "alt": "alt", "mod1": "alt",
    "shift": "shift", "maj": "shift"
};

var KEYS = {
    "←": "left", "left": "left", "gauche": "left",
    "→": "right", "right": "right", "droite": "right",
    "↑": "up", "up": "up", "haut": "up",
    "↓": "down", "down": "down", "bas": "down",
    "enter": "enter", "return": "enter", "entrée": "enter", "entree": "enter",
    "space": "space", "espace": "space",
    "tab": "tab", "tabulation": "tab",
    "esc": "escape", "escape": "escape", "échap": "escape", "echap": "escape",
    "lclick": "mouse:272", "mouse:272": "mouse:272", "clic gauche": "mouse:272",
    "rclick": "mouse:273", "mouse:273": "mouse:273", "clic droit": "mouse:273",
    "mouse:274": "mouse:274", "clic milieu": "mouse:274", "clic du milieu": "mouse:274", "middle click": "mouse:274",
    "scroll ↓": "wheel", "scroll ↑": "wheel", "mouse_down": "wheel", "mouse_up": "wheel", "molette": "wheel",
    "wheel": "wheel"
};

var ARROWS = ["left", "right", "up", "down"];
var ARROW_GROUPS = ["↕ ↔", "←→↑↓", "←↑→↓", "↑↓←→", "flèches", "fleches", "arrows", "les flèches"];

function _digits(a, b) {
    var out = [];
    // "1..0": the number row, 1 to 9 then 0.
    var last = (b === 0 && a > 0) ? 9 : b;
    for (var d = a; d <= last; d++)
        out.push(String(d));
    if (b === 0 && a > 0)
        out.push("0");
    return out;
}

// One token -> {mod} or {keys: [...]} or null (empty, a "+", a backward range).
function normToken(token) {
    if (typeof token !== "string")
        return null;
    var l = token.trim().toLowerCase().replace(/\s+/g, " ");
    if (l.length === 0)
        return null;
    if (MODS[l] !== undefined)
        return { mod: MODS[l] };
    if (KEYS[l] !== undefined)
        return { keys: [KEYS[l]] };
    if (ARROW_GROUPS.indexOf(l) !== -1)
        return { keys: ARROWS.slice() };
    var r = /^([0-9])\s*(?:\.\.|…|-|à)\s*([0-9])$/.exec(l);
    if (r !== null) {
        var a = Number(r[1]);
        var b = Number(r[2]);
        if (a <= b || (b === 0 && a > 0))
            return { keys: _digits(a, b) };
        return null;
    }
    var code = /^(?:digitcode\(([0-9])\)|code:(1[0-9]))$/.exec(l);
    if (code !== null) {
        if (code[1] !== undefined)
            return { keys: [code[1]] };
        var c = Number(code[2]);
        return { keys: [c === 19 ? "0" : String(c - 9)] };
    }
    // Any other key by its name (a character, F1, Print, "Vol ↑", "Play/Pause"…): it can only match
    // the same name.
    if (l.indexOf("+") === -1)
        return { keys: [l] };
    return null;
}

// Tokens of one combination -> its normalized combinations ("ctrl+super+left"), [] if a token is not
// understood or there is not exactly one key.
function combos(tokens) {
    var mods = [];
    var keyLists = [];
    for (var i = 0; i < tokens.length; i++) {
        var n = normToken(tokens[i]);
        if (n === null)
            return [];
        if (n.mod !== undefined) {
            if (mods.indexOf(n.mod) === -1)
                mods.push(n.mod);
        } else {
            keyLists.push(n.keys);
        }
    }
    if (keyLists.length !== 1)
        return [];
    mods.sort();
    var prefix = mods.length > 0 ? mods.join("+") + "+" : "";
    var out = [];
    for (var k = 0; k < keyLists[0].length; k++)
        out.push(prefix + keyLists[0][k]);
    return out;
}

// toile's text (lua/toile/binds.lua M.DOC, MOD made real), split into its alternatives:
// [{mods: [tokens], keys: [tokens], sep}]. Alternatives are separated by ", " (or " ou "), each a
// whole combination ("SUPER + CTRL + ↓, Échap": two); within one, "/" gives other keys with the
// same modifiers ("SUPER + CTRL + ← / →") or another whole combination ("SUPER + = / SUPER + )").
// `sep` is the separator before the alternative ("," or "/"; "" for the first).
function splitKeys(text) {
    if (typeof text !== "string" || text.trim().length === 0)
        return [];
    var groups = text.split(/\s*,\s*|\s+ou\s+/);
    var out = [];
    for (var g = 0; g < groups.length; g++) {
        var parts = groups[g].split(/\s*\/\s*/);
        var cur = null;
        for (var i = 0; i < parts.length; i++) {
            var tokens = parts[i].split(/\s*\+\s*/).map(function(t) { return t.trim(); }).filter(function(t) { return t.length > 0; });
            if (tokens.length === 0)
                continue;
            if (tokens.length === 1 && cur !== null) {
                cur.keys.push(tokens[0]);
            } else {
                cur = {
                    mods: tokens.slice(0, tokens.length - 1),
                    keys: [tokens[tokens.length - 1]],
                    sep: out.length === 0 ? "" : (cur === null ? "," : "/")
                };
                out.push(cur);
            }
        }
    }
    return out;
}

function toileCombos(text) {
    var out = [];
    var alts = splitKeys(text);
    for (var i = 0; i < alts.length; i++) {
        for (var k = 0; k < alts[i].keys.length; k++)
            out = out.concat(combos(alts[i].mods.concat([alts[i].keys[k]])));
    }
    return out;
}

// A Minflair entry as parse_keybinds.py gives it ({keys: [...], desc}), with the same reading of the
// description's suffixes as KeybindsCheatSheet.processKeybindData.
function minflairCombos(bind) {
    if (!bind || !Array.isArray(bind.keys) || bind.keys.length === 0 || typeof bind.desc !== "string")
        return [];
    var mods = bind.keys.slice(0, bind.keys.length - 1);
    var last = bind.keys[bind.keys.length - 1];
    var lasts = [last];
    if (/ ←→↑↓$/.test(bind.desc))
        lasts = ["←→↑↓"];
    else if (/ 1\.\.0$/.test(bind.desc))
        lasts = ["1..0"];
    else if (bind.desc === "Previous / Next Workspace")
        lasts = ["←", "→"];
    else if (bind.desc === "Scroll Through Workspaces")
        lasts = ["molette"];
    var out = [];
    for (var i = 0; i < lasts.length; i++)
        out = out.concat(combos(mods.concat([lasts[i]])));
    return out;
}

// Every combination toile binds, as a set ({combo: true}). Not the bare keys: toile names them for a
// context of its own (Échap, a click: in the overview), never in place of a bind of the config.
function toileSet(binds) {
    var set = {};
    if (!Array.isArray(binds))
        return set;
    for (var i = 0; i < binds.length; i++) {
        var c = toileCombos(binds[i] ? binds[i].keys : "");
        for (var k = 0; k < c.length; k++) {
            if (c[k].indexOf("+") !== -1)
                set[c[k]] = true;
        }
    }
    return set;
}

// The entry's combinations toile does not bind: all of them (nothing understood included), some
// (toile binds the others), or none (toile replaces the entry).
function _left(bind, set) {
    var c = minflairCombos(bind);
    var out = [];
    for (var i = 0; i < c.length; i++) {
        if (set[c[i]] !== true)
            out.push(c[i]);
    }
    return { all: c.length, left: c.length === 0 ? null : out };
}

// parse_keybinds.py's sections without the entries toile replaces; a subheader left with no entry
// and a section left empty go too. An entry toile binds in part stays with only the combinations
// still its own (`left`, normalized: say SUPER + SHIFT + 0 of "Send Window to Workspace 1..0" with a
// toile that takes only 1 to 9; toile's own list names SUPER + SHIFT + 0 too, Hyprland's workspace 10
// off the canvas), so that no combination shows twice. A new list; the input is left alone.
function dropCovered(sections, binds) {
    if (!Array.isArray(sections))
        return [];
    var set = toileSet(binds);
    var out = [];
    for (var i = 0; i < sections.length; i++) {
        var sec = sections[i];
        if (!sec || !Array.isArray(sec.binds))
            continue;
        var kept = [];
        for (var j = 0; j < sec.binds.length; j++) {
            var b = sec.binds[j];
            if (b && b.is_subheader) {
                kept.push(b);
                continue;
            }
            var l = _left(b, set);
            if (l.left === null || l.left.length === l.all)
                kept.push(b);
            else if (l.left.length > 0)
                kept.push({ keys: b.keys, desc: b.desc, left: l.left });
        }
        // Subheaders with nothing under them.
        var tidy = [];
        for (var k = 0; k < kept.length; k++) {
            if (kept[k].is_subheader && (k + 1 >= kept.length || kept[k + 1].is_subheader))
                continue;
            tidy.push(kept[k]);
        }
        if (tidy.some(function(x) { return !x.is_subheader; }))
            out.push({ section: sec.section, binds: tidy });
    }
    return out;
}

// ---- display: words, icons, languages ---------------------------------------------------------

// The modifiers, spelled one way whoever names them (toile's "SUPER", Minflair's "Super").
var MOD_NAMES = { "super": "Super", "ctrl": "Ctrl", "alt": "Alt", "shift": "Shift" };

// Key caps by their name (as toile or parse_keybinds.py spell them, lower case): an icon of assets/
// with a short label beside it, and the words in both languages.
var CAPS = {
    "molette": { icon: "mouse-middle", label: "↕", fr: "molette", en: "wheel" },
    "wheel": { icon: "mouse-middle", label: "↕", fr: "molette", en: "wheel" },
    "scroll ↓": { icon: "mouse-middle", label: "↓", fr: "molette ↓", en: "wheel ↓" },
    "scroll ↑": { icon: "mouse-middle", label: "↑", fr: "molette ↑", en: "wheel ↑" },
    "clic milieu": { icon: "mouse-middle", label: "", fr: "clic milieu", en: "middle click" },
    "middle click": { icon: "mouse-middle", label: "", fr: "clic milieu", en: "middle click" },
    "clic": { icon: "mouse-left", label: "", fr: "clic", en: "click" },
    "click": { icon: "mouse-left", label: "", fr: "clic", en: "click" },
    "double-clic": { icon: "mouse-left", label: "×2", fr: "double-clic", en: "double-click" },
    "double-click": { icon: "mouse-left", label: "×2", fr: "double-clic", en: "double-click" },
    "lclick": { icon: "mouse-left", label: "", fr: "clic gauche", en: "left click" },
    "rclick": { icon: "mouse-right", label: "", fr: "clic droit", en: "right click" },
    "flèches": { label: "↕ ↔", fr: "flèches", en: "arrows" },
    "arrows": { label: "↕ ↔", fr: "flèches", en: "arrows" },
    "↕ ↔": { label: "↕ ↔", fr: "flèches", en: "arrows" },
    "échap": { label: "Échap", fr: "Échap", en: "Esc" },
    "esc": { label: "Esc", fr: "Échap", en: "Esc", frLabel: "Échap" },
    "enter": { label: "Enter", fr: "Entrée", en: "Enter", frLabel: "Entrée" },
    "space": { label: "Space", fr: "Espace", en: "Space", frLabel: "Espace" },
    "vol ↑": { icon: "volume", label: "+", fr: "volume +", en: "volume up" },
    "vol ↓": { icon: "volume", label: "−", fr: "volume −", en: "volume down" },
    "mute": { icon: "volume-off", label: "", fr: "couper le son", en: "mute" },
    "mic mute": { icon: "microphone-off", label: "", fr: "couper le micro", en: "mic mute" },
    "bri ↑": { icon: "sun", label: "+", fr: "luminosité +", en: "brightness up" },
    "bri ↓": { icon: "sun", label: "−", fr: "luminosité −", en: "brightness down" },
    "play/pause": { icon: "player-play", label: "", fr: "lecture / pause", en: "play / pause" },
    "next": { icon: "player-next", label: "", fr: "piste suivante", en: "next track" },
    "prev": { icon: "player-previous", label: "", fr: "piste précédente", en: "previous track" },
    "stop": { icon: "player-stop", label: "", fr: "arrêt", en: "stop" },
    "touchpad": { icon: "touchpad", label: "", fr: "pavé tactile", en: "touchpad" }
};

// One key cap: {text, isKey: true, icon, label}. `text` is the key's words in `lang` (searched,
// read aloud, the tooltip); the cap shows the icon (if any) and `label`.
function cap(name, lang) {
    var n = typeof name === "string" ? name.trim() : "";
    var l = n.toLowerCase();
    var mod = MODS[l];
    if (mod !== undefined && MOD_NAMES[mod] !== undefined)
        return { text: MOD_NAMES[mod], isKey: true, icon: "", label: MOD_NAMES[mod] };
    var c = CAPS[l];
    if (c === undefined)
        return { text: n, isKey: true, icon: "", label: n };
    var words = lang === "fr" ? c.fr : c.en;
    var label = (lang === "fr" && c.frLabel !== undefined) ? c.frLabel : c.label;
    return { text: words, isKey: true, icon: c.icon || "", label: label };
}

function _sep(text) {
    return { text: text, isKey: false, icon: "", label: text };
}

// toile's text as the cheat sheet's key caps: [{text, isKey, icon, label}].
function elements(text, lang) {
    var alts = splitKeys(text);
    var out = [];
    for (var i = 0; i < alts.length; i++) {
        if (i > 0)
            out.push(_sep(alts[i].sep));
        for (var m = 0; m < alts[i].mods.length; m++) {
            out.push(cap(alts[i].mods[m], lang));
            out.push(_sep("+"));
        }
        for (var k = 0; k < alts[i].keys.length; k++) {
            if (k > 0)
                out.push(_sep("/"));
            out.push(cap(alts[i].keys[k], lang));
        }
    }
    return out;
}

// A touchpad gesture's chip (shown after the touchpad icon): "2 doigts ↕ / pincer" -> "2 ↕ /
// pincer", the icon saying the fingers. Never a bare number ("3 doigts" stays whole). The whole
// text stays the chip's words.
function gestureLabel(gesture) {
    if (typeof gesture !== "string")
        return "";
    var short = gesture.replace(/^(\d)\s+(?:doigts|fingers)\b/i, "$1").trim();
    return /^\d$/.test(short) ? gesture.trim() : short;
}

// Whether Minflair's rows wait for toile's: only while toile is there, has given none yet, and a
// request is out (ToileService's "loading", which always ends).
function waitForToile(available, count, status) {
    return available === true && count === 0 && status === "loading";
}

// toile's binds as one cheat-sheet section (processSections's shape), by toile's groups in the
// order of their first entry; null when there is none. toile's texts are in the OS's language
// already (its own rule, the same as the sheet's).
function toileSection(binds, lang) {
    if (!Array.isArray(binds) || binds.length === 0)
        return null;
    var groups = [];
    var at = {};
    for (var i = 0; i < binds.length; i++) {
        var b = binds[i];
        if (!b || typeof b.action !== "string")
            continue;
        var g = typeof b.group === "string" && b.group.length > 0 ? b.group : SECTION;
        if (at[g] === undefined) {
            at[g] = groups.length;
            groups.push({ name: g, items: [] });
        }
        var gesture = typeof b.gesture === "string" ? b.gesture : "";
        groups[at[g]].items.push({
            uiElements: elements(b.keys, lang),
            desc: b.action,
            gesture: gesture,
            gestureLabel: gestureLabel(gesture)
        });
    }
    var out = [];
    var count = 0;
    for (var j = 0; j < groups.length; j++) {
        out.push({ is_subheader: true, name: groups[j].name, uiElements: [], desc: "" });
        for (var k = 0; k < groups[j].items.length; k++) {
            out.push(groups[j].items[k]);
            count++;
        }
    }
    return count > 0 ? { section: SECTION, title: SECTION, binds: out, bindCount: count } : null;
}

// Minflair's sections and subheaders (keybinds.lua's `-- ## ` names, parse_keybinds.py's merged
// sections): [French, English].
var NAMES = {
    "Toile": ["Toile", "Toile"],
    "Applications": ["Applications", "Applications"],
    // Not "Fenêtres" / "Windows": toile's section has a group of that name.
    "Windows": ["Gestion des fenêtres", "Window management"],
    "System": ["Système", "System"],
    "Quickshell": ["Quickshell", "Quickshell"],
    "Workspaces": ["Espaces de travail", "Workspaces"],
    "Window Management": ["Général", "General"],
    "Window Groups": ["Groupes de fenêtres", "Window groups"],
    "Navigation": ["Navigation", "Navigation"],
    "Mouse Binds": ["Souris", "Mouse"],
    "Tools": ["Outils", "Tools"],
    "Volume": ["Volume", "Volume"],
    "Brightness": ["Luminosité", "Brightness"],
    "Media Player": ["Lecteur multimédia", "Media player"],
    "Quickshell Widgets": ["Widgets", "Widgets"],
    "Quickshell Apps": ["Applications Quickshell", "Quickshell apps"],
    "Package Manager": ["Gestionnaire de paquets", "Package manager"],
    "General": ["Général", "General"]
};

// Minflair's entries (keybinds.lua's `-- # ` comments, the suffix " ←→↑↓" or " 1..0" taken off):
// [French, English]. Short: a verb first, two to five words.
var LABELS = {
    "Open Terminal": ["Ouvrir un terminal", "Open terminal"],
    "Open Floating Terminal": ["Terminal flottant", "Floating terminal"],
    "Open File Manager": ["Ouvrir les fichiers", "Open files"],
    "Open Browser": ["Ouvrir le navigateur", "Open browser"],
    "Close Active Window": ["Fermer la fenêtre", "Close window"],
    "Exit Hyprland": ["Quitter Hyprland", "Exit Hyprland"],
    "Lock Screen": ["Verrouiller l'écran", "Lock screen"],
    "Toggle Floating Mode": ["Basculer flottante", "Toggle floating"],
    "Toggle Maximize Window": ["Agrandir / rendre", "Maximize / restore"],
    "Toggle True Fullscreen": ["Plein écran", "Fullscreen"],
    "Tile Window": ["Mettre en tuile", "Tile window"],
    "Toggle Split Direction": ["Inverser le partage", "Toggle split"],
    "Center Floating Window": ["Centrer la fenêtre", "Center window"],
    "Pin Window on All Workspaces": ["Épingler partout", "Pin everywhere"],
    "Minimize Window to Scratchpad": ["Réduire la fenêtre", "Minimize window"],
    "Restore Minimized Windows": ["Afficher les réduites", "Show minimized"],
    "Create / Dissolve Group": ["Créer / défaire un groupe", "Create / dissolve group"],
    "Cycle Group Windows": ["Suivante du groupe", "Next in group"],
    "Lock / Unlock Group": ["Verrouiller le groupe", "Lock / unlock group"],
    "Move Focus": ["Fenêtre voisine", "Neighbour window"],
    "Move Window Position": ["Déplacer la fenêtre", "Move window"],
    "Resize Active Window": ["Redimensionner", "Resize window"],
    "Swap Window Position": ["Échanger les fenêtres", "Swap windows"],
    "Drag to Move Window": ["Glisser pour déplacer", "Drag to move"],
    "Drag to Resize Window": ["Glisser pour redimensionner", "Drag to resize"],
    "Pick Color": ["Prendre une couleur", "Pick color"],
    "Switch Keyboard Layout": ["Changer de disposition", "Switch layout"],
    "Restart Quickshell": ["Relancer Quickshell", "Restart Quickshell"],
    "Toggle Touchpad": ["Activer / couper le pavé", "Toggle touchpad"],
    "Raise Volume": ["Monter le son", "Volume up"],
    "Lower Volume": ["Baisser le son", "Volume down"],
    "Mute Speaker": ["Couper le son", "Mute"],
    "Mute Microphone": ["Couper le micro", "Mute microphone"],
    "Increase Brightness": ["Plus lumineux", "Brightness up"],
    "Decrease Brightness": ["Moins lumineux", "Brightness down"],
    "Play / Pause": ["Lecture / pause", "Play / pause"],
    "Next Track": ["Piste suivante", "Next track"],
    "Previous Track": ["Piste précédente", "Previous track"],
    "Stop": ["Arrêter", "Stop"],
    "Toggle App Launcher": ["Lanceur d'applications", "App launcher"],
    "Toggle Control Center": ["Centre de contrôle", "Control center"],
    "Toggle Power Menu": ["Menu d'alimentation", "Power menu"],
    "Toggle Clipboard History": ["Presse-papiers", "Clipboard history"],
    "Toggle Wallpaper Selector": ["Fonds d'écran", "Wallpapers"],
    "Toggle Screenshot": ["Capture d'écran", "Screenshot"],
    // The beta's dashboard socket opens the start menu.
    "Toggle Dashboard": ["Menu démarrer", "Start menu"],
    "Toggle Music": ["Musique", "Music"],
    "Toggle Notifications Center": ["Notifications", "Notifications"],
    "Toggle System Usage": ["Ressources système", "System usage"],
    "Toggle Calendar": ["Calendrier", "Calendar"],
    "Toggle Settings": ["Réglages", "Settings"],
    "Toggle Package Manager": ["Gestionnaire de paquets", "Package manager"],
    "Toggle Keybinds Cheat Sheet": ["Raccourcis", "Shortcuts"],
    "Toggle Pomodoro": ["Pomodoro", "Pomodoro"],
    "Switch to Workspace": ["Aller à l'espace", "Go to workspace"],
    "Send Window to Workspace": ["Envoyer à l'espace", "Send to workspace"],
    "Previous / Next Workspace": ["Espace précédent / suivant", "Previous / next workspace"],
    "Scroll Through Workspaces": ["Parcourir les espaces", "Scroll workspaces"],
    "Focus search": ["Rechercher", "Search"],
    "Close / Blur search": ["Quitter la recherche", "Leave search"],
    "Navigate list": ["Parcourir la liste", "Browse list"],
    "Open details": ["Ouvrir les détails", "Open details"]
};

// The sheet's own words: [French, English]; "%1" is a number.
var UI = {
    "title": ["RACCOURCIS", "SHORTCUTS"],
    "subtitle": ["AIDE-MÉMOIRE", "CHEAT SHEET"],
    "categories": ["CATÉGORIES", "CATEGORIES"],
    "all": ["Tous", "All"],
    "allTitle": ["Tous les raccourcis", "All shortcuts"],
    "count": ["%1 raccourcis", "%1 shortcuts"],
    "count1": ["1 raccourci", "1 shortcut"],
    "found": ["%1 trouvés", "%1 found"],
    "found1": ["1 trouvé", "1 found"],
    "search": ["Rechercher (/)", "Search (/)"],
    "empty": ["Aucun raccourci", "No shortcuts"],
    "loading": ["Chargement…", "Loading…"]
};

function _pair(table, key, lang) {
    var p = table[key];
    if (p === undefined)
        return key;
    return lang === "fr" ? p[0] : p[1];
}

// A word of the sheet in `lang`, "%1" replaced by n (its singular, key + "1", for one).
function ui(key, lang, n) {
    if (n === 1 && UI[key + "1"] !== undefined)
        key = key + "1";
    var t = _pair(UI, key, lang);
    return n === undefined ? t : t.replace("%1", String(n));
}

// A section's or subheader's name in `lang` (a name not in NAMES: as it is).
function sectionName(name, lang) {
    return typeof name === "string" ? _pair(NAMES, name, lang) : "";
}

// A Minflair entry's label in `lang` (a label not in LABELS: as it is).
function label(desc, lang) {
    return typeof desc === "string" ? _pair(LABELS, desc, lang) : "";
}

// A normalized key ("left", "0", "wheel") as a cap's name.
var NORM_CAPS = { "left": "←", "right": "→", "up": "↑", "down": "↓", "wheel": "molette", "escape": "esc" };

// parse_keybinds.py's sections (dropCovered's) as the sheet shows them, in `lang`:
// [{section, title, binds: [{is_subheader, name} | {uiElements, desc}], bindCount}]. `section` is
// the name the categories are kept by; `title` and the rest are what is shown.
function processSections(rawData, lang) {
    var processed = [];
    if (!Array.isArray(rawData))
        return processed;
    for (var i = 0; i < rawData.length; i++) {
        var section = rawData[i];
        if (!section || !Array.isArray(section.binds))
            continue;
        var newBinds = [];
        var bindCount = 0;
        for (var j = 0; j < section.binds.length; j++) {
            var bind = section.binds[j];
            if (!bind)
                continue;
            if (bind.is_subheader) {
                newBinds.push({ is_subheader: true, name: sectionName(bind.name, lang), uiElements: [], desc: "" });
                continue;
            }
            if (!Array.isArray(bind.keys) || bind.keys.length === 0 || typeof bind.desc !== "string")
                continue;
            bindCount++;
            var keys = bind.keys;
            var desc = bind.desc;
            var multiKeys = [];
            var joiner = "";
            if (desc.endsWith(" ←→↑↓")) {
                desc = desc.replace(" ←→↑↓", "");
                multiKeys = ["↕ ↔"];
            } else if (desc.endsWith(" 1..0")) {
                desc = desc.replace(" 1..0", "");
                multiKeys = ["1", "0"];
                joiner = "..";
            } else if (desc === "Previous / Next Workspace") {
                multiKeys = ["←", "→"];
                joiner = "/";
            } else if (desc === "Scroll Through Workspaces") {
                multiKeys = ["Scroll ↓", "Scroll ↑"];
                joiner = "/";
            } else {
                multiKeys = [keys[keys.length - 1]];
            }
            // Only the combinations toile leaves to Minflair (dropCovered).
            if (Array.isArray(bind.left) && bind.left.length > 0) {
                multiKeys = bind.left.map(function(c) {
                    var k = c.slice(c.lastIndexOf("+") + 1);
                    return NORM_CAPS[k] !== undefined ? NORM_CAPS[k] : k;
                });
                joiner = "/";
            }
            var result = [];
            for (var k = 0; k < keys.length - 1; k++) {
                result.push(cap(keys[k], lang));
                result.push(_sep("+"));
            }
            for (var m = 0; m < multiKeys.length; m++) {
                result.push(cap(multiKeys[m], lang));
                if (m < multiKeys.length - 1 && joiner !== "")
                    result.push(_sep(joiner));
            }
            newBinds.push({ uiElements: result, desc: label(desc, lang), gesture: "", gestureLabel: "" });
        }
        processed.push({
            section: section.section,
            title: sectionName(section.section, lang),
            binds: newBinds,
            bindCount: bindCount
        });
    }
    return processed;
}
