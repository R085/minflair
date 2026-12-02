.pragma library
// The start menu's search, pure (Modules/Dashboard/StartSearchModel.qml, Core/Services/FileSearchService.qml;
// tests/toile/start_search.test.mjs): what is typed is matched against the applications first, then
// the files of the folders the user chose (Settings > Search), then the menu's actions.
//
// Files: like Windows, not everything is indexed. The index is a list of the paths under a few
// folders (the XDG user folders by default, without hidden ones), built by one bounded process
// (Modules/Dashboard/scripts/start_search.py) when the menu searches and the list is older than
// MAX_AGE_MS or was made for other folders; never at rest, never watched. It is read back checked,
// and filtered again here: an entry outside the folders chosen now, or under a hidden folder, is
// never shown, even before the next scan.
//
// Matching: on the name, accents and case aside: whole name, start, start of a word, anywhere,
// then the letters in order close together (a typo, a skipped letter). Several words: each must
// match.
//
// Top-level declarations are `var` and `function` only (tests/toile/load_qmljs.mjs).

var INDEX_VERSION = 1;
var CONFIG_VERSION = 1;
// Bounds the scanner keeps too (start_search.py): read back, more is refused.
var MAX_ENTRIES = 20000;
var MAX_ROOTS = 32;
var MAX_PATH = 4096;
// A folder to index: shorter, so that all of them in the settings (one argument of the script that
// writes them) stay far below Linux's 128 KiB for one argument.
var MAX_ROOT = 1024;
var MAX_INDEX_TEXT = 8 * 1024 * 1024;
var MAX_CONFIG_TEXT = 256 * 1024;
// An index older than this is rebuilt when the menu searches.
var MAX_AGE_MS = 10 * 60 * 1000;
// Results shown per kind.
var APPS_MAX = 6;
var FILES_MAX = 8;
var ACTIONS_MAX = 5;
var QUERY_MAX = 200;

// A list: a JS array, or a list QML hands over (a property passed through createObject or a C++
// list arrives as a sequence, not an Array).
function _isList(v) {
    return Array.isArray(v) || (v !== null && typeof v === "object" && typeof v.length === "number");
}

// ---- Text ------------------------------------------------------------------------------------

var _ACCENTS = {
    "à": "a", "á": "a", "â": "a", "ã": "a", "ä": "a", "å": "a", "æ": "ae", "ç": "c",
    "è": "e", "é": "e", "ê": "e", "ë": "e", "ì": "i", "í": "i", "î": "i", "ï": "i",
    "ñ": "n", "ò": "o", "ó": "o", "ô": "o", "õ": "o", "ö": "o", "ø": "o", "œ": "oe",
    "ù": "u", "ú": "u", "û": "u", "ü": "u", "ý": "y", "ÿ": "y", "ß": "ss"
};

// Lower case, without accents: "Télé Été" -> "tele ete".
function fold(s) {
    if (typeof s !== "string")
        return "";
    var low = s.toLowerCase();
    // Most names are plain ASCII: nothing more to do (the index is folded once, 20 000 names).
    if (!/[^\x00-\x7f]/.test(low))
        return low;
    if (typeof low.normalize === "function")
        low = low.normalize("NFD").replace(/[\u0300-\u036f]/g, "");
    // Letters NFD does not split (æ, œ, ø, ß), and any engine without normalize.
    return low.replace(/[^\x00-\x7f]/g, function(c) {
        return _ACCENTS[c] !== undefined ? _ACCENTS[c] : c;
    });
}

function _isSep(c) {
    return c === " " || c === "_" || c === "-" || c === "." || c === "(" || c === ")" || c === "[" || c === "]" || c === "/";
}

