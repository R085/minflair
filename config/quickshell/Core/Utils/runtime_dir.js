.pragma library
// Minflair's runtime folder: where its sockets (`quickshell_<name>`, one per widget, the switcher's,
// the lock screen's) are. MINFLAIR_RUNTIME_DIR when it is a plain absolute path of at most DIR_MAX
// bytes (ASCII letters, digits, '/', '.', '_', '-'; no empty, "." or ".." component), else /tmp,
// as always. toile's binds decide it the same way (lua/toile/binds.lua runtime_dir), and so does
// config/hypr/keybinds.lua: the three must name the same sockets. Used by toile's end-to-end tests
// (a folder of their own, never the live shell's).
//
// Top-level declarations are `var` and `function` only: tests/toile/load_qmljs.mjs reads them as
// properties of a vm context.

var DEFAULT_DIR = "/tmp";
var DIR_MAX = 64;
var RE_PLAIN = /^\/[A-Za-z0-9\/._-]+$/;

function _plain(path) {
    if (typeof path !== "string" || path.length > DIR_MAX || !RE_PLAIN.test(path) || path.charAt(path.length - 1) === "/")
        return false;
    var parts = path.substring(1).split("/");
    for (var i = 0; i < parts.length; i++) {
        if (parts[i] === "" || parts[i] === "." || parts[i] === "..")
            return false;
    }
    return true;
}

// value: Quickshell.env("MINFLAIR_RUNTIME_DIR") (undefined or null when unset).
function dir(value) {
    return _plain(value) ? value : DEFAULT_DIR;
}

// The socket of `name` (a widget id, "switcher", "lockScreen"...): "" for a name that is not plain.
function socket(value, name) {
    if (typeof name !== "string" || !/^[A-Za-z0-9_]+$/.test(name))
        return "";
    return dir(value) + "/quickshell_" + name;
}
