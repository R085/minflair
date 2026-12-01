pragma Singleton
import QtQuick

// Test stand-in for Minflair's FileSearchService: its state set by the test, and the calls made.
QtObject {
    property string lang: "fr"
    property string home: "/home/u"
    property bool configLoaded: true
    property bool filesEnabled: true
    property var customRoots: null
    property var defaultRoots: ["/home/u/Documents", "/home/u/Images"]
    readonly property bool usingDefaults: customRoots === null
    readonly property var roots: customRoots !== null ? customRoots : defaultRoots
    property bool rootsKnown: true
    property var files: ({ "paths": [], "keys": [], "dirs": [], "count": 0 })
    property real indexCreated: 0
    property int indexCount: 0
    property bool indexTruncated: false
    property string status: "idle"
    property string addState: ""
    property int users: 0
    property var calls: []

    function _call(name, arg) {
        calls = calls.concat([arg === undefined ? name : name + ":" + arg]);
    }

    function acquire(scan) {
        users++;
        _call("acquire", scan === true);
    }

    function release() {
        users--;
        _call("release");
    }

    function setFilesEnabled(on) {
        filesEnabled = on;
        _call("setFilesEnabled", on);
    }

    function addRoot(text) {
        _call("addRoot", text);
    }

    function clearAddState() {
        if (addState !== "checking")
            addState = "";
        _call("clearAddState");
    }

    function removeRoot(path) {
        customRoots = roots.filter((r) => r !== path);
        _call("removeRoot", path);
    }

    function resetRoots() {
        customRoots = null;
        _call("resetRoots");
    }

    function rebuild() {
        _call("rebuild");
    }

    function clearIndex() {
        _call("clearIndex");
    }
}
