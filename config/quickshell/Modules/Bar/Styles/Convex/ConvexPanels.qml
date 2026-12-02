import QtQuick
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Bar.Styles.Convex
import qs.Modules.Dashboard
import "../../../Toile"

Item {
    id: root

    required property int barHeight
    required property int bezelSize
    required property var notificationService
    // toile's minimap (MinimapHost): may it show on this screen.
    property bool minimapAllowed: false
    // A real fullscreen window, and the frame's presence (FrameMotion): the map leaves with it.
    property bool minimapFullscreen: false
    property real minimapPresence: 1
    // Its input regions, for ConvexDesktop's mask: {x, y, w, h} in whole pixels, or null.
    readonly property var minimapMask: minimapHost.maskRegion
    readonly property var minimapCorner: minimapHost.cornerRegion
    // The minimap wants the keyboard on demand (it shows) and a click-outside grab (its menu).
    readonly property bool minimapWantsKeyboard: minimapHost.wantsKeyboard
    readonly property bool minimapWantsGrab: minimapHost.wantsGrab

    // A click outside the window while the minimap's menu is open (the grab cleared): the menu
    // closes and a held map folds.
    function minimapDismiss() {
        minimapHost.dismiss();
    }
    property alias dashboardWidget: sidebarDashboard
    property alias controlCenterWidget: rightHost.controlCenterWidget
    property alias notificationsCenterWidget: rightHost.notificationsCenterWidget
    property alias activeTrayMenu: rightHost.activeTrayMenu
    readonly property bool hasAnySidebarOpen: (sidebarDashboard && (sidebarDashboard.isOpen || sidebarDashboard._visible)) || (rightHost && (rightHost.isOpen || rightHost._visible))
    readonly property bool hasAnyDrawerOpen: bottomDrawer && (bottomDrawer.isOpen || bottomDrawer._visible)
    readonly property bool hasAnyPanelOpen: hasAnyDrawerOpen || hasAnySidebarOpen
    readonly property bool isConvexCenterOpen: SettingsService.barConvexMode && AppState.openCenterWidget !== ""
    // Where the open panels take input ({x, y, w, h} of the screen, or null each): the start menu,
    // the right sidebar, the drawer.
    readonly property var dashboardMask: sidebarDashboard.maskRect
    readonly property var rightMask: rightHost.maskRect
    readonly property var drawerMask: bottomDrawer.maskRect

    anchors.fill: parent

    // Click outside to close any open panels/drawers. With the outside catcher (ConvexDesktop's
    // own layer, under this one), only the clicks in this layer's input regions come here: an empty
    // spot of the bar or a band.
    MouseArea {
        anchors.fill: parent
        // A left or right click (a two-finger tap) closes, as beside the panel; never the middle one.
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        enabled: root.hasAnyPanelOpen || root.isConvexCenterOpen
        onClicked: {
            AppState.closeAllWidgets();
        }
    }

    // toile's minimap, out of the frame's bottom-right corner. Here, below the sidebars and the
    // drawer, which take the screen when open (an open one folds a map that is not pinned).
    MinimapHost {
        id: minimapHost

        anchors.fill: parent
        allowed: root.minimapAllowed
        fullscreen: root.minimapFullscreen
        presence: root.minimapPresence
        bezelSize: root.bezelSize
        blocked: root.hasAnyPanelOpen
    }

    // Left Sidebar: Dashboard
    Dashboard {
        id: sidebarDashboard

        anchors.fill: parent
        isOpen: AppState.isWidgetOpen("dashboard")
    }

    // Unified Right Sidebar: Control Center, Notification Center & System Tray
    ConvexRightHost {
        id: rightHost

        anchors.fill: parent
        notificationService: root.notificationService
    }

    // Unified Bottom Drawer: Launcher, Clipboard, Wallpaper, Power Menu & Screen Capture. Full
    // size: it places itself on the bottom band and is born from it.
    ConvexBottomHost {
        id: bottomDrawer

        anchors.fill: parent
        bezelSize: root.bezelSize
    }

}
