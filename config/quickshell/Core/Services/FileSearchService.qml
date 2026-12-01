pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../Utils/start_search.js" as Search
import "../Utils/lang.js" as Lang

// The start menu's files (Modules/Dashboard/DashboardContent.qml) and their settings (Settings >
// Search, Modules/Settings/SearchSettings).
//
// Like Windows, not everything is indexed: the XDG user folders by default, or the folders the user
// chose; Minflair's own files, private (0600) and written atomically, never ~/.config/hypr:
//   ~/.cache/quickshell/start_search.json        {"version", "files", "roots"} (roots null: the defaults)
//   ~/.cache/quickshell/start_search_index.json  the list of paths (start_search.py scan)
//
// The index: a list of the paths under the folders, built by one process
// (Modules/Dashboard/scripts/start_search.py: bounded in depth, count and time, hidden files
// skipped, links never followed, at low priority), when the menu searches and the list is older
// than ten minutes or was made for other folders, or when Settings asks. A list on disk rather than
// a walk at each search: the first letters find files at once, from the last list, while a newer one
// is made. Nothing runs at rest, nothing watches: the files are read only while someone uses them
// (acquire / release), and dropped from memory after. A scan still running when the menu closes is
// stopped (the old index stays).
//
// No binding to another singleton (tests/test_singleton_cycles.py).
Item {
    id: svc

    // The OS's language (fr / en), for the menu's and the settings' texts.
    readonly property string lang: Lang.fromLocale(Quickshell.env("LC_ALL"), Quickshell.env("LC_MESSAGES"), Quickshell.env("LANG"))
    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string configPath: svc.home + "/.cache/quickshell/start_search.json"
    readonly property string indexPath: svc.home + "/.cache/quickshell/start_search_index.json"
    readonly property string script: Quickshell.shellDir + "/Modules/Dashboard/scripts/start_search.py"
    // Settings, read once (first use), kept after.
    property bool configLoaded: false
    property bool filesEnabled: true
    // null: the XDG user folders (defaultRoots, asked to the script on first use).
    property var customRoots: null
    property var defaultRoots: []
    property bool defaultsKnown: false
    readonly property bool usingDefaults: svc.customRoots === null
    readonly property var roots: svc.customRoots !== null ? svc.customRoots : svc.defaultRoots
    readonly property bool rootsKnown: svc.configLoaded && (svc.customRoots !== null || svc.defaultsKnown)
    // The files the search goes through (start_search.js prepare): only while someone uses them.
    property var files: Search.prepare(null, [])
    // The index on disk: when it was made (ms), how many entries, whether a bound cut it.
    property real indexCreated: 0
    property int indexCount: 0
    property bool indexTruncated: false
    // "idle" (nobody uses it) | "loading" | "scanning" | "ready" | "off" (file search turned off) | "error".
    property string status: "idle"
    // A folder typed in Settings: "" | "checking" | "missing" | "duplicate" (already listed).
    property string addState: ""
    property int _users: 0
    property bool _wantScan: false
    property bool _forceScan: false
    property bool _scanned: false
    property bool _clearAfterScan: false
    // A scan this service stopped: its exit (143, or 0 if it had just ended) is not a failure. A
    // stopped process still runs until its end is seen (Quickshell's Process): a new use meanwhile
    // waits, and the next step is taken from that exit.
    property bool _scanStopped: false
    property bool _configLoading: false
    // The index as read (start_search.js parseIndex), while someone uses it.
    property var _index: null
    // "unknown" | "loading" | "loaded"
    property string _indexState: "unknown"

    // Someone uses the files (the menu searches: scan true, so an old list is renewed; Settings
    // shows: false). Every acquire has its release.
    function acquire(scan) {
        svc._users++;
        if (scan === true)
            svc._wantScan = true;

        svc._step();
    }

    function release() {
        svc._users = Math.max(0, svc._users - 1);
        if (svc._users > 0)
            return ;

        if (scanProc.running) {
            svc._scanStopped = true;
            scanProc.running = false;
        }

        svc._wantScan = false;
        svc._forceScan = false;
        svc._scanned = false;
        svc._index = null;
        svc._indexState = "unknown";
        indexView.path = "";
        svc.files = Search.prepare(null, []);
        svc.status = "idle";
    }

    // Settings > Search.
    function setFilesEnabled(on) {
        if (svc.filesEnabled === on)
            return ;

        svc.filesEnabled = on;
        svc._save();
        if (on) {
            svc._scanned = false;
            svc._wantScan = true;
            svc._step();
        } else {
            // Turned off: the list of the user's files goes too.
            svc.clearIndex();
        }
    }

    // What the user typed ("~/Projets", "/data/x"): checked by the script (an existing folder), then added.
    function addRoot(text) {
        if (resolveProc.running)
            return ;

        let path = Search.expandRoot(text, svc.home);
        if (path === null) {
            svc.addState = "missing";
            return ;
        }
        if (svc.roots.indexOf(path) !== -1) {
            svc.addState = "duplicate";
            return ;
        }
        svc.addState = "checking";
        resolveProc.command = ["python3", svc.script, "resolve", path];
        resolveProc.running = true;
    }

    // The folder field edited: its last message goes.
    function clearAddState() {
        if (svc.addState !== "checking")
            svc.addState = "";

    }

    function removeRoot(path) {
        svc._setRoots(svc.roots.filter((r) => {
            return r !== path;
        }));
    }

    function resetRoots() {
        svc.customRoots = null;
        svc._rootsChanged();
    }

    // A new list now, even if the last one is recent.
    function rebuild() {
        svc._forceScan = true;
        svc._wantScan = true;
        svc._scanned = false;
        svc._step();
    }

    // The index file removed (made again at the next search while file search is on).
    function clearIndex() {
        svc._wantScan = false;
        svc._forceScan = false;
        svc._index = null;
        svc.files = Search.prepare(null, []);
        svc.indexCreated = 0;
        svc.indexCount = 0;
        svc.indexTruncated = false;
        svc._indexState = svc._users > 0 ? "loaded" : "unknown";
        svc.status = svc._users > 0 ? (svc.filesEnabled ? "ready" : "off") : "idle";
        // A scan running would write its list after: removed once it stopped.
        if (scanProc.running) {
            svc._clearAfterScan = true;
            svc._scanStopped = true;
            scanProc.running = false;
        } else {
            svc._runClear();
        }
    }

    function _runClear() {
        clearProc.command = ["python3", svc.script, "clear", svc.indexPath];
        clearProc.running = true;
    }

    function _setRoots(list) {
        svc.customRoots = Search.cleanRoots(list);
        svc._rootsChanged();
    }

    function _rootsChanged() {
        svc._save();
        // A folder removed: its files leave the results at once; added: a new list.
        if (svc._index !== null)
            svc.files = Search.prepare(svc._index, svc.roots);

        if (svc._users > 0) {
            svc._wantScan = true;
            svc._scanned = false;
            svc._step();
        }
    }

    // Only once the file was read: never the defaults written over the user's settings.
    function _save() {
        if (svc.configLoaded)
            saveTimer.restart();

    }

    // The next thing to do while someone uses the files: read the settings, the default folders,
    // the index; renew it when old.
    function _step() {
        if (svc._users === 0)
            return ;

        if (!svc.configLoaded) {
            if (!svc._configLoading) {
                svc._configLoading = true;
                if (configView.path === "")
                    configView.path = svc.configPath;
                else
                    configView.reload();
            }
            return ;
        }
        if (svc.customRoots === null && !svc.defaultsKnown) {
            if (!defaultsProc.running)
                defaultsProc.running = true;

            return ;
        }
        if (!svc.filesEnabled) {
            svc.status = "off";
            return ;
        }
        if (svc._indexState === "unknown") {
            svc._indexState = "loading";
            svc.status = "loading";
            if (indexView.path === "")
                indexView.path = svc.indexPath;
            else
                indexView.reload();
            return ;
        }
        if (svc._indexState === "loading" || scanProc.running)
            return ;

        let stale = svc._forceScan || Search.isStale(svc._index, svc.roots, Date.now(), Search.MAX_AGE_MS);
        if (svc._wantScan && !svc._scanned && stale && svc.roots.length > 0) {
            svc._scanned = true;
            svc._forceScan = false;
            svc.status = "scanning";
            scanProc.command = ["python3", svc.script, "scan", svc.indexPath].concat(svc.roots);
            scanProc.running = true;
            return ;
        }
        svc.status = "ready";
    }

    function _indexRead(text) {
        let index = Search.parseIndex(text);
        svc._index = index;
        svc._indexState = "loaded";
        svc.indexCreated = index !== null ? index.created : 0;
        svc.indexCount = index !== null ? index.entries.length : 0;
        svc.indexTruncated = index !== null && index.truncated;
        svc.files = Search.prepare(index, svc.roots);
        svc._step();
    }

    FileView {
        id: configView

        path: ""
        preload: true
        printErrors: false
        onLoaded: {
            let c = Search.parseConfig(configView.text());
            svc.filesEnabled = c.files;
            svc.customRoots = c.roots;
            svc._configLoading = false;
            svc.configLoaded = true;
            svc._step();
        }
        onLoadFailed: (error) => {
            // None yet (or unreadable): the defaults, written only when the user changes them.
            svc._configLoading = false;
            svc.configLoaded = true;
            svc._step();
        }
    }

    FileView {
        id: indexView

        path: ""
        preload: true
        printErrors: false
        onLoaded: {
            if (svc._users > 0)
                svc._indexRead(indexView.text());

        }
        onLoadFailed: (error) => {
            if (svc._users > 0)
                svc._indexRead("");

        }
    }

    Process {
        id: defaultsProc

        command: ["python3", svc.script, "defaults"]
        onExited: (exitCode) => {
            let list = [];
            try {
                list = exitCode === 0 ? JSON.parse(defaultsOut.text) : [];
            } catch (e) {
                list = [];
            }
            svc.defaultRoots = Search.cleanRoots(list);
            svc.defaultsKnown = true;
            if (svc._index !== null)
                svc.files = Search.prepare(svc._index, svc.roots);

            svc._step();
        }

        stdout: StdioCollector {
            id: defaultsOut
        }

    }

    Process {
        id: scanProc

        onExited: (exitCode) => {
            let stopped = svc._scanStopped;
            svc._scanStopped = false;
            if (svc._clearAfterScan) {
                svc._clearAfterScan = false;
                svc._runClear();
                return ;
            }
            if (stopped) {
                // Stopped by a release (or a clear): not run, and not a failure; whoever uses the
                // files now may have a scan.
                svc._scanned = false;
                svc._step();
                return ;
            }
            if (svc._users === 0)
                return ;

            if (exitCode !== 0) {
                svc.status = "error";
                return ;
            }
            svc._indexState = "loading";
            indexView.reload();
        }
    }

    Process {
        id: resolveProc

        onExited: (exitCode) => {
            let path = null;
            try {
                path = exitCode === 0 ? Search.cleanRoot(JSON.parse(resolveOut.text)) : null;
            } catch (e) {
                path = null;
            }
            if (path === null) {
                svc.addState = "missing";
                return ;
            }
            // "~/x/" and "/home/u/x" are one folder: said, not added twice.
            if (svc.roots.indexOf(path) !== -1) {
                svc.addState = "duplicate";
                return ;
            }
            svc.addState = "";
            svc._setRoots(svc.roots.concat([path]));

        }

        stdout: StdioCollector {
            id: resolveOut
        }

    }

    Process {
        id: clearProc
    }

    Timer {
        id: saveTimer

        interval: 300
        repeat: false
        onTriggered: {
            if (saveProc.running) {
                saveTimer.restart();
                return ;
            }
            // Atomic and private (the script); the JSON and the path are arguments.
            saveProc.command = ["python3", svc.script, "write-config", svc.configPath, Search.configText(svc.filesEnabled, svc.customRoots)];
            saveProc.running = true;
        }
    }

    Process {
        id: saveProc
    }

}
