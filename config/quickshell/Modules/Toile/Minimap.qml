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
// animated, at rest. While a gesture of ours runs on the map (a press, a pin drag, a scroll or a
// pinch burst), the fit is frozen: the camera command never feeds back into the scale that made
// it (a rectangle held at the edge would otherwise push the world out for ever).
//
// Input -> request:
// - click or tap: centerRequested(point, glide); on a window: its centre (focus unchanged);
// - drag of the camera rectangle: centerRequested(..., false) at most every 33 ms, and a last one
//   at the release;
// - wheel (angleDelta): zoomRequested(1.1^notches, the view's centre); two-finger scroll (pixelDelta): the
//   view moves by -delta, converted into canvas units, as in any scroll view; same 33 ms bound;
// - pinch (PinchHandler, spike S2): zoomRequested(scale, the view's centre), same bound;
// - the zoom anchor is the last `view` event's centre (at most one frame old); toile zooms the
//   camera as shown, so a zoom right after a glide or during a pan shifts the centre by a
//   fraction of that lag. A zoom-about-the-centre verb on toile's side would remove it;
// - pin: a click is gotoRequested(n); a drag sends nothing until the release, then
//   placeMoveRequested(n, drop point); a right click during the drag, or a release off the map,
//   cancels it.
Item {
    id: root

    // ---- inputs
    property var scene: null                // ToileService.scene: {windows, places, target, ...}
    property var view: ({ x: 0, y: 0, zoom: 1, w: 0, h: 0 })
    property int currentPlace: 0
    property bool moving: false             // the camera moves (a `view` came, no rest yet)
    property int animMs: 250                // the fit's animation at rest; 0 = none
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
    readonly property bool dragging: area.draggingCamera || root._pinDrag > 0
    // The fit drawn now (and used to read the pointer): map = canvas * s + o.
    readonly property var shown: ({ s: root._s, ox: root._ox, oy: root._oy })

    // ---- private
    property var _world: Mini.worldBounds(null, null, null, false)
    readonly property var _fit: Mini.fit(root._world, root.width, root.height, Mini.MAP_PAD)
    readonly property bool _frozen: area.pressed || root._pinDrag > 0 || burst.running || pinch.active
    property real _s: root._fit.s
    property real _ox: root._fit.ox
    property real _oy: root._fit.oy
    readonly property bool _animateFit: root.animMs > 0 && !root.moving && !root._frozen
    property var _glideTarget: null         // {x, y, zoom} of a glide we asked for
    property bool _sceneWhileMoving: false
    property int _pinDrag: 0                // the place whose pin is dragged, 0 = none
    property point _pinAt: Qt.point(0, 0)   // its centre while dragged, map pixels
    property var _pinOverride: null         // {n, x, y}: a dropped pin, until toile's scene shows it
    property bool _pinAwaitScene: false
    property var _pending: null             // the next camera command: {kind, x, y, f}
    property real _lastSendMs: NaN
    property var _panAt: null               // the scroll's target so far, in this burst
    property real _wheelAcc: 0
    readonly property var _cameraMini: {
        const vr = Mini.viewRect(root.view);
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

    function _updateWorld() {
        if (root._frozen)
            return;
        root._world = Mini.worldBounds(root.scene, root.view, root._world, root.moving);
    }

    function _clampToMap(x, y) {
        return { x: Math.max(0, Math.min(root.width, x)), y: Math.max(0, Math.min(root.height, y)) };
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

    function _dragCamera(x, y, last) {
        const p = root._clampToMap(x, y);
        const c = root._canvasAt(p.x, p.y);
        root._queue({ kind: "center", x: c.x, y: c.y }, last);
    }

    function _wheel(w) {
        burst.restart();
        if (w.pixelDelta.x !== 0 || w.pixelDelta.y !== 0) {
            const base = root._panAt !== null ? root._panAt : Mini.viewCentre(root.view);
            const t = Mini.panTarget(base, w.pixelDelta.x, w.pixelDelta.y, root.shown.s);
            if (t !== null) {
                root._panAt = Mini.canvasPoint(t);
                root._queue({ kind: "center", x: root._panAt.x, y: root._panAt.y }, false);
            }
        } else if (w.angleDelta.y !== 0) {
            const r = Mini.wheelSteps(root._wheelAcc, w.angleDelta.y);
            root._wheelAcc = r.acc;
            if (r.steps !== 0) {
                const c = Mini.zoomAnchor(root.view);
                if (c !== null)
                    root._queue({ kind: "zoom", f: Mini.zoomFactor(r.steps), x: c.x, y: c.y }, false);
            }
        }
        w.accepted = true;
    }

    function _pinch(delta) {
        if (!(delta > 0) || !isFinite(delta) || delta === 1)
            return;
        const c = Mini.zoomAnchor(root.view);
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
    onViewChanged: root._updateWorld()
    onMovingChanged: {
        if (!root.moving) {
            root._glideTarget = null;
            root._sceneWhileMoving = false;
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
            root._pinDrag = 0;
        }
    }
    Component.onCompleted: root._updateWorld()

    Behavior on _s {
        enabled: root._animateFit

        NumberAnimation {
            duration: root.animMs
            easing.type: Easing.OutCubic
        }
    }

    Behavior on _ox {
        enabled: root._animateFit

        NumberAnimation {
            duration: root.animMs
            easing.type: Easing.OutCubic
        }
    }

    Behavior on _oy {
        enabled: root._animateFit

        NumberAnimation {
            duration: root.animMs
            easing.type: Easing.OutCubic
        }
    }

    HoverHandler {
        id: hover
    }

    // Clicks, the camera drag and the wheel. Below the pins.
    MouseArea {
        id: area

        property point start: Qt.point(0, 0)
        property point grab: Qt.point(0, 0)
        property bool moved: false
        property bool onCamera: false
        readonly property bool draggingCamera: area.pressed && area.onCamera && area.moved

        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        preventStealing: true
        onPressed: (mouse) => {
            area.start = Qt.point(mouse.x, mouse.y);
            area.moved = false;
            const c = root._cameraMini;
            area.onCamera = c !== null && Mini.inside(c, { x: mouse.x, y: mouse.y });
            area.grab = area.onCamera ? Qt.point(mouse.x - (c.x + c.w / 2), mouse.y - (c.y + c.h / 2)) : Qt.point(0, 0);
        }
        onPositionChanged: (mouse) => {
            if (!area.moved && Math.hypot(mouse.x - area.start.x, mouse.y - area.start.y) < root.dragThreshold)
                return;
            area.moved = true;
            if (area.onCamera)
                root._dragCamera(mouse.x - area.grab.x, mouse.y - area.grab.y, false);
        }
        onReleased: (mouse) => {
            if (area.moved && area.onCamera)
                root._dragCamera(mouse.x - area.grab.x, mouse.y - area.grab.y, true);
            else if (!area.moved)
                root._click(mouse.x, mouse.y);
            area.moved = false;
            area.onCamera = false;
        }
        onCanceled: {
            root._flush();
            area.moved = false;
            area.onCamera = false;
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

    // A scroll or pinch burst: the fit stays frozen until 250 ms without an event.
    Timer {
        id: burst

        objectName: "minimapBurstTimer"
        interval: 250
        repeat: false
        onTriggered: {
            root._flush();
            root._panAt = null;
            root._wheelAcc = 0;
        }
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
            required property var modelData
            readonly property var box: Mini.minRect(Mini.miniRect(modelData, root.shown), Mini.WINDOW_MIN_W, Mini.WINDOW_MIN_H)

            x: box.x
            y: box.y
            width: box.w
            height: box.h
            color: modelData.m ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.3) : root.windowColor
            border.width: 1
            border.color: modelData.f ? root.accentColor : root.borderColor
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
        color: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.08)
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
                color: pin.n === root.currentPlace ? root.accentColor : root.mutedColor
            }

            Text {
                anchors.centerIn: parent
                text: String(pin.n)
                textFormat: Text.PlainText
                color: root.pinTextColor
                font.family: root.fontFamily
                font.pixelSize: 9
                font.bold: true
            }

            MouseArea {
                id: pinArea

                property point start: Qt.point(0, 0)
                property bool moved: false
                property bool cancelled: false

                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                preventStealing: true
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
