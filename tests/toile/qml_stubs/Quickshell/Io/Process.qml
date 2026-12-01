import QtQuick

// Test stand-in for Quickshell.Io's Process: started when running is set; it runs until the test
// calls finish() (or running is set false: stopped, exit code 143).
QtObject {
    id: proc

    property var command: []
    property bool running: false
    property var stdout: null
    property bool _live: false

    signal exited(int exitCode, int exitStatus)

    function finish(code, out) {
        if (!proc._live)
            return;
        if (proc.stdout)
            proc.stdout.text = out || "";
        proc._live = false;
        proc.running = false;
        proc.exited(code, 0);
    }

    onRunningChanged: {
        if (proc.running && !proc._live) {
            proc._live = true;
            IoLog.started = IoLog.started.concat([proc]);
        } else if (!proc.running && proc._live) {
            proc._live = false;
            proc.exited(143, 1);
        }
    }
}
