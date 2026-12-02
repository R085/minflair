import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.Core.Services
import qs.Core.Utils
import "../Utils/lang.js" as Lang
import "../Utils/toile_prefs.js" as Prefs
import "../Utils/toile_proto.js" as Proto
pragma Singleton

// What toile (the infinite canvas plugin) tells the HUD, and the few numeric commands the HUD
// sends back. Without toile (a plain Hyprland session), `hello` gets "unknown request",
// `available` stays false and nothing else happens.
//
// Nothing at rest: driven by events only. `view` and `scene` exist only while a consumer holds a
// watch (watch(true) when it shows, watch(false) when it hides). Every timer is one-shot:
// - a reply's 2 s bound (ToileIpc);
// - the lease renewal, armed only while a consumer watches (45 s, 5 s after a failed renewal);
// - a hello retry after a transient failure, and a reconnection after Hyprland dropped our
//   event socket (bounded backoff: 0.25 s doubling, 8 tries).
// The ordering logic (held events, info queue, scene single-flight, lease, backoff) is pure, in
// toile_proto.js, tested by node.
Item {
    id: toileService

    // State, from the hello reply and the events (pure reducer in toile_proto.js).
    property bool available: false
    property bool active: false
    property bool maximized: false
    property bool overview: false
    // A canvas window is in Hyprland's real fullscreen (`toile>>fullscreen`, hello's "fullscreen"),
    // and the time its transition takes (0: instant; set before `fullscreen` changes, so that a
    // consumer reading it on that change gets this transition's time). Cleared on `ready,0` and
    // when the event socket is lost: the HUD never stays hidden on a stale claim.
    property bool fullscreen: false
    property int fullscreenMs: 0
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
    // retours-7: the workspaces' names (feature `names`), by place (index n - 1, "" unnamed): from
    // the last scene read (a consumer that shows them while nothing watches asks with
    // refreshNames), and at once from a rename toile accepted.
    property var placeNames: Proto.placeNames(null)
    // The OS's language (lang.js): « Espace 3 » or "Workspace 3".
    readonly property string lang: Lang.fromLocale(Quickshell.env("LC_ALL"), Quickshell.env("LC_MESSAGES"), Quickshell.env("LANG"))
    property string _sceneText: ""
    property real sceneSerial: 0
    // retours-5 patch: which toile answers (hello's "build", "" unknown) and the protocol's optional
    // features it implements (hello's "features"; [] for an older toile: the base verbs only). A
    // session keeps the toile it loaded while toile's files and this HUD move on: an action that
    // needs a feature the toile loaded lacks is not sent, falls back where it can (has, need), and
    // the capsule says once per session that the beta session must restart.
    property string build: ""
    property var features: []
    // toile draws a layer of this HUD resized while it shows from its last buffer, at that buffer's
    // size and at its anchors, until the new one comes (hello's "hud_resize", split decision 10):
    // the HUD's layers may then follow what they hold while it shows (HudLayer). Without it (no
    // toile, an older one, Hyprland alone) the compositor stretches that buffer for a frame: a
    // layer draws only at the size it asked for.
    readonly property bool hudResize: toileService.has("hud_resize")
    property bool _outdatedAnnounced: false
    // toile's own settings (`settings`, toile_prefs.js), for the Settings page's Toile section:
    // asked when a consumer starts watching them (watchSettings), again on `toile>>settings` while
    // one does. Never polled.
    property var settings: []
    // "absent" (no toile), "idle" (not asked yet), "loading", "ready", "unsupported" (toile answered
    // something else: a toile without the verb), "outdated" (the toile loaded does not name the
    // feature in its hello: never asked), "error" (no answer; asking again may work).
    readonly property string settingsStatus: toileService.available ? toileService._settingsStatus : "absent"
    // toile's binds and gestures (`binds`), asked by the keybinds cheat sheet each time it opens.
    property var binds: []
    readonly property string bindsStatus: toileService.available ? toileService._bindsStatus : "absent"
    property string _settingsStatus: "idle"
    property string _bindsStatus: "idle"
    property int _settingsWatchers: 0
    property var _settingsFlight: Proto.sceneIdle()
    property bool _bindsPending: false
    readonly property int dwellMs: 400
    // Info notices wait for the capsule's OSD to be free.
    readonly property bool osdBusy: OsdService.isOpen
    readonly property bool shellReady: SettingsService.settingsLoaded
    property var _state: Proto.initialState()
    property int _watchers: 0
    property int _pressers: 0               // consumers of `press` events (a held minimap)
    property bool _pressPending: false
    property int _hellosOk: 0               // successful hellos: a lease asked before the last one is stale
    property real _lastWatchMs: 0
    property bool _watchPending: false
    property int _helloSeq: 0
    property bool _helloInFlight: false
    property int _helloTries: 0
    property var _heldEvents: []
    property var _sceneFlight: Proto.sceneIdle()
    property var _infoQueue: []
    property int _reconnects: 0
    property real _connectedAt: 0
    property bool _resetting: false
    property bool _betaAnnounced: false

    signal notice(string level, string text, int ms)
    signal hudCommand(string what)
    signal viewRest()
    // A `view` event of a camera in motion (not a hello replay, not the rest).
    signal viewMoved()
    // A pointer press toile saw go to no layer surface (a window, the empty canvas, the frame's
    // band), while someone asked for presses.
    signal press()

    // Does the toile that said hello implement `feature` (toile_proto.js hasFeature)? No question
    // sent, nothing said.
    function has(feature) {
        return toileService.available && Proto.hasFeature(toileService.features, feature);
    }

    // As has, for an action the user asked for: without the feature (toile there, but older), the
    // capsule says once per session that toile is not up to date. Without toile, nothing is said
    // (the HUD's own "absent" texts say it).
    function need(feature) {
        if (toileService.has(feature))
            return true;

        if (toileService.available)
            toileService._announceOutdated();

        return false;
    }

    function _announceOutdated() {
        if (toileService._outdatedAnnounced)
            return ;

        toileService._outdatedAnnounced = true;
        console.warn("ToileService: the toile loaded (" + (toileService.build || "build unknown") + ") lacks a feature this HUD needs");
        toileService._deliver("info", Proto.OUTDATED_TEXT, Proto.OUTDATED_MS);
    }

    function hello() {
        helloRetryTimer.stop();
        let seq = ++toileService._helloSeq;
        toileService._helloInFlight = true;
        ipc.request(Proto.cmdHello(), function(text, reason) {
            if (seq !== toileService._helloSeq)
                return ;

            toileService._helloInFlight = false;
            let held = toileService._heldEvents;
            toileService._heldEvents = [];
            let h = Proto.parseHello(text);
            if (h === null && Proto.isTransient(reason)) {
                // Busy, timed out or not connected: keep what we know and ask again later.
                toileService._retryHello();
                return ;
            }
            toileService._helloTries = 0;
            toileService._setState(Proto.replayHello(toileService._state, h, held));
            if (toileService.available)
                toileService._hellosOk++;
            if (toileService.available && toileService._watchers > 0) {
                toileService._sendWatch(true);
                toileService.refreshScene();
            } else if (toileService.has("names")) {
                // The workspaces' names, once per hello: the bar's, the switcher's and the start
                // menu's know them before anything watches toile.
                toileService.refreshScene();
            }
            // A toile (re)loaded: its settings may have changed while nobody listened.
            if (toileService.available && toileService._settingsWatchers > 0)
                toileService.refreshSettings();
            // toile drops a presses lease taken before its hello at the first press: (re)lease
            // after each successful hello only.
            if (toileService.available && toileService._pressers > 0)
                toileService._sendPresses(true);
        });
    }

    // Reference-counted: each consumer calls watch(true) when it shows and watch(false) when it
    // hides. While anyone watches, the service renews toile's 60 s lease itself.
    function watch(on) {
        if (on) {
            toileService._watchers++;
            if (toileService._watchers === 1) {
                toileService._sendWatch(true);
                toileService.refreshScene();
            } else {
                toileService._renewWatch();
            }
        } else {
            if (toileService._watchers === 0)
                return ;

            toileService._watchers--;
            if (toileService._watchers === 0) {
                renewTimer.stop();
                toileService._sendWatch(false);
            }
        }
    }

    // Reference-counted like watch: presses(true) while a consumer needs `press` events (a held
    // minimap), presses(false) when it no longer does. While anyone asks, the service renews
    // toile's 60 s lease itself (one one-shot timer); nobody asking, no timer and `presses 0`.
    function presses(on) {
        if (on) {
            toileService._pressers++;
            if (toileService._pressers === 1)
                toileService._sendPresses(true);
        } else {
            if (toileService._pressers === 0)
                return ;

            toileService._pressers--;
            if (toileService._pressers === 0) {
                pressRenewTimer.stop();
                toileService._sendPresses(false);
            }
        }
    }

    // Only once toile answered hello (`available` comes from its reply alone).
    function _sendPresses(on) {
        // An older toile without `presses`: nothing asked (the minimap's other ways out remain).
        if (!toileService.has("presses"))
            return ;

        if (!on) {
            ipc.request(Proto.cmdPresses(false), null);
            return ;
        }
        if (toileService._pressPending)
            return ;

        toileService._pressPending = true;
        pressRenewTimer.stop();
        const hellos = toileService._hellosOk;
        ipc.request(Proto.cmdPresses(true), function(text) {
            toileService._pressPending = false;
            // A hello came back while this was out (toile reloaded): lease again, after it.
            if (hellos !== toileService._hellosOk && toileService.available && toileService._pressers > 0) {
                toileService._sendPresses(true);
                return ;
            }
            let delay = toileService.available ? Proto.watchRenewDelay(toileService._pressers, text === "ok") : null;
            if (delay === null) {
                pressRenewTimer.stop();
                // Released while the request was out: make sure toile stops too.
                if (toileService.available && toileService._pressers === 0 && text === "ok")
                    ipc.request(Proto.cmdPresses(false), null);
                return ;
            }
            pressRenewTimer.interval = delay;
            pressRenewTimer.restart();
        });
    }

    function refreshScene() {
        if (!toileService.available)
            return ;

        let ask = Proto.sceneAsk(toileService._sceneFlight);
        toileService._sceneFlight = ask.flight;
        if (!ask.send)
            return ;

        ipc.request(Proto.cmdScene(), function(text) {
            let done = Proto.sceneDone(toileService._sceneFlight);
            toileService._sceneFlight = done.flight;
            // The same answer as the scene shown: nothing to redraw (perf audit 8).
            let sc = text === toileService._sceneText ? null : Proto.parseScene(text);
            if (sc && toileService.available) {
                toileService._sceneText = text;
                toileService.scene = sc;
                toileService._setNames(Proto.placeNames(sc));
            }

            if (done.again)
                toileService.refreshScene();

        });
    }

    function _setNames(names) {
        if (!Proto.sameNames(toileService.placeNames, names))
            toileService.placeNames = names;

    }

    // Workspace n's name, "" unnamed (or unknown yet).
    function placeName(n) {
        return (n >= 1 && n <= toileService.placeNames.length) ? toileService.placeNames[n - 1] : "";
    }

    // What workspace n is called on screen: "3 · Mails", else « Espace 3 » / "Workspace 3".
    function placeLabel(n) {
        return Proto.placeLabel(n, toileService.placeName(n), toileService.lang);
    }

    // A consumer that shows the names while nothing watches toile (the start menu, as it opens):
    // one scene, asked once (single-flight). Nothing without the feature.
    function refreshNames() {
        if (toileService.has("names"))
            toileService.refreshScene();

    }

    // Name workspace n (toile's `name <n> <text>`, feature `names`; an empty text clears it):
    // false at once when refused before sending (a bad number, a text over 32 characters, toile
    // absent or older: the capsule then says once that it is not up to date). On ok the name shows
    // at once; the scene toile posts confirms it (asked here when nothing watches). A refusal from
    // toile (an empty place, a bad name) or no answer: the capsule says so, briefly.
    function renamePlace(n, text, cb) {
        const cmd = Proto.cmdName(n, text);
        const answer = function(ok) {
            if (typeof cb === "function")
                cb(ok);

        };
        if (cmd === null || !toileService.available || !toileService.need("names")) {
            answer(false);
            return false;
        }
        return ipc.request(cmd, function(reply) {
            const ok = reply === "ok";
            if (ok) {
                let names = toileService.placeNames.slice();
                names[n - 1] = Proto.nameText(text);
                toileService._setNames(names);
                if (toileService._watchers === 0)
                    toileService.refreshScene();

            } else if (toileService.available) {
                toileService._deliver("info", Proto.nameRefusal(reply, toileService.lang), Proto.NAME_REFUSAL_MS);
            }
            answer(ok);
        });
    }

    // Reference-counted like watch: watchSettings(true) while the Toile settings show; the first
    // watcher asks for them, and `toile>>settings` asks again while anyone watches.
    function watchSettings(on) {
        if (on) {
            toileService._settingsWatchers++;
            if (toileService._settingsWatchers === 1)
                toileService.refreshSettings();

        } else if (toileService._settingsWatchers > 0) {
            toileService._settingsWatchers--;
        }
    }

    // Single-flight like the scene: at most one `settings` in flight and one more afterwards.
    function refreshSettings() {
        if (!toileService.available)
            return ;

        if (!toileService.need("settings")) {
            toileService.settings = [];
            toileService._settingsStatus = "outdated";
            return ;
        }

        let ask = Proto.sceneAsk(toileService._settingsFlight);
        toileService._settingsFlight = ask.flight;
        if (!ask.send)
            return ;

        if (toileService._settingsStatus !== "ready")
            toileService._settingsStatus = "loading";

        ipc.request(Prefs.cmdSettings(), function(text, reason) {
            let done = Proto.sceneDone(toileService._settingsFlight);
            toileService._settingsFlight = done.flight;
            if (!toileService.available)
                return ;

            let list = Prefs.parseSettings(text);
            if (list !== null) {
                toileService.settings = list;
                toileService._settingsStatus = "ready";
            } else if (text !== null || reason === "closed") {
                toileService.settings = [];
                toileService._settingsStatus = "unsupported";
            } else if (toileService._settingsStatus !== "ready") {
                toileService._settingsStatus = "error";
            }
            if (done.again)
                toileService.refreshSettings();

        });
    }

    // Set one of toile's settings (`set <key> <value>`; toile persists it in its own file). The
    // value is checked against the setting toile described (toile_prefs.js): false at once when
    // refused. On ok the shown value changes at once (toile's `settings` event confirms it); a
    // refusal shows toile's values again.
    function setSetting(key, value, cb) {
        let s = Prefs.findSetting(toileService.settings, key);
        let cmd = s ? Prefs.cmdSet(s, value) : null;
        let shown = (s && s.type === "num") ? Prefs.snap(s, value) : value;
        return toileService._command(cmd, function(ok) {
            if (ok)
                toileService.settings = Prefs.withValue(toileService.settings, key, shown);
            else if (cmd !== null)
                toileService.refreshSettings();
            if (typeof cb === "function")
                cb(ok);

        });
    }

    // Ask toile for its binds once (the cheat sheet, when it opens). False when toile is absent.
    function fetchBinds() {
        if (!toileService.available)
            return false;

        if (!toileService.need("binds")) {
            toileService.binds = [];
            toileService._bindsStatus = "outdated";
            return false;
        }

        if (toileService._bindsPending)
            return true;

        toileService._bindsPending = true;
        if (toileService._bindsStatus !== "ready")
            toileService._bindsStatus = "loading";

        return ipc.request(Prefs.cmdBinds(), function(text, reason) {
            toileService._bindsPending = false;
            if (!toileService.available)
                return ;

            let list = Prefs.parseBinds(text);
            if (list !== null) {
                toileService.binds = list;
                toileService._bindsStatus = "ready";
            } else if (text !== null || reason === "closed") {
                toileService.binds = [];
                toileService._bindsStatus = "unsupported";
            } else if (toileService._bindsStatus !== "ready") {
                toileService._bindsStatus = "error";
            }
        });
    }

    // Commands. Each returns false when refused before sending (bad number, toile absent, 4
    // requests in flight); cb, if given, gets whether toile answered "ok".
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

    // Save place n at the canvas point (cx, cy) (toile's `save` verb, created or replaced); the
    // mask comes back as a `place` event.
    function savePlace(n, cx, cy, cb) {
        return toileService._command(Proto.cmdSave(n, cx, cy), cb);
    }

    // Forget saved place n (toile's `forget` verb); the mask comes back as a `place` event.
    function forgetPlace(n, cb) {
        return toileService._command(Proto.cmdForget(n), cb);
    }

    // The session's windows, most recently used first (toile's `windows` verb, for the Alt + Tab
    // switcher): cb(list) with [{address, cls, title, canvas, place}], or cb(null) when toile is
    // absent, older (no `windows`) or did not answer. Asked when needed only.
    function windows(cb) {
        let answer = (typeof cb === "function") ? cb : function(list) {
        };
        if (!toileService.need("windows")) {
            answer(null);
            return false;
        }
        return ipc.request(Proto.cmdWindows(), function(text) {
            answer(text === null ? null : Proto.parseWindows(text));
        });
    }

    // Focus a window and, on the canvas, glide the camera to it (toile's `show` verb); cb(ok).
    function show(address, cb) {
        return toileService._command(Proto.cmdShow(address), cb);
    }

    // A command whose verb is an optional feature the toile loaded lacks is not sent: false, and
    // the capsule's line once (need).
    function _command(cmd, cb) {
        let answer = function(ok) {
            if (typeof cb === "function")
                cb(ok);

        };
        if (cmd === null || !toileService.available) {
            answer(false);
            return false;
        }
        let feature = Proto.commandFeature(cmd);
        if (feature !== "" && !toileService.need(feature)) {
            answer(false);
            return false;
        }
        return ipc.request(cmd, function(text) {
            answer(text === "ok");
        });
    }

    // watch 1 is stamped only once toile answered ok; a failed one retries on the next one-shot.
    function _sendWatch(on) {
        if (!toileService.available)
            return ;

        if (!on) {
            toileService._lastWatchMs = 0;
            ipc.request(Proto.cmdWatch(false), null);
            return ;
        }
        if (toileService._watchPending)
            return ;

        toileService._watchPending = true;
        renewTimer.stop();
        ipc.request(Proto.cmdWatch(true), function(text) {
            toileService._watchPending = false;
            let ok = (text === "ok");
            if (ok)
                toileService._lastWatchMs = Date.now();

            toileService._armRenew(ok);
        });
    }

    function _armRenew(ok) {
        let delay = toileService.available ? Proto.watchRenewDelay(toileService._watchers, ok) : null;
        if (delay === null) {
            renewTimer.stop();
            return ;
        }
        renewTimer.interval = delay;
        renewTimer.restart();
    }

    // An event renews a watch whose last ok is over 30 s old (and then re-arms the timer).
    function _renewWatch() {
        if (Proto.watchNeedsRenew(toileService._watchers, Date.now(), toileService._lastWatchMs, toileService._watchPending))
            toileService._sendWatch(true);

    }

    function _retryHello() {
        let delay = Proto.backoffMs(toileService._helloTries);
        if (delay === null) {
            console.warn("ToileService: toile does not answer hello, giving up");
            return ;
        }
        toileService._helloTries++;
        helloRetryTimer.interval = delay;
        helloRetryTimer.restart();
    }

    function _setState(s) {
        let wasAvailable = toileService.available;
        let mask = toileService.placesMask;
        toileService._state = s;
        // In toile_proto.js's order (serviceUpdates): build and features before available and
        // overview, whose change handlers may call need().
        let updates = Proto.serviceUpdates(toileService, s);
        for (let i = 0; i < updates.length; i++)
            toileService[updates[i].name] = updates[i].value;

        // A workspace forgotten (toile drops its name too) is unnamed at once, scene or not.
        if (toileService.placesMask !== mask)
            toileService._setNames(Proto.namesInMask(toileService.placeNames, toileService.placesMask));

        if (wasAvailable && !s.available) {
            toileService.scene = null;
            toileService._setNames(Proto.placeNames(null));
            toileService._sceneText = "";
            toileService._sceneFlight = Proto.sceneIdle();
            toileService._lastWatchMs = 0;
            renewTimer.stop();
            pressRenewTimer.stop();
            // toile's settings and binds belong to the toile that went away.
            toileService.settings = [];
            toileService._settingsStatus = "idle";
            toileService._settingsFlight = Proto.sceneIdle();
            toileService.binds = [];
            toileService._bindsStatus = "idle";
        }
    }

    function _onLine(line) {
        // Every Hyprland event reaches this socket: drop the others at once.
        if (typeof line !== "string" || !line.startsWith("toile>>"))
            return ;

        let ev = Proto.parseLine(line);
        if (ev === null)
            return ;

        if (ev.kind !== "notice" && ev.kind !== "hud" && ev.kind !== "press" && ev.kind !== "settings") {
            if (toileService._helloInFlight)
                toileService._heldEvents = Proto.holdEvent(toileService._heldEvents, ev);

            toileService._setState(Proto.applyEvent(toileService._state, ev));
        }
        switch (ev.kind) {
        case "ready":
            if (ev.on) {
                toileService._helloTries = 0;
                toileService.hello();
            } else {
                toileService._infoQueue = [];
            }
            break;
        case "notice":
            toileService._deliver(ev.level, ev.text, ev.ms);
            break;
        case "hud":
            toileService.hudCommand(ev.what);
            break;
        case "press":
            if (toileService._pressers > 0)
                toileService.press();
            break;
        case "view":
            toileService._renewWatch();
            if (!ev.rest)
                toileService.viewMoved();
            if (ev.rest) {
                toileService.viewRest();
                if (toileService._watchers > 0)
                    toileService.refreshScene();

            }
            break;
        case "settings":
            if (toileService._settingsWatchers > 0)
                toileService.refreshSettings();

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

    // info -> the capsule (one at a time, at most 4 waiting, the oldest drops);
    // warn / error -> a notification card (shell.qml routes the signal).
    function _deliver(level, text, ms) {
        if (level === "info") {
            toileService._infoQueue = Proto.queueInfo(toileService._infoQueue, text, ms);
            toileService._drainInfo();
        } else {
            toileService.notice(level, text, ms);
        }
    }

    function _drainInfo() {
        let next = Proto.drainInfo(toileService._infoQueue, toileService.osdBusy);
        toileService._infoQueue = next.queue;
        if (next.item !== null)
            toileService.notice("info", next.item.text, next.item.ms);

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
        if (!path || eventSocket.connected)
            return ;

        eventSocket.path = path;
        // Cleared first, so that a stale "wanted" flag after a failed connect cannot make the
        // next `connected = true` a no-op. The state change this may cause is ours: ignored.
        toileService._resetting = true;
        eventSocket.connected = false;
        toileService._resetting = false;
        eventSocket.connected = true;
    }

    // Hyprland drops an event-socket client that leaves more than 63 events unread (spike S1b).
    function _scheduleReconnect() {
        if (reconnectTimer.running || eventSocket.connected)
            return ;

        let delay = Proto.backoffMs(toileService._reconnects);
        if (delay === null) {
            console.warn("ToileService: Hyprland event socket lost, giving up");
            return ;
        }
        toileService._reconnects++;
        reconnectTimer.interval = delay;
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
            if (toileService._resetting)
                return ;

            if (connected) {
                // Every connect, the first included: a ready,1 sent before we listened is not lost.
                toileService._connectedAt = Date.now();
                toileService.hello();
            } else {
                // Events may be lost until the next hello: no fullscreen claim survives that.
                toileService._setState(Proto.clearFullscreen(toileService._state));
                // Accept-then-close keeps counting towards the 8 tries; 5 s up starts afresh.
                let up = toileService._connectedAt > 0 ? Date.now() - toileService._connectedAt : 0;
                toileService._reconnects = Proto.reconnectTries(toileService._reconnects, up);
                toileService._connectedAt = 0;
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

    Timer {
        id: helloRetryTimer

        repeat: false
        onTriggered: toileService.hello()
    }

    Timer {
        id: renewTimer

        repeat: false
        onTriggered: toileService._sendWatch(true)
    }

    // The presses lease's renewal: armed only while someone asks for presses.
    Timer {
        id: pressRenewTimer

        repeat: false
        onTriggered: toileService._sendPresses(true)
    }

}
