import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Core.Services
import qs.Core.Utils
import "../Utils/toile_proto.js" as Proto
pragma Singleton

// What toile (the infinite canvas plugin) tells the HUD, and the few numeric commands the HUD
// sends back. Without toile (a plain Hyprland session), `hello` gets "unknown request",
// `available` stays false and nothing else happens.
//
// Nothing at rest: driven by events only. `view` and `scene` exist only while a consumer holds a
// watch (watch(true) when it shows, watch(false) when it hides). The only timers are one-shot: a
// reply's 2 s bound (ToileIpc) and a reconnection after Hyprland dropped our event socket.
Item {
    id: toileService

    // State, from the hello reply and the events (pure reducer in toile_proto.js).
    property bool available: false
    property bool active: false
    property bool maximized: false
    property bool overview: false
    property int currentPlace: 0
    property int placesMask: 0
    property string monitor: ""
    property var view: ({
        "x": 0,
        "y": 0,
        "zoom": 1,
        "w": 0,
        "h": 0
    })
    property var scene: null
    property real sceneSerial: 0
    readonly property int dwellMs: 400
    // Info notices wait for the capsule's OSD to be free.
    readonly property bool osdBusy: OsdService.isOpen
    readonly property bool shellReady: SettingsService.settingsLoaded
    property var _state: Proto.initialState()
    property int _watchers: 0
    property real _lastWatchMs: 0
    property int _helloSeq: 0
    property bool _helloInFlight: false
    property var _heldEvents: []
    property bool _sceneBusy: false
    property bool _sceneDirty: false
    property var _infoQueue: []
    property int _reconnects: 0
    property bool _everConnected: false
    property bool _betaAnnounced: false

    signal notice(string level, string text, int ms)
    signal hudCommand(string what)
    signal viewRest()

    function hello() {
        let seq = ++toileService._helloSeq;
        toileService._helloInFlight = true;
        ipc.request(Proto.cmdHello(), function(text) {
            if (seq !== toileService._helloSeq)
                return ;

            toileService._helloInFlight = false;
            let h = Proto.parseHello(text);
            let s = Proto.applyHello(toileService._state, h);
            // Events read while the reply was on its way may be newer than it: replay them in order.
            // Older ones end on the value the reply already holds.
            let held = toileService._heldEvents;
            toileService._heldEvents = [];
            for (let i = 0; i < held.length; i++) {
                s = Proto.applyEvent(s, held[i]);
            }
            toileService._setState(s);
            if (toileService.available && toileService._watchers > 0) {
                toileService._sendWatch(true);
                toileService.refreshScene();
            }
        });
    }

    // Reference-counted: each consumer calls watch(true) when it shows and watch(false) when it
    // hides. toile's lease lasts 60 s; it is renewed by the events it carries (after 30 s).
    function watch(on) {
        if (on) {
            toileService._watchers++;
            if (toileService._watchers === 1 || Date.now() - toileService._lastWatchMs > 30000) {
                toileService._sendWatch(true);
                toileService.refreshScene();
            }
        } else {
            if (toileService._watchers === 0)
                return ;

            toileService._watchers--;
            if (toileService._watchers === 0)
                toileService._sendWatch(false);

        }
    }

    function refreshScene() {
        if (!toileService.available)
            return ;

        if (toileService._sceneBusy) {
            toileService._sceneDirty = true;
            return ;
        }
        toileService._sceneBusy = true;
        ipc.request(Proto.cmdScene(), function(text) {
            toileService._sceneBusy = false;
            let sc = Proto.parseScene(text);
            if (sc && toileService.available)
                toileService.scene = sc;

            if (toileService._sceneDirty) {
                toileService._sceneDirty = false;
                toileService.refreshScene();
            }
        });
    }

    // Commands. Each returns false when refused before sending (bad number, toile absent); cb, if
    // given, gets whether toile answered "ok".
    function center(cx, cy, glide, cb) {
        return toileService._command(Proto.cmdCenter(cx, cy, glide === true), cb);
    }

    function zoom(f, cx, cy, cb) {
        return toileService._command(Proto.cmdZoom(f, cx, cy), cb);
    }

    function gotoPlace(n, cb) {
        return toileService._command(Proto.cmdGoto(n), cb);
    }

    function movePlace(n, cx, cy, cb) {
        return toileService._command(Proto.cmdPlace(n, cx, cy), cb);
    }

    function _command(cmd, cb) {
        if (cmd === null || !toileService.available) {
            if (typeof cb === "function")
                cb(false);

            return false;
        }
        ipc.request(cmd, function(text) {
            if (typeof cb === "function")
                cb(text === "ok");

        });
        return true;
    }

    function _sendWatch(on) {
        if (!toileService.available)
            return ;

        if (on)
            toileService._lastWatchMs = Date.now();

        ipc.request(Proto.cmdWatch(on), null);
    }

    function _setState(s) {
        let wasAvailable = toileService.available;
        toileService._state = s;
        toileService.available = s.available;
        toileService.active = s.active;
        toileService.maximized = s.maximized;
        toileService.overview = s.overview;
        toileService.currentPlace = s.currentPlace;
        toileService.placesMask = s.placesMask;
        toileService.monitor = s.monitor;
        let v = toileService.view;
        if (!v || v.x !== s.view.x || v.y !== s.view.y || v.zoom !== s.view.zoom || v.w !== s.view.w || v.h !== s.view.h)
            toileService.view = s.view;

        toileService.sceneSerial = s.sceneSerial;
        if (wasAvailable && !s.available) {
            toileService.scene = null;
            toileService._sceneDirty = false;
        }
    }

    function _onLine(line) {
        // Every Hyprland event reaches this socket: drop the others at once.
        if (typeof line !== "string" || !line.startsWith("toile>>"))
            return ;

        let ev = Proto.parseLine(line);
        if (ev === null)
            return ;

        if (ev.kind !== "notice" && ev.kind !== "hud") {
            // Bounded like a notice queue: the oldest drops.
            if (toileService._helloInFlight)
                toileService._heldEvents = Proto.pushNotice(toileService._heldEvents, ev, 32);

            toileService._setState(Proto.applyEvent(toileService._state, ev));
        }
        switch (ev.kind) {
        case "ready":
            if (ev.on)
                toileService.hello();
            else
                toileService._infoQueue = [];
            break;
        case "notice":
            toileService._deliver(ev.level, ev.text, ev.ms);
            break;
        case "hud":
            toileService.hudCommand(ev.what);
            break;
        case "view":
            toileService._renewWatch();
            if (ev.rest) {
                toileService.viewRest();
                if (toileService._watchers > 0)
                    toileService.refreshScene();

            }
            break;
        case "scene":
            toileService._renewWatch();
            if (toileService._watchers > 0)
                toileService.refreshScene();

            break;
        default:
            break;
        }
    }

    function _renewWatch() {
        if (toileService._watchers > 0 && Date.now() - toileService._lastWatchMs > 30000)
            toileService._sendWatch(true);

    }

    // info -> the capsule (one at a time, at most 4 waiting, the oldest drops);
    // warn / error -> a notification card (shell.qml routes the signal).
    function _deliver(level, text, ms) {
        if (level === "info") {
            toileService._infoQueue = Proto.pushNotice(toileService._infoQueue, {
                "text": text,
                "ms": Proto.noticeMs(ms)
            });
            toileService._drainInfo();
        } else {
            toileService.notice(level, text, ms);
        }
    }

    function _drainInfo() {
        if (toileService.osdBusy || toileService._infoQueue.length === 0)
            return ;

        let q = toileService._infoQueue.slice();
        let item = q.shift();
        toileService._infoQueue = q;
        toileService.notice("info", item.text, item.ms);
    }

    function _announceBeta() {
        if (toileService._betaAnnounced)
            return ;

        toileService._betaAnnounced = true;
        if (Proto.isBetaShell(Quickshell.shellDir, String(Quickshell.env("HOME") || "")))
            toileService._deliver("info", "Minflair bêta", 3000);

    }

    function _connectEvents() {
        let path = Hyprland.eventSocketPath;
        if (!path)
            return ;

        eventSocket.path = path;
        eventSocket.connected = true;
    }

    // Hyprland drops an event-socket client that leaves more than 63 events unread (spike S1b).
    // Reconnect with a one-shot timer (0.25 s, doubling, 8 tries), then say hello again.
    function _scheduleReconnect() {
        if (reconnectTimer.running || eventSocket.connected)
            return ;

        if (toileService._reconnects >= 8) {
            console.warn("ToileService: Hyprland event socket lost, giving up");
            return ;
        }
        reconnectTimer.interval = Math.min(16000, 250 * Math.pow(2, toileService._reconnects));
        toileService._reconnects++;
        reconnectTimer.restart();
    }

    onOsdBusyChanged: {
        if (!osdBusy)
            toileService._drainInfo();

    }
    onShellReadyChanged: {
        if (shellReady)
            toileService._announceBeta();

    }
    Component.onCompleted: {
        toileService._connectEvents();
        toileService.hello();
        if (toileService.shellReady)
            Qt.callLater(toileService._announceBeta);

    }

    ToileIpc {
        id: ipc
    }

    // Our own reader of Hyprland's event socket, so that a dropped connection can be reopened
    // (Quickshell's own Hyprland connection does not reconnect).
    Socket {
        id: eventSocket

        onConnectionStateChanged: {
            if (connected) {
                toileService._reconnects = 0;
                if (toileService._everConnected)
                    toileService.hello();

                toileService._everConnected = true;
            } else {
                toileService._scheduleReconnect();
            }
        }
        onError: function(error) {
            toileService._scheduleReconnect();
        }

        parser: SplitParser {
            onRead: (line) => {
                return toileService._onLine(line);
            }
        }

    }

    Timer {
        id: reconnectTimer

        repeat: false
        onTriggered: toileService._connectEvents()
    }

}
