pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "../../Core/Utils/toile_proto.js" as Proto

// The Alt + Tab switcher (retours-4 L1): the sockets that drive it, its window while it is open
// (on the focused monitor, the keyboard exclusively its own), and the plain-Hyprland halves of
// SwitcherCore (the clients' list, the focus).
//
// Sockets, like every Minflair module (`socat - UNIX-CONNECT:/tmp/quickshell_<name>`, a connection
// is the message):
// - /tmp/quickshell_switcher: ALT + Tab (toile's bind, task J3, on the canvas and off it). Opens,
//   or moves to the next window while open (back while SHIFT is held: ALT + SHIFT + Tab through
//   the same socket);
// - /tmp/quickshell_switcher_prev: ALT + SHIFT + Tab, when bound apart: opens on the oldest
//   window, or moves back;
// - /tmp/quickshell_switcher_commit: ALT's release, when a release bind sends it (it also comes as
//   the window's own key event while the switcher has the keyboard). It closes a quick tap whose
//   release came before the switcher had the keyboard.
// Nothing is mapped and nothing runs while it is closed.
Item {
    id: root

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

    function _onSocket(which) {
        if (which === "switcher") {
            if (core.active && root._shiftHeld)
                core.prev();
            else
                core.next();
        } else if (which === "switcher_prev") {
            core.prev();
        } else {
            core.release();
        }
    }

    Component.onCompleted: socketCleanup.running = true

    SwitcherCore {
        id: core

        onWantsClients: (seq) => {
            clientsProc.seq = seq;
            clientsProc.running = false;
            clientsProc.running = true;
        }
        onFocusFallback: (address) => {
            let a = Proto.windowAddress(address);
            if (a === null)
                return ;

            focusProc.command = ["hyprctl", "eval", "hl.dispatch(hl.dsp.focus({ window = \"address:" + a + "\" }))"];
            focusProc.running = false;
            focusProc.running = true;
        }
    }

    // Without toile (or when it does not answer): Hyprland's clients, focus history included.
    Process {
        id: clientsProc

        property int seq: 0

        command: ["hyprctl", "clients", "-j"]
        onExited: (code) => {
            return core.clientsListed(clientsProc.seq, code === 0 ? clientsOut.text : "");
        }

        stdout: StdioCollector {
            id: clientsOut
        }

    }

    Process {
        id: focusProc
    }

    Process {
        id: socketCleanup

        command: ["rm", "-f", "/tmp/quickshell_switcher", "/tmp/quickshell_switcher_prev", "/tmp/quickshell_switcher_commit"]
        onExited: {
            openSocket.active = true;
            prevSocket.active = true;
            commitSocket.active = true;
        }
    }

    SwitcherSocket {
        id: openSocket

        name: "switcher"
        onMessage: root._onSocket(openSocket.name)
    }

    SwitcherSocket {
        id: prevSocket

        name: "switcher_prev"
        onMessage: root._onSocket(prevSocket.name)
    }

    SwitcherSocket {
        id: commitSocket

        name: "switcher_commit"
        onMessage: root._onSocket(commitSocket.name)
    }

    // Mapped only while open: the keyboard is the switcher's only then.
    Loader {
        id: windowLoader

        active: core.active

        sourceComponent: PanelWindow {
            id: panelWindow

            screen: root._screenNamed(Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "")
            color: "transparent"
            focusable: true
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "minflair-switcher"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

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

    // One socket: a connection is the message (as WidgetLoader's).
    component SwitcherSocket: SocketServer {
        id: server

        required property string name

        // A client connected: the message.
        signal message()

        path: "/tmp/quickshell_" + server.name
        active: false
        Component.onDestruction: server.active = false

        handler: Component {
            Socket {
                id: client

                onConnectedChanged: {
                    if (client.connected) {
                        server.message();
                        Qt.callLater(() => {
                            client.connected = false;
                        });
                    }
                }
            }

        }

    }

}
