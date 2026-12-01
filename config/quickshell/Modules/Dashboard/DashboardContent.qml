import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Widgets
import qs.Core
import qs.Core.Components
import qs.Core.Services
import "../../Core/Utils/start_menu.js" as StartMenu
import "../../Core/Utils/toile_proto.js" as Proto
import "../../Core/Utils/runtime_dir.js" as RuntimeDir

// The start menu: the star of the bar (and CTRL + ALT + D) opens it, more than the launcher of
// SUPER + A. From the top: who and when; a search field that hands what is typed to the launcher;
// the pinned applications (suggestions while none is); the recent ones; toile's saved places (go
// there); quick actions; GitHub, folded.
//
// Keyboard: the search field has the focus when it opens, and typing goes to the launcher. Down or
// Tab enter the sections; the arrows move in a grid and from one section to the next (up from the
// first row is the search field again), Tab / Shift + Tab jump a section, Home / End; Enter or Space
// act; Ctrl + P pins or unpins the application under the cursor; any letter typed goes to the
// launcher; Escape closes. A right click pins or unpins too. The keyboard's way is start_menu.js.
FocusScope {
    id: root

    // The host (SidebarWindow on the convex bar), and its Flickable when it scrolls the menu.
    property var widget
    property var flickable: null
    // Kept for the hosts that set it: the menu is one column whatever the host.
    property bool isVertical: true
    readonly property int menuWidth: 440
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
    // Read only while the menu shows: hidden, a place change rebuilds nothing.
    readonly property var places: (root.visible && root.toileHere) ? Proto.placesPills(ToileService.placesMask, ToileService.currentPlace).filter((p) => {
        return p.saved;
    }) : []
    readonly property var actions: [{
        "id": "settings",
        "label": "Réglages",
        "icon": "tune"
    }, {
        "id": "keybinds",
        "label": "Raccourcis",
        "icon": "keyboard"
    }, {
        "id": "capture",
        "label": "Capture",
        "icon": "capture"
    }, {
        "id": "lock",
        "label": "Verrouiller",
        "icon": "lock"
    }, {
        "id": "power",
        "label": "Éteindre",
        "icon": "power"
    }]
    readonly property var sections: [{
        "count": root.appTiles.length,
        "cols": 4
    }, {
        "count": root.recent.length,
        "cols": 1
    }, {
        "count": root.places.length,
        "cols": 5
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

    function isCurrent(s, i) {
        return root.cursor.s === s && root.cursor.i === i;
    }

    function close() {
        AppState.closeWidget("dashboard");
    }

    // At each opening: the search field, empty, has the focus.
    function reset() {
        root.cursor = {
            "s": -1,
            "i": 0
        };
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

    // What was typed goes to the launcher (SUPER + A), which this menu gives way to.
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

    function goPlace(n) {
        root.close();
        ToileService.gotoPlace(n);
    }

    function runAction(id) {
        switch (id) {
        case "settings":
            root.close();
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
        if (root.cursor.s === root.secApps)
            return root.appTiles[root.cursor.i] || null;

        if (root.cursor.s === root.secRecent)
            return root.recent[root.cursor.i] || null;

        return null;
    }

    function activate() {
        let c = root.cursor;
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
        case Qt.Key_Space:
            root.activate();
            break;
        case Qt.Key_Escape:
            root.close();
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
            // A letter typed anywhere: the search.
            if (!ctrl && !alt && event.text && event.text.length > 0 && event.text.charCodeAt(0) > 32) {
                root.openLauncher(event.text);
                break;
            }
            return ;
        }
        event.accepted = true;
    }

    implicitWidth: root.menuWidth
    implicitHeight: column.implicitHeight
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
        spacing: Constants.sizeLg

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
                    text: StartMenu.greeting(root.now.getHours()) + (root.userName !== "" ? ", " + root.userName : "")
                    customSize: Constants.sizeMd
                    font.bold: true
                    elide: Text.ElideRight
                }

                ThemedText {
                    Layout.fillWidth: true
                    text: StartMenu.capitalize(Qt.locale("fr_FR").toString(root.now, "dddd d MMMM"))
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
            placeholderText: "Rechercher une application, > une commande, un calcul…"
            autoFocus: false
            onSearchRequested: (text) => {
                if (text === "")
                    return ;

                searchBar.text = "";
                root.openLauncher(text);
            }
            onAccepted: root.openLauncher("")
            textField.Keys.onPressed: (event) => {
                if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) {
                    root.moveCursor("tab");
                    event.accepted = true;
                } else if (event.key === Qt.Key_Backtab) {
                    root.moveCursor("backtab");
                    event.accepted = true;
                } else if (event.key === Qt.Key_Escape) {
                    root.close();
                    event.accepted = true;
                }
            }
        }

        // Pinned applications, or suggestions while none is.
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeSm
            visible: root.appTiles.length > 0

            StartSectionLabel {
                text: root.suggesting ? "Suggestions" : "Épinglées"
                hint: root.suggesting ? "Clic droit ou Ctrl + P : épingler" : ""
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
                                customSize: Constants.sizeXs + 3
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
            spacing: Constants.size2Xs
            visible: root.recent.length > 0

            StartSectionLabel {
                text: "Récentes"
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

        // toile's saved places: go there.
        ColumnLayout {
            Layout.fillWidth: true
            spacing: Constants.sizeSm
            visible: root.toileHere

            StartSectionLabel {
                text: "Lieux"
                hint: root.places.length > 0 ? "" : "Aucun lieu : Super + Ctrl + 1…9 garde la vue"
            }

            Grid {
                id: placeGrid

                Layout.fillWidth: true
                visible: root.places.length > 0
                columns: 5
                rowSpacing: Constants.size2Xs
                columnSpacing: Constants.size2Xs

                Repeater {
                    model: root.places

                    StartTile {
                        id: placeTile

                        required property var modelData
                        required property int index

                        width: (placeGrid.width - placeGrid.columnSpacing * 4) / 5
                        height: 36
                        selected: placeTile.modelData.current
                        current: root.isCurrent(root.secPlaces, placeTile.index)
                        onCurrentChanged: {
                            if (placeTile.current)
                                root.ensureVisible(placeTile);

                        }
                        onActivated: root.goPlace(placeTile.modelData.n)

                        ThemedText {
                            anchors.centerIn: parent
                            text: "Lieu " + placeTile.modelData.n
                            font.bold: placeTile.selected
                            color: placeTile.selected ? Theme.accent : Theme.fg
                        }

                    }

                }

            }

        }

        // Quick actions.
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
                    height: 64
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
                            text: actionTile.modelData.label
                            customSize: Constants.sizeXs + 3
                            color: Theme.muted
                        }

                    }

                }

            }

        }

        // GitHub, folded at first.
        StartTile {
            id: githubHeader

            Layout.fillWidth: true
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
            active: root.githubOpen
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
