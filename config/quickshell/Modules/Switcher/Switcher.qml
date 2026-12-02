pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Core.Services
import "../../Core/Utils/toile_proto.js" as Proto
import "switcher.js" as Sw
import "../../Core/Utils/runtime_dir.js" as RuntimeDir

// The Alt + Tab switcher (retours-4 L1): the sockets that drive it, its window while it is open
// (on the focused monitor, the keyboard exclusively its own), and the plain-Hyprland halves of
// SwitcherCore (the clients' list, the focus).
//
// Sockets (`quickshell_<name>` in Minflair's runtime folder, Core/Utils/runtime_dir.js:
// MINFLAIR_RUNTIME_DIR, else /tmp; one message per connection):
// - quickshell_switcher: toile (task J3, on the canvas and off it) writes one line, `next`
//   (ALT + Tab) or `prev` (ALT + SHIFT + Tab). Closed, it opens; open, it steps the selection
//   (while ALT is held Hyprland's bind takes every Tab: each one is a new connection). Also
//   `commit` (ALT's release) and `cancel`. A bare connect without a line is `next` (back while
//   SHIFT is held), as for the other modules. toile's plugin writes the lines itself, in the keys'
//   order (an older one: its binds, through socat);
// - quickshell_switcher_prev, quickshell_switcher_commit: the same as `prev` and `commit`, for
//   binds that only connect. The switcher never takes the keyboard: ALT's release, Tab and Escape
//   come from toile (its plugin sees ALT go up; its submap binds take Tab and Escape) as lines on
//   the socket.
// Nothing is mapped and nothing runs while it is closed.
Item {
    id: root

    // Minflair's runtime folder (its sockets).
    readonly property string _runtimeDir: RuntimeDir.dir(Quickshell.env("MINFLAIR_RUNTIME_DIR"))
    // SHIFT held, as the open switcher's surface saw it.
    property bool _shiftHeld: false

    function _iconFor(cls) {
        if (typeof cls !== "string" || cls === "")
            return "";

        let entry = DesktopEntries.heuristicLookup(cls);
        let name = (entry && entry.icon) ? entry.icon : cls.toLowerCase();
        return Quickshell.iconPath(name, true) || "";
    }

    function _screenNamed(name) {
        let screens = Quickshell.screens;
        for (let i = 0; i < screens.length; i++) {
            if (screens[i].name === name)
                return screens[i];

        }
        return screens.length > 0 ? screens[0] : null;
    }

    // which: the socket's name; verb: its line (switcher.js socketVerb).
    function _onSocket(which, line) {
        if (which === "switcher_prev") {
            core.prev();
            return ;
        }
        if (which === "switcher_commit") {
            core.release();
            return ;
        }
        switch (Sw.socketVerb(line)) {
        case "next":
            core.next();
            break;
        case "prev":
            core.prev();
            break;
        case "commit":
            core.release();
            break;
        case "cancel":
            core.cancel();
            break;
        case "":
            if (core.active && root._shiftHeld)
                core.prev();
            else
                core.next();
            break;
        default:
            break;
        }
    }

    Component.onCompleted: socketCleanup.running = true

    SwitcherCore {
        id: core

        onWantsClients: (seq) => {
            return clientsProc.ask(seq);
        }
        onFocusFallback: (address) => {
            return focusProc.focus(address);
        }
    }

    // Without toile (or when it does not answer): Hyprland's clients, focus history included.
    Process {
        id: clientsProc

        // The opening this run answers, and one asked while it ran (-1: none). A running Process
        // is not restarted by running = false / true: a newer ask waits for this run's end, and
        // this run's reply, an older opening's, is dropped then.
        property int seq: 0
        property int queued: -1

        function ask(seq) {
            if (clientsProc.running) {
                clientsProc.queued = seq;
                return ;
            }
            clientsProc.seq = seq;
            clientsProc.running = true;
        }

        command: ["hyprctl", "clients", "-j"]
        onExited: (code) => {
            if (clientsProc.queued >= 0) {
                clientsProc.seq = clientsProc.queued;
                clientsProc.queued = -1;
                clientsProc.running = true;
                return ;
            }
            core.clientsListed(clientsProc.seq, code === 0 ? clientsOut.text : "");
        }

        stdout: StdioCollector {
            id: clientsOut
        }

    }

    // Hyprland's focus for a window toile does not show. One at a time: a newer one waits for the
    // running one's end (the last asked wins).
    Process {
        id: focusProc

        property string queued: ""

        function focus(address) {
            let a = Proto.windowAddress(address);
            if (a === null)
                return ;

            if (focusProc.running) {
                focusProc.queued = a;
                return ;
            }
            focusProc.command = ["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({ window = \"address:" + a + "\" }))"];
            focusProc.running = true;
        }

        onExited: {
            let next = focusProc.queued;
            focusProc.queued = "";
            if (next !== "")
                focusProc.focus(next);

        }
    }

    Process {
        id: socketCleanup

        command: ["rm", "-f", root._runtimeDir + "/quickshell_switcher", root._runtimeDir + "/quickshell_switcher_prev", root._runtimeDir + "/quickshell_switcher_commit"]
        onExited: {
            openSocket.active = true;
            prevSocket.active = true;
            commitSocket.active = true;
        }
    }

    SwitcherSocket {
        id: openSocket

        name: "switcher"
        onMessage: (line) => {
            return root._onSocket(openSocket.name, line);
        }
    }

    SwitcherSocket {
        id: prevSocket

        name: "switcher_prev"
        onMessage: (line) => {
            return root._onSocket(prevSocket.name, line);
        }
    }

    SwitcherSocket {
        id: commitSocket

        name: "switcher_commit"
        onMessage: (line) => {
            return root._onSocket(commitSocket.name, line);
        }
    }

    // Mapped only while open: the keyboard is the switcher's only then.
    Loader {
        id: windowLoader

        active: core.active

        sourceComponent: PanelWindow {
            id: panelWindow

            screen: root._screenNamed(Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "")
            color: "transparent"
            // No keyboard: toile's ALT + Tab submap sends next / prev / commit / cancel on the socket.
            // Holding the keyboard (Exclusive) made Hyprland refuse toile's focus of the chosen
            // window, then give it back to the previous one when the switcher closed.
            focusable: false
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "minflair-switcher"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            SwitcherPanel {
                id: panel

                anchors.fill: parent
                windows: core.windows
                index: core.index
                shown: core.shown
                loading: core.loading
                placeNames: ToileService.placeNames
                lang: ToileService.lang
                iconFor: root._iconFor
                onShiftHeldChanged: root._shiftHeld = panel.shiftHeld
                Component.onDestruction: root._shiftHeld = false
                onMove: (dir) => {
                    return core.move(dir);
                }
                onReleased: core.release()
                onCommit: core.commit()
                onCancel: core.cancel()
                onChoose: (i) => {
                    return core.choose(i);
                }
            }

        }

    }

    // One socket. A client writes one line (toile's plugin; an older toile's binds:
    // `printf 'next\n' | socat - ...`) and closes: the line is the message; a client that closes
    // without a line sends "" (a bare connect, as WidgetLoader's). One message per connection, then
    // it is closed.
    component SwitcherSocket: SocketServer {
        id: server

        required property string name

        signal message(string line)

        path: root._runtimeDir + "/quickshell_" + server.name
        active: false
        Component.onDestruction: server.active = false

        handler: Component {
            Socket {
                id: client

                property bool done: false

                function finish(line) {
                    if (client.done)
                        return ;

                    client.done = true;
                    server.message(line);
                    Qt.callLater(() => {
                        if (client && client.connected)
                            client.connected = false;

                    });
                }

                onConnectedChanged: {
                    if (!client.connected)
                        client.finish("");

                }

                parser: SplitParser {
                    onRead: (data) => {
                        return client.finish(data);
                    }
                }

            }

        }

    }

}
