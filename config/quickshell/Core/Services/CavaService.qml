import QtQuick
import Quickshell
import Quickshell.Io
import qs.Core.Services
pragma Singleton

Item {
    id: root

    property var cavaData: []
    // cava runs only while a visualizer shows (perf audit 13): each calls acquire() when it shows
    // and release() when it hides.
    property int _users: 0
    readonly property bool isCavaActive: root._users > 0 && MprisService.isPlaying && SystemInfoService.powerProfile !== "power-saver"

    function acquire() {
        root._users++;
    }

    function release() {
        if (root._users > 0)
            root._users--;

    }

    Timer {
        id: watchdog

        interval: 1000
        repeat: true
        running: root.isCavaActive
        onTriggered: {
            if (root.isCavaActive && !cavaProc.running)
                cavaProc.running = true;

        }
    }

    Process {
        id: cavaProc

        command: ["sh", "-c", "exec cava -p \"$1\"", "minflair-cava", Quickshell.shellDir + "/Modules/Music/cava.conf"]
        running: root.isCavaActive
        onRunningChanged: {
            if (!running)
                root.cavaData = [];

        }

        stdout: SplitParser {
            onRead: (data) => {
                let trimmed = data.trim();
                if (!trimmed)
                    return ;

                let parts = trimmed.split(";");
                let vals = [];
                for (let i = 0; i < 36 && i < parts.length; i++) {
                    let val = parseInt(parts[i]);
                    vals.push(isNaN(val) ? 0 : val);
                }
                // The same bars (silence, mostly): nothing to redraw.
                let prev = root.cavaData;
                let same = prev.length === vals.length;
                for (let i = 0; same && i < vals.length; i++)
                    same = prev[i] === vals[i];
                if (vals.length > 0 && !same)
                    root.cavaData = vals;

            }
        }

    }

}
