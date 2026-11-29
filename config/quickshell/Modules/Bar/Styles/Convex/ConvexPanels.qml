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
    // toile's minimap (MinimapHost): may it show on this screen, is the frame melted around an
    // anchored window, and the frame bands' live thickness (0..1 of bezelSize).
    property bool minimapAllowed: false
    property bool frameMelted: false
    property real bezelProg: 1
    // Its input regions, for ConvexDesktop's mask: {x, y, w, h} in whole pixels, or null.
    readonly property var minimapMask: minimapHost.maskRegion
    readonly property var minimapCorner: minimapHost.cornerRegion
    property alias dashboardWidget: sidebarDashboard
    property alias controlCenterWidget: rightHost.controlCenterWidget
    property alias notificationsCenterWidget: rightHost.notificationsCenterWidget
    property alias activeTrayMenu: rightHost.activeTrayMenu
    readonly property bool hasAnySidebarOpen: (sidebarDashboard && (sidebarDashboard.isOpen || sidebarDashboard._visible)) || (rightHost && (rightHost.isOpen || rightHost._visible))
    readonly property bool hasAnyDrawerOpen: bottomDrawer && (bottomDrawer.isOpen || bottomDrawer._visible)
    readonly property bool hasAnyPanelOpen: hasAnyDrawerOpen || hasAnySidebarOpen
    readonly property bool isConvexCenterOpen: SettingsService.barConvexMode && AppState.openCenterWidget !== ""

    anchors.fill: parent

    // Click outside to close any open panels/drawers
    MouseArea {
        anchors.fill: parent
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
        frameMelted: root.frameMelted
        bezelProg: root.bezelProg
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

    // Unified Bottom Drawer: Launcher, Clipboard, Wallpaper, Power Menu & Screen Capture
    ConvexBottomHost {
        id: bottomDrawer

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.bezelSize
    }

}