// One word of the query (folded, non-empty) against a folded name: 0 when it does not match.
function scoreWord(q, key) {
    if (q.length === 0 || key.length === 0)
        return 0;
    var at = key.indexOf(q);
    if (at === 0) {
        if (key.length === q.length)
            return 1000;
        // The whole name but its extension: "rapport" for "rapport.pdf".
        if (key.charAt(q.length) === "." && key.indexOf(".", q.length + 1) === -1)
            return 950;
        return 900;
    }
    if (at > 0) {
        // A later start of a word, else anywhere.
        var w = at;
        while (w !== -1 && !_isSep(key.charAt(w - 1)))
            w = key.indexOf(q, w + 1);
        return w !== -1 ? 700 - Math.min(w, 50) : 500 - Math.min(at, 50);
    }
    // The letters in order, close together: at most twice the word's length, plus two.
    if (q.length < 2)
        return 0;
    // (indexOf, the engine's own search, rather than a loop over the letters: thousands of names
    // per key typed.)
    var first = q.charAt(0);
    var start = key.indexOf(first);
    while (start !== -1) {
        var limit = start + q.length * 2 + 2;
        var i = start;
        var j = 1;
        while (j < q.length) {
            i = key.indexOf(q.charAt(j), i + 1);
            if (i === -1 || i >= limit)
                break;
            j++;
        }
        if (j === q.length) {
            var span = i + 1 - start;
            return 300 - (span - q.length) * 10 - Math.min(start, 50);
        }
        if (i === -1)
            return 0;
        start = key.indexOf(first, start + 1);
    }
    return 0;
}

// The query's words (folded, split on spaces), at most 8.
function words(query) {
    if (typeof query !== "string")
        return [];
    return fold(query.slice(0, QUERY_MAX)).split(/\s+/).filter(function(w) {
        return w.length > 0;
    }).slice(0, 8);
}

// Whether the letters of q are in key, in order (anywhere): what any match needs.
function _subseq(q, key) {
    var i = -1;
    for (var j = 0; j < q.length; j++) {
        i = key.indexOf(q.charAt(j), i + 1);
        if (i === -1)
            return false;
    }
    return true;
}

// The score (> 0), or 0 when the key does not match but may match a longer query (each word's
// letters in it, in order), or -1 when no longer query can match it either.
function _rank(ws, key) {
    var total = 0;
    var matched = true;
    for (var i = 0; i < ws.length; i++) {
        var s = scoreWord(ws[i], key);
        if (s > 0) {
            total += s;
        } else {
            matched = false;
            if (!_subseq(ws[i], key))
                return -1;
        }
    }
    if (!matched)
        return 0;
    // The whole query as typed, in one piece, is better than its words apart.
    if (ws.length > 1 && key.indexOf(ws.join(" ")) !== -1)
        total += 100 * ws.length;
    return total / ws.length;
}

// Every word must match: their mean, 0 otherwise.
function score(ws, key) {
    if (ws.length === 0)
        return 0;
    return Math.max(0, _rank(ws, key));
}

// The best `limit` of the candidates {score, len, tie} (higher score, then shorter name, then tie),
// kept in order as they come: never the whole list sorted.
function _better(a, b) {
    if (a.score !== b.score)
        return a.score > b.score;
    if (a.len !== b.len)
        return a.len < b.len;
    return a.tie < b.tie;
}

function _keep(best, cand, limit) {
    if (best.length === limit && !_better(cand, best[best.length - 1]))
        return;
    var i = best.length;
    while (i > 0 && _better(cand, best[i - 1]))
        i--;
    best.splice(i, 0, cand);
    if (best.length > limit)
        best.pop();
}

// ---- Paths -----------------------------------------------------------------------------------

// What a path may not hold (start_search.py _bad_char): C0 and C1 controls, bidirectional marks,
// overrides and isolates ("facture\u202efdp.exe" shown as "factureexe.pdf"), line and paragraph
// separators, invisible operators, the byte order mark.
var _BAD = /[\x00-\x1f\x7f-\x9f\u061c\u200b\u200e\u200f\u2028-\u202e\u2060-\u2069\ufeff]/;
var _BAD_ALL = /[\x00-\x1f\x7f-\x9f\u061c\u200b\u200e\u200f\u2028-\u202e\u2060-\u2069\ufeff]/g;

function _cleanStr(v, max) {
    return typeof v === "string" && v.length > 0 && v.length <= max && !_BAD.test(v);
}

