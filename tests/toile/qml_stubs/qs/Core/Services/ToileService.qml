pragma Singleton
import QtQuick
import "../../../../../../config/quickshell/Core/Utils/toile_proto.js" as Proto

// Test stand-in for Minflair's ToileService: the state a test sets, and every command and watch
// it is asked for (`calls`), answered `ok` by `answer` (true by default) at once.
QtObject {
    property bool available: true
    property bool overview: false
    // As Minflair's: a canvas window in a real fullscreen (`toile>>fullscreen`) and its time.
    property bool fullscreen: false
    property int fullscreenMs: 0
    property int currentPlace: 0
    property int placesMask: 0
    property string monitor: ""
    property var view: ({ x: 0, y: 0, zoom: 1, w: 1920, h: 1080 })
    property var scene: null
    readonly property int dwellMs: 400
    property bool answer: true
    property var calls: []
    property int watchers: 0
    property int pressers: 0
    // toile's settings and binds (retours-4), as Minflair's: what a test sets, the status it says.
    property var settings: []
    property string settingsStatus: available ? "ready" : "absent"
    property var binds: []
    property string bindsStatus: available ? "ready" : "absent"
    property int settingsWatchers: 0
    // As Minflair's (retours-5 patch): the toile's build and the optional features its hello named
    // (all of today's by default; a test sets fewer for an older toile). need() counts the
    // capsule's "toile n'est pas à jour" notices it would show (once per session: `outdated` 0 or 1).
    property string build: "0.0.1+test"
    property var features: ["forget", "fullscreen", "save", "presses", "overview_pick", "settings", "binds", "windows", "show", "names", "hud_resize"]
    // As Minflair's: toile draws a HUD layer resized while it shows unstretched (split decision 10).
    readonly property bool hudResize: available && features.indexOf("hud_resize") >= 0
    // retours-7, as Minflair's: the workspaces' names by place (index n - 1, "" unnamed), the OS's
    // language, and renamePlace (on ok the name shows at once).
    property var placeNames: ["", "", "", "", "", "", "", "", ""]
    property string lang: "fr"
    property int outdated: 0
    property var needed: []

    function has(feature) {
        return available && features.indexOf(feature) >= 0;
    }

    function need(feature) {
        if (has(feature))
            return true;
        if (available) {
            needed = needed.concat([feature]);
            outdated = 1;
        }
        return false;
    }

    signal viewRest()
    signal viewMoved()
    signal hudCommand(string what)
    signal press()

    function _call(c, cb) {
        calls = calls.concat([c]);
        if (typeof cb === "function")
            cb(answer);
        return true;
    }

    function watch(on) {
        watchers += on ? 1 : -1;
        calls = calls.concat([{ verb: "watch", on: on }]);
    }

    function presses(on) {
        pressers += on ? 1 : -1;
        calls = calls.concat([{ verb: "presses", on: on }]);
    }

    function center(cx, cy, glide, cb) {
        return _call({ verb: "center", x: cx, y: cy, glide: glide }, cb);
    }

    function zoom(f, cx, cy, cb) {
        return _call({ verb: "zoom", f: f, x: cx, y: cy }, cb);
    }

    function gotoPlace(n, cb) {
        return _call({ verb: "goto", n: n }, cb);
    }

    function movePlace(n, cx, cy, cb) {
        return _call({ verb: "place", n: n, x: cx, y: cy }, cb);
    }

    function savePlace(n, cx, cy, cb) {
        return _call({ verb: "save", n: n, x: cx, y: cy }, cb);
    }

    function forgetPlace(n, cb) {
        return _call({ verb: "forget", n: n }, cb);
    }

    function placeName(n) {
        return (n >= 1 && n <= placeNames.length) ? placeNames[n - 1] : "";
    }

    function placeLabel(n) {
        const name = placeName(n);
        return name !== "" ? n + " · " + name : (lang === "fr" ? "Espace " : "Workspace ") + n;
    }

    function refreshNames() {
        calls = calls.concat([{ verb: "names" }]);
    }

    function renamePlace(n, text, cb) {
        if (!need("names")) {
            if (typeof cb === "function")
                cb(false);
            return false;
        }
        return _call({ verb: "name", n: n, text: text }, function(ok) {
            if (ok) {
                let names = placeNames.slice();
                names[n - 1] = Proto.nameText(text);
                placeNames = names;
            }
            if (typeof cb === "function")
                cb(ok);
        });
    }

    function watchSettings(on) {
        settingsWatchers += on ? 1 : -1;
        calls = calls.concat([{ verb: "watchSettings", on: on }]);
    }

    function refreshSettings() {
        calls = calls.concat([{ verb: "settings" }]);
    }

    // As Minflair's: on ok the shown value changes at once.
    function setSetting(key, value, cb) {
        return _call({ verb: "set", key: key, value: value }, function(ok) {
            if (ok) {
                let next = [];
                for (let i = 0; i < settings.length; i++) {
                    let s = settings[i];
                    if (s.key === key) {
                        let c = {};
                        for (let k in s)
                            c[k] = s[k];
                        c.value = value;
                        next.push(c);
                    } else {
                        next.push(s);
                    }
                }
                settings = next;
            }
            if (typeof cb === "function")
                cb(ok);
        });
    }

    function fetchBinds() {
        calls = calls.concat([{ verb: "binds" }]);
        return available;
    }

    // As Minflair's (retours-4 L1): `windows` answers windowsList (null: toile did not answer),
    // at once unless holdWindows, then by replyWindows(); `show` is a command.
    property var windowsList: []
    property bool holdWindows: false
    property var _windowsCbs: []

    function windows(cb) {
        calls = calls.concat([{ verb: "windows" }]);
        if (!available) {
            cb(null);
            return false;
        }
        if (holdWindows)
            _windowsCbs = _windowsCbs.concat([cb]);
        else
            cb(windowsList);
        return true;
    }

    function replyWindows() {
        const cbs = _windowsCbs;
        _windowsCbs = [];
        for (const cb of cbs)
            cb(windowsList);
    }

    function show(address, cb) {
        return _call({ verb: "show", address: address }, cb);
    }
}
