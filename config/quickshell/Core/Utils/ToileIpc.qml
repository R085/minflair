pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Hyprland
import Quickshell.Io

// One request to toile through Hyprland's request socket ("hyprctl toile ..." without hyprctl):
// one Socket per request, written once connected (spike S1), with no "\n" (toile's parser would
// accept one, Hyprland does not need one). Hyprland answers one line ending in "\n", then closes.
//
// Bounded: at most 4 requests in flight (beyond that, cb(null) at once) and a one-shot 2 s timer
// per request. Commands come from toile_proto.js (fixed words and validated numbers); they are
// checked again here, so that nothing else can ever be written to the socket.
Item {
    id: ipc

    readonly property int maxInFlight: 4
    readonly property int timeoutMs: 2000
    property int inFlight: 0

    // cb(text | null): the reply line without its "\n", or null on any failure.
    function request(cmd, cb) {
        let done = (typeof cb === "function") ? cb : function(text) {
        };
        if (typeof cmd !== "string" || cmd.length === 0 || cmd.length > 128 || !/^toile( [a-z0-9.-]+)+$/.test(cmd)) {
            done(null);
            return ;
        }
        let path = Hyprland.requestSocketPath;
        if (!path || ipc.inFlight >= ipc.maxInFlight) {
            done(null);
            return ;
        }
        // Counted first: a request can finish while it is being created.
        ipc.inFlight++;
        let req = requestComponent.createObject(ipc, {
            "command": cmd,
            "callback": done,
            "path": path
        });
        if (!req) {
            ipc.inFlight = Math.max(0, ipc.inFlight - 1);
            done(null);
        }
    }

    Component {
        id: requestComponent

        QtObject {
            id: req

            property string command: ""
            property string path: ""
            property var callback: null
            property bool finished: false
            property bool wasConnected: false
            property string reply: ""
            property bool hasReply: false
            property Timer timer: Timer {
                interval: ipc.timeoutMs
                repeat: false
                onTriggered: req.finish(false)
            }
            property Socket socket: Socket {
                parser: SplitParser {
                    onRead: (data) => {
                        // The first line is the whole reply.
                        if (!req.hasReply) {
                            req.reply = data;
                            req.hasReply = true;
                            req.finish(true);
                        }
                    }
                }
                onConnectionStateChanged: {
                    if (req.finished)
                        return ;

                    if (connected) {
                        req.wasConnected = true;
                        write(req.command);
                        flush();
                    } else if (req.wasConnected) {
                        // Closed without a full line ("unknown request" has no "\n"). The bytes
                        // before the close were already parsed: readyRead comes before it.
                        req.finish(false);
                    }
                }
                onError: function(error) {
                    req.finish(false);
                }
            }

            function finish(ok) {
                if (finished)
                    return ;

                finished = true;
                timer.stop();
                ipc.inFlight = Math.max(0, ipc.inFlight - 1);
                let cb = callback;
                let result = (ok && hasReply) ? reply : null;
                callback = null;
                if (socket.connected)
                    socket.connected = false;

                req.destroy();
                try {
                    cb(result);
                } catch (e) {
                    console.warn("ToileIpc: callback failed: " + e);
                }
            }

            Component.onCompleted: {
                timer.start();
                socket.path = req.path;
                socket.connected = true;
            }
        }

    }

}
