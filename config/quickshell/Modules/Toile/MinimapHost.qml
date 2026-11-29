pragma ComponentBehavior: Bound
import QtQuick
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
// - peek: the pointer rests 400 ms in the corner (8 x 8, 2 x 2 when the frame is melted around an
//   anchored window); it folds 400 ms after the pointer left the map and the corner, never
//   during a drag on it;
// - overview: shown while toile's overview is on (`overview,1`), folds at `overview,0` unless
//   hovered (then a peek) or pinned;
// - flash: a change of place to n > 0 shows a closed map for 1.2 s (then a peek if hovered);
// - pinned: `hud,minimap` (MOD + X in toile) toggles pinned / closed.
// A sidebar or drawer that opens folds it, unless pinned.
//
// Never keyboard focus, so no Escape (a departure from design §3.1, which closes a pinned map
// with Escape and cancels a pin drag with it): MOD + X closes it, a right click or a release off
// the map cancels a pin drag.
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
    property bool toileOpen: false          // ConvexDesktop.toileOpen: the frame is melted
    property real bezelProg: 1
    property int bezelSize: Constants.sizeXs
    property bool blocked: false            // a sidebar or drawer is open

    // ---- outputs
    // Off at once when the map is denied (the fold is then instant too): the mask never outlives
    // the visible map, leaving convex mode or under a fullscreen window.
    readonly property var maskRegion: Mini.liveRegion(surface.maskRect, root.allowed)
    readonly property var cornerRegion: root.allowed ? Mini.cornerRect(root.width, root.height, root.toileOpen) : null
    property string mode: "closed"
    readonly property var map: surface.currentItem
    readonly property bool hovered: zone.hovered || (root.map !== null && root.map.hovered === true)
    readonly property bool dragging: root.map !== null && root.map.dragging === true

    // ---- private
    property var _cam: ({ x: 0, y: 0, zoom: 1, w: 0, h: 0 })
    property bool _moving: false
    property bool _watching: false
    property bool _settled: false           // a change of place after the first state flashes
    readonly property bool _leaveWanted: root.mode === "peek" && !root.hovered && !root.dragging

    function step(ev) {
        root.mode = Mini.nextMode(root.mode, ev, { hovered: root.hovered, blocked: root.blocked });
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
        root._syncWatch();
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

        seed: Mini.seedRect(root.width, root.height, root.bezelSize * root.bezelProg, root.bezelSize, Constants.size2Xl)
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

        // The frame thickening in its corner: the frame's colour, only the inner corner rounded
        // (the others lie against the bands). Nothing drawn when folded.
        Rectangle {
            anchors.fill: parent
            visible: surface.busy || surface.settledKey !== ""
            color: Theme.bg
            topLeftRadius: surface.radius
        }
    }

    Component {
        id: mapComponent

        Minimap {
            id: mapItem

            enabled: root.mode !== "closed" && root.allowed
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
            onCenterRequested: (cx, cy, glide) => ToileService.center(cx, cy, glide)
            onZoomRequested: (f, cx, cy) => ToileService.zoom(f, cx, cy)
            onGotoRequested: (n) => ToileService.gotoPlace(n)
            // The callback runs in every case, a refusal before sending included.
            onPlaceMoveRequested: (n, cx, cy) => ToileService.movePlace(n, cx, cy, (ok) => mapItem.placeMoveDone(ok))
        }
    }

    // The active corner. Above the map (a MouseArea above a DwellZone would take presses first).
    DwellZone {
        id: zone

        readonly property var corner: Mini.cornerRect(root.width, root.height, root.toileOpen)

        z: 2
        x: zone.corner.x
        y: zone.corner.y
        width: zone.corner.w
        height: zone.corner.h
        dwellMs: ToileService.dwellMs
        enabled: root.allowed && !root.blocked
        onDwelled: root.step("dwell")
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
