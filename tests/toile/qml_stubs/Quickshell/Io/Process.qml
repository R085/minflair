import QtQuick

// Test stand-in for Quickshell.Io's Process, as Quickshell 0.3.2 behaves: started when running is set
// true; running = false asks it to stop (`killed`), but like the real one (running is "a process
// exists") it still reads true until its end is seen, which the test decides: finish(code, out), or
// land() for the stop's own end (exit 143).
QtObject {
    id: proc

    property var command: []
    property bool running: false
    property var stdout: null
    property bool killed: false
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

    function land() {
        proc.finish(143, "");
    }

    onRunningChanged: {
        if (proc.running && !proc._live) {
            proc._live = true;
            proc.killed = false;
            IoLog.started = IoLog.started.concat([proc]);
        } else if (!proc.running && proc._live) {
            // Asked to stop: still there until its end is seen.
            proc.killed = true;
            proc.running = true;
        }
    }
}
