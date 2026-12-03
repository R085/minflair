import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs.Core
import qs.Core.Components
import qs.Core.Services
import qs.Modules.Bar
import qs.Modules.Bar.Components
import "../../../../Core/Utils/FrameCurve.js" as FrameCurve
import "../../../../Core/Utils/FrameMotion.js" as FrameMotion
import "../../../../Core/Utils/HudLayer.js" as Hud
import "../../../../Core/Utils/toile_proto.js" as Proto

// The convex HUD's top band (split T6, perf audit n° 3): Minflair's `quickshell` Top layer, anchored
// to the top edge, as tall as what it holds (the frame's top with its inner corners, the bar, the
// capsule and its bubbles); the frame's other bands, the panels, the minimap and the outside catcher
// are Top layers of their own (ConvexFrameBand, ConvexPanels, HudLayer), stacked by toile's
// session's `order` rules (Minflair's windowrules HUD_LAYERS). In toile's session (its hello names
// `hud_resize`: it draws a layer resized while it shows unstretched) the band follows what it holds:
// it grows at once to where the capsule goes and shrinks once the capsule is still and the bubbles
// gone. Otherwise (Hyprland alone, an older toile), and until the layers are seen in order, it
// covers the screen as the single layer did (a resized layer would show a stretched frame).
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
    // drawer's, the minimap's), or this one (the capsule's mini launcher); "" for none.
    readonly property string keyboardOwner: root.isConvexMode ? Hud.keyboardOwner(AppState.activeWidgetsList, {
        "focus": AppState.focusWidgets,
        "drawer": convexPanels.hasAnyDrawerOpen,
        "minimap": root.minimapKeyboard
    }) : ""
    // The layer that owns the keyboard, and whether the compositor gave it the keyboard yet.
    readonly property var keyboardLayer: root.keyboardOwner === "menu" ? convexPanels.menuLayer : (root.keyboardOwner === "drawer" ? convexPanels.drawerLayer : (root.keyboardOwner === "minimap" ? convexPanels.mapLayer : root))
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
    // The focus grab (below), from settled states only (review M1): its inputs (the widgets open,
    // the keyboard's owner, its layer's size) change one after the other within one pass of the
    // bindings; read after it (Qt.callLater), never on a folded 1 px layer nor before the owner is
    // known. Wide (the bar, the catcher, the frame's and the panels' layers) once the keyboard's layer
    // has the keyboard, or once the grab has started (review M2: another client's Exclusive layer
    // may keep the keyboard; the catcher must still be in the grab), narrow again if the keyboard is
    // lost (the layer gets it back at the grab's refocus).
    // Once started for an owner, the grab holds while that owner keeps it (review M1: its layer
    // growing while it shows, a configure round trip not ready, never tears it down).
    readonly property bool _grabWanted: (root.needsFocus && root.keyboardOwner !== "" && ((root._grabOn && root.keyboardOwner === root._grabOwner) || root.keyboardLayer === root || root.keyboardLayer.ready)) || root.minimapGrab
    property bool _grabOn: false
    property bool _grabWide: false
    property string _grabOwner: ""

    function _syncGrab() {
        root._grabOn = root._grabWanted;
        root._grabOwner = root._grabOn ? root.keyboardOwner : "";
        if (!root._grabOn)
            root._grabWide = false;
        else if (!root._grabWide)
            root._widenLater();
    }

    // Wide one pass of the loop later: the narrow set has reached Hyprland and its refocus had its
    // chance (at the start, and again after the keyboard was lost: review M2, a foreign Exclusive
    // layer that takes it while the grab runs).
    function _widenLater() {
        Qt.callLater(() => {
            if (root._grabOn)
                root._grabWide = true;

        });
    }
    // The room a shadow takes past what casts it (Hyprland's: its blur, and the light edge's 4), as
    // soon as Hyprland's shadows may show (its setting; not the power profile nor game mode, which
    // would resize the frame's layers while they show: review M4).
    readonly property real shadowRoom: HyprlandService.hyprShadow ? HyprlandService.hyprShadowRange + 4 : 0
    // Where the frame's four layers meet (HudLayer.js frameCuts): this band down to `top`, the side
    // bands `side` wide between it and the bottom band, `bottom` high.
    readonly property var frameCuts: Hud.frameCuts({
        "bezel": root.bezelSize,
        "bar": root.barHeight,
        "radius": root.frameRadius,
        "overlap": FrameCurve.OVERLAP,
        "shadow": root.shadowRoom
    })
    readonly property real screenW: root.screen ? root.screen.width : 0
    readonly property real screenH: root.screen ? root.screen.height : 0
    // The band follows what it holds: toile draws it unstretched while it resizes, and the outside
    // catcher takes the clicks beside a panel (otherwise this layer covers the screen then).
    // Until the order check has answered (1.5 s after a start or a hot reload) the band keeps to what
    // it holds too (review M5: a hot reload or a toile reload otherwise sent it to the full screen and
    // back, the bar blinking out while the layer grew under the guard); it goes to the full screen only
    // once the order is seen wrong, or without toile's hook.
    readonly property bool bandFollows: ToileService.hudResize && (root.outsideLayered || !orderCheck.checked)
    readonly property bool _bandHeld: !orderCheck.checked
    // What the band holds ({x, y, w, h} of the screen), null when the convex style is gone.
    readonly property var bandEnvelope: {
        const full = {
            "x": 0,
            "y": 0,
            "w": root.screenW,
            "h": root.screenH
        };
        if (!root.isConvexMode && unifiedShadowGroup.opacity <= 0.001)
            return null;

        if (!root.bandFollows && !root._bandHeld)
            return full;

        const room = 4 + root.shadowRoom;
        let h = root.frameCuts.top;
        const bar = barContainer.activeItem;
        if (bar) {
            h = Math.max(h, (bar.centerReach || 0) + room);
            const b = bar.bubblesPresent ? bar.bubbleMask : null;
            if (b)
                h = Math.max(h, b.y + b.h + room);

        }
        const pop = HudPopups.unionIn(barContainer.Window.window);
        if (pop)
            h = Math.max(h, pop.y + pop.h);

        return {
            "x": 0,
            "y": 0,
            "w": root.screenW,
            "h": h
        };
    }
    // The panels' shapes that reach under the frame's top in this band, while it casts Hyprland's
    // shadow: its shadow is cut out there (bandShadowCut).
    readonly property var _bandCuts: {
        if (!root.hudShadow)
            return [];

        const y0 = Math.max(0, Math.round(root.frameTop)), y1 = root.height + root.shadowRoom;
        return convexPanels.silhouettes.filter((c) => {
            return c && c.y < y1 && c.y + c.h > y0;
        });
    }
    readonly property bool _bandCutting: root._bandCuts.length > 0
    // The band may shrink: the capsule is still and no bubble is on screen.
    readonly property bool bandAtRest: !barContainer.activeItem || (barContainer.activeItem.centerSettled !== false && !barContainer.activeItem.bubblesPresent)

    function triggerStyleSwitch() {
        root.activeBarStyle = SettingsService.barStyle;
    }

    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    implicitHeight: bandState.asked.h
    WlrLayershell.keyboardFocus: keyboardOwner === "capsule" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    focusable: keyboardOwner === "capsule"
    color: "transparent"
    onKeyboardOwnerChanged: {
        HudFocus.claim(root.keyboardOwner);
        Qt.callLater(root._syncGrab);
    }
    on_GrabWantedChanged: Qt.callLater(root._syncGrab)
    onKeyboardInChanged: {
        if (!root.keyboardIn && root._grabWide) {
            root._grabWide = false;
            root._widenLater();
        }
    }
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
        active: root._grabOn
        windows: (root.keyboardIn || root._grabWide) ? [root.keyboardLayer, root, outsideLayer, frameLeft, frameRight, frameBottom].concat(convexPanels.panelLayers.filter((w) => w !== root.keyboardLayer)) : [root.keyboardLayer]
        onCleared: {
            if (root.minimapGrab)
                convexPanels.minimapDismiss();
            else
                slurpCheckProcess.running = true;
        }
    }

    anchors {
        top: true
        left: true
        right: true
    }

    // The band's size: HudLayerState's rule (rounded up to 16, grown at once, shrunk at rest), at
    // its cut at rest, the screen while it does not follow.
    HudLayerState {
        id: bandState

        edge: "top"
        screenSize: ({
            "w": root.screenW,
            "h": root.screenH
        })
        envelope: root.bandEnvelope
        atRest: root.bandAtRest
        width: root.width
        height: root.height
        live: ToileService.hudResize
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
            "w": root.screenW,
            "h": root.screenH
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

    // The frame's side and bottom bands, each in its own layer (under this band, over the panels):
    // the frame's one path cut on frameCuts' lines, its shadow from a widened source.
    ConvexFrameBand {
        id: frameLeft

        side: "left"
        screen: root.screen
        cuts: root.frameCuts
        isShellReady: root.isShellReady
        barHeight: Math.round(root.animatedBarHeight)
        activeBarStyle: root.activeBarStyle
        bezelSize: root.bezelSize
        fsTransitionProg: root.fsTransitionProg
        frameTop: root.frameTop
        bandInset: root.isConvexMode ? root.bandInset : 0
        inputOn: root.isConvexMode && !root.outsideUp
        contentOpacity: unifiedShadowGroup.opacity
        folded: !root.isConvexMode && unifiedShadowGroup.opacity <= 0.001
        shadowOn: root.hudShadow
        shadowColor: root.hudShadowColor
        shadowBlurMax: HyprlandService.hyprShadowRange
        shadowRoom: root.shadowRoom
        silhouettes: root.hudShadow ? convexPanels.silhouettes : []
    }

    ConvexFrameBand {
        id: frameRight

        side: "right"
        screen: root.screen
        cuts: root.frameCuts
        isShellReady: root.isShellReady
        barHeight: Math.round(root.animatedBarHeight)
        activeBarStyle: root.activeBarStyle
        bezelSize: root.bezelSize
        fsTransitionProg: root.fsTransitionProg
        frameTop: root.frameTop
        bandInset: root.isConvexMode ? root.bandInset : 0
        inputOn: root.isConvexMode && !root.outsideUp
        contentOpacity: unifiedShadowGroup.opacity
        folded: !root.isConvexMode && unifiedShadowGroup.opacity <= 0.001
        shadowOn: root.hudShadow
        shadowColor: root.hudShadowColor
        shadowBlurMax: HyprlandService.hyprShadowRange
        shadowRoom: root.shadowRoom
        silhouettes: root.hudShadow ? convexPanels.silhouettes : []
    }

    // The bottom band, with the minimap's active corner (its zone lives here, over the map's layer).
    ConvexFrameBand {
        id: frameBottom

        side: "bottom"
        screen: root.screen
        cuts: root.frameCuts
        isShellReady: root.isShellReady
        barHeight: Math.round(root.animatedBarHeight)
        activeBarStyle: root.activeBarStyle
        bezelSize: root.bezelSize
        fsTransitionProg: root.fsTransitionProg
        frameTop: root.frameTop
        bandInset: root.isConvexMode ? root.bandInset : 0
        inputOn: root.isConvexMode && !root.outsideUp
        extraInput: root.isConvexMode ? convexPanels.minimapCorner : null
        contentOpacity: unifiedShadowGroup.opacity
        folded: !root.isConvexMode && unifiedShadowGroup.opacity <= 0.001
        shadowOn: root.hudShadow
        shadowColor: root.hudShadowColor
        shadowBlurMax: HyprlandService.hyprShadowRange
        shadowRoom: root.shadowRoom
        silhouettes: root.hudShadow ? convexPanels.silhouettes : []
    }

    // The side bands' boxes are theirs: while this band is taller than its cut (the capsule, the
    // bubbles; the screen when it does not follow) and casts Hyprland's shadow from the frame's whole
    // path, what it draws there is cut away (a pixel drawn by two layers would show its alpha twice).
    Item {
        id: bandShare

        visible: false
        width: root.width
        height: root.height
        layer.enabled: bandCut.layer.enabled

        Rectangle {
            width: parent.width
            height: Math.min(parent.height, root.frameCuts.top)
            color: "white"
        }

        Rectangle {
            x: root.frameCuts.side
            y: root.frameCuts.top
            width: Math.max(0, parent.width - 2 * root.frameCuts.side)
            height: Math.max(0, Math.min(parent.height, root.screenH - root.frameCuts.bottom) - root.frameCuts.top)
            color: "white"
        }

    }

    // This band's share of the frame and its shadow (bandShare): cut only while it is taller than its
    // cut with Hyprland's shadows on (without, the frame is cut at its line below: no shadow to keep).
    Item {
        id: bandCut

        anchors.fill: parent
        layer.enabled: root.hudShadow && root.height > root.frameCuts.top + 0.5
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: bandShare
            maskThresholdMin: 0.5
            maskSpreadAtMin: 0
        }

    // The band's shadow cut out where a panel's shape reaches under the frame's top (decision 3: its
    // shadow never falls on a panel, as under the single layer's group shadow); below the bar's base
    // the band holds only the frame and its shadow, drawn there plain again by bandFrameUnder.
    Item {
        id: bandShadowCut

        anchors.fill: parent
        layer.enabled: root._bandCutting
        layer.effect: MultiEffect {
            maskEnabled: true
            maskInverted: true
            maskSource: bandSilhouettes
            maskThresholdMin: 0.5
            maskSpreadAtMin: 0
        }

    Item {
        id: unifiedShadowGroup

        // Widened past the band's bottom by a shadow's room (the frame goes on there: near the cut, its
        // shadow is the whole frame's, as the side bands' is).
        x: 0
        y: 0
        width: root.width
        height: root.height + root.shadowRoom
        opacity: root.isConvexMode ? 1 : 0
        visible: root.isConvexMode || opacity > 0.001
        layer.enabled: root.hudShadow

        ConvexPanels {
            id: convexPanels

            z: 1
            anchors.fill: parent
            screen: root.screen
            cornerParent: frameBottom.screenItem
            contentOpacity: unifiedShadowGroup.opacity
            shadowOn: unifiedShadowGroup.layer.enabled
            shadowPossible: HyprlandService.hyprShadow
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

        // The frame's top (its inner corners), laid out on the screen: cut at its line without
        // Hyprland's shadows, whole with them (bandCut then cuts what the side bands draw).
        Item {
            z: 10
            width: parent.width
            height: root.hudShadow ? parent.height : Math.min(parent.height, root.frameCuts.top)
            clip: !root.hudShadow

            ConvexFrameBezel {
                id: shellFrameContainer

                anchors.fill: undefined
                width: root.screenW
                height: root.screenH
                hasFrame: true
                isShellReady: root.isShellReady
                barHeight: Math.round(root.animatedBarHeight)
                activeBarStyle: root.activeBarStyle
                bezelSize: root.bezelSize
                fsTransitionProg: root.fsTransitionProg
                frameTop: root.frameTop
            }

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

    }

    }

    // The frame plain where a panel's shape is, under the bar's base and above the frame's top cut.
    Item {
        anchors.fill: parent
        opacity: unifiedShadowGroup.opacity
        visible: root._bandCutting && opacity > 0.001
        layer.enabled: root._bandCutting
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: bandSilhouettes
            maskThresholdMin: 0.5
            maskSpreadAtMin: 0
        }

        Item {
            width: parent.width
            height: Math.min(parent.height, root.frameCuts.top)
            clip: true

            ConvexFrameBezel {
                anchors.fill: undefined
                width: root.screenW
                height: root.screenH
                hasFrame: true
                isShellReady: root.isShellReady
                barHeight: Math.round(root.animatedBarHeight)
                activeBarStyle: root.activeBarStyle
                bezelSize: root.bezelSize
                fsTransitionProg: root.fsTransitionProg
                frameTop: root.frameTop
            }

        }

    }

    // The panels' shapes that reach under the frame's top, below the bar's base (never the bar's own
    // pixels), in this layer's coordinates: the masks' source.
    Item {
        id: bandSilhouettes

        width: root.width
        height: root.height
        visible: false
        layer.enabled: root._bandCutting

        Item {
            y: Math.max(0, Math.round(root.frameTop))
            width: parent.width
            height: Math.max(0, parent.height - y)
            clip: true

            Repeater {
                // A fixed set of delegates, each bound to its entry (a new array on every frame of a morph
                // would destroy and rebuild them: review I1); at most the four hosts' shapes.
                model: 4

                Shape {
                    required property int index
                    readonly property var modelData: root._bandCuts[index] || null

                    x: modelData ? modelData.x : 0
                    y: modelData ? modelData.y - Math.max(0, Math.round(root.frameTop)) : 0
                    visible: modelData !== null
                    width: modelData ? Math.max(1, modelData.w) : 1
                    height: modelData ? Math.max(1, modelData.h) : 1
                    // Mask-only, changed on every frame of a morph: the cheap tessellation.
                    preferredRendererType: Shape.GeometryRenderer

                    ShapePath {
                        strokeWidth: -1
                        strokeColor: "transparent"
                        fillColor: "white"

                        PathSvg {
                            path: modelData ? modelData.path : ""
                        }

                    }

                }

            }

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

        // The side bands above the frame's top cut (their share in this band; below it, and the
        // bottom band, are the frame's own layers': ConvexFrameBand, with the minimap's corner).
        // Left border
        Region {
            x: 0
            y: Math.max(0, Math.round(root.frameTop))
            width: root.isConvexMode ? Math.round(root.bandInset) : 0
            height: root.isConvexMode ? Math.max(0, root.frameCuts.top - Math.max(0, Math.round(root.frameTop))) : 0
        }

        // Right border
        Region {
            x: root.width - Math.round(root.bandInset)
            y: Math.max(0, Math.round(root.frameTop))
            width: root.isConvexMode ? Math.round(root.bandInset) : 0
            height: root.isConvexMode ? Math.max(0, root.frameCuts.top - Math.max(0, Math.round(root.frameTop))) : 0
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

            // The minimap and the popups past a panel, in their own layers too (review M5).
            Region {
                readonly property var r: Hud.localRegion(overlayRegion.isActive ? convexPanels.minimapMask : null, ({ "x": 0, "y": 0 }), ({ "w": root.width, "h": root.height }))

                intersection: Intersection.Subtract
                x: r.x
                y: r.y
                width: r.w
                height: r.h
            }

            Region {
                readonly property var r: Hud.localRegion(overlayRegion.isActive ? convexPanels.panelPopups : null, ({ "x": 0, "y": 0 }), ({ "w": root.width, "h": root.height }))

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

    }

}
