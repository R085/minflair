pragma ComponentBehavior: Bound
import QtQuick
import Quickshell.Hyprland
import Quickshell.Io
import "toile_proto.js" as Proto

// One request to toile through Hyprland's request socket ("hyprctl toile ..." without hyprctl):
// one Socket per request, written once connected (spike S1), with no "\n" (toile's parser would
// accept one, Hyprland does not need one). Hyprland answers one line ending in "\n", then closes.
// Each word of a command is lowercase ASCII, digits, '.', '_' or '-' (a setting's key: `set`),
// but for a workspace's name (`name <n> <text>`, retours-7): exactly what toile_proto.js cmdName
// builds (a clean text of 1 to 32 characters, no control, invisible or bidi character, single
// spaces), written as UTF-8.
//
// Bounded: at most 4 requests in flight (beyond that, cb(null, "busy") at once) and a one-shot 2 s
// timer per request. Commands come from toile_proto.js (fixed words and validated numbers); they are
// checked again here, so that nothing else can ever be written to the socket.
Item {
    id: ipc

    readonly property int maxInFlight: 4
    readonly property int timeoutMs: 2000
    property int inFlight: 0

    // cb(text, reason): text is the reply line without its "\n", or null on a failure; reason is
    // then "refused" (bad command, no Hyprland), "busy" (4 in flight), "timeout", "error" (could
    // not connect) or "closed" (Hyprland closed without a line: "unknown request", no toile).
    // Returns false when the request was refused at once (cb has already run).
    function request(cmd, cb) {
        let done = (typeof cb === "function") ? cb : function(text, reason) {
        };
        if (typeof cmd !== "string" || cmd.length === 0 || cmd.length > 128 || !(/^toile( [a-z0-9._-]+)+$/.test(cmd) || Proto.isNameCommand(cmd))) {
            done(null, "refused");
            return false;
        }
        let path = Hyprland.requestSocketPath;
        if (!path) {
            done(null, "refused");
            return false;
        }
        if (ipc.inFlight >= ipc.maxInFlight) {
            done(null, "busy");
            return false;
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
            done(null, "error");
            return false;
        }
        return true;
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
                onTriggered: req.finish("timeout")
            }
            property Socket socket: Socket {
                parser: SplitParser {
                    onRead: (data) => {
                        // The first line is the whole reply.
                        if (!req.hasReply) {
                            req.reply = data;
                            req.hasReply = true;
                            req.finish("");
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
                        req.finish("closed");
                    }
                }
                onError: function(error) {
                    // Once connected, an error is Hyprland closing (PeerClosedError), not a failure
                    // worth a retry.
                    req.finish(req.wasConnected ? "closed" : "error");
                }
            }

            // reason: "" for a reply, else why there is none.
            function finish(reason) {
                if (finished)
                    return ;

                finished = true;
                timer.stop();
                ipc.inFlight = Math.max(0, ipc.inFlight - 1);
                let cb = callback;
                let ok = (reason === "" && hasReply);
                let result = ok ? reply : null;
                let why = ok ? "" : (reason || "error");
                callback = null;
                if (socket.connected)
                    socket.connected = false;

                req.destroy();
                try {
                    cb(result, why);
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