// A text to show (a name from the index, an application's name): those characters taken out, so
// that what is shown is what is there, in its order.
function displayText(s) {
    return typeof s === "string" ? s.replace(_BAD_ALL, "") : "";
}

// A path the menu may hand to xdg-open: absolute, clean, no "." or ".." part, at most MAX_PATH.
function isCleanPath(p) {
    if (!_cleanStr(p, MAX_PATH) || p.charAt(0) !== "/" || p.indexOf("//") !== -1)
        return false;
    var parts = p.split("/");
    for (var i = 1; i < parts.length; i++) {
        if (parts[i] === "." || parts[i] === ".." || (parts[i] === "" && i < parts.length - 1))
            return false;
    }
    return p.length === 1 || p.charAt(p.length - 1) !== "/";
}

// An absolute path without "." or ".." parts, without a trailing slash; "/" is refused (not
// everything is indexed). null otherwise.
function cleanRoot(p) {
    if (!_cleanStr(p, MAX_ROOT) || p.charAt(0) !== "/")
        return null;
    var parts = p.split("/").filter(function(x) {
        return x.length > 0;
    });
    if (parts.length === 0)
        return null;
    for (var i = 0; i < parts.length; i++) {
        if (parts[i] === "." || parts[i] === "..")
            return null;
    }
    return "/" + parts.join("/");
}

// A checked list of folders without repeats, at most MAX_ROOTS.
function cleanRoots(list) {
    var out = [];
    if (!_isList(list))
        return out;
    for (var i = 0; i < list.length && out.length < MAX_ROOTS; i++) {
        var r = cleanRoot(list[i]);
        if (r !== null && out.indexOf(r) === -1)
            out.push(r);
    }
    return out;
}

function sameRoots(a, b) {
    if (!_isList(a) || !_isList(b) || a.length !== b.length)
        return false;
    for (var i = 0; i < a.length; i++) {
        if (b.indexOf(a[i]) === -1)
            return false;
    }
    return true;
}

// The root the path is under (the longest), or null.
function rootOf(path, roots) {
    var found = null;
    for (var i = 0; i < roots.length; i++) {
        var r = roots[i];
        if (path.length > r.length + 1 && path.charAt(r.length) === "/" && path.slice(0, r.length) === r) {
            if (found === null || r.length > found.length)
                found = r;
        }
    }
    return found;
}

// The roots as prefixes ("/a/b/"), the longest first: the first that holds a path is its root.
function _prefixes(roots) {
    return cleanRoots(roots).map(function(r) {
        return r + "/";
    }).sort(function(a, b) {
        return b.length - a.length;
    });
}

// Below its root: no hidden part ("/."), no empty part ("//"). Index entries were checked already.
function _allowedIn(path, prefixes) {
    for (var i = 0; i < prefixes.length; i++) {
        var pre = prefixes[i];
        if (path.length > pre.length && path.lastIndexOf(pre, 0) === 0)
            return path.indexOf("/.", pre.length - 1) === -1 && path.indexOf("//", pre.length - 1) === -1;
    }
    return false;
}

// Whether a path may be shown: under a root chosen now, no hidden part below it.
function allowed(path, roots) {
    if (!_cleanStr(path, MAX_PATH) || path.charAt(0) !== "/")
        return false;
    return _allowedIn(path, _prefixes(roots));
}

// "/home/r/Documents/a.txt" -> "a.txt"; a folder ("…/Photos/") -> "Photos".
function baseName(path) {
    var p = path.charAt(path.length - 1) === "/" ? path.slice(0, -1) : path;
    return p.slice(p.lastIndexOf("/") + 1);
}

// The folder holding the path: "/home/r/Documents/a.txt" -> "/home/r/Documents".
function parentDir(path) {
    var p = path.charAt(path.length - 1) === "/" ? path.slice(0, -1) : path;
    var at = p.lastIndexOf("/");
    return at <= 0 ? "/" : p.slice(0, at);
}

// The home folder as "~".
function tildePath(path, home) {
    if (typeof home === "string" && home.length > 1) {
        if (path === home)
            return "~";
        if (path.slice(0, home.length + 1) === home + "/")
            return "~" + path.slice(home.length);
    }
    return path;
}

