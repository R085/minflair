import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Bar
import qs.Modules.Bar.Components
import "../../../../Core/Utils/FrameMotion.js" as FrameMotion
import "../../../../Core/Utils/HudLayer.js" as Hud
import "../../../../Core/Utils/toile_proto.js" as Proto

PanelWindow {
    id: root

    required property var notificationService
    property bool isShellReady: false
    property string activeBarStyle: "convex"
    // The cached settings are read asynchronously, so barStyle still holds its
    // "convex" default for the first frames. Require settingsLoaded so the
    // convex surface (content and mask) never flashes before the saved style
    // is known.
    readonly property bool isConvexMode: SettingsService.settingsLoaded && SettingsService.barConvexMode && !DisplayProfileService.gameModeActive
    readonly property bool isExiting: !isConvexMode
    property int barHeight: BarStyleConfig.barHeight("convex")
    property real animatedBarHeight: barHeight
    property int bezelSize: Constants.sizeXs
    // Hyprland's own path: its `fullscreen` event, then the mode query (HyprlandService).
    readonly property bool hyprFullscreen: (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen) ? HyprlandService.isTrueFullscreen : false
    // A real fullscreen window: from toile's event for a canvas window (its instant, its window's
    // time), else from Hyprland's path (ConvexFullscreenMotion).
    readonly property bool hasFullscreen: fsMotion.hidden
    // The frame's presence (1 shown, 0 gone for a real fullscreen window): the ONE progress the bar,
    // its capsules, the frame and the input mask all follow (FrameMotion), on the window's curve
    // (OutCubic) for the window's own time. The bar and the capsules slide up, the bands slide out
    // past the screen's edges with their rounded corners; nothing fades. Instant with the
    // animations off.
    readonly property real fsTransitionProg: fsMotion.progress
    readonly property int frameRadius: shellFrameContainer.innerRadius
    // How far up the bar goes (<= 0): its height, or the capsule's when that is taller, plus the
    // frame's inner radius; the frame's top edge stays glued to the base bar's bottom.
    readonly property real barShift: FrameMotion.barShift(Math.max(root.barHeight, barContainer.height), root.frameRadius, root.fsTransitionProg)
    readonly property real frameTop: FrameMotion.frameTop(root.barHeight, Math.max(root.barHeight, barContainer.height), root.frameRadius, root.fsTransitionProg)
    // The side and bottom bands' inner edges, from the screen's edges (input: never below 0).
    readonly property real bandInset: Math.max(0, FrameMotion.inset(root.bezelSize, root.frameRadius, root.fsTransitionProg))
    // toile's canvas is on this screen (both names known; never without toile).
    readonly property var toile: ToileService
    readonly property bool toileHere: toile.available && Proto.appliesToScreen(root.screen ? root.screen.name : "", toile.monitor)
    // The keyboard, exclusively: a drawer's focus widget (launcher, clipboard…), the start menu
    // (the dashboard: its search and its keyboard navigation), or the capsule's mini launcher
    // opened as a widget (its shortcut, its socket, a click: arrows, Enter, Escape; never when the
    // pointer merely unfolded it).
    readonly property bool needsFocus: root.isConvexMode && ((AppState.isFocusWidgetOpen && convexPanels.hasAnyDrawerOpen) || AppState.isWidgetOpen("dashboard") || AppState.isWidgetOpen("capsule"))
    // toile's minimap: the keyboard on demand while it shows (a click on it takes the keyboard,
    // a click on a window gives it back, which folds a held map; Escape, F, its menu), and the
    // grab only while its menu is open (never while it is merely held: under a seat grab toile
    // routes every canvas gesture natively).
    readonly property bool minimapKeyboard: root.isConvexMode && convexPanels.minimapWantsKeyboard && !root.needsFocus
    readonly property bool minimapGrab: root.isConvexMode && convexPanels.minimapWantsGrab && !root.needsFocus
    // Which of the HUD's layers owns the keyboard (HudFocus; HudLayer.js keyboardOwner): the panel
    // that opened last among those that take it, each in its own layer (the start menu's, the
    // drawer's), or this one (the capsule's mini launcher, the minimap); "" for none.
    readonly property string keyboardOwner: root.isConvexMode ? Hud.keyboardOwner(AppState.activeWidgetsList, {
        "focus": AppState.focusWidgets,
        "drawer": convexPanels.hasAnyDrawerOpen,
        "minimap": root.minimapKeyboard
    }) : ""
    // The layer that owns the keyboard, and whether the compositor gave it the keyboard yet.
    readonly property var keyboardLayer: root.keyboardOwner === "menu" ? convexPanels.menuLayer : (root.keyboardOwner === "drawer" ? convexPanels.drawerLayer : root)
    readonly property bool keyboardIn: root.keyboardLayer === root ? barContainer.Window.active : root.keyboardLayer.windowActive
    // Hyprland's shadows, which the single layer cast as one group: now each panel's layer casts its
    // own (the frame's and the bar's stay this layer's group).
    readonly property bool hudShadow: HyprlandService.hyprShadow && !DisplayProfileService.gameModeActive && (SystemInfoService.powerProfile !== "power-saver")
    readonly property color hudShadowColor: Qt.rgba(Theme.shadow.r, Theme.shadow.g, Theme.shadow.b, Theme.isDark ? 1 : Math.min(1, Theme.shadow.a * 1.6))
    // The capsule's panel is open as a peek and nothing else is open: only the capsule takes clicks.
    readonly property bool isPeekAlone: convexPanels.isConvexCenterOpen && !convexPanels.hasAnyPanelOpen && AppState.centerPeek
    // A panel is open (a sidebar, the drawer, the capsule's panel but for a peek alone): a click
    // beside it closes it.
    readonly property bool clickOutsideCloses: root.isConvexMode && (convexPanels.hasAnyPanelOpen || convexPanels.isConvexCenterOpen) && !root.isPeekAlone
    // The outside catcher is up: a panel is open, or the capsule's widget launcher (MOD + D, its
    // focus grab closed it on a click beside it, and still does: the catcher is in the grab).
    readonly property bool outsideUp: root.outsideLayered && (root.clickOutsideCloses || (root.isConvexMode && AppState.isWidgetOpen("capsule")))
    // The split HUD (perf audit n° 3), once Hyprland is seen to stack its layers in toile's
    // session's order (HudOrderCheck): the click beside an open panel is the outside catcher's
    // (its own layer, under this one), and this layer takes input only where its panels are. Until
    // then, and if the order is never right (Hyprland without toile's session and out of order),
    // this layer covers the screen while a panel is open, as before.
    readonly property bool outsideLayered: orderCheck.ordered

    function triggerStyleSwitch() {
        root.activeBarStyle = SettingsService.barStyle;
    }

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: keyboardOwner === "capsule" ? WlrKeyboardFocus.Exclusive : (keyboardOwner === "minimap" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None)
    focusable: keyboardOwner === "capsule" || keyboardOwner === "minimap"
    color: "transparent"
    onKeyboardOwnerChanged: HudFocus.claim(root.keyboardOwner)
    Component.onCompleted: {
        HudFocus.claim(root.keyboardOwner);
        activeBarStyle = SettingsService.barStyle;
        Qt.callLater(() => {
            isShellReady = true;
        });
    }
    onVisibleChanged: {
        if (visible && SettingsService.barStyle === "convex") {
            shellFrameContainer.enableTransitionAnim = false;
            root.activeBarStyle = "convex";
            barContainer.switchOpacity = 1;
            barContainer.scale = 1;
            convexBarTranslate.y = 0;
        }
    }

    Connections {
        function onSettingsLoadedChanged() {
            if (SettingsService.settingsLoaded)
                root.activeBarStyle = SettingsService.barStyle;

        }

        function onBarStyleChanged() {
            root.triggerStyleSwitch();
        }

        target: SettingsService
    }

    Process {
        id: slurpCheckProcess

        command: ["sh", "-c", "pidof slurp"]
        onExited: {
            if (exitCode !== 0) {
                if (AppState.activeWidget !== "")
                    AppState.activeWidget = "";

            }
        }
    }

    // One grab for the HUD: the drawer's focus widget, the start menu, the capsule's mini launcher,
    // or the minimap's menu (never both: an open drawer folds a map that is not pinned and closes
    // its menu). Its windows: the layer that owns the keyboard alone until it has the keyboard
    // (Hyprland gives a grab's keyboard to any one of its surfaces when the keyboard is elsewhere:
    // with several, it could be the catcher's), then also this one, the outside catcher and the
    // panels' layers. A click beside the panel is the catcher's own (it closes the panel), and
    // toile, seeing the grab accept the catcher, keeps a middle drag there for the view (the panel
    // stays open).
    HyprlandFocusGrab {
        id: surfaceFocusGrab

        // Once the keyboard's layer has its size: a grab that starts on a layer still 1 px across
        // enters the pointer there at a point outside it, and its panel never gets the hover of a
        // row born under a still pointer.
        active: (root.needsFocus && (root.keyboardLayer === root || root.keyboardLayer.sized)) || root.minimapGrab
        windows: root.keyboardIn ? [root.keyboardLayer, root, outsideLayer].concat(convexPanels.panelLayers.filter((w) => w !== root.keyboardLayer)) : [root.keyboardLayer]
        onCleared: {
            if (root.minimapGrab)
                convexPanels.minimapDismiss();
            else
                slurpCheckProcess.running = true;
        }
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    ConvexFullscreenMotion {
        id: fsMotion

        toileHere: root.toileHere
        toileFullscreen: root.toile.fullscreen
        toileMs: root.toile.fullscreenMs
        hyprFullscreen: root.hyprFullscreen
        animationsOn: Constants.durationFactor > 0
        fallbackMs: Constants.animUltraSlow
    }

    // Whether the split HUD's layers are in order (once, at load; a notice in toile's session if
    // they are not: its rules are missing).
    HudOrderCheck {
        id: orderCheck

        active: SettingsService.settingsLoaded
        lang: Constants.lang
        onNotice: (text) => OsdService.displayNotice(text, 4000)
    }

    // The outside catcher (`minflair-outside`, under every other layer of the HUD by toile's
    // rules): the screen while a panel is open, 1 x 1 without input otherwise. A left or right
    // click there closes the panels; the middle button does nothing (toile keeps a middle drag
    // there for the view, and the wheel and two fingers for the canvas). It draws nothing.
    HudLayer {
        id: outsideLayer

        readonly property var screenRect: ({
            "x": 0,
            "y": 0,
            "w": root.width,
            "h": root.height
        })

        layerName: Hud.OUTSIDE
        screen: root.screen
        edge: "top-left"
        envelope: root.outsideUp ? screenRect : null
        inputRect: envelope

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: AppState.closeAllWidgets()
        }

    }

    ConvexExclusions {
        hasFullscreen: root.hasFullscreen
        barHeight: root.barHeight
        bezelSize: root.bezelSize
        isExiting: root.isExiting
    }

    Item {
        id: unifiedShadowGroup

        anchors.fill: parent
        opacity: root.isConvexMode ? 1 : 0
        visible: root.isConvexMode || opacity > 0.001
        layer.enabled: root.hudShadow

        ConvexPanels {
            id: convexPanels

            z: 1
            anchors.fill: parent
            screen: root.screen
            contentOpacity: unifiedShadowGroup.opacity
            shadowOn: unifiedShadowGroup.layer.enabled
            shadowColor: root.hudShadowColor
            shadowBlurMax: HyprlandService.hyprShadowRange
            barHeight: root.barHeight
            bezelSize: root.bezelSize
            notificationService: root.notificationService
            minimapAllowed: root.isConvexMode && root.toileHere
            // A real fullscreen window: inert at once, it leaves with the frame, then folds.
            minimapFullscreen: root.hasFullscreen
            minimapPresence: root.fsTransitionProg
        }

        ConvexFrameBezel {
            id: shellFrameContainer

            z: 10
            hasFrame: true
            isShellReady: root.isShellReady
            barHeight: Math.round(root.animatedBarHeight)
            activeBarStyle: root.activeBarStyle
            bezelSize: root.bezelSize
            fsTransitionProg: root.fsTransitionProg
            frameTop: root.frameTop
        }

        Item {
            id: barContainer

            property QtObject activeItem: convexLoader.item
            property real switchOpacity: 1

            z: 20
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: (activeItem && (activeItem.centerHeight || 0) > root.barHeight) ? activeItem.centerHeight : root.barHeight
            transformOrigin: Item.Top
            opacity: switchOpacity
            visible: opacity > 0.01 && FrameMotion.shown(root.fsTransitionProg)
            transform: [
                Translate {
                    id: convexBarTranslate

                    y: 0
                },
                // A real fullscreen window: up and off the screen, with the frame's top edge.
                Translate {
                    y: root.barShift
                }
            ]

            Loader {
                id: convexLoader

                anchors.fill: parent
                active: true
                visible: true
                source: "ConvexBar.qml"
                onLoaded: {
                    if (item) {
                        item.notificationService = root.notificationService;
                        item.bandFilled = Qt.binding(() => {
                            return root.toileHere && root.toile.maximized;
                        });
                        item.mainPanelWidget = Qt.binding(() => {
                            return convexPanels.dashboardWidget;
                        });
                        item.controlCenterWidget = Qt.binding(() => {
                            return convexPanels.controlCenterWidget;
                        });
                        item.notificationsCenterWidget = Qt.binding(() => {
                            return convexPanels.notificationsCenterWidget;
                        });
                    }
                }
            }

        }

        Behavior on opacity {
            NumberAnimation {
                duration: Constants.animFast
                easing.type: Easing.OutCubic
            }

        }

        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: root.hudShadowColor
            blurMax: HyprlandService.hyprShadowRange
            shadowBlur: 1
            shadowVerticalOffset: 0
            shadowHorizontalOffset: 0
        }

    }

    // Resting the pointer at the top centre peeks the capsule's panel (AppState.peekCenter). A
    // direct child of the window (DwellZone's placement rule), above the bar so that a press on the
    // bar under it cancels the stay; passive, the bar keeps its clicks and its hover. Disabled over
    // a sidebar, a drawer or a fullscreen window. DwellZone re-arms only when the pointer leaves the
    // zone, also across a disable/enable: a peek that folds back, or a sidebar closed by keyboard,
    // under a still pointer never opens a peek before the pointer leaves and comes back. While the
    // capsule's panel is open the zone stays enabled and does nothing.
    ConvexPeekZone {
        z: 100
        capsuleWidth: notchRegion.cW
        dwellMs: ToileService.dwellMs
        enabled: root.isConvexMode && !root.hasFullscreen && !convexPanels.hasAnyPanelOpen
        onDwelled: {
            if (!convexPanels.isConvexCenterOpen)
                AppState.peekCenter();

        }
    }

    mask: Region {
        // Top border + Bar: where the base bar is drawn, moved with it.
        Region {
            x: 0
            y: 0
            width: root.isConvexMode ? root.width : 0
            height: root.isConvexMode ? Math.max(0, Math.round(root.frameTop)) : 0
        }

        // Left border
        Region {
            x: 0
            y: Math.max(0, Math.round(root.frameTop))
            width: root.isConvexMode ? Math.round(root.bandInset) : 0
            height: root.isConvexMode ? root.height : 0
        }

        // Right border
        Region {
            x: root.width - Math.round(root.bandInset)
            y: Math.max(0, Math.round(root.frameTop))
            width: root.isConvexMode ? Math.round(root.bandInset) : 0
            height: root.isConvexMode ? root.height : 0
        }

        // Bottom border
        Region {
            x: Math.round(root.bandInset)
            y: root.height - Math.round(root.bandInset)
            width: root.isConvexMode ? (root.width - 2 * Math.round(root.bandInset)) : 0
            height: root.isConvexMode ? Math.round(root.bandInset) : 0
        }

        // Active Panels Overlay (Full Screen for Clicks/Focus), when the outside catcher is not
        // used (outsideLayered). Not for a peek of the capsule's panel alone: then only the capsule
        // takes clicks, a click on a window reaches it. The panels' own layers take their input
        // there: cut out (wherever Hyprland stacks those layers then; nothing bound otherwise: a
        // change of this layer's mask is a new buffer of the whole layer).
        Region {
            id: overlayRegion

            property bool isActive: root.clickOutsideCloses && !root.outsideLayered

            x: 0
            y: 0
            width: isActive ? root.width : 0
            height: isActive ? root.height : 0

            Region {
                readonly property var r: Hud.localRegion(overlayRegion.isActive ? convexPanels.dashboardMask : null, ({ "x": 0, "y": 0 }), ({ "w": root.width, "h": root.height }))

                intersection: Intersection.Subtract
                x: r.x
                y: r.y
                width: r.w
                height: r.h
            }

            Region {
                readonly property var r: Hud.localRegion(overlayRegion.isActive ? convexPanels.rightMask : null, ({ "x": 0, "y": 0 }), ({ "w": root.width, "h": root.height }))

                intersection: Intersection.Subtract
                x: r.x
                y: r.y
                width: r.w
                height: r.h
            }

            Region {
                readonly property var r: Hud.localRegion(overlayRegion.isActive ? convexPanels.drawerMask : null, ({ "x": 0, "y": 0 }), ({ "w": root.width, "h": root.height }))

                intersection: Intersection.Subtract
                x: r.x
                y: r.y
                width: r.w
                height: r.h
            }

        }

        // Convex Center Notch Expanded Region (exact during a peek alone: a click beside the capsule
        // reaches the window there)
        Region {
            id: notchRegion

            readonly property int pad: root.isPeekAlone ? 0 : 8
            readonly property bool isConvexExpanded: root.activeBarStyle === "convex" && !root.hasFullscreen && barContainer.activeItem && (barContainer.activeItem.centerHeight > root.barHeight)
            readonly property real cX: (root.activeBarStyle === "convex" && barContainer.activeItem) ? (barContainer.activeItem.centerX || 0) : 0
            readonly property real cW: (root.activeBarStyle === "convex" && barContainer.activeItem) ? (barContainer.activeItem.centerWidth || 0) : 0
            readonly property real cH: (root.activeBarStyle === "convex" && barContainer.activeItem) ? (barContainer.activeItem.centerHeight || 0) : 0

            x: isConvexExpanded ? (cX - pad) : 0
            y: 0
            width: isConvexExpanded ? (cW + 2 * pad) : 0
            height: isConvexExpanded ? Math.max(0, cH + 2 * pad + Math.round(root.barShift)) : 0
        }

        // Notification bubbles under the notch: the band they cover at rest (whole pixels, rounded
        // outwards); nothing when there is none, the notch's panel is open, or a fullscreen window
        // hides the bar.
        Region {
            readonly property var bar: barContainer.activeItem
            readonly property var r: (root.isConvexMode && !root.hasFullscreen && bar && bar.bubbleMask) ? bar.bubbleMask : null

            x: r ? Math.floor(r.x) : 0
            y: r ? Math.floor(r.y) : 0
            width: r ? Math.ceil(r.w) + 1 : 0
            height: r ? Math.ceil(r.h) + 1 : 0
        }

        // A popup open in this layer (a select's list in the capsule's panel), which may spill past
        // its panel's edge. The panels' layers add their own (HudLayer).
        Region {
            readonly property var r: Hud.localRegion(root.isConvexMode ? HudPopups.unionIn(convexPanels.Window.window) : null, ({ "x": 0, "y": 0 }), ({ "w": root.width, "h": root.height }))

            x: r.x
            y: r.y
            width: r.w
            height: r.h
        }

        // toile's minimap: exactly the surface on every frame of its morph (the union of where it
        // started and where it goes, whole pixels rounded outwards; nothing when folded), so a click
        // in it never reaches the window under it and a click beside it reaches the canvas. Convex
        // mode only, like the bands: leaving it, the map folds at once and its regions go with it.
        Region {
            readonly property var r: root.isConvexMode ? convexPanels.minimapMask : null

            x: r ? r.x : 0
            y: r ? r.y : 0
            width: r ? r.w : 0
            height: r ? r.h : 0
        }

        // Its active corner, while toile's canvas is on this screen: 8 x 8 (inside the bands
        // already).
        Region {
            readonly property var r: root.isConvexMode ? convexPanels.minimapCorner : null

            x: r ? r.x : 0
            y: r ? r.y : 0
            width: r ? r.w : 0
            height: r ? r.h : 0
        }

    }

}
