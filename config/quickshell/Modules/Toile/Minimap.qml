pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "minimap.js" as Mini

// toile's minimap, the content (design §3.2): the canvas windows, the camera, the target of a
// glide and the places' pins, fitted in 288 x 180. It only draws and turns input into requests;
// MinimapHost sends them to toile (ToileService) and draws the background under it.
//
// Imports QtQuick only (and its own pure minimap.js): tested off screen by qmltestrunner
// (tests/toile/qml/tst_minimap.qml).
//
// Drawing: a Repeater of Rectangles for the windows (they change only with a `scene`), ONE
// Rectangle for the camera (moved by `view`), a dashed outline for the target, a Repeater of
// pins. No Canvas 2D: no drawing JavaScript per frame. Every text is PlainText.
//
// The world (windows + view + pins + 8 %) only grows while the camera moves, and fits again,
// animated, at rest. While the camera moves, the fit and the camera rectangle follow toile's
// `view` events (at most one per 33 ms) through a 33 ms linear animation, so they glide at the
// screen's rate instead of stepping at toile's. While the pointer holds the map (a press, a pin
// drag), the fit is frozen: the camera command never feeds back into the scale that made it (a
// rectangle held at the edge would otherwise push the world out for ever). A zoom does not read
// the fit, so the map keeps fitting during a wheel or pinch burst.
//
// Input -> request:
// - click or tap: centerRequested(point, glide); on a window: its centre (focus unchanged);
// - press and drag anywhere: the camera follows the pointer from where it was pressed (no jump):
//   centerRequested(..., false) at most every 33 ms, and a last one at the release. The camera
//   rectangle is drawn where the pointer puts it, not where toile's last `view` was, until toile's
//   view reaches it (or HELD_SETTLE_MS after the release);
// - wheel (angleDelta) and two-finger scroll (pixelDelta), vertical only, in the direction of the
//   hand (WheelEvent.inverted undone): zoomRequested(f, the view's centre), up = closer; a wheel
//   notch is 1.1, a scroll exp(0.005 * px) as on toile's canvas; same 33 ms bound. No scroll moves
//   the camera; a horizontal scroll does nothing;
// - pinch (PinchHandler, spike S2): zoomRequested(scale, the view's centre), same bound;
// - the zoom anchor is the centre of a camera we drag (exact: toile runs our commands in order),
//   else the last `view` event's centre (at most one frame old); toile zooms the camera as shown,
//   so a zoom right after a glide shifts the centre by a fraction of that lag. A
//   zoom-about-the-centre verb on toile's side would remove it;
// - pin: a click is gotoRequested(n); a drag sends nothing until the release, then
//   placeMoveRequested(n, drop point); a right click during the drag, or a release off the map,
//   cancels it.
//
// Pointer feedback: an open hand over the map, a closed one while pressed; the window a click
// would glide to is lit; a pin grows under the pointer (pointing hand), a dragged one too.
Item {
    id: root

    // ---- inputs
    property var scene: null                // ToileService.scene: {windows, places, target, ...}
    property var view: ({ x: 0, y: 0, zoom: 1, w: 0, h: 0 })
    property int currentPlace: 0
    property bool moving: false             // the camera moves (a `view` came, no rest yet)
    property int animMs: 250                // the fit's animation at rest; 0 = none (also no smoothing)
    // Hover feedback: by default Constants.animFast to its animNormal (150 / 250), so 0 with the
    // animations off; a host may set it.
    property int fastMs: Math.round(root.animMs * 0.6)
    property int dragThreshold: 4
    property color windowColor: "#1affffff"
    property color borderColor: "#33ffffff"
    property color accentColor: "#5c9cf5"
    property color fgColor: "#ffffff"
    property color mutedColor: "#66ffffff"
    property color pinTextColor: "#000000"
    property string fontFamily: ""

    // ---- outputs
    readonly property bool hovered: hover.hovered
    readonly property bool dragging: area.dragging || root._pinDrag > 0
    // The fit drawn now (and used to read the pointer): map = canvas * s + o.
    readonly property var shown: ({ s: root._s, ox: root._ox, oy: root._oy })

    // ---- private
    property var _world: Mini.worldBounds(null, null, null, false)
    readonly property var _fit: Mini.fit(root._world, root.width, root.height, Mini.MAP_PAD)
    readonly property bool _frozen: area.pressed || root._pinDrag > 0
    property real _s: root._fit.s
    property real _ox: root._fit.ox
    property real _oy: root._fit.oy
    readonly property bool _animateFit: root.animMs > 0 && !root._frozen
    // While the camera moves: follow toile's 33 ms steps smoothly; at rest: the fit's animation.
    // Plain properties, set by _syncFitAnim before the world changes: an animation takes the
    // duration it has when it starts, and a binding on `moving` could update after the world.
    property int _fitMs: root.animMs
    property int _fitEasing: Easing.OutCubic
    // The camera's canvas rectangle, smoothed over toile's 33 ms steps while moving (in canvas
    // units: drawn through `shown` like the windows, so both follow the fit in the same frame).
    // While a dragged camera is held, it is the held one, not smoothed: when toile's view takes
    // over, within a map pixel of it, there is nothing to jump. Written by _syncCam only, the
    // smoothing switch before the values, so no order of binding updates can animate a held step
    // or start the hand-over from a stale view.
    property bool _camValid: false
    property bool _camGlides: false
    property real _camX: 0
    property real _camY: 0
    property real _camW: 0
    property real _camH: 0
    property var _glideTarget: null         // {x, y, zoom} of a glide we asked for
    property bool _sceneWhileMoving: false
    property int _pinDrag: 0                // the place whose pin is dragged, 0 = none
    property point _pinAt: Qt.point(0, 0)   // its centre while dragged, map pixels
    property var _pinOverride: null         // {n, x, y}: a dropped pin, until toile's scene shows it
    property bool _pinAwaitScene: false
    property var _pending: null             // the next camera command: {kind, x, y, f}
    property real _lastSendMs: NaN
    property real _wheelAcc: 0
    property var _dragStart: null           // the camera centre (canvas) at the press
    property var _heldCentre: null          // a dragged camera's centre (canvas), until toile shows it
    // The window a click would glide to, lit while the pointer is over the map (not over a pin:
    // a pin takes the hover).
    readonly property int _hoverWin: area.containsMouse && !area.pressed && root.scene && Array.isArray(root.scene.windows) ? Mini.hitWindow(root.scene.windows, root.shown, { x: area.mouseX, y: area.mouseY }) : -1
    readonly property var _cameraMini: {
        const vr = root._camValid ? { x: root._camX, y: root._camY, w: root._camW, h: root._camH } : null;
        return vr === null ? null : Mini.minRect(Mini.miniRect(vr, root.shown), Mini.CAMERA_MIN_W, Mini.CAMERA_MIN_H);
    }
    readonly property var _targetMini: {
        if (!root.moving)
            return null;
        const t = root._glideTarget !== null ? root._glideTarget : (root._sceneWhileMoving && root.scene ? root.scene.target : null);
        if (!t)
            return null;
        const vr = Mini.viewRect({ x: t.x, y: t.y, zoom: t.zoom, w: root.view.w, h: root.view.h });
        if (vr === null)
            return null;
        const r = Mini.minRect(Mini.miniRect(vr, root.shown), Mini.CAMERA_MIN_W, Mini.CAMERA_MIN_H);
        const c = root._cameraMini;
        if (c !== null && Math.abs(r.x - c.x) < 1 && Math.abs(r.y - c.y) < 1 && Math.abs(r.w - c.w) < 1)
            return null;    // already there
        return r;
    }

    signal centerRequested(real cx, real cy, bool glide)
    signal zoomRequested(real f, real cx, real cy)
    signal gotoRequested(int n)
    signal placeMoveRequested(int n, real cx, real cy)

    // The host's answer to placeMoveRequested: a refusal puts the pin back at once; an ok keeps
    // it where it was dropped until the next scene.
    function placeMoveDone(ok) {
        if (ok)
            root._pinAwaitScene = true;
        else
            root._pinOverride = null;
    }

    function _camShouldGlide() {
        return root.animMs > 0 && root.moving && root._heldCentre === null;
    }

    function _syncCam() {
        root._camGlides = root._camShouldGlide();
        const r = Mini.viewRect(root._heldCentre !== null ? Mini.heldView(root.view, root._heldCentre) : root.view);
        root._camValid = r !== null;
        if (r === null)
            return;
        root._camX = r.x;
        root._camY = r.y;
        root._camW = r.w;
        root._camH = r.h;
    }

    function _syncFitAnim() {
        root._fitMs = root.moving ? Mini.VIEW_MS : root.animMs;
        root._fitEasing = root.moving ? Easing.Linear : Easing.OutCubic;
    }

    function _updateWorld() {
        if (root._frozen)
            return;
        root._world = Mini.worldBounds(root.scene, root.view, root._world, root.moving);
    }

    // ---- the 33 ms bound on camera commands (a one-shot timer, only while a gesture sends)
    function _queue(a, last) {
        if (root._pending !== null && root._pending.kind !== a.kind)
            root._flush();
        if (a.kind === "zoom" && root._pending !== null)
            a = { kind: "zoom", f: root._pending.f * a.f, x: a.x, y: a.y };
        root._pending = a;
        const now = Date.now();
        if (last || Mini.due(root._lastSendMs, now, Mini.SEND_MS)) {
            root._flush();
        } else if (!send.running) {
            send.interval = Math.max(1, Math.ceil(Mini.SEND_MS - (now - root._lastSendMs)));
            send.start();
        }
    }

    function _flush() {
        send.stop();
        const a = root._pending;
        root._pending = null;
        if (a === null)
            return;
        root._lastSendMs = Date.now();
        if (a.kind === "center")
            root.centerRequested(a.x, a.y, false);
        else
            root.zoomRequested(Mini.clampFactor(a.f), a.x, a.y);
    }

    function _canvasAt(x, y) {
        return Mini.canvasPoint(Mini.toCanvas({ x: x, y: y }, root.shown));
    }

    function _glideTo(c) {
        root._flush();
        root._clearHeld();      // a glide goes on from toile's camera, not from a drag's last point
        // toile keeps its target's zoom (cameraTarget), not the zoom of a glide's current frame.
        const z = Mini.targetZoom(root.view.zoom, root.moving, root._sceneWhileMoving && root.scene ? root.scene.target : null, root._glideTarget);
        root._glideTarget = Mini.cameraAt(c, z, root.view.w, root.view.h);
        root.centerRequested(c.x, c.y, true);
    }

    function _click(x, y) {
        const windows = root.scene && Array.isArray(root.scene.windows) ? root.scene.windows : [];
        const i = Mini.hitWindow(windows, root.shown, { x: x, y: y });
        if (i >= 0) {
            const w = windows[i];
            root._glideTo(Mini.canvasPoint({ x: w.x + w.w / 2, y: w.y + w.h / 2 }));
        } else {
            root._glideTo(root._canvasAt(x, y));
        }
    }

    // The camera follows the pointer from the press (x, y: the pointer now, map pixels).
    function _dragCamera(x, y, last) {
        const c = Mini.dragCentre(root._dragStart, area.start, { x: x, y: y }, root.shown, root.width, root.height);
        if (c === null)
            return;
        settle.stop();
        root._heldCentre = c;
        root._queue({ kind: "center", x: c.x, y: c.y }, last);
    }

    function _releaseHeld() {
        if (root._heldCentre !== null)
            settle.restart();
    }

    function _clearHeld() {
        settle.stop();
        root._heldCentre = null;
    }

    // The point a zoom keeps fixed: the centre of the camera we drag (toile runs our commands in
    // order, so it is the centre once the drag's last command is in), else the view's.
    function _zoomAnchor() {
        return root._heldCentre !== null ? Mini.canvasPoint(root._heldCentre) : Mini.zoomAnchor(root.view);
    }

    function _zoom(f) {
        const c = root._zoomAnchor();
        if (c !== null)
            root._queue({ kind: "zoom", f: f, x: c.x, y: c.y }, false);
    }

    // Vertical scroll zooms (touchpad and wheel alike); nothing else is read.
    function _wheel(w) {
        burst.restart();
        const inverted = w.inverted === true;
        if (w.pixelDelta.x !== 0 || w.pixelDelta.y !== 0) {
            const up = Mini.handDelta(w.pixelDelta.y, inverted);
            if (up !== 0)
                root._zoom(Mini.scrollZoomFactor(up));
        } else if (w.angleDelta.y !== 0) {
            const r = Mini.wheelSteps(root._wheelAcc, Mini.handDelta(w.angleDelta.y, inverted));
            root._wheelAcc = r.acc;
            if (r.steps !== 0)
                root._zoom(Mini.zoomFactor(r.steps));
        }
        w.accepted = true;
    }

    function _pinch(delta) {
        if (!(delta > 0) || !isFinite(delta) || delta === 1)
            return;
        const c = root._zoomAnchor();
        if (c !== null)
            root._queue({ kind: "zoom", f: delta, x: c.x, y: c.y }, false);
    }

    function _placeOf(n) {
        const places = root.scene && Array.isArray(root.scene.places) ? root.scene.places : [];
        for (let i = 0; i < places.length; i++) {
            if (places[i].n === n)
                return places[i];
        }
        return null;
    }

    function _gotoPlace(n) {
        root._flush();
        root._clearHeld();
        const p = root._placeOf(n);
        root._glideTarget = p ? { x: p.x, y: p.y, zoom: p.zoom } : null;
        root.gotoRequested(n);
    }

    // (x, y): the pin's centre, where the place goes; pointer: where the button came up.
    function _dropPin(n, x, y, pointer) {
        if (!Mini.inside({ x: 0, y: 0, w: root.width, h: root.height }, pointer))
            return;     // released off the map: cancelled
        const c = root._canvasAt(x, y);
        root._pinOverride = { n: n, x: c.x, y: c.y };
        root._pinAwaitScene = false;
        root.placeMoveRequested(n, c.x, c.y);
    }

    implicitWidth: Mini.MAP_W
    implicitHeight: Mini.MAP_H
    clip: true

    onSceneChanged: {
        if (root.moving)
            root._sceneWhileMoving = true;
        if (root._pinAwaitScene) {
            root._pinAwaitScene = false;
            root._pinOverride = null;
        }
        root._updateWorld();
    }
    onViewChanged: {
        // A dragged camera, released: drawn from toile's view again once the view is there.
        if (root._heldCentre !== null && !area.pressed && Mini.heldReached(root.view, root._heldCentre, root.shown.s))
            root._clearHeld();
        root._syncCam();
        root._updateWorld();
    }
    on_HeldCentreChanged: root._syncCam()
    onAnimMsChanged: {
        root._syncFitAnim();
        root._camGlides = root._camShouldGlide();
    }
    onMovingChanged: {
        root._syncFitAnim();    // first: the refit below starts with the right duration
        root._camGlides = root._camShouldGlide();
        if (!root.moving) {
            root._glideTarget = null;
            root._sceneWhileMoving = false;
            if (!area.pressed)
                root._clearHeld();
        }
        root._updateWorld();
    }
    on_FrozenChanged: {
        if (!root._frozen)
            root._updateWorld();
    }
    onEnabledChanged: {
        if (!root.enabled) {
            root._pending = null;
            send.stop();
            burst.stop();
            root._clearHeld();
            root._pinDrag = 0;
        }
    }
    Component.onCompleted: {
        root._syncFitAnim();
        root._syncCam();
        root._updateWorld();
    }

    Behavior on _s {
        enabled: root._animateFit

        NumberAnimation {
            duration: root._fitMs
            easing.type: root._fitEasing
        }
    }

    Behavior on _ox {
        enabled: root._animateFit

        NumberAnimation {
            duration: root._fitMs
            easing.type: root._fitEasing
        }
    }

    Behavior on _oy {
        enabled: root._animateFit

        NumberAnimation {
            duration: root._fitMs
            easing.type: root._fitEasing
        }
    }

    Behavior on _camX {
        enabled: root._camGlides

        NumberAnimation {
            duration: Mini.VIEW_MS
        }
    }

    Behavior on _camY {
        enabled: root._camGlides

        NumberAnimation {
            duration: Mini.VIEW_MS
        }
    }

    Behavior on _camW {
        enabled: root._camGlides

        NumberAnimation {
            duration: Mini.VIEW_MS
        }
    }

    Behavior on _camH {
        enabled: root._camGlides

        NumberAnimation {
            duration: Mini.VIEW_MS
        }
    }

    HoverHandler {
        id: hover
    }

    // Clicks, the camera drag and the wheel. Below the pins.
    MouseArea {
        id: area

        property point start: Qt.point(0, 0)
        property bool moved: false
        readonly property bool dragging: area.pressed && area.moved

        objectName: "minimapArea"
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        preventStealing: true
        hoverEnabled: true
        cursorShape: area.pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onPressed: (mouse) => {
            area.start = Qt.point(mouse.x, mouse.y);
            area.moved = false;
        }
        onPositionChanged: (mouse) => {
            if (!area.pressed)
                return;     // a hover
            if (!area.moved && Math.hypot(mouse.x - area.start.x, mouse.y - area.start.y) < root.dragThreshold)
                return;
            if (!area.moved) {
                // The camera where it is when the drag starts (a glide may have gone on since
                // the press), moved by the pointer's whole travel since the press.
                root._dragStart = root._heldCentre !== null ? root._heldCentre : Mini.viewCentre(root.view);
                area.moved = true;
            }
            root._dragCamera(mouse.x, mouse.y, false);
        }
        onReleased: (mouse) => {
            if (area.moved)
                root._dragCamera(mouse.x, mouse.y, true);
            else
                root._click(mouse.x, mouse.y);
            area.moved = false;
            root._releaseHeld();
        }
        onCanceled: {
            root._flush();
            area.moved = false;
            root._releaseHeld();
        }
        onWheel: (wheel) => root._wheel(wheel)
    }

    // A touchpad pinch over the map (Hyprland forwards it to the surface under the pointer).
    PinchHandler {
        id: pinch

        target: null
        onScaleChanged: (delta) => root._pinch(delta)
        onActiveChanged: {
            if (!pinch.active)
                root._flush();
        }
    }

    // A scroll or pinch burst: its partial wheel notches are kept until 250 ms without an event.
    Timer {
        id: burst

        objectName: "minimapBurstTimer"
        interval: 250
        repeat: false
        onTriggered: {
            root._flush();
            root._wheelAcc = 0;
        }
    }

    // A released camera drag whose last view never comes (toile kept the camera, or clamped it).
    Timer {
        id: settle

        objectName: "minimapSettleTimer"
        interval: Mini.HELD_SETTLE_MS
        repeat: false
        onTriggered: root._heldCentre = null
    }

    Timer {
        id: send

        objectName: "minimapSendTimer"
        repeat: false
        onTriggered: root._flush()
    }

    Repeater {
        model: root.scene && Array.isArray(root.scene.windows) ? root.scene.windows : []

        delegate: Rectangle {
            id: win

            required property var modelData
            required property int index
            readonly property var box: Mini.minRect(Mini.miniRect(modelData, root.shown), Mini.WINDOW_MIN_W, Mini.WINDOW_MIN_H)
            readonly property bool lit: win.index === root._hoverWin
            readonly property color base: modelData.m ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.3) : root.windowColor

            objectName: "minimapWindow" + win.index
            x: box.x
            y: box.y
            width: box.w
            height: box.h
            radius: Math.min(2, width / 3, height / 3)
            color: win.lit ? Qt.tint(win.base, Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)) : win.base
            border.width: 1
            border.color: modelData.f ? root.accentColor : (win.lit ? Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.6) : root.borderColor)

            Behavior on color {
                ColorAnimation {
                    duration: root.fastMs
                }
            }

            Behavior on border.color {
                ColorAnimation {
                    duration: root.fastMs
                }
            }
        }
    }

    Rectangle {
        id: camera

        objectName: "minimapCamera"
        visible: root._cameraMini !== null
        x: root._cameraMini ? root._cameraMini.x : 0
        y: root._cameraMini ? root._cameraMini.y : 0
        width: root._cameraMini ? root._cameraMini.w : 0
        height: root._cameraMini ? root._cameraMini.h : 0
        radius: Math.min(3, width / 4, height / 4)
        color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, area.dragging ? 0.14 : 0.08)
        border.width: 1.5
        border.color: root.fgColor
    }

    // The target of a glide, dashed.
    Shape {
        id: target

        objectName: "minimapTarget"
        visible: root._targetMini !== null
        x: root._targetMini ? root._targetMini.x : 0
        y: root._targetMini ? root._targetMini.y : 0
        width: root._targetMini ? root._targetMini.w : 0
        height: root._targetMini ? root._targetMini.h : 0

        ShapePath {
            strokeColor: root.fgColor
            strokeWidth: 1
            fillColor: "transparent"
            strokeStyle: ShapePath.DashLine
            dashPattern: [3, 3]
            startX: 0
            startY: 0

            PathLine {
                x: target.width
                y: 0
            }

            PathLine {
                x: target.width
                y: target.height
            }

            PathLine {
                x: 0
                y: target.height
            }

            PathLine {
                x: 0
                y: 0
            }
        }
    }

    // The places: round numbered pins at the centre of their view. Meeting points, never a frame.
    Repeater {
        model: root.scene && Array.isArray(root.scene.places) ? root.scene.places : []

        delegate: Item {
            id: pin

            required property var modelData
            readonly property int n: modelData.n
            readonly property bool held: root._pinDrag === pin.n
            readonly property var centre: (root._pinOverride && root._pinOverride.n === pin.n) ? root._pinOverride : Mini.placeCentre(modelData, root.view.w, root.view.h)
            readonly property var at: pin.held ? root._pinAt : (pin.centre ? Mini.toMini(pin.centre, root.shown) : null)
            // The face only (the MouseArea keeps its size: a drag reads its pointer unscaled).
            property real look: pin.held || (pinArea.containsMouse && !pinArea.pressed) ? 1.2 : (pinArea.pressed ? 0.9 : 1)

            objectName: "minimapPin" + pin.n
            visible: pin.at !== null
            x: pin.at ? pin.at.x - Mini.PIN_SIZE / 2 : 0
            y: pin.at ? pin.at.y - Mini.PIN_SIZE / 2 : 0
            z: pin.held ? 2 : 1
            width: Mini.PIN_SIZE
            height: Mini.PIN_SIZE

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                scale: pin.look
                color: pin.n === root.currentPlace ? root.accentColor : root.mutedColor
            }

            Text {
                anchors.centerIn: parent
                scale: pin.look
                text: String(pin.n)
                textFormat: Text.PlainText
                color: root.pinTextColor
                font.family: root.fontFamily
                font.pixelSize: 9
                font.bold: true
            }

            Behavior on look {
                NumberAnimation {
                    duration: root.fastMs
                    easing.type: Easing.OutQuad
                }
            }

            MouseArea {
                id: pinArea

                property point start: Qt.point(0, 0)
                property bool moved: false
                property bool cancelled: false

                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                preventStealing: true
                hoverEnabled: true
                cursorShape: pin.held ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                onPressed: (mouse) => {
                    if (mouse.button !== Qt.LeftButton) {
                        // A right click during a drag cancels it; alone, it is not ours. (Qt 6.12:
                        // if the right button goes up first, the left release then comes as
                        // `canceled`; if the left goes up first, it is a release: this flag.)
                        if (pinArea.pressedButtons & Qt.LeftButton) {
                            pinArea.cancelled = true;
                            root._pinDrag = 0;
                        } else {
                            mouse.accepted = false;
                        }
                        return;
                    }
                    pinArea.start = Qt.point(mouse.x, mouse.y);
                    pinArea.moved = false;
                    pinArea.cancelled = false;
                }
                onPositionChanged: (mouse) => {
                    if (pinArea.cancelled || !(pinArea.pressedButtons & Qt.LeftButton))
                        return;
                    if (!pinArea.moved && Math.hypot(mouse.x - pinArea.start.x, mouse.y - pinArea.start.y) < root.dragThreshold)
                        return;
                    pinArea.moved = true;
                    const p = pinArea.mapToItem(root, mouse.x - pinArea.start.x + Mini.PIN_SIZE / 2, mouse.y - pinArea.start.y + Mini.PIN_SIZE / 2);
                    root._pinAt = p;
                    root._pinDrag = pin.n;
                }
                onReleased: (mouse) => {
                    if (mouse.button !== Qt.LeftButton)
                        return;
                    const wasDrag = pinArea.moved && !pinArea.cancelled;
                    const wasCancelled = pinArea.cancelled;
                    const p = pinArea.mapToItem(root, mouse.x - pinArea.start.x + Mini.PIN_SIZE / 2, mouse.y - pinArea.start.y + Mini.PIN_SIZE / 2);
                    const pointer = pinArea.mapToItem(root, mouse.x, mouse.y);
                    pinArea.moved = false;
                    pinArea.cancelled = false;
                    root._pinDrag = 0;
                    if (wasCancelled)
                        return;
                    if (wasDrag)
                        root._dropPin(pin.n, p.x, p.y, { x: pointer.x, y: pointer.y });
                    else
                        root._gotoPlace(pin.n);
                }
                onCanceled: {
                    pinArea.moved = false;
                    pinArea.cancelled = false;
                    root._pinDrag = 0;
                }
            }
        }
    }
}
