import QtQuick
import Quickshell
import Quickshell.Io
pragma Singleton

Singleton {
    id: root

    property bool running: false
    property int durationInSeconds: 0
    // wf-recorder is looked for once at start, then only around a recording (perf audit 7): every
    // second while one runs (to see it end), and for up to a minute after a start until it shows
    // (a region is chosen first). Nothing at rest.
    property real _watchUntil: 0

    function formattedTime() {
        let m = Math.floor(durationInSeconds / 60);
        let s = durationInSeconds % 60;
        return m + ":" + (s < 10 ? "0" : "") + s;
    }

    function toggle(args) {
        if (args === undefined)
            args = [];

        let cmd = [Quickshell.shellDir + "/Modules/ScreenCapture/scripts/record.sh"].concat(args);
        Quickshell.execDetached(cmd);
        root._watchUntil = root.running ? 0 : Date.now() + 60000;
        checkDelay.restart();
    }

    onRunningChanged: {
        if (!running) {
            durationInSeconds = 0;
            durationTimer.stop();
        } else {
            durationInSeconds = 0;
            durationTimer.start();
        }
    }

    Timer {
        id: durationTimer

        interval: 1000
        repeat: true
        onTriggered: root.durationInSeconds++
    }

    Timer {
        id: checkTimer

        interval: 1000
        running: root.running || root._watchUntil > 0
        repeat: true
        onTriggered: {
            if (!root.running && Date.now() > root._watchUntil)
                root._watchUntil = 0;
            else if (!checkProc.running)
                checkProc.running = true;
        }
    }

    Timer {
        id: checkDelay

        interval: 300
        repeat: false
        onTriggered: {
            if (!checkProc.running)
                checkProc.running = true;

        }
    }

    Process {
        id: checkProc

        command: ["pidof", "wf-recorder"]
        running: true
        onExited: (code) => {
            root.running = (code === 0);
            if (root.running)
                root._watchUntil = 0;

        }
    }

}
