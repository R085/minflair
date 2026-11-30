pragma Singleton
import QtQuick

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
}
