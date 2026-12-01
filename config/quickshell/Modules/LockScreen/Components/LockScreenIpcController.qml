import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Core.Services
import "../../../Core/Utils/runtime_dir.js" as RuntimeDir

Item {
    id: root

    property bool authenticating: false
    property bool authFailed: false
    property bool unlocking: false
    // Its socket, in Minflair's runtime folder (runtime_dir.js: MINFLAIR_RUNTIME_DIR, else /tmp).
    readonly property string _socketPath: RuntimeDir.socket(Quickshell.env("MINFLAIR_RUNTIME_DIR"), "lockScreen")

    signal authSucceeded()
    signal toggleLockRequested()
    signal unlockRequested()

    function reset() {
        root.authFailed = false;
        root.authenticating = false;
        root.unlocking = false;
    }

    function submitPassword(pwd) {
        if (root.authenticating)
            return ;

        authProc.running = false;
        root.authenticating = true;
        root.authFailed = false;
        authProc.command = ["python3", Quickshell.shellDir + "/Scripts/system/auth.py"];
        authProc.running = true;
        authProc.write(pwd + "\n");
    }

    Component.onCompleted: {
        socketCleanupProc.running = true;
    }
    Component.onDestruction: {
        server.active = false;
    }

    Timer {
        id: socketRecoveryTimer

        interval: 350
        running: true
        repeat: false
        onTriggered: {
            server.active = false;
            server.active = true;
        }
    }

    IpcHandler {
        function toggle() {
            root.toggleLockRequested();
        }

        function unlock() {
            root.unlockRequested();
        }

        target: "lockScreen"
    }

    Process {
        id: socketCleanupProc

        command: ["rm", "-f", root._socketPath]
        onExited: {
            server.active = true;
        }
    }

    SocketServer {
        id: server

        path: root._socketPath
        active: false

        handler: Component {
            Socket {
                onConnectedChanged: {
                    if (connected) {
                        root.toggleLockRequested();
                        Qt.callLater(() => {
                            connected = false;
                        });
                    }
                }
            }

        }

    }

    Process {
        id: authProc

        onExited: function(exitCode) {
            if (!root.authenticating)
                return ;

            root.authenticating = false;
            if (exitCode === 0) {
                root.unlocking = true;
                root.authSucceeded();
            } else {
                root.authFailed = true;
            }
        }
    }

}