// What the user typed in Settings: "~/x" or "$HOME/x" -> the home's; then cleanRoot.
function expandRoot(text, home) {
    if (typeof text !== "string")
        return null;
    var t = text.trim();
    if (typeof home === "string" && home.charAt(0) === "/") {
        if (t === "~" || t === "$HOME")
            t = home;
        else if (t.slice(0, 2) === "~/")
            t = home + t.slice(1);
        else if (t.slice(0, 6) === "$HOME/")
            t = home + t.slice(5);
    }
    return cleanRoot(t);
}

// ---- Index -----------------------------------------------------------------------------------

// The scanner's file: {"version": 1, "created": ms, "roots": [...], "truncated": bool,
// "entries": ["/abs/file", "/abs/folder/", ...]}. A checked copy {created, roots, truncated,
// entries}, or null when it is not that shape.
function parseIndex(text) {
    if (typeof text !== "string" || text.length === 0 || text.length > MAX_INDEX_TEXT)
        return null;
    var o;
    try {
        o = JSON.parse(text);
    } catch (e) {
        return null;
    }
    if (o === null || typeof o !== "object" || Array.isArray(o) || o.version !== INDEX_VERSION)
        return null;
    if (typeof o.created !== "number" || !isFinite(o.created) || !Array.isArray(o.roots) || !Array.isArray(o.entries))
        return null;
    var entries = [];
    for (var i = 0; i < o.entries.length && entries.length < MAX_ENTRIES; i++) {
        var e = o.entries[i];
        if (_cleanStr(e, MAX_PATH) && e.charAt(0) === "/")
            entries.push(e);
    }
    return { created: o.created, roots: cleanRoots(o.roots), truncated: o.truncated === true, entries: entries };
}

// Whether the index must be rebuilt for these folders now.
function isStale(index, roots, now, maxAge) {
    if (index === null || typeof index !== "object")
        return true;
    if (!sameRoots(index.roots, roots))
        return true;
    var age = now - index.created;
    return age < 0 || age > (maxAge === undefined ? MAX_AGE_MS : maxAge);
}

// The entries kept for the search, the names folded once: {paths, keys, dirs, count}. Only those
// allowed under the folders chosen now.
function prepare(index, roots) {
    var out = { paths: [], keys: [], dirs: [], count: 0 };
    if (index === null || typeof index !== "object" || !_isList(index.entries))
        return out;
    var pre = _prefixes(roots);
    for (var i = 0; i < index.entries.length; i++) {
        var p = index.entries[i];
        if (typeof p !== "string" || !_allowedIn(p, pre))
            continue;
        var dir = p.charAt(p.length - 1) === "/";
        var path = dir ? p.slice(0, -1) : p;
        out.paths.push(path);
        out.keys.push(fold(baseName(path)));
        out.dirs.push(dir);
    }
    out.count = out.paths.length;
    return out;
}

// The best files for the query: [{path, name, dir, parent, kind}], at most limit.
//
// As one types, each text extends the last: only the names that could still match it are gone
// through again (each word's letters in order: kept in `prepared`, a cache of the last search). A
// text that does not extend the last goes through them all.
function searchFiles(prepared, query, limit) {
    var ws = words(query);
    var max = limit === undefined ? FILES_MAX : limit;
    if (ws.length === 0 || !prepared || !_isList(prepared.keys) || max <= 0)
        return [];
    var keys = prepared.keys;
    var qn = ws.join(" ");
    var from = (typeof prepared._q === "string" && qn.lastIndexOf(prepared._q, 0) === 0) ? prepared._idx : null;
    var n = from === null ? keys.length : from.length;
    var still = [];
    var best = [];
    for (var k = 0; k < n; k++) {
        var i = from === null ? k : from[k];
        var s = _rank(ws, keys[i]);
        if (s < 0)
            continue;
        still.push(i);
        if (s <= 0)
            continue;
        // A shallower path first among equals. Most matches of a short text are worse than the
        // last kept: refused before anything is made for them.
        var len = keys[i].length;
        if (best.length === max) {
            var worst = best[max - 1];
            if (s < worst.score || (s === worst.score && len > worst.len))
                continue;
        }
        _keep(best, { score: s, len: len, tie: prepared.paths[i].length * 1e6 + i, i: i }, max);
    }
    prepared._q = qn;
    prepared._idx = still;
    return best.map(function(b) {
        var path = prepared.paths[b.i];
        var dir = prepared.dirs[b.i] === true;
        var name = baseName(path);
        return { path: path, name: name, dir: dir, parent: parentDir(path), kind: dir ? "folder" : kindOf(name) };
    });
}

