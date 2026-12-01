import QtQuick

// Test stand-in for Quickshell.Io's FileView: a path set (or reload()) reads IoLog.files on the
// next turn of the event loop: loaded, or loadFailed when the file is not there.
QtObject {
    id: view

    property string path: ""
    property bool preload: true
    property bool printErrors: true
    property string _text: ""

    signal loaded()
    signal loadFailed(int error)

    function text() {
        return view._text;
    }

    function reload() {
        Qt.callLater(view._load);
    }

    function _load() {
        if (view.path === "")
            return;
        IoLog.reads = IoLog.reads.concat([view.path]);
        let t = IoLog.files[view.path];
        if (t === undefined) {
            view._text = "";
            view.loadFailed(1);
        } else {
            view._text = t;
            view.loaded();
        }
    }

    onPathChanged: {
        if (view.path !== "")
            Qt.callLater(view._load);
    }
}
