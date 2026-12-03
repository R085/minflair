pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import qs.Core
import qs.Core.Services
import "../../Core/Components"
import "../../Core/Utils/FrameMotion.js" as FrameMotion
import "minimap.js" as Mini

// toile's minimap in the convex frame (design §3): a MorphSurface born from the frame's inner
// bottom-right corner (a bezelSize square, radius Constants.frameRadius), whose content is the
// 288 x 180 map (Minimap.qml). The corner swells and becomes the map; it folds back into it.
//
// Placement: full size in ConvexPanels, right after its click-outside MouseArea, so below the
// sidebars and the drawer (they take the screen when open). The DwellZone's HoverHandler lives on
// this item (DwellZone's rule: a full-size parent with nothing hoverable beneath it).
//
// Shows only while `allowed`: toile's canvas is on this screen (ToileService.available and
// appliesToScreen), convex mode. Otherwise it folds AT ONCE (no morph over what now owns the
// screen), the corner is inert and nothing reaches the mask: fail closed.
//
// A real fullscreen window (`fullscreen`): inert at once (no mask, no corner, no keyboard, no grab,
// no lease, its menu closed), but still drawn while the frame leaves: it rides the frame's
// presence (`presence`, ConvexDesktop's FrameMotion progress, 1 shown, 0 gone), glued to the right
// band and sliding down past the screen's bottom edge as the bar slides up past its top (its
// height, the band and the frame's radius). Once the frame is gone it folds at once, unseen. With
// the animations off the presence is 0 at once: it folds at once.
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
//   menu, its size): it stays until a click elsewhere, Escape, MOD + X, or a sidebar or drawer.
//   Opened by the overview, the map keeps the overview's rule.
// A sidebar or drawer that opens folds it (and closes its menu), unless pinned.
//
// A held map takes NO grab: under a Hyprland seat grab toile routes every gesture natively (no
// pan, swipe, pinch or MOD drag on the canvas), keeps the keyboard in the shell and eats the
// releasing click. It learns of a click elsewhere from what the click causes (Mini.dismissOn):
// - the shell's window loses the keyboard. While the map shows, ConvexDesktop gives the window
//   the keyboard on demand (`wantsKeyboard`), so a click on the map takes it and a click on a
//   window takes it back (`windowActive`, the window's Window.active);
// - Hyprland focuses a window (HyprlandService.windowActivated), when the shell never had the
//   keyboard (a map used by its wheel or a pinch only);
// - toile's camera moves and the map did not ask (a pan, a swipe, a pinch on the canvas);
// - toile saw a press go to no layer surface (`toile>>press`: a window, the active one included,
//   the empty canvas, the frame's band). Leased from toile only while the map is held
//   (ToileService.presses, which renews the 60 s lease and sends `presses 0` at the fold).
// None counts with the pointer on the map or a drag on it, nor (but the keyboard's loss) during
// a camera motion the map started. Only the open menu, a short-lived popup, takes a grab
// (`wantsGrab`, one per window in ConvexDesktop): a click outside it calls dismiss().
//
// Keyboard (when the window has it): the map reads Escape (the menu, then the map), F (enlarge /
// reduce) and the Menu key.
//
// Size: `large` enlarges the map to Mini.largeSize of the screen, anchored at the corner, and back
// (the map, the menu and the F key ask). The map's size is animated (OutQuint over
// animExpressive growing, OutCubic over animNormal shrinking) and the surface follows it live,
// so the frame's corner swells and shrinks with it; the mask is, while it runs, the larger of both
// sizes. Back to the normal size once folded.
//
// Look: the frame's colour under the whole surface; the map draws its softer gridded panel inside
// a band as thick as the frame's. Where the map meets the bands (its top-right and bottom-left
// corners), two concave flares join it to them with the frame's flare (Constants.frameFlare, the
// sidebars' and the drawer's: a quarter circle); they grow with the morph. Its open corner is the
// frame's radius (Constants.frameRadius, the windows' one), its panel's concentric inside the
// band. Drawn only, never in the mask.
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
// pixels rounded outwards, while live only; `cornerRegion` the active corner while live. A
// click in the map is the HUD's and never reaches the window under it; a click outside reaches
// the canvas. `moving` follows toile's moving `view` events and its rest (ToileService.viewMoved
// / viewRest), never a mere change of the property (a hello replay).
Item {
    id: root

    // ---- inputs (ConvexPanels)
    property bool allowed: false
    property bool fullscreen: false         // a real fullscreen window: the map leaves with the frame
    property real presence: 1               // the frame's presence (FrameMotion), 1 shown, 0 gone
    property int bezelSize: Constants.sizeXs
    property bool blocked: false            // a sidebar or drawer is open
    // The split HUD (perf audit n° 3): the map draws in a layer of its own (ConvexPanels), as large
    // as the enlarged map while it shows (`layerShown`, `maxSize`) and 1 px folded. `openGate`: that
    // layer has its size (a layer resized while it shows would show its last frame stretched), the
    // morph may start; closing never waits. `cornerParent`: a full-size item of the window that
    // takes the active corner (the frame's band, above the map's layer), where the corner's zone
    // lives; this item when null.
    property bool openGate: true
    property Item cornerParent: null

    // ---- outputs
    // Off at once when the map is denied (the fold is then instant too): the mask never outlives
    // the visible map, leaving convex mode or under a fullscreen window.
    readonly property var maskRegion: Mini.liveRegion(root.resizing ? Mini.resizeMask(surface.maskRect, root.width - root.bezelSize, root.height - root.bezelSize, root._sizeFrom.w, root._sizeFrom.h, root._mapW0, root._mapH0) : surface.maskRect, root._live)
    readonly property var cornerRegion: root._live ? Mini.cornerRect(root.width, root.height) : null
    // Its shape while it is drawn, flares included ({x, y, w, h, path}: the path on the screen,
    // moved by x, y as it rides the frame), or null: the frame's bands cast no shadow on it. Its edge
    // (the outline facing the hole, from the right band to the bottom one) closed through the
    // screen's corner.
    readonly property var silhouette: root._drawn ? ({
        "x": root._rideX,
        "y": root._rideY,
        "w": root.width,
        "h": root.height,
        "path": root._edgePath(surface.x, surface.y, surface.width, surface.height, surface.radius, root._flare > 0 ? root._flareSize * root._flare : 0) + ` L ${root.width} ${root.height} Z`
    }) : null
    property string mode: "closed"
    readonly property var map: surface.currentItem
    readonly property bool hovered: zone.hovered || (root.map !== null && root.map.hovered === true)
    readonly property bool dragging: root.map !== null && root.map.dragging === true
    readonly property bool menuOpen: root.map !== null && root.map.menuOpen === true
    // ConvexDesktop: the keyboard on demand while the map is transient (peek, flash, held: Escape
    // and F) or its menu is open, never for a pinned or overview map that stays a long time (a
    // click on the bar would give the shell the keyboard); a grab while its menu is open.
    readonly property bool wantsKeyboard: root._live && (root.mode === "peek" || root.mode === "flash" || root.mode === "held" || (root.mode !== "closed" && root.menuOpen))
    readonly property bool wantsGrab: root._live && root.mode !== "closed" && root.menuOpen
    // The shell's window has the keyboard (a test sets it).
    property bool windowActive: Window.active
    property bool large: false
    readonly property bool resizing: sizeAnimW.running || sizeAnimH.running
    // The map's layer holds it: it is wanted, or still drawn (folding, leaving with the frame).
    readonly property bool layerShown: root._wantOpen || root._drawn
    // The most the map, its flares and its edge take from the screen's bottom-right corner: the
    // enlarged map in the frame's corner.
    readonly property var maxSize: ({
        "w": root._largeSize.w + root.bezelSize + root._flareSize,
        "h": root._largeSize.h + root.bezelSize + root._flareSize
    })
    // What it takes from that corner now: the map's size, or the size it goes to when larger (it
    // grows at once as the map starts growing), with the band and the flares. For a layer that may
    // resize while it shows (toile's `hud_resize`: ConvexPanels), shrunk once `resizing` is over.
    readonly property var reachSize: ({
        "w": Math.max(root._mapW, root._mapW0) + root.bezelSize + root._flareSize,
        "h": Math.max(root._mapH, root._mapH0) + root.bezelSize + root._flareSize
    })

    // ---- private
    // Live: shown and used (no fullscreen window). Present: drawn (live, or leaving with the frame).
    readonly property bool _live: root.allowed && !root.fullscreen
    readonly property bool _present: root.allowed && (!root.fullscreen || FrameMotion.shown(root.presence))
    readonly property bool _wantOpen: root.mode !== "closed" && root._present
    // The morph's key: "" at once when the map is no longer wanted; "minimap" once it is and its
    // layer has its size, decided after the bindings settled (the layer's size follows the same
    // change: a binding would read its gate before it dropped).
    property string _key: ""
    // Riding the frame's presence: glued to the right band, down past the bottom edge.
    readonly property real _rideX: root.bezelSize - FrameMotion.inset(root.bezelSize, root._radius, root.presence)
    readonly property real _rideY: -FrameMotion.barShift(root._mapH + root.bezelSize, root._radius, root.presence)
    property var _cam: ({ x: 0, y: 0, zoom: 1, w: 0, h: 0 })
    property bool _moving: false
    property bool _watching: false
    property bool _settled: false           // a change of place after the first state flashes
    property bool _ownMotion: false         // the camera moves because the map asked
    property bool _ownMoved: false          // ... and a moving `view` came since that request
    property bool _pressing: false          // leasing toile's `press` events (held only)
    readonly property bool _wantPresses: root._live && root.mode === "held"
    property real _lastCamRequestMs: NaN
    property real _menuClosedMs: NaN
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
    // The frame's curve (G3): the windows' corner radius and the bands' concave join.
    readonly property int _radius: Constants.frameRadius
    readonly property int _flareSize: Constants.frameFlare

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
        const animate = root._drawn && Mini.morphAnimates(Constants.durationFactor, root._present);
        root._sizeMs = animate ? (on ? Constants.motionLong : Constants.motionMedium) : 0;
        root._sizeEasing = on ? Constants.easeEnter : Constants.easeStandard;
        root.large = on;
    }

    // The map's free edge (root coordinates, before the ride): from the right band down the top
    // flare, along the top edge, round the inner corner, down the left edge, along the bottom
    // flare to the bottom band. SurfaceEdge strokes it; the bands cover its ends.
    function _edgePath(sx, sy, sw, sh, r, f) {
        if (sw <= 0 || sh <= 0)
            return "";
        const k = 0.552285;
        const rr = Math.max(0, Math.min(r, sw / 2, sh / 2));
        let p = `M ${sx + sw} ${sy - f} `;
        if (f > 0)
            p += `C ${sx + sw} ${sy - f + f * 0.55}, ${sx + sw - f + f * 0.55} ${sy}, ${sx + sw - f} ${sy} `;
        p += `L ${sx + rr} ${sy} `;
        p += `C ${sx + rr - rr * k} ${sy}, ${sx} ${sy + rr - rr * k}, ${sx} ${sy + rr} `;
        p += `L ${sx} ${sy + sh - f} `;
        if (f > 0)
            p += `C ${sx} ${sy + sh - f + f * 0.55}, ${sx - f + f * 0.55} ${sy + sh}, ${sx - f} ${sy + sh}`;
        return p;
    }

    function _syncKey() {
        if (!root._wantOpen)
            root._key = "";
        else if (root.openGate)
            root._key = "minimap";
    }

    function _used() {
        root.step("used");
    }

    // A camera request from the map: the motion it starts is the map's own, until its rest.
    function _camRequest() {
        root._ownMotion = true;
        root._ownMoved = false;
        root._lastCamRequestMs = Date.now();
        root._used();
    }

    // A sign of a click elsewhere (Mini.dismissOn): a held map folds, a menu closes.
    function _signal(ev) {
        if (root.mode === "closed")
            return;
        if (Mini.dismissOn(ev, { sinceMenuMs: Date.now() - root._menuClosedMs, ownMotion: root._ownMotionNow(), hovered: root.hovered, dragging: root.dragging }))
            root.dismiss();
    }

    // The map's own camera motion, read now: a request that moved nothing has none (no timer).
    function _ownMotionNow() {
        const own = Mini.ownMotionNow(root._ownMotion, root._ownMoved, Date.now() - root._lastCamRequestMs);
        if (!own)
            root._ownMotion = false;
        return own;
    }

    function _syncPresses() {
        const want = root._wantPresses;
        if (want === root._pressing)
            return;
        root._pressing = want;
        ToileService.presses(want);
    }

    // Folded: the next opening is at the normal size.
    function _foldedCheck() {
        if (!surface.busy && surface.settledKey === "" && root.large)
            root.setLarge(false);
    }

    function _syncWatch() {
        const want = root.mode !== "closed" && root._present;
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

    on_WantOpenChanged: {
        if (root._wantOpen)
            Qt.callLater(root._syncKey);
        else
            root._syncKey();
    }
    onOpenGateChanged: Qt.callLater(root._syncKey)
    on_PresentChanged: {
        if (!root._present)
            root.step("deny");
        root._syncWatch();
    }
    on_LiveChanged: {
        if (!root._live && root.map !== null)
            root.map.closeMenu();   // a fullscreen window: its menu (and its grab) go at once
    }
    onBlockedChanged: {
        if (!root.blocked)
            return;
        if (root.map !== null)
            root.map.closeMenu();   // a pinned map stays, its menu (and its grab) not
        root.step("block");
    }
    onWindowActiveChanged: {
        if (!root.windowActive)
            root._signal("windowInactive");
    }
    onMenuOpenChanged: {
        if (!root.menuOpen)
            root._menuClosedMs = Date.now();
    }
    onMapChanged: {
        // The map reads the keys whenever the window has them (Escape, F, the Menu key).
        if (root.map !== null && !root.blocked)
            root.map.forceActiveFocus();
    }
    on_LeaveWantedChanged: {
        if (root._leaveWanted)
            leaveTimer.restart();
        else
            leaveTimer.stop();
    }
    Component.onCompleted: root._settled = ToileService.available
    on_WantPressesChanged: root._syncPresses()
    Component.onDestruction: {
        if (root._pressing) {
            root._pressing = false;
            ToileService.presses(false);
        }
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
            if (!root._watching)
                return;
            root._moving = true;
            // Before marking it: a foreign move after a request that moved nothing is foreign.
            if (root.mode === "held")
                root._signal("viewMoved");
            if (root._ownMotionNow())
                root._ownMoved = true;
        }

        function onViewRest() {
            root._moving = false;
            if (!Mini.ownMotionAfterRest(Date.now() - root._lastCamRequestMs))
                root._ownMotion = false;
        }

        function onSceneChanged() {
            // The scene's view is the camera when it was read; a view event is newer while moving.
            const s = ToileService.scene;
            if (root._watching && s && !root._moving)
                root._cam = s.view;
        }

        function onPress() {
            if (root.mode === "held")
                root._signal("press");
        }

        function onHudCommand(what) {
            if (what === "minimap" && root._live)
                root.step("toggle");
        }

        function onOverviewChanged() {
            if (root._live)
                root.step(ToileService.overview ? "overview1" : "overview0");
        }

        function onCurrentPlaceChanged() {
            if (!root._live || !root._settled || ToileService.currentPlace <= 0)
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

    Connections {
        function onWindowActivated(address) {
            if (root.mode === "held")
                root._signal("windowActivated");
        }

        target: HyprlandService
    }

    MorphSurface {
        id: surface

        objectName: "minimapSurface"
        seed: Mini.seedRect(root.width, root.height, root.bezelSize, root.bezelSize, root._radius)
        contentKey: root._key
        sources: ({
            "minimap": mapComponent
        })
        anchorCorner: Qt.BottomRightCorner
        openRadius: root._radius
        // A flash (a change of place: the camera glides) opens with the camera, for as long
        // (Constants.motionMedium: toile's glide); any other opening is a panel's (motionLong).
        openDuration: root.mode === "flash" ? Constants.motionMedium : Constants.motionLong
        closeDuration: Constants.motionMedium
        // Denied (convex mode left, toile gone, the frame gone for a fullscreen window): folded at
        // once, no morph over what now owns the screen.
        animationsOn: Mini.morphAnimates(Constants.durationFactor, root._present)
        // The map is cut along the corner's shape while it morphs (never past its rounded corner).
        shape: cornerShape

        transform: Translate {
            x: root._rideX
            y: root._rideY
        }
        onBusyChanged: root._foldedCheck()
        onSettledKeyChanged: root._foldedCheck()

        // The frame thickening in its corner: the frame's colour, only the inner corner rounded
        // (the others lie against the bands). Nothing drawn when folded.
        Rectangle {
            id: cornerShape

            anchors.fill: parent
            visible: root._drawn
            color: Theme.bg
            topLeftRadius: surface.radius
        }
    }

    // Where it is, for the overview's place numbers (they keep clear of it); toile's screen only.
    Binding {
        target: AppState
        property: "minimapRect"
        value: root.maskRegion
        when: root.allowed
    }

    // Its edge over the windows (outline; a light shadow without Hyprland's), under it.
    SurfaceEdge {
        z: -1
        anchors.fill: parent
        visible: root._drawn
        path: visible ? root._edgePath(surface.x, surface.y, surface.width, surface.height, surface.radius, root._flare > 0 ? root._flareSize * root._flare : 0) : ""
        transform: Translate {
            x: root._rideX
            y: root._rideY
        }
    }

    // The flares where the map meets the right band (above its top-right corner) and the bottom
    // band (left of its bottom-left corner): the frame's concave flare (a quarter circle), from
    // the band to the map's edge. Fixed paths, grown by `scale` with the morph.
    Shape {
        id: flareRight

        objectName: "minimapFlareRight"
        visible: root._drawn && root._flare > 0
        x: surface.x + surface.width - root._flareSize
        y: surface.y - root._flareSize
        width: root._flareSize
        height: root._flareSize
        scale: root._flare
        transformOrigin: Item.BottomRight
        transform: Translate {
            x: root._rideX
            y: root._rideY
        }
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillColor: Theme.bg

            PathSvg {
                // Band point (16, 0) down the band to the corner, along the map's top edge to
                // (0, 18), and the curve back up to the band.
                path: {
                    const w = root._flareSize;
                    const h = root._flareSize;
                    return `M ${w} 0 L ${w} ${h} L 0 ${h} C ${w * 0.55} ${h}, ${w} ${h * 0.55}, ${w} 0 Z`;
                }
            }
        }
    }

    Shape {
        id: flareBottom

        objectName: "minimapFlareBottom"
        visible: root._drawn && root._flare > 0
        x: surface.x - root._flareSize
        y: surface.y + surface.height - root._flareSize
        width: root._flareSize
        height: root._flareSize
        scale: root._flare
        transformOrigin: Item.BottomRight
        transform: Translate {
            x: root._rideX
            y: root._rideY
        }
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillColor: Theme.bg

            PathSvg {
                // Band point (0, 16) along the band to the corner, up the map's left edge to
                // (18, 0), and the curve back down to the band.
                path: {
                    const w = root._flareSize;
                    const h = root._flareSize;
                    return `M 0 ${h} L ${w} ${h} L ${w} 0 C ${w} ${h * 0.55}, ${w * 0.55} ${h}, 0 ${h} Z`;
                }
            }
        }
    }

    Component {
        id: mapComponent

        Minimap {
            id: mapItem

            enabled: root.mode !== "closed" && root._live
            implicitWidth: root._mapW
            implicitHeight: root._mapH
            resizing: root.resizing
            large: root.large
            pinned: root.mode === "pinned"
            frameInset: root.bezelSize
            panelRadius: Math.max(0, root._radius - root.bezelSize)
            // A lift over the frame's colour drawn under it (not a colour of its own): the panel is
            // exactly as opaque as the frame, whatever Theme.bgOpacity.
            panelColor: Theme.bgSecondary
            gridColor: Qt.rgba(Theme.fg.r, Theme.fg.g, Theme.fg.b, 0.06)
            menuColor: Theme.bg
            scene: ToileService.scene
            view: root._cam
            currentPlace: ToileService.currentPlace
            placesMask: ToileService.placesMask
            // retours-5 patch: a toile too old to save or forget a place (its hello does not name
            // them): the menu's entries say so.
            canSave: ToileService.has("save")
            canForget: ToileService.has("forget")
            // retours-7: the workspaces' names, renamed from a pin's menu (feature `names`).
            placeNames: ToileService.placeNames
            canRename: ToileService.has("names")
            lang: ToileService.lang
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
                root._camRequest();
                ToileService.center(cx, cy, glide);
            }
            onZoomRequested: (f, cx, cy) => {
                root._camRequest();
                ToileService.zoom(f, cx, cy);
            }
            onGotoRequested: (n) => {
                root._camRequest();
                ToileService.gotoPlace(n);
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
            onRenameRequested: (n, text) => {
                ToileService.renamePlace(n, text);
                root._used();
            }
            // The map's menu: place n (the lowest free one) at the canvas point it was opened on.
            // The pin comes with toile's `place` and scene.
            onSaveRequested: (n, cx, cy) => {
                ToileService.savePlace(n, cx, cy);
                root._used();
            }
            // A menu with an entry the toile loaded cannot run: the capsule says once why (the
            // map's menu holds save, a pin's forget).
            onMenuOpened: {
                root._used();
                if (mapItem.menuKind === "map" && !mapItem.canSave)
                    ToileService.need("save");
                else if (mapItem.menuKind === "place" && !mapItem.canForget)
                    ToileService.need("forget");
                else if (mapItem.menuKind === "place" && !mapItem.canRename)
                    ToileService.need("names");
            }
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

        parent: root.cornerParent ? root.cornerParent : root
        z: 2
        x: zone.corner.x
        y: zone.corner.y
        width: zone.corner.w
        height: zone.corner.h
        dwellMs: ToileService.dwellMs
        enabled: root._live && !root.blocked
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
