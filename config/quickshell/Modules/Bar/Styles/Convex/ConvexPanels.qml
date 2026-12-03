import QtQuick
import Quickshell
import Quickshell.Io
import qs.Core
import qs.Core.Components
import qs.Core.Services
import Quickshell.Wayland
import qs.Modules.Bar.Styles.Convex
import qs.Modules.Dashboard
import "../../../Toile"
import "../../../../Core/Utils/HudLayer.js" as Hud

Item {
    id: root

    required property int barHeight
    required property int bezelSize
    required property var notificationService
    // The screen of the HUD (the layers' own), the convex style's fade, Hyprland's shadows (each
    // panel's layer casts its own: see ConvexDesktop).
    property var screen: null
    property real contentOpacity: 1
    property bool shadowOn: false
    // Hyprland's shadows may show (its setting): the margins hold them whatever the power profile or
    // game mode says now, so that a change while a panel shows never resizes its layer (review M4).
    property bool shadowPossible: shadowOn
    property color shadowColor: "black"
    property real shadowBlurMax: 0
    // toile's minimap (MinimapHost): may it show on this screen.
    property bool minimapAllowed: false
    // A full-size item of the screen on the frame's bottom band's layer (ConvexFrameBand), over the
    // map's: where the minimap's active corner lives (its own item below when null).
    property Item cornerParent: null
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
    // The shapes of the panels and the map that show ({x, y, w, h, path} each): the frame's bands cast
    // no shadow on them (decision 3: as under the single layer's group shadow).
    readonly property var silhouettes: [sidebarDashboard.silhouette, rightHost.silhouette, bottomDrawer.silhouette, minimapHost.silhouette].filter((s) => {
        return s !== null && s !== undefined;
    })
    // The popups open in the panels' and the map's layers, on the screen (their union), or null.
    readonly property var panelPopups: Hud.envelope([leftLayer.popupRect, rightLayer.popupRect, bottomDrawerLayer.popupRect, minimapLayer.popupRect], 0)
    // The panels' layers (the split HUD, perf audit n° 3): the start menu's, the right sidebar's,
    // the drawer's, for the focus grab; the one that holds a keyboard owner's panel (HudFocus).
    readonly property var panelLayers: [leftLayer, rightLayer, bottomDrawerLayer, minimapLayer]
    readonly property var menuLayer: leftLayer
    readonly property var mapLayer: minimapLayer
    readonly property var drawerLayer: bottomDrawerLayer
    // Around a panel: SurfaceEdge's light shadow (3 px, 4), and Hyprland's shadow's blur.
    readonly property real _margin: 4 + (root.shadowPossible ? root.shadowBlurMax : 0)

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

    // The minimap's active corner (8 x 8, on the frame's bottom band): its zone lives in that band's
    // layer (cornerParent), above the map's own (a full-size parent with nothing hoverable under it:
    // DwellZone's rule); here only without one.
    Item {
        id: minimapCornerZone

        anchors.fill: parent
    }

    // toile's minimap, out of the frame's bottom-right corner, in a Top layer of its own
    // (`minflair-minimap`, with the panels: under the bands, over the outside catcher; an open
    // sidebar or drawer folds a map that is not pinned). 1 px folded; while it shows, in toile's
    // session (which draws a layer resized while it shows unstretched: ToileService.hudResize) the
    // map's size (grown as it starts growing, shrunk once its resize is over), else the enlarged
    // map's size (it changes size while it shows: enlarged, reduced). Grown before its morph starts.
    // Its input is the map's mask; its keyboard on demand while it owns it.
    HudLayer {
        id: minimapLayer

        readonly property real screenW: root.screen ? root.screen.width : 0
        readonly property real screenH: root.screen ? root.screen.height : 0
        readonly property var size: minimapLayer.drawsResized ? minimapHost.reachSize : minimapHost.maxSize
        readonly property bool drawsResized: ToileService.hudResize

        layerName: "minflair-minimap"
        screen: root.screen
        edge: "bottom-right"
        envelope: minimapHost.layerShown ? Hud.envelope([{
            "x": minimapLayer.screenW - minimapLayer.size.w,
            "y": minimapLayer.screenH - minimapLayer.size.h,
            "w": minimapLayer.size.w,
            "h": minimapLayer.size.h
        }], root._margin) : null
        atRest: !minimapHost.layerShown || (minimapLayer.drawsResized && !minimapHost.resizing)
        inputRect: minimapHost.maskRegion
        focusKey: "minimap"
        focusMode: WlrKeyboardFocus.OnDemand
        contentOpacity: root.contentOpacity
        shadowOn: root.shadowOn
        shadowColor: root.shadowColor
        shadowBlurMax: root.shadowBlurMax

        MinimapHost {
            id: minimapHost

            anchors.fill: parent
            allowed: root.minimapAllowed
            fullscreen: root.minimapFullscreen
            presence: root.minimapPresence
            bezelSize: root.bezelSize
            blocked: root.hasAnyPanelOpen
            openGate: minimapLayer.sized
            cornerParent: root.cornerParent ? root.cornerParent : minimapCornerZone
        }

    }

    // The panels, each in its own Top layer under the frame (HudLayer; `minflair-panel-*`, ordered
    // by the layer rules: under the bands as before, over the outside catcher). A layer is 1 px
    // across while its panel is folded, and as large as its panel can get while it shows (a layer
    // resized while it shows would show its last frame stretched): it grows before the panel
    // starts its morph (openGate: the seed under the band, nothing seen yet) and shrinks once it is
    // folded. Its input is the panel's morph mask (and an open select's list).

    // Left Sidebar: Dashboard (the start menu, its keyboard while it owns it).
    HudLayer {
        id: leftLayer

        layerName: "minflair-panel-left"
        screen: root.screen
        edge: "left"
        envelope: sidebarDashboard._visible ? Hud.envelope([sidebarDashboard.openRect, {
            "x": 0,
            "y": 0,
            "w": sidebarDashboard.panelWidth,
            "h": 1
        }], root._margin) : null
        atRest: !sidebarDashboard._visible
        inputRect: sidebarDashboard.maskRect
        focusKey: "menu"
        contentOpacity: root.contentOpacity
        shadowOn: root.shadowOn
        shadowColor: root.shadowColor
        shadowBlurMax: root.shadowBlurMax

        Dashboard {
            id: sidebarDashboard

            anchors.fill: parent
            isOpen: AppState.isWidgetOpen("dashboard")
            openGate: leftLayer.sized
        }

    }

    // Unified Right Sidebar: Control Center, Notification Center & System Tray (its widest panel).
    HudLayer {
        id: rightLayer

        readonly property real screenW: root.screen ? root.screen.width : 0

        layerName: "minflair-panel-right"
        screen: root.screen
        edge: "right"
        envelope: rightHost._visible ? Hud.envelope([{
            "x": rightLayer.screenW - rightHost.maxPanelWidth,
            "y": 0,
            "w": rightHost.maxPanelWidth,
            "h": 1
        }, rightHost.maskRect], root._margin) : null
        atRest: !rightHost._visible
        inputRect: rightHost.maskRect
        contentOpacity: root.contentOpacity
        shadowOn: root.shadowOn
        shadowColor: root.shadowColor
        shadowBlurMax: root.shadowBlurMax

        ConvexRightHost {
            id: rightHost

            anchors.fill: parent
            notificationService: root.notificationService
            openGate: rightLayer.sized
        }

    }

    // Unified Bottom Drawer: Launcher, Clipboard, Wallpaper, Power Menu & Screen Capture. Full
    // size: it places itself on the bottom band and is born from it. Its layer is centred on the
    // bottom edge, as the drawer, and holds the largest its panel gets (its keyboard while it owns
    // it).
    HudLayer {
        id: bottomDrawerLayer

        readonly property real screenW: root.screen ? root.screen.width : 0
        readonly property real screenH: root.screen ? root.screen.height : 0

        // The largest any of its panels took this session, and the room of all five (Hud.DRAWER_ROOM).
        property var seen: ({
            "w": 0,
            "h": 0
        })
        readonly property var room: ({
            "w": Math.max(Hud.DRAWER_ROOM.w, bottomDrawerLayer.seen.w),
            "h": Math.max(Hud.DRAWER_ROOM.h, bottomDrawerLayer.seen.h)
        })

        layerName: "minflair-panel-bottom"
        screen: root.screen
        edge: "bottom-center"
        // Room for any of its panels for as long as the drawer shows, in every mode (decision 13): the
        // envelope of all five, centred on the bottom band, so a switch never resizes it while it shows
        // (a layer anchored at the bottom that grows while it shows has Qt draw its first buffer of the
        // new size with the former layout). Grown before the drawer's morph starts (openGate), 1 px
        // once folded.
        envelope: bottomDrawer._visible ? Hud.envelope([{
            "x": (bottomDrawerLayer.screenW - bottomDrawerLayer.room.w) / 2,
            "y": bottomDrawerLayer.screenH - root.bezelSize - bottomDrawerLayer.room.h,
            "w": bottomDrawerLayer.room.w,
            "h": bottomDrawerLayer.room.h + root.bezelSize
        }, bottomDrawer.maskRect], root._margin) : null
        atRest: !bottomDrawer._visible
        inputRect: bottomDrawer.maskRect
        focusKey: "drawer"
        contentOpacity: root.contentOpacity
        shadowOn: root.shadowOn
        shadowColor: root.shadowColor
        shadowBlurMax: root.shadowBlurMax

        ConvexBottomHost {
            id: bottomDrawer

            anchors.fill: parent
            bezelSize: root.bezelSize
            openGate: bottomDrawerLayer.sized
            layerReady: bottomDrawerLayer.ready
            onMaxOpenSizeChanged: {
                const m = bottomDrawer.maxOpenSize, r = bottomDrawerLayer.seen;
                if (m.w > r.w || m.h > r.h)
                    bottomDrawerLayer.seen = {
                    "w": Math.max(r.w, m.w),
                    "h": Math.max(r.h, m.h)
                };

            }
        }

    }

}