var _KINDS = {
    picture: ["png", "jpg", "jpeg", "gif", "webp", "svg", "bmp", "tif", "tiff", "heic", "avif", "raw", "cr2", "nef", "xcf", "kra", "psd"],
    music: ["mp3", "flac", "ogg", "opus", "wav", "m4a", "aac", "wma", "aiff", "mid", "midi"],
    movie: ["mp4", "mkv", "webm", "avi", "mov", "m4v", "wmv", "flv", "mpg", "mpeg", "ogv"],
    "file-text": ["txt", "md", "pdf", "odt", "ods", "odp", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "rtf", "epub", "csv", "tex", "org"],
    code: ["c", "h", "cpp", "hpp", "cc", "rs", "go", "py", "js", "mjs", "ts", "qml", "lua", "sh", "java", "kt", "rb", "php", "html", "css", "json", "toml", "yaml", "yml", "xml", "nix", "zig"],
    box: ["zip", "tar", "gz", "xz", "zst", "bz2", "7z", "rar", "deb", "rpm", "iso", "appimage"]
};

// The icon of a file by its extension (assets/<kind>.svg); "file" when unknown.
function kindOf(name) {
    var dot = typeof name === "string" ? name.lastIndexOf(".") : -1;
    if (dot <= 0 || dot === name.length - 1)
        return "file";
    var ext = name.slice(dot + 1).toLowerCase();
    for (var k in _KINDS) {
        if (_KINDS[k].indexOf(ext) !== -1)
            return k;
    }
    return "file";
}

// ---- Applications and actions -----------------------------------------------------------------

function _execBase(exec) {
    var first = String(exec || "").trim().split(/\s+/)[0] || "";
    return first.slice(first.lastIndexOf("/") + 1);
}

// The best applications ({name, exec, icon, terminal, keywords?}) for the query: by name, then by
// the command ("code" finds Visual Studio Code) or a search term (get_apps.py: the English name,
// "files" finds « Fichiers »; GenericName, Keywords). Minflair's own shortcuts are left to their keys.
function searchApps(apps, query, limit) {
    var ws = words(query);
    var max = limit === undefined ? APPS_MAX : limit;
    if (ws.length === 0 || !_isList(apps) || max <= 0)
        return [];
    var best = [];
    for (var i = 0; i < apps.length; i++) {
        var a = apps[i];
        if (!a || typeof a.name !== "string" || typeof a.exec !== "string" || a.exec.indexOf("open_minflair_") !== -1)
            continue;
        var key = fold(a.name);
        var s = Math.max(score(ws, key), score(ws, fold(_execBase(a.exec))) - 150);
        if (_isList(a.keywords)) {
            for (var k = 0; k < a.keywords.length && k < 16; k++)
                s = Math.max(s, score(ws, fold(a.keywords[k])) - 100);
        }
        if (s > 0)
            _keep(best, { score: s, len: key.length, tie: i, app: a }, max);
    }
    return best.map(function(b) {
        return b.app;
    });
}

