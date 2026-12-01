import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Core.Windows
import qs.Modules.KeybindsCheatSheet.Components
import "../../Core/Utils/lang.js" as Lang
import "keybinds.js" as KB

AppWindow {
    id: root

    // The OS's language ("fr" or "en"), by toile's rule: toile's rows come in it, the rest follows.
    readonly property string lang: Lang.fromLocale(Quickshell.env("LC_ALL"), Quickshell.env("LC_MESSAGES"), Quickshell.env("LANG"))
    // Minflair's rows wait for toile's (when toile is there) rather than show first and then lose
    // the ones toile replaces: the sheet is laid out once. Only while a request is out ("loading",
    // which always ends: ToileIpc's timeout), never on a toile that came back while the sheet was
    // open ("idle": nothing would ask it until the next opening).
    readonly property bool waitingForToile: KB.waitForToile(ToileService.available, ToileService.binds.length, ToileService.bindsStatus)
    property var hyprlandData: []
    // parse_keybinds.py's sections as read, before the sort against toile's binds.
    property var _rawHypr: []
    // toile's binds and gestures (ToileService, asked at each opening): a "Toile" section first, and
    // the Minflair entries toile replaces left out (keybinds.js).
    readonly property var toileBinds: ToileService.available ? ToileService.binds : []
    property string searchText: ""
    property string selectedCategory: "All"
    readonly property alias searchField: keybindsHeader.searchField
    property var categories: {
        let cats = ["All"];
        for (let i = 0; i < hyprlandData.length; i++) {
            if (cats.indexOf(hyprlandData[i].section) === -1)
                cats.push(hyprlandData[i].section);

        }
        return cats;
    }
    property int totalKeybinds: {
        let count = 0;
        for (let i = 0; i < hyprlandData.length; i++) {
            count += hyprlandData[i].bindCount || 0;
        }
        return count;
    }
    property var computedBinds: {
        if (hyprlandData.length === 0)
            return [];

        let matches = [];
        let lowerSearch = searchText.toLowerCase();
        for (let i = 0; i < hyprlandData.length; i++) {
            let cat = hyprlandData[i];
            if (selectedCategory !== "All" && cat.section !== selectedCategory)
                continue;

            let hasAddedHeader = false;
            for (let j = 0; j < cat.binds.length; j++) {
                let bind = cat.binds[j];
                if (searchText !== "") {
                    if (bind.is_subheader)
                        continue;

                    let matchDesc = (bind.desc && bind.desc.toLowerCase().indexOf(lowerSearch) !== -1) || (bind.gesture && bind.gesture.toLowerCase().indexOf(lowerSearch) !== -1);
                    let matchKey = false;
                    for (let k = 0; k < bind.uiElements.length; k++) {
                        if (bind.uiElements[k].isKey && bind.uiElements[k].text.toLowerCase().indexOf(lowerSearch) !== -1) {
                            matchKey = true;
                            break;
                        }
                    }
                    if (matchDesc || matchKey) {
                        if (!hasAddedHeader) {
                            matches.push({
                                "is_subheader": true,
                                "name": cat.title || cat.section,
                                "uiElements": [],
                                "desc": ""
                            });
                            hasAddedHeader = true;
                        }
                        matches.push(bind);
                    }
                } else {
                    if (bind.is_subheader)
                        matches.push({
                        "is_subheader": true,
                        "name": bind.name,
                        "uiElements": [],
                        "desc": ""
                    });
                    else
                        matches.push(bind);
                }
            }
        }
        return matches;
    }
    property var displayedBinds: []

    function selectCategory(cat) {
        if (root.selectedCategory === cat)
            return ;

        let prevIdx = root.categories.indexOf(root.selectedCategory);
        let nextIdx = root.categories.indexOf(cat);
        let dir = (prevIdx !== -1 && nextIdx !== -1) ? (nextIdx > prevIdx ? 1 : -1) : 1;
        if (typeof pageTransition !== "undefined" && pageTransition)
            pageTransition.triggerTransition(dir, function() {
            root.selectedCategory = cat;
        });
        else
            root.selectedCategory = cat;
    }

    // A category's name as shown (categories are kept by their source name).
    function categoryTitle(catName) {
        if (catName === "All")
            return KB.ui("allTitle", root.lang);

        for (let i = 0; i < hyprlandData.length; i++) {
            if (hyprlandData[i].section === catName)
                return hyprlandData[i].title || catName;

        }
        return catName;
    }

    function categoryBindCount(catName) {
        for (let i = 0; i < hyprlandData.length; i++) {
            if (hyprlandData[i].section === catName)
                return hyprlandData[i].bindCount || 0;

        }
        return 0;
    }

    function categoryIcon(sectionName) {
        let s = (sectionName || "").toLowerCase();
        if (s === "toile")
            return "layout-filled";

        if (s.indexOf("workspace") !== -1)
            return "apps";

        if (s.indexOf("window") !== -1)
            return "window";

        if (s.indexOf("app") !== -1 || s.indexOf("launcher") !== -1)
            return "rocket";

        if (s.indexOf("media") !== -1 || s.indexOf("audio") !== -1 || s.indexOf("music") !== -1)
            return "music";

        if (s.indexOf("volume") !== -1)
            return "volume";

        if (s.indexOf("system") !== -1 || s.indexOf("session") !== -1 || s.indexOf("power") !== -1)
            return "power";

        if (s.indexOf("mouse") !== -1 || s.indexOf("touchpad") !== -1)
            return "cursor";

        if (s.indexOf("capture") !== -1 || s.indexOf("screen") !== -1)
            return "capture";

        if (s.indexOf("clipboard") !== -1)
            return "clipboard";

        if (s.indexOf("special") !== -1 || s.indexOf("utility") !== -1)
            return "sparkles";

        return "keyboard";
    }

    function loadKeybinds() {
        root._rawHypr = [];
        root.rebuild();
        hyprProc.running = true;
        ToileService.fetchBinds();
    }

    function rebuild() {
        let toile = KB.toileSection(root.toileBinds, root.lang);
        let data = root.waitingForToile ? [] : KB.processSections(KB.dropCovered(root._rawHypr, root.toileBinds), root.lang);
        root.hyprlandData = toile ? [toile].concat(data) : data;
    }

    onComputedBindsChanged: {
        root.displayedBinds = root.computedBinds;
    }
    onToileBindsChanged: root.rebuild()
    onWaitingForToileChanged: root.rebuild()
    onLangChanged: root.rebuild()
    widgetId: "minflair_keybinds"
    // Not translated: windowrules.lua matches this title (float, size, centre).
    windowTitle: "Minflair Keybinds Cheat Sheet"
    contentPadding: 0
    onIsOpenChanged: {
        if (isOpen)
            root.loadKeybinds();

    }
    onWindowReadyForFocus: {
        searchField.textField.forceActiveFocus();
    }

    Shortcut {
        sequence: "/"
        onActivated: {
            if (!searchField.textField.activeFocus) {
                searchField.textField.forceActiveFocus();
                searchField.textField.selectAll();
            }
        }
    }

    Shortcut {
        sequence: "Ctrl+Tab"
        onActivated: {
            let cats = root.categories;
            if (cats.length === 0)
                return ;

            let idx = cats.indexOf(root.selectedCategory);
            if (idx === -1)
                idx = 0;

            let nextIdx = (idx + 1) % cats.length;
            root.selectCategory(cats[nextIdx]);
        }
    }

    Shortcut {
        sequence: "Ctrl+Shift+Tab"
        onActivated: {
            let cats = root.categories;
            if (cats.length === 0)
                return ;

            let idx = cats.indexOf(root.selectedCategory);
            if (idx === -1)
                idx = 0;

            let prevIdx = (idx - 1 + cats.length) % cats.length;
            root.selectCategory(cats[prevIdx]);
        }
    }

    Process {
        id: hyprProc

        command: ["python3", Quickshell.shellDir + "/Modules/KeybindsCheatSheet/scripts/parse_keybinds.py"]
        onExited: function(exitCode) {
            if (exitCode === 0) {
                try {
                    root._rawHypr = JSON.parse(hyprOutput.text);
                    root.rebuild();
                } catch (e) {
                    console.error("Error parsing Hyprland keybinds: " + e);
                }
            }
        }

        stdout: StdioCollector {
            id: hyprOutput
        }

    }

    RowLayout {
        Layout.fillWidth: true
        Layout.fillHeight: true
        spacing: 0

        KeybindsSidebar {
            id: sidebar

            keybindsRoot: root
        }

        // Content Area
        ColumnLayout {
            id: contentContainer

            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            KeybindsHeader {
                id: keybindsHeader

                keybindsRoot: root
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.margins: Constants.sizeLg

                PageTransitionView {
                    id: pageTransition

                    anchors.fill: parent

                    KeybindsList {
                        id: bindsList

                        anchors.fill: parent
                        currentBinds: root.displayedBinds
                        lang: root.lang
                        loading: root.waitingForToile
                    }

                }

            }

        }

    }

}
