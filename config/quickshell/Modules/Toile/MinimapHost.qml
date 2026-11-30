pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.Core
import qs.Core.Services
import "../../Core/Components"
import "minimap.js" as Mini

// toile's minimap in the convex frame (design §3): a MorphSurface born from the frame's inner
// bottom-right corner (a bezelSize square, radius Constants.size2Xl), whose content is the
// 288 x 180 map (Minimap.qml). The corner swells and becomes the map; it folds back into it.
//
// Placement: full size in ConvexPanels, right after its click-outside MouseArea, so below the
// sidebars and the drawer (they take the screen when open). The DwellZone's HoverHandler lives on
// this item (DwellZone's rule: a full-size parent with nothing hoverable beneath it).
//
// Shows only while `allowed`: toile's canvas is on this screen (ToileService.available and
// appliesToScreen), convex mode, no fullscreen window. Otherwise it folds AT ONCE (no morph over
// what now owns the screen), the corner is inert and nothing reaches the mask: fail closed.
//
// When it shows (Mini.nextMode):
// - peek: the pointer rests 400 ms in the corner (8 x 8); it folds 400 ms after the pointer left the
//   map and the corner, never during a drag on it;
// - overview: shown while toile's overview is on (`overview,1`), folds at `overview,0` unless
//   hovered (then a peek) or pinned;
// - flash: a change of place to n > 0 shows a closed map for 1.2 s (then a peek if hovered);
// - pinned: `hud,minimap` (MOD + X in toile) toggles pinned / closed; the map's menu pins and
//   unpins it too;
// - held: a peek or a flash the map was used in (a camera move, a pin moved or forgotten, its
//   menu, its size): it stays until a click elsewhere or Escape (`dismiss()`), MOD + X, or a
//   sidebar or drawer. Opened by the overview, the map keeps the overview's rule.
// A sidebar or drawer that opens folds it, unless pinned.
//
// Keyboard: only while `wantsFocus` (held, or its menu open). ConvexDesktop then takes a focus
// grab on its window (a click outside it calls dismiss()) and the keyboard on demand; the map
// reads Escape (the menu, then the map), F (enlarge / reduce) and the Menu key. Never otherwise.
//
// Size: `large` enlarges the map to Mini.largeSize of the screen, anchored at the corner, and back
// (the map, the menu and the F key ask). The map's size is animated (OutQuint over
// animExpressive growing, OutCubic over animNormal shrinking) and the surface follows it live,
// so the frame's corner swells and shrinks with it; the mask is, while it runs, the larger of both
// sizes. Back to the normal size once folded.
//
// Look: the frame's colour under the whole surface; the map draws its softer gridded panel inside
// a band as thick as the frame's. Where the map meets the bands (its top-right and bottom-left
// corners), two concave flares join it to them with the top capsule's curve (ConvexShape: 18
// along the band, 16 across it); they grow with the morph. Drawn only, never in the mask.
//
// toile's channel: shown -> ToileService.watch(true), hidden -> watch(false) (reference-counted;
// the service renews the lease while watched). The scene: the service's first watch(true) asks
// for it, and the service asks again on every `scene,<serial>` and every rest `view` while
// watched (single-flight). Asking here too would double each request, so the host does not.
// Nothing at rest: closed, no watch, no request, no timer (the two one-shots below run only in a
// peek with the pointer away, or during a flash).
//
// Input mask (ConvexDesktop): `maskRegion` is the MorphSurface's mask (the union of where the
// morph started and where it goes, so every frame lies inside it; nothing when folded) in whole
// pixels rounded outwards, while allowed only; `cornerRegion` the active corner while allowed. A
// click in the map is the HUD's and never reaches the window under it; a click outside reaches
// the canvas. `moving` follows toile's moving `view` events and its rest (ToileService.viewMoved
// / viewRest), never a mere change of the property (a hello replay).
Item {
    id: root

    // ---- inputs (ConvexPanels)
    property bool allowed: false
    property int bezelSize: Constants.sizeXs
    property bool blocked: false            // a sidebar or drawer is open

    // ---- outputs
    // Off at once when the map is denied (the fold is then instant too): the mask never outlives
    // the visible map, leaving convex mode or under a fullscreen window.
    readonly property var maskRegion: Mini.liveRegion(root.resizing ? Mini.resizeMask(surface.maskRect, root.width - root.bezelSize, root.height - root.bezelSize, root._sizeFrom.w, root._sizeFrom.h, root._mapW0, root._mapH0) : surface.maskRect, root.allowed)
    readonly property var cornerRegion: root.allowed ? Mini.cornerRect(root.width, root.height) : null
    property string mode: "closed"
    readonly property var map: surface.currentItem
    readonly property bool hovered: zone.hovered || (root.map !== null && root.map.hovered === true)
    readonly property bool dragging: root.map !== null && root.map.dragging === true
    readonly property bool menuOpen: root.map !== null && root.map.menuOpen === true
    // The keyboard and a click-outside grab are wanted (ConvexDesktop): held, or the menu open.
    readonly property bool wantsFocus: root.allowed && root.mode !== "closed" && (root.mode === "held" || root.menuOpen)
    property bool large: false
    readonly property bool resizing: sizeAnimW.running || sizeAnimH.running

    // ---- private
    property var _cam: ({ x: 0, y: 0, zoom: 1, w: 0, h: 0 })
    property bool _moving: false
    property bool _watching: false
    property bool _settled: false           // a change of place after the first state flashes
    readonly property bool _leaveWanted: root.mode === "peek" && !root.hovered && !root.dragging
    readonly property var _largeSize: Mini.largeSize(root.width, root.height)
    // The map's size: its target (_mapW0/_mapH0) and the animated one the map takes.
    readonly property real _mapW0: root.large ? root._largeSize.w : Mini.MAP_W
    readonly property real _mapH0: root.large ? root._largeSize.h : Mini.MAP_H
    property real _mapW: root._mapW0
    property real _mapH: root._mapH0
    property var _sizeFrom: ({ w: Mini.MAP_W, h: Mini.MAP_H })
    property int _sizeMs: 0
    property int _sizeEasing: Easing.OutQuint
    readonly property bool _drawn: surface.busy || surface.settledKey !== ""
    readonly property real _flare: Mini.flareGrowth(surface.width, surface.height, root.bezelSize, root.bezelSize)

    function step(ev) {
        root.mode = Mini.nextMode(root.mode, ev, { hovered: root.hovered, blocked: root.blocked });
    }

    // A click outside the shell's window (the focus grab cleared), or Escape: the menu closes,
    // a held map folds. A pinned map or the overview's stays.
    function dismiss() {
        if (root.map !== null)
            root.map.closeMenu();
        root.step("dismiss");
    }

    // Enlarge or reduce, animated while the map shows (instant when folded or animations off).
    function setLarge(on) {
        if (on === root.large)
            return;
        root._sizeFrom = { w: root._mapW, h: root._mapH };
        const animate = root._drawn && Mini.morphAnimates(Constants.durationFactor, root.allowed);
        root._sizeMs = animate ? (on ? Constants.animExpressive : Constants.animNormal) : 0;
        root._sizeEasing = on ? Easing.OutQuint : Easing.OutCubic;
        root.large = on;
    }

    function _used() {
        root.step("used");
    }

    // Folded: the next opening is at the normal size.
    function _foldedCheck() {
        if (!surface.busy && surface.settledKey === "" && root.large)
            root.setLarge(false);
    }

    function _syncWatch() {
        const want = root.mode !== "closed" && root.allowed;
        if (want === root._watching)
            return;
        root._watching = want;
        if (want) {
            root._moving = false;
            root._cam = ToileService.view;
        }
        ToileService.watch(want);
    }

    onModeChanged: {
        if (root.mode !== "flash")
            flashTimer.stop();
        if (root.mode === "closed" && root.map !== null)
            root.map.closeMenu();
        root._syncWatch();
    }
    onWantsFocusChanged: {
        // The menu takes the keyboard itself; a held map gives it to the map (Escape, F).
        if (root.wantsFocus && root.map !== null && !root.menuOpen)
            root.map.forceActiveFocus();
    }
    onAllowedChanged: {
        if (!root.allowed)
            root.step("deny");
        root._syncWatch();
    }
    onBlockedChanged: {
        if (root.blocked)
            root.step("block");
    }
    on_LeaveWantedChanged: {
        if (root._leaveWanted)
            leaveTimer.restart();
        else
            leaveTimer.stop();
    }
    Component.onCompleted: root._settled = ToileService.available
    Component.onDestruction: {
        if (root._watching) {
            root._watching = false;
            ToileService.watch(false);
        }
    }

    Connections {
        function onViewChanged() {
            if (root._watching)
                root._cam = ToileService.view;
        }

        // Motion comes from `view` events only: a hello replay changes the view without a rest.
        function onViewMoved() {
            if (root._watching)
                root._moving = true;
        }

        function onViewRest() {
            root._moving = false;
        }

        function onSceneChanged() {
            // The scene's view is the camera when it was read; a view event is newer while moving.
            const s = ToileService.scene;
            if (root._watching && s && !root._moving)
                root._cam = s.view;
        }

        function onHudCommand(what) {
            if (what === "minimap" && root.allowed)
                root.step("toggle");
        }

        function onOverviewChanged() {
            if (root.allowed)
                root.step(ToileService.overview ? "overview1" : "overview0");
        }

        function onCurrentPlaceChanged() {
            if (!root.allowed || !root._settled || ToileService.currentPlace <= 0)
                return;
            root.step("place");
            if (root.mode === "flash")
                flashTimer.restart();
        }

        function onAvailableChanged() {
            // The hello that brings toile also brings its current place: not a change to show.
            if (ToileService.available)
                Qt.callLater(() => {
                    root._settled = ToileService.available;
                });
            else
                root._settled = false;
        }

        target: ToileService
    }

    MorphSurface {
        id: surface

        seed: Mini.seedRect(root.width, root.height, root.bezelSize, root.bezelSize, Constants.size2Xl)
        contentKey: root.mode !== "closed" && root.allowed ? "minimap" : ""
        sources: ({
            "minimap": mapComponent
        })
        anchorCorner: Qt.BottomRightCorner
        openRadius: Constants.size2Xl
        openDuration: Constants.animExpressive
        closeDuration: Constants.animNormal
        // Denied (convex mode left, a fullscreen window, toile gone): folded at once, no morph
        // over what now owns the screen.
        animationsOn: Mini.morphAnimates(Constants.durationFactor, root.allowed)

        onBusyChanged: root._foldedCheck()
        onSettledKeyChanged: root._foldedCheck()

        // The frame thickening in its corner: the frame's colour, only the inner corner rounded
        // (the others lie against the bands). Nothing drawn when folded.
        Rectangle {
            anchors.fill: parent
            visible: root._drawn
            color: Theme.bg
            topLeftRadius: surface.radius
        }
    }

    // The flares where the map meets the right band (above its top-right corner) and the bottom
    // band (left of its bottom-left corner): the top capsule's concave curve (ConvexShape), from
    // the band to the map's edge. Fixed paths, grown by `scale` with the morph.
    Shape {
        id: flareRight

        objectName: "minimapFlareRight"
        visible: root._drawn && root._flare > 0
        x: surface.x + surface.width - Mini.FLARE_H
        y: surface.y - Mini.FLARE_W
        width: Mini.FLARE_H
        height: Mini.FLARE_W
        scale: root._flare
        transformOrigin: Item.BottomRight
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillColor: Theme.bg

            PathSvg {
                // Band point (16, 0) down the band to the corner, along the map's top edge to
                // (0, 18), and the curve back up to the band.
                path: {
                    const w = Mini.FLARE_H;
                    const h = Mini.FLARE_W;
                    return `M ${w} 0 L ${w} ${h} L 0 ${h} C ${w * 0.55} ${h}, ${w} ${h * 0.55}, ${w} 0 Z`;
                }
            }
        }
    }

    Shape {
        id: flareBottom

        objectName: "minimapFlareBottom"
        visible: root._drawn && root._flare > 0
        x: surface.x - Mini.FLARE_W
        y: surface.y + surface.height - Mini.FLARE_H
        width: Mini.FLARE_W
        height: Mini.FLARE_H
        scale: root._flare
        transformOrigin: Item.BottomRight
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillColor: Theme.bg

            PathSvg {
                // Band point (0, 16) along the band to the corner, up the map's left edge to
                // (18, 0), and the curve back down to the band.
                path: {
                    const w = Mini.FLARE_W;
                    const h = Mini.FLARE_H;
                    return `M 0 ${h} L ${w} ${h} L ${w} 0 C ${w} ${h * 0.55}, ${w * 0.55} ${h}, 0 ${h} Z`;
                }
            }
        }
    }

    Component {
        id: mapComponent

        Minimap {
            id: mapItem

            enabled: root.mode !== "closed" && root.allowed
            implicitWidth: root._mapW
            implicitHeight: root._mapH
            resizing: root.resizing
            large: root.large
            pinned: root.mode === "pinned"
            frameInset: root.bezelSize
            panelRadius: Math.max(0, Constants.size2Xl - root.bezelSize)
            panelColor: Qt.tint(Theme.bg, Theme.bgSecondary)
            gridColor: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)
            menuColor: Theme.bg
            scene: ToileService.scene
            view: root._cam
            currentPlace: ToileService.currentPlace
            moving: root._moving
            animMs: Constants.animNormal
            windowColor: Theme.bgSecondary
            borderColor: Theme.border
            accentColor: Theme.accent
            fgColor: Theme.fg
            mutedColor: Theme.muted
            pinTextColor: Theme.opaqueBg
            fontFamily: Constants.fontFamily
            // Every request from the map is a use: a peek or a flash is then held.
            onCenterRequested: (cx, cy, glide) => {
                ToileService.center(cx, cy, glide);
                root._used();
            }
            onZoomRequested: (f, cx, cy) => {
                ToileService.zoom(f, cx, cy);
                root._used();
            }
            onGotoRequested: (n) => {
                ToileService.gotoPlace(n);
                root._used();
            }
            // The callback runs in every case, a refusal before sending included.
            onPlaceMoveRequested: (n, cx, cy) => {
                ToileService.movePlace(n, cx, cy, (ok) => mapItem.placeMoveDone(ok));
                root._used();
            }
            onForgetRequested: (n) => {
                ToileService.forgetPlace(n);
                root._used();
            }
            onMenuOpened: root._used()
            onLargeToggleRequested: {
                root.setLarge(!root.large);
                root._used();
            }
            onPinToggleRequested: root.step(root.mode === "pinned" ? "unpin" : "pin")
            onDismissRequested: root.dismiss()
        }
    }

    // The active corner. Above the map (a MouseArea above a DwellZone would take presses first).
    DwellZone {
        id: zone

        readonly property var corner: Mini.cornerRect(root.width, root.height)

        z: 2
        x: zone.corner.x
        y: zone.corner.y
        width: zone.corner.w
        height: zone.corner.h
        dwellMs: ToileService.dwellMs
        enabled: root.allowed && !root.blocked
        onDwelled: root.step("dwell")
    }

    // The map's size: animated with the durations setLarge chose.
    Behavior on _mapW {
        NumberAnimation {
            id: sizeAnimW

            duration: root._sizeMs
            easing.type: root._sizeEasing
        }
    }

    Behavior on _mapH {
        NumberAnimation {
            id: sizeAnimH

            duration: root._sizeMs
            easing.type: root._sizeEasing
        }
    }

    Timer {
        id: leaveTimer

        interval: Mini.LEAVE_MS
        repeat: false
        onTriggered: root.step("leave")
    }

    Timer {
        id: flashTimer

        interval: Mini.FLASH_MS
        repeat: false
        onTriggered: root.step("flashEnd")
    }
}
