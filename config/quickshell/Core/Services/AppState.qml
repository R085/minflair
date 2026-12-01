import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import qs.Core
import qs.Core.Services
pragma Singleton

Item {
    id: appState

    property string activeWidget: ""
    property var activeWidgetsList: []
    readonly property bool isFocusWidgetOpen: isWidgetOpen("launcher") || isWidgetOpen("clipboard") || isWidgetOpen("wallpaper") || isWidgetOpen("powerMenu") || isWidgetOpen("screenshot")
    property int pendingSettingsTab: -1
    // Text typed in the start menu's search field, handed to the launcher it opens (read once by the
    // launcher, then cleared).
    property string launcherQuery: ""
    property var launcherApps: []
    property bool socketsCleaned: true
    property real islandWidth: 180
    property real islandHeight: Constants.islandBarHeight
    property alias barIslandWidth: appState.islandWidth
    property alias barIslandHeight: appState.islandHeight
    property bool isIslandOpen: false
    property bool islandClosing: false
    property bool isConvexOpen: false
    property real barConvexWidth: 220
    property real barConvexHeight: Constants.size4Xl
    property var activeTrayItem: null
    property bool activeTrayItemPinned: false
    readonly property var trayItems: SystemTray.items
    property bool hasActiveNotification: false
    property real activeNotificationWidth: 0
    property real activeNotificationHeight: 0
    readonly property var focusWidgets: ["launcher", "clipboard", "wallpaper", "screenshot", "powerMenu"]
    // The capsule's panels (convex style: the "center" slot), in the capsule's order of precedence.
    readonly property var centerWidgets: ["music", "calendar", "systemUsage"]
    // The capsule's panel open now, "" when none.
    readonly property string openCenterWidget: isWidgetOpen("music") ? "music" : (isWidgetOpen("calendar") ? "calendar" : (isWidgetOpen("systemUsage") ? "systemUsage" : ""))
    // The capsule's panel opened last (in memory only): the one a peek shows.
    property string lastCenterWidget: "calendar"
    // The capsule's panel is open as a peek (the pointer rested at the top centre): it closes when
    // the pointer leaves it and takes no click outside it. A click inside, or any other opening
    // (bar button, CTRL + ALT + C / F / M), makes it a normal open panel.
    property bool centerPeek: false
    property bool _peeking: false
    readonly property var standaloneWindows: ["minflair_settings", "minflair_keybinds", "packagemanager", "pomodoro"]
    readonly property int activeTrayIndex: {
        if (!activeWidget || !activeWidget.startsWith("systemTray_"))
            return -1;

        const idx = parseInt(activeWidget.split("_")[1]);
        return isNaN(idx) ? -1 : idx;
    }
    readonly property var resolvedTrayItem: {
        if (isTrayItemPresent(activeTrayItem))
            return activeTrayItem;

        // The pinned item was destroyed (its application quit). Do not fall
        // back to the index: it now points at a different tray item.
        if (activeTrayItemPinned)
            return null;

        return trayItemAt(activeTrayIndex);
    }

    signal toggleWidget(string widgetId)
    signal openWidget(string widgetId)

    function isBarWidget(id) {
        if (!id)
            return false;

        return id === "dashboard" || id === "controlCenter" || id === "notificationsCenter" || id === "music" || id === "calendar" || id === "systemUsage" || id === "capsule" || id.startsWith("systemTray_");
    }

    function isCenterWidget(id) {
        return centerWidgets.indexOf(id) !== -1;
    }

    // Opens the last capsule panel as a peek. Nothing when one is already open.
    function peekCenter() {
        if (openCenterWidget !== "")
            return ;

        _peeking = true;
        try {
            centerPeek = true;
            openWidgetInternal(lastCenterWidget);
        } finally {
            _peeking = false;
        }
    }

    function closeCenterWidgets() {
        for (let i = 0; i < centerWidgets.length; i++) {
            if (isWidgetOpen(centerWidgets[i]))
                closeWidget(centerWidgets[i]);

        }
    }

    function isFocusWidget(id) {
        return focusWidgets.indexOf(id) !== -1;
    }

    function isBarOverlayWidget(id) {
        return isFocusWidget(id) || isBarWidget(id);
    }

    function isStandaloneWindow(id) {
        return standaloneWindows.indexOf(id) !== -1;
    }

    function trayItemAt(index) {
        if (index < 0)
            return null;

        const items = SystemTray.items;
        if (!items)
            return null;

        if (items.values && index < items.values.length)
            return items.values[index];

        if (index < items.length)
            return items[index];

        return null;
    }

    function isTrayItemValid(item) {
        if (!item)
            return false;

        try {
            return item.id !== undefined;
        } catch (e) {
            return false;
        }
    }

    function isTrayItemPresent(item) {
        if (!isTrayItemValid(item))
            return false;

        const items = SystemTray.items;
        if (!items)
            return false;

        const list = items.values ? items.values : items;
        for (let i = 0; i < list.length; i++) {
            if (list[i] === item)
                return true;

        }
        return false;
    }

    function validateTrayWidgets() {
        let ids = [];
        for (let i = 0; i < activeWidgetsList.length; i++) {
            const id = activeWidgetsList[i];
            if (id && id.startsWith("systemTray_"))
                ids.push(id);

        }
        if (activeWidget && activeWidget.startsWith("systemTray_") && ids.indexOf(activeWidget) === -1)
            ids.push(activeWidget);

        if (ids.length === 0) {
            // Drop a stale pin left by an item that died while its menu was
            // already closed (e.g. another widget replaced it).
            if (activeTrayItemPinned && !isTrayItemPresent(activeTrayItem))
                activeTrayItemPinned = false;

            return ;
        }
        if (activeTrayItemPinned) {
            if (!isTrayItemPresent(activeTrayItem)) {
                for (let i = 0; i < ids.length; i++) closeWidget(ids[i])
            }
            return ;
        }
        for (let i = 0; i < ids.length; i++) {
            const idx = parseInt(ids[i].split("_")[1]);
            if (isNaN(idx) || !trayItemAt(idx))
                closeWidget(ids[i]);

        }
    }

    function trayTitle(item) {
        if (!item)
            return "Menu";

        const title = item.title ? item.title.toString().trim() : "";
        if (title !== "")
            return title;

        const tooltip = item.tooltipTitle ? item.tooltipTitle.toString().trim() : (item.toolTipTitle ? item.toolTipTitle.toString().trim() : "");
        if (tooltip !== "")
            return tooltip;

        const id = item.id ? item.id.toString().trim() : "";
        if (id !== "" && !id.startsWith("org.kde.StatusNotifier")) {
            const clean = id.replace(/_status_icon_\d+$/i, "").replace(/[-_]/g, " ");
            return clean.charAt(0).toUpperCase() + clean.slice(1);
        }
        return "Menu";
    }

    function isWidgetOpen(id) {
        if (!id || isStandaloneWindow(id))
            return false;

        if (activeWidget === id)
            return true;

        return activeWidgetsList.indexOf(id) !== -1;
    }

    function getSlot(widgetId, barStyle) {
        if (isFocusWidget(widgetId))
            return "focus";

        let s = barStyle || SettingsService.barStyle;
        if (s === "island")
            return "center";

        // convex
        if (widgetId === "dashboard")
            return "left";

        // The capsule's mini launcher (its row of widgets) shares the capsule's slot: opening one of
        // its panels folds the row, opening the row folds the panel.
        if (widgetId === "music" || widgetId === "calendar" || widgetId === "systemUsage" || widgetId === "capsule")
            return "center";

        if (widgetId === "controlCenter" || widgetId === "notificationsCenter" || widgetId.startsWith("systemTray_"))
            return "right";

        return widgetId;
    }

    function closeWidget(widgetId) {
        if (!widgetId)
            return ;

        if (widgetId.startsWith("systemTray_") || activeWidget === widgetId) {
            activeTrayItem = null;
            activeTrayItemPinned = false;
        }
        let idx = activeWidgetsList.indexOf(widgetId);
        if (idx !== -1) {
            let next = activeWidgetsList.slice();
            next.splice(idx, 1);
            activeWidgetsList = next;
        }
        if (activeWidget === widgetId)
            activeWidget = "";

    }

    function closeAllWidgets() {
        activeTrayItem = null;
        activeTrayItemPinned = false;
        activeWidgetsList = [];
        activeWidget = "";
    }

    function openWidgetInternal(widgetId) {
        if (!widgetId || isStandaloneWindow(widgetId))
            return ;

        // The capsule's mini launcher exists in the convex bar only: elsewhere nothing would show it.
        if (widgetId === "capsule" && (!SettingsService.barConvexMode || DisplayProfileService.gameModeActive))
            return ;

        // Opening a tray widget by index (IPC/keybind) has no item reference
        // yet. Pin the current item so closing its application also closes
        // the menu instead of showing whichever item takes over the index.
        if (widgetId.startsWith("systemTray_") && !isTrayItemValid(activeTrayItem)) {
            const index = parseInt(widgetId.split("_")[1]);
            const item = isNaN(index) ? null : trayItemAt(index);
            if (item)
                activeTrayItem = item;

        }
        if (isCenterWidget(widgetId)) {
            lastCenterWidget = widgetId;
            if (!_peeking)
                centerPeek = false;

        }
        let slot = getSlot(widgetId);
        // Rule 1: Focus widgets close each other, but do NOT close bar widgets
        if (slot === "focus") {
            let next = [];
            for (let i = 0; i < activeWidgetsList.length; i++) {
                let item = activeWidgetsList[i];
                if (isFocusWidget(item))
                    continue;

                next.push(item);
            }
            next.push(widgetId);
            activeWidgetsList = next;
            activeWidget = widgetId;
            return ;
        }
        // Rule 2: Opening a bar widget closes widgets in the same slot, but keeps focus widgets open
        let next = [];
        for (let i = 0; i < activeWidgetsList.length; i++) {
            let item = activeWidgetsList[i];
            if (getSlot(item) === slot)
                continue;

            next.push(item);
        }
        if (next.indexOf(widgetId) === -1)
            next.push(widgetId);

        activeWidgetsList = next;
        activeWidget = widgetId;
    }

    function toggleWidgetInternal(widgetId) {
        if (!widgetId) {
            closeAllWidgets();
            return ;
        }
        if (isStandaloneWindow(widgetId))
            return ;

        if (isWidgetOpen(widgetId))
            closeWidget(widgetId);
        else
            openWidgetInternal(widgetId);
    }

    onOpenCenterWidgetChanged: {
        if (openCenterWidget === "")
            centerPeek = false;

    }
    onActiveTrayItemChanged: {
        if (isTrayItemValid(activeTrayItem))
            activeTrayItemPinned = true;

    }
    onActiveWidgetChanged: {
        if (activeWidget === "") {
            let next = [];
            for (let i = 0; i < activeWidgetsList.length; i++) {
                let item = activeWidgetsList[i];
                if (isFocusWidget(item))
                    next.push(item);

            }
            if (next.length !== activeWidgetsList.length)
                activeWidgetsList = next;

        } else {
            if (activeWidgetsList.indexOf(activeWidget) === -1)
                openWidgetInternal(activeWidget);

        }
    }
    onToggleWidget: (widgetId) => {
        toggleWidgetInternal(widgetId);
    }
    onOpenWidget: (widgetId) => {
        openWidgetInternal(widgetId);
    }

    Connections {
        function onValuesChanged() {
            appState.validateTrayWidgets();
        }

        target: appState.trayItems
    }

}
