import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Widgets
import qs.Core
import qs.Core.Components
import qs.Core.Services
import "../../Core/Utils/lang.js" as Lang
import "../../Core/Utils/start_menu.js" as StartMenu
import "../../Core/Utils/start_search.js" as Search
import "../../Core/Utils/toile_proto.js" as Proto
import "../../Core/Utils/runtime_dir.js" as RuntimeDir

// The start menu: the star of the bar (and CTRL + ALT + D) opens it, more than the launcher of
// SUPER + A. From the top: who and when; a search field; the pinned applications (suggestions while
// none is); the recent ones; toile's workspaces (« espaces de travail », its saved places: go there,
// rename one); quick actions; GitHub, folded.
//
// Search, in the menu itself: what is typed shows the applications first, then the files of the
// folders chosen in Settings > Search (FileSearchService: the XDG user folders by default), then the
// actions, and last the launcher (its commands, calculator, web search) with the text. Enter opens
// the best result (accented); a file opens with xdg-open, Ctrl + Enter (or the folder button, or a
// right click) opens the folder holding it. The files are read only once something is typed, and
// dropped when the menu closes.
//
// Keyboard: the search field has the focus when it opens: type at once. Down or Tab enter the
// sections (or the results); the arrows move in a grid and from one section to the next (up from
// the first row is the search field again), Tab / Shift + Tab jump a section, Home / End; Enter
// (or Space, but while searching) acts; Ctrl + P pins or unpins the application under the cursor;
// a letter typed anywhere goes to the search field; Escape clears the text, or closes when there is
// none; Enter on an empty field opens the launcher. A right click pins or unpins too.
// A workspace is renamed in its tile (retours-7): its pencil (on hover), a right click, or F2 on
// the cursor open a short field there; Enter saves (an empty name clears it), Escape cancels.
// The keyboard's way is start_menu.js. Texts in the OS's language (lang.js).
FocusScope {
    id: root

    // The host (SidebarWindow on the convex bar), and its Flickable when it scrolls the menu.
    property var widget
    property var flickable: null
    // Kept for the hosts that set it: the menu is one column whatever the host.
    property bool isVertical: true
    readonly property int menuWidth: 440
    // The OS's language (lang.js), as FileSearchService reads it.
    readonly property string lang: FileSearchService.lang
    readonly property string query: searchBar.text
    readonly property bool searching: searchModel.active
    // Open now (whatever the host): the files are let go when it closes.
    readonly property bool menuOpen: AppState.isWidgetOpen("dashboard")
    property bool _filesHeld: false
    // The keyboard's order of the sections.
    readonly property int secApps: 0
    readonly property int secRecent: 1
    readonly property int secPlaces: 2
    readonly property int secActions: 3
    readonly property int secGithub: 4
    readonly property var allApps: AppState.launcherApps || []
    readonly property var pinned: StartMenu.present(SettingsService.startPinned, root.allApps)
    readonly property bool suggesting: root.pinned.length === 0
    readonly property var appTiles: root.suggesting ? StartMenu.suggestions(root.allApps, 4) : root.pinned
    readonly property var recent: StartMenu.present(SettingsService.startRecent, root.allApps).filter((a) => {
        return !StartMenu.isPinned(root.pinned, a);
    }).slice(0, 4)
    readonly property bool toileHere: ToileService.available
    // Read only while the menu shows: hidden, a place change rebuilds nothing. Each {n, current,
    // name} ("" unnamed).
    readonly property var places: (root.visible && root.toileHere) ? Proto.placesPills(ToileService.placesMask, ToileService.currentPlace).filter((p) => {
        return p.saved;
    }).map((p) => {
        return {
            "n": p.n,
            "current": p.current,
            "name": ToileService.placeName(p.n)
        };
    }) : []
    // Three to a row: room for a name after its number, and for the tile's pencil.
    readonly property int placeCols: 3
    // The workspace whose name is being edited in its tile, 0 = none.
    property int renaming: 0
    // The quick actions: the search's own (start_search.js actionList), in the OS's language.
    readonly property var actions: Search.actionList(root.lang, []).filter((a) => {
        return ["settings", "keybinds", "capture", "lock", "power"].indexOf(a.id) !== -1;
    })
    // While searching, the results' three sections (StartSearchModel); else the menu's.
    readonly property var sections: root.searching ? searchModel.sections : root.browseSections
    readonly property var browseSections: [{
        "count": root.appTiles.length,
        "cols": 4
    }, {
        "count": root.recent.length,
        "cols": 1
    }, {
        "count": root.places.length,
        "cols": root.placeCols
    }, {
        "count": root.actions.length,
        "cols": 5
    }, {
        "count": 1,
        "cols": 1
    }]
    // GitHub's section, folded at first; open or folded as left while the shell runs.
    property bool githubOpen: false
    // {s, i}: the keyboard's item; s = -1 is the search field.
    property var cursor: ({
        "s": -1,
        "i": 0
    })
    readonly property string userName: {
        let full = GithubService.fullName ? String(GithubService.fullName).trim() : "";
        if (full !== "")
            return full.split(/\s+/)[0];

        return StartMenu.capitalize(String(Quickshell.env("USER") || ""));
    }
    // The shell's clock, read only while the menu shows (hidden, its header follows nothing).
    readonly property date now: root.visible ? SystemInfoService.currentTime : new Date(0)

    function tr(fr, en) {
        return Lang.pick(root.lang, fr, en);
    }

    function isCurrent(s, i) {
        return root.cursor.s === s && root.cursor.i === i;
    }

    function close() {
        AppState.closeWidget("dashboard");
    }

    // At each opening: the search field, empty, has the focus.
    function reset() {
        root.renaming = 0;
        root.cursor = {
            "s": -1,
            "i": 0
        };
        // The workspaces' names may have changed while nothing showed them.
        if (root.toileHere)
            ToileService.refreshNames();

        searchBar.text = "";
        if (root.flickable)
            root.flickable.contentY = 0;

        if (root.allApps.length === 0 && !appsProc.running)
            appsProc.running = true;

        Qt.callLater(root.focusSearch);
    }

    function focusSearch() {
        searchBar.textField.forceActiveFocus();
    }

    function moveCursor(key) {
        root.cursor = StartMenu.move(root.sections, root.cursor, key);
        if (root.cursor.s === -1)
            root.focusSearch();
        else
            keyArea.forceActiveFocus();
    }

    // The launcher (SUPER + A) with the text: its commands, calculator, web search.
    // The drawer's widget opens first, then this menu closes: the shell's keyboard never goes away
    // in between.
    function openLauncher(query) {
        AppState.launcherQuery = query;
        AppState.openWidget("launcher");
        root.close();
    }

    function launch(app) {
        let cmd = StartMenu.launchCommand(app);
        if (cmd === null)
            return ;

        SettingsService.noteLaunch(app);
        root.close();
        // Through the compositor, as the launcher and the keybinds do.
        Hyprland.dispatch(Hyprland.usingLua ? "hl.dsp.exec_cmd(" + JSON.stringify(cmd) + ")" : "exec " + cmd);
    }

    // A file or folder of the search with xdg-open (an argument, never a shell line); folder: the one
    // holding it. Only an absolute, clean path (the index's, checked again).
    function openFile(path, folder) {
        let target = folder ? Search.parentDir(path) : path;
        if (!Search.isCleanPath(target))
            return ;

        root.close();
        Quickshell.execDetached(["xdg-open", target]);
    }

    // A result of the search (StartSearchModel.at); folder: its folder (files only).
    function activateResult(r, folder) {
        if (!r)
            return ;

        if (r.kind === "app") {
            root.launch(r.item);
        } else if (r.kind === "file") {
            root.openFile(r.item.path, folder === true);
        } else if (r.kind === "action") {
            if (r.item.id === "place")
                root.goPlace(r.item.n);
            else if (r.item.id === "launcher")
                root.openLauncher(root.query);
            else
                root.runAction(r.item.id);
        }
    }

    // Escape: with text, the text goes (the menu's sections come back, the field keeps the focus);
    // with none, the menu closes.
    function escapePressed() {
        if (searchBar.text === "") {
            root.close();
            return ;
        }
        searchBar.text = "";
        root.focusSearch();
    }

    // A key typed while the cursor is in the sections: back to the search field, with it
    // (erase: Backspace).
    function typeInSearch(text, erase) {
        root.focusSearch();
        if (erase === true)
            searchBar.text = searchBar.text.slice(0, -1);
        else
            searchBar.text = searchBar.text + text;
    }

    function goPlace(n) {
        root.close();
        ToileService.gotoPlace(n);
    }

    // The field in workspace n's tile (a toile without `names`: the capsule says once why not).
    function startRename(n) {
        if (!ToileService.need("names"))
            return ;

        root.renaming = n;
    }

    // The field's end: `text` sent (save: an empty one clears the name), or nothing (cancel). The
    // keyboard back on the sections, the cursor where it was.
    function endRename(save, text) {
        const n = root.renaming;
        if (n === 0)
            return ;

        root.renaming = 0;
        if (save)
            ToileService.renamePlace(n, text);

        if (root.menuOpen)
            keyArea.forceActiveFocus();

    }

    function runAction(id) {
        switch (id) {
        case "settings":
            root.close();
            AppState.openWidget("minflair_settings");
            break;
        case "search-settings":
            root.close();
            AppState.pendingSettingsTab = 10;
            AppState.openWidget("minflair_settings");
            break;
        case "keybinds":
            root.close();
            AppState.openWidget("minflair_keybinds");
            break;
        case "capture":
            AppState.openWidget("screenshot");
            root.close();
            break;
        case "lock":
            root.close();
            // As the power menu: once this menu has let the keyboard go.
            Quickshell.execDetached(["sh", "-c", "sleep 0.3; socat - \"UNIX-CONNECT:$1\"", "sh", RuntimeDir.socket(Quickshell.env("MINFLAIR_RUNTIME_DIR"), "lockScreen")]);
            break;
        case "power":
            AppState.openWidget("powerMenu");
            root.close();
            break;
        }
    }

    // The application under the cursor, or null.
    function cursorApp() {
        if (root.searching) {
            let r = searchModel.at(root.cursor.s, root.cursor.i);
            return (r && r.kind === "app") ? r.item : null;
        }
        if (root.cursor.s === root.secApps)
            return root.appTiles[root.cursor.i] || null;

        if (root.cursor.s === root.secRecent)
            return root.recent[root.cursor.i] || null;

        return null;
    }

    function activate(folder) {
        let c = root.cursor;
        if (root.searching) {
            root.activateResult(searchModel.at(c.s, c.i), folder);
            return ;
        }
        switch (c.s) {
        case root.secApps:
        case root.secRecent: {
            let app = root.cursorApp();
            if (app)
                root.launch(app);

            break;
        }
        case root.secPlaces:
            if (root.places[c.i])
                root.goPlace(root.places[c.i].n);

            break;
        case root.secActions:
            if (root.actions[c.i])
                root.runAction(root.actions[c.i].id);

            break;
        case root.secGithub:
            root.githubOpen = !root.githubOpen;
            break;
        }
    }

    // Scrolls the host's Flickable to show the item.
    function ensureVisible(item) {
        let f = root.flickable;
        if (!f || !item || !f.contentItem)
            return ;

        let p = item.mapToItem(f.contentItem, 0, 0);
        let margin = Constants.sizeSm;
        let y = f.contentY;
        if (p.y - margin < y)
            y = p.y - margin;
        else if (p.y + item.height + margin > y + f.height)
            y = p.y + item.height + margin - f.height;
        f.contentY = Math.max(0, Math.min(y, Math.max(0, f.contentHeight - f.height)));
    }

    function handleKey(event) {
        let ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
        let alt = (event.modifiers & Qt.AltModifier) !== 0;
        switch (event.key) {
        case Qt.Key_Up:
            root.moveCursor("up");
            break;
        case Qt.Key_Down:
            root.moveCursor("down");
            break;
        case Qt.Key_Left:
            root.moveCursor("left");
            break;
        case Qt.Key_Right:
            root.moveCursor("right");
            break;
        case Qt.Key_Tab:
            root.moveCursor("tab");
            break;
        case Qt.Key_Backtab:
            root.moveCursor("backtab");
            break;
        case Qt.Key_Home:
            root.moveCursor("home");
            break;
        case Qt.Key_End:
            root.moveCursor("end");
            break;
        case Qt.Key_Return:
        case Qt.Key_Enter:
            root.activate(ctrl);
            break;
        case Qt.Key_Space:
            // Searching, a space is part of the text.
            if (root.searching)
                root.typeInSearch(" ");
            else
                root.activate(false);
            break;
        case Qt.Key_Backspace:
            root.typeInSearch("", true);
            break;
        case Qt.Key_Escape:
            root.escapePressed();
            break;
        case Qt.Key_F2:
            if (!root.searching && root.cursor.s === root.secPlaces && root.places[root.cursor.i])
                root.startRename(root.places[root.cursor.i].n);

            break;
        case Qt.Key_Menu:
            if (root.cursorApp())
                SettingsService.togglePin(root.cursorApp());

            break;
        default:
            if (ctrl && event.key === Qt.Key_P) {
                if (root.cursorApp())
                    SettingsService.togglePin(root.cursorApp());

                break;
            }
            // A letter typed anywhere: the search field.
            if (!ctrl && !alt && event.text && event.text.length > 0 && event.text.charCodeAt(0) > 32) {
                root.typeInSearch(event.text);
                break;
            }
            return ;
        }
        event.accepted = true;
    }

    implicitWidth: root.menuWidth
    implicitHeight: column.implicitHeight
    // Something typed: the files are read (and renewed when old) for as long as the menu is open.
    onSearchingChanged: {
        root.cursor = {
            "s": -1,
            "i": 0
        };
        if (root.searching && !root._filesHeld) {
            root._filesHeld = true;
            FileSearchService.acquire(true);
        }
    }
    onQueryChanged: {
        // A new text: the cursor back on the field (Enter opens the new best result).
        if (root.cursor.s !== -1)
            root.cursor = {
                "s": -1,
                "i": 0
            };

    }
    onMenuOpenChanged: {
        if (root.menuOpen)
            return ;

        root.renaming = 0;
        searchBar.text = "";
        if (root._filesHeld) {
            root._filesHeld = false;
            FileSearchService.release();
        }
    }
    Component.onDestruction: {
        if (root._filesHeld) {
            root._filesHeld = false;
            FileSearchService.release();
        }
    }
    onSectionsChanged: {
        // An application unpinned, a place forgotten: the cursor stays on something.
        if (root.cursor.s >= 0) {
            let c = StartMenu.clamp(root.sections, root.cursor);
            if (c.s !== root.cursor.s || c.i !== root.cursor.i)
                root.cursor = c;

            if (c.s === -1)
                root.focusSearch();

        }
    }
    // A host that creates the menu as it shows it (island, gaming); the convex sidebar creates it
    // hidden at start and says when it opens (widgetOpened): nothing runs before that.
    Component.onCompleted: {
        if (root.visible)
            root.reset();

    }

    Connections {
        function onWidgetOpened() {
            root.reset();
        }

        target: root.widget
        ignoreUnknownSignals: true
    }

    // The application list, when the launcher has not read it yet.
    Process {
        id: appsProc

        command: ["python3", Quickshell.shellDir + "/Modules/Launcher/scripts/get_apps.py"]
        onExited: function(exitCode) {
            if (exitCode !== 0)
                return ;

            try {
                let parsed = JSON.parse(appsOut.text);
                if (Array.isArray(parsed))
                    AppState.launcherApps = parsed;

            } catch (e) {
                console.warn("StartMenu: could not read the applications: " + e);
            }
        }

        stdout: StdioCollector {
            id: appsOut
        }

    }

    StartSearchModel {
        id: searchModel

        query: root.query
        apps: root.allApps
        files: FileSearchService.files
        filesEnabled: FileSearchService.filesEnabled
        places: root.places
        lang: root.lang
    }

    // The keyboard's target while the cursor is in the sections.
    Item {
        id: keyArea

        width: 0
        height: 0
        Keys.onPressed: (event) => {
            return root.handleKey(event);
        }
    }

    ColumnLayout {
        id: column

        width: root.width > 0 ? root.width : root.menuWidth
        // Between the menu's sections; a section's title sits Constants.gapItem over its items.
        spacing: Constants.gapSection

        // Who and when.
        RowLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeMd

            ClippingRectangle {
                Layout.preferredWidth: 44
                Layout.preferredHeight: 44
                radius: 22
                color: Theme.bgAccent

                Image {
                    id: avatar

                    anchors.fill: parent
                    source: GithubService.avatarUrl
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(88, 88)
                    asynchronous: true
                    visible: status === Image.Ready
                }

                ThemedText {
                    anchors.centerIn: parent
                    visible: !avatar.visible
                    text: root.userName.charAt(0)
                    customSize: Constants.sizeXl
                    font.bold: true
                    color: Theme.accent
                }

            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Constants.size3Xs

                ThemedText {
                    Layout.fillWidth: true
                    text: StartMenu.greeting(root.now.getHours(), root.lang) + (root.userName !== "" ? ", " + root.userName : "")
                    customSize: Constants.sizeMd
                    font.bold: true
                    elide: Text.ElideRight
                }

                ThemedText {
                    Layout.fillWidth: true
                    text: StartMenu.capitalize(Qt.locale(Lang.localeName(root.lang)).toString(root.now, Lang.dateFormat(root.lang, "long")))
                    color: Theme.muted
                    elide: Text.ElideRight
                }

            }

            ThemedText {
                text: Qt.formatTime(root.now, SettingsService.clock24h ? "HH:mm" : "h:mm AP")
                customSize: Constants.size2Xl
                font.bold: true
            }

        }

        ThemedSearchBar {
            id: searchBar

            Layout.fillWidth: true
            preferredHeight: Constants.size4Xl
            placeholderText: root.tr("Chercher applis, fichiers, actions…", "Search apps, files, actions…")
            autoFocus: false
            // Enter on an empty field: the launcher, as before the search was in the menu.
            onAccepted: {
                if (!root.searching)
                    root.openLauncher("");

            }
            // Enter: the best result (Ctrl + Enter: its folder).
            textField.Keys.onPressed: (event) => {
                if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && root.searching) {
                    root.activateResult(searchModel.at(searchModel.best().s, searchModel.best().i), (event.modifiers & Qt.ControlModifier) !== 0);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                    root.moveCursor("tab");
                    event.accepted = true;
                } else if (event.key === Qt.Key_Backtab) {
                    root.moveCursor("backtab");
                    event.accepted = true;
                } else if (event.key === Qt.Key_Escape) {
                    root.escapePressed();
                    event.accepted = true;
                }
            }
        }

        // The search's results, in place of the sections while something is typed.
        Repeater {
            model: root.searching ? 3 : 0

            ColumnLayout {
                id: resultSection

                required property int index
                readonly property var results: resultSection.index === 0 ? searchModel.appResults : (resultSection.index === 1 ? searchModel.fileResults : searchModel.actionResults)
                readonly property bool indexing: resultSection.index === 1 && FileSearchService.status === "scanning"

                Layout.fillWidth: true
                spacing: Constants.gapItem
                visible: resultSection.results.length > 0 || resultSection.indexing

                StartSectionLabel {
                    text: [root.tr("Applications", "Apps"), root.tr("Fichiers", "Files"), root.tr("Actions", "Actions")][resultSection.index]
                    hint: resultSection.indexing ? root.tr("Indexation des fichiers…", "Indexing the files…") : (resultSection.index === 1 ? root.tr("Ctrl + Entrée : ouvrir le dossier", "Ctrl + Enter: open folder") : "")
                }

                Repeater {
                    model: resultSection.results

                    StartResultRow {
                        id: resultRow

                        required property var modelData
                        required property int index

                        Layout.fillWidth: true
                        Layout.preferredHeight: 44
                        kind: ["app", "file", "action"][resultSection.index]
                        item: resultRow.modelData
                        // What is shown is what is there: no bidirectional override or invisible mark.
                        title: Search.displayText(resultSection.index === 2 ? resultRow.modelData.label : resultRow.modelData.name)
                        subtitle: {
                            if (resultSection.index === 0)
                                return root.tr("Application", "App");

                            if (resultSection.index === 1)
                                return Search.displayText(Search.tildePath(resultRow.modelData.parent, FileSearchService.home));

                            return resultRow.modelData.id === "launcher" ? "« " + Search.displayText(root.query.trim()) + " »" : "";
                        }
                        folderLabel: root.tr("Ouvrir le dossier", "Open the folder")
                        best: root.cursor.s === -1 && searchModel.best().s === resultSection.index && resultRow.index === 0
                        current: root.isCurrent(resultSection.index, resultRow.index)
                        onCurrentChanged: {
                            if (resultRow.current)
                                root.ensureVisible(resultRow);

                        }
                        onActivated: root.activateResult(searchModel.at(resultSection.index, resultRow.index), false)
                        onOpenFolder: root.activateResult(searchModel.at(resultSection.index, resultRow.index), true)
                    }

                }

            }

        }

        // Pinned applications, or suggestions while none is.
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.gapItem
            visible: !root.searching && root.appTiles.length > 0

            StartSectionLabel {
                text: root.suggesting ? root.tr("Suggestions", "Suggestions") : root.tr("Épinglées", "Pinned")
                hint: root.suggesting ? root.tr("Épingler : Ctrl + P", "Pin: Ctrl + P") : ""
            }

            Grid {
                id: appGrid

                Layout.fillWidth: true
                columns: 4
                rowSpacing: Constants.size2Xs
                columnSpacing: Constants.size2Xs

                Repeater {
                    model: root.appTiles

                    StartTile {
                        id: appTile

                        required property var modelData
                        required property int index

                        width: (appGrid.width - appGrid.columnSpacing * 3) / 4
                        height: 84
                        current: root.isCurrent(root.secApps, appTile.index)
                        onCurrentChanged: {
                            if (appTile.current)
                                root.ensureVisible(appTile);

                        }
                        onActivated: root.launch(appTile.modelData)
                        onSecondary: SettingsService.togglePin(appTile.modelData)

                        ColumnLayout {
                            anchors.centerIn: parent
                            width: appTile.width - Constants.sizeSm
                            spacing: Constants.size2Xs

                            StartAppIcon {
                                Layout.alignment: Qt.AlignHCenter
                                icon: appTile.modelData.icon
                                size: 32
                                highlighted: appTile.current
                            }

                            ThemedText {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: appTile.modelData.name
                                customSize: Constants.typeCaption
                                elide: Text.ElideRight
                            }

                        }

                    }

                }

            }

        }

        // Recent applications (not pinned).
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.gapItem
            visible: !root.searching && root.recent.length > 0

            StartSectionLabel {
                text: root.tr("Récentes", "Recent")
            }

            Repeater {
                model: root.recent

                StartTile {
                    id: recentTile

                    required property var modelData
                    required property int index

                    Layout.fillWidth: true
                    Layout.preferredHeight: 40
                    current: root.isCurrent(root.secRecent, recentTile.index)
                    onCurrentChanged: {
                        if (recentTile.current)
                            root.ensureVisible(recentTile);

                    }
                    onActivated: root.launch(recentTile.modelData)
                    onSecondary: SettingsService.togglePin(recentTile.modelData)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Constants.sizeMd
                        anchors.rightMargin: Constants.sizeXs
                        spacing: Constants.sizeSm

                        StartAppIcon {
                            icon: recentTile.modelData.icon
                            size: Constants.size2Xl
                            highlighted: recentTile.current
                        }

                        ThemedText {
                            Layout.fillWidth: true
                            text: recentTile.modelData.name
                            elide: Text.ElideRight
                        }

                        SvgIconButton {
                            visible: recentTile.hovered || recentTile.current
                            icon: "star"
                            iconSize: Constants.sizeMd
                            flat: true
                            iconColor: Theme.muted
                            onClicked: SettingsService.togglePin(recentTile.modelData)
                        }

                    }

                }

            }

        }

        // toile's workspaces (its saved places): go there, rename one in its tile.
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.gapItem
            visible: !root.searching && root.toileHere

            StartSectionLabel {
                text: root.tr("Espaces de travail", "Workspaces")
                hint: root.places.length > 0 ? "" : root.tr("Aucun · Super + Ctrl + 1…9", "None · Super + Ctrl + 1…9")
            }

            Grid {
                id: placeGrid

                Layout.fillWidth: true
                visible: root.places.length > 0
                columns: root.placeCols
                rowSpacing: Constants.size2Xs
                columnSpacing: Constants.size2Xs

                Repeater {
                    model: root.places

                    StartTile {
                        id: placeTile

                        required property var modelData
                        required property int index
                        readonly property bool editing: root.renaming === placeTile.modelData.n

                        objectName: "startPlace" + placeTile.modelData.n
                        width: (placeGrid.width - placeGrid.columnSpacing * (root.placeCols - 1)) / root.placeCols
                        height: 36
                        selected: placeTile.modelData.current
                        current: root.isCurrent(root.secPlaces, placeTile.index)
                        // Editing: the focus stroke, as the keyboard's cursor has.
                        border.width: (placeTile.current || placeTile.editing) ? Constants.strokeFocus : 0
                        border.color: (placeTile.current || placeTile.editing) ? Theme.focus : "transparent"
                        onCurrentChanged: {
                            if (placeTile.current)
                                root.ensureVisible(placeTile);

                        }
                        onActivated: {
                            if (!placeTile.editing)
                                root.goPlace(placeTile.modelData.n);

                        }
                        onSecondary: root.startRename(placeTile.modelData.n)
                        onEditingChanged: {
                            if (placeTile.editing) {
                                nameField.text = placeTile.modelData.name;
                                nameField.selectAll();
                                nameField.forceActiveFocus();
                            }
                        }

                        // Its number, and its name after it ("3 · Mails"), else « Espace 3 ».
                        ThemedText {
                            objectName: "startPlaceLabel"
                            visible: !placeTile.editing
                            anchors.verticalCenter: parent.verticalCenter
                            x: Constants.sizeSm
                            // The pencil's room kept: the text does not move when it shows.
                            width: parent.width - 2 * Constants.sizeSm - pencil.width
                            text: Proto.placeLabel(placeTile.modelData.n, placeTile.modelData.name, root.lang)
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.bold: placeTile.selected
                            color: placeTile.selected ? Theme.accent : Theme.fg
                        }

                        SvgIconButton {
                            id: pencil

                            objectName: "startPlaceRename"
                            visible: !placeTile.editing && (placeTile.hovered || placeTile.current) && ToileService.has("names")
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            anchors.rightMargin: Constants.size2Xs
                            icon: "pencil"
                            iconSize: Constants.sizeSm
                            padding: Constants.size2Xs
                            flat: true
                            iconColor: Theme.muted
                            Accessible.name: root.tr("Renommer", "Rename")
                            onClicked: root.startRename(placeTile.modelData.n)

                            ThemedTooltip {
                                text: root.tr("Renommer", "Rename")
                                visible: pencil.hovered
                            }

                        }

                        // The name's field: Enter saves, Escape cancels (and never closes the
                        // menu), a click elsewhere cancels.
                        TextInput {
                            id: nameField

                            objectName: "startPlaceField"
                            visible: placeTile.editing
                            enabled: placeTile.editing
                            anchors.verticalCenter: parent.verticalCenter
                            x: Constants.sizeSm
                            width: parent.width - 2 * Constants.sizeSm
                            clip: true
                            maximumLength: Proto.NAME_MAX
                            color: Theme.fg
                            selectionColor: Theme.accent
                            selectedTextColor: Theme.opaqueBg
                            selectByMouse: true
                            font.family: Constants.fontFamily
                            font.pixelSize: Math.round(Math.max(Constants.typeCaption, Constants.sizeSm) * SettingsService.fontScale)
                            onAccepted: root.endRename(true, nameField.text)
                            onActiveFocusChanged: {
                                if (!nameField.activeFocus && placeTile.editing)
                                    root.endRename(false, "");

                            }
                            Keys.onEscapePressed: (event) => {
                                root.endRename(false, "");
                                event.accepted = true;
                            }

                            ThemedText {
                                visible: nameField.text === "" && !nameField.preeditText
                                anchors.verticalCenter: parent.verticalCenter
                                text: Proto.placeTitle(placeTile.modelData.n, root.lang)
                                textFormat: Text.PlainText
                                color: Theme.muted
                            }

                        }

                    }

                }

            }

        }

        // Quick actions, under their own title (never read as places).
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.gapItem
            visible: !root.searching

            StartSectionLabel {
                text: root.tr("Actions", "Actions")
            }

            Grid {
                id: actionGrid

                Layout.fillWidth: true
                columns: 5
                columnSpacing: Constants.size2Xs

                Repeater {
                    model: root.actions

                    StartTile {
                        id: actionTile

                        required property var modelData
                        required property int index

                        width: (actionGrid.width - actionGrid.columnSpacing * 4) / 5
                        height: 76
                        current: root.isCurrent(root.secActions, actionTile.index)
                        onCurrentChanged: {
                            if (actionTile.current)
                                root.ensureVisible(actionTile);

                        }
                        onActivated: root.runAction(actionTile.modelData.id)

                        ColumnLayout {
                            anchors.centerIn: parent
                            spacing: Constants.size2Xs

                            SvgIcon {
                                Layout.alignment: Qt.AlignHCenter
                                icon: actionTile.modelData.icon
                                iconSize: Constants.sizeXl
                                flat: true
                                iconColor: (actionTile.current || actionTile.hovered) ? Theme.accent : Theme.fg
                            }

                            ThemedText {
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: actionTile.width - Constants.sizeXs
                                horizontalAlignment: Text.AlignHCenter
                                text: actionTile.modelData.label
                                customSize: Constants.typeCaption
                                color: Theme.muted
                                wrapMode: Text.WordWrap
                                maximumLineCount: 2
                                elide: Text.ElideRight
                            }

                        }

                    }

                }

            }

        }

        // GitHub, folded at first.
        StartTile {
            id: githubHeader

            Layout.fillWidth: true
            visible: !root.searching
            Layout.preferredHeight: 40
            current: root.isCurrent(root.secGithub, 0)
            onCurrentChanged: {
                if (githubHeader.current)
                    root.ensureVisible(githubHeader);

            }
            onActivated: root.githubOpen = !root.githubOpen

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Constants.sizeMd
                anchors.rightMargin: Constants.sizeMd
                spacing: Constants.sizeSm

                SvgIcon {
                    icon: "github"
                    iconSize: Constants.sizeLg
                    flat: true
                    iconColor: Theme.fg
                }

                ThemedText {
                    text: "GitHub"
                    font.bold: true
                }

                ThemedText {
                    Layout.fillWidth: true
                    text: GithubService.username !== "" ? GithubService.username : ""
                    color: Theme.muted
                    elide: Text.ElideRight
                }

                SvgIcon {
                    icon: root.githubOpen ? "chevron-up" : "chevron-down"
                    iconSize: Constants.sizeMd
                    flat: true
                    iconColor: Theme.muted
                }

            }

        }

        Loader {
            Layout.fillWidth: true
            active: root.githubOpen && !root.searching
            visible: active

            sourceComponent: ColumnLayout {
                spacing: Constants.sizeMd

                GithubWidget {
                    Layout.fillWidth: true
                }

                GithubContributionsWidget {
                    Layout.fillWidth: true
                }

            }

        }

    }

}