// The menu's actions in the user's language: {id, label, icon, keys} (keys: words in both
// languages, so either finds it), and one per toile workspace (« espace de travail », a saved
// place: {n, name?}; its name, if any, is in its label and its keys).
function actionList(lang, places) {
    var fr = lang === "fr";
    var list = [
        { id: "settings", icon: "tune", label: fr ? "Ouvrir les réglages" : "Open settings",
          keys: "reglages parametres preferences settings options configuration" },
        { id: "search-settings", icon: "search", label: fr ? "Choisir les dossiers indexés" : "Choose indexed folders",
          keys: "recherche fichiers dossiers index search files folders" },
        { id: "keybinds", icon: "keyboard", label: fr ? "Voir les raccourcis" : "Show keyboard shortcuts",
          keys: "raccourcis clavier touches shortcuts keybinds keyboard keys" },
        { id: "capture", icon: "capture", label: fr ? "Prendre une capture" : "Take a screenshot",
          keys: "capture ecran screenshot screen" },
        { id: "lock", icon: "lock", label: fr ? "Verrouiller l'écran" : "Lock the screen",
          keys: "verrouiller lock" },
        { id: "power", icon: "power", label: fr ? "Éteindre ou redémarrer" : "Shut down or restart",
          keys: "eteindre redemarrer veille deconnexion alimentation power shutdown reboot restart suspend logout" }
    ];
    if (_isList(places)) {
        for (var i = 0; i < places.length; i++) {
            var n = places[i] && places[i].n;
            var name = places[i] && typeof places[i].name === "string" ? displayText(places[i].name).trim() : "";
            if (typeof n === "number" && n >= 0 && n <= 99)
                list.push({ id: "place", n: n, icon: "layout-filled",
                            label: name !== "" ? (fr ? "Aller à " : "Go to ") + n + " · " + name
                                               : (fr ? "Aller à l'espace " : "Go to workspace ") + n,
                            keys: "espace travail workspace lieu place toile " + n + (name !== "" ? " " + name : "") });
        }
    }
    return list;
}

// The actions that match, best first, at most limit; then, whatever was typed, the launcher
// (its commands, calculator and web search), which it opens with the text.
function searchActions(actions, query, lang, limit) {
    var ws = words(query);
    var max = limit === undefined ? ACTIONS_MAX : limit;
    if (ws.length === 0)
        return [];
    var best = [];
    for (var i = 0; _isList(actions) && i < actions.length; i++) {
        var a = actions[i];
        var key = fold(a.label);
        var s = Math.max(score(ws, key), score(ws, fold(a.keys || "")) - 100);
        if (s > 0)
            _keep(best, { score: s, len: key.length, tie: i, action: a }, max);
    }
    var out = best.map(function(b) {
        return b.action;
    });
    out.push({ id: "launcher", icon: "rocket", label: lang === "fr" ? "Chercher dans le lanceur" : "Search in the launcher", keys: "" });
    return out;
}

// ---- Settings file ---------------------------------------------------------------------------

// ~/.cache/quickshell/start_search.json: {"version": 1, "files": bool, "roots": [...] | null}
// (null: the XDG user folders). Read back checked; the defaults when it is not that shape.
function parseConfig(text) {
    var out = { files: true, roots: null };
    if (typeof text !== "string" || text.length === 0 || text.length > MAX_CONFIG_TEXT)
        return out;
    var o;
    try {
        o = JSON.parse(text);
    } catch (e) {
        return out;
    }
    if (o === null || typeof o !== "object" || Array.isArray(o) || o.version !== CONFIG_VERSION)
        return out;
    out.files = o.files !== false;
    out.roots = Array.isArray(o.roots) ? cleanRoots(o.roots) : null;
    return out;
}

function configText(files, roots) {
    return JSON.stringify({ version: CONFIG_VERSION, files: files !== false, roots: _isList(roots) ? cleanRoots(roots) : null });
}

// "il y a 3 min" / "3 min ago", from the index's time.
function ageText(created, now, lang) {
    var fr = lang === "fr";
    if (typeof created !== "number" || created <= 0)
        return "";
    var min = Math.max(0, Math.floor((now - created) / 60000));
    if (min < 1)
        return fr ? "à l'instant" : "just now";
    if (min < 60)
        return fr ? "il y a " + min + " min" : min + " min ago";
    var h = Math.floor(min / 60);
    if (h < 48)
        return fr ? "il y a " + h + " h" : h + " h ago";
    var d = Math.floor(h / 24);
    return fr ? "il y a " + d + " jours" : d + " days ago";
}
