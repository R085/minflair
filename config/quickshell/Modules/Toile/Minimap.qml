pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Shapes
import "../../Core/Utils/toile_proto.js" as Proto
import "minimap.js" as Mini

// toile's minimap, the content (design §3.2): the canvas windows, the camera, the target of a
// glide and the places' pins, fitted in 288 x 180. It only draws and turns input into requests;
// MinimapHost sends them to toile (ToileService) and draws the background under it.
//
// Imports QtQuick only (and its own pure minimap.js): tested off screen by qmltestrunner
// (tests/toile/qml/tst_minimap.qml).
//
// Drawing: a Repeater of Rectangles for the windows (they change only with a `scene`; each kept
// by its window's address, r9, and gliding from its own last box to its new one), ONE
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
// - context menu: a right click (a two-finger tap on a touchpad), or a press held still
//   LONG_PRESS_MS: on a pin (a workspace, « espace de travail », retours-7) "Aller ici"
//   (gotoRequested), "Renommer" (a short field in the menu: Enter sends renameRequested, Escape
//   cancels; disabled without canRename) and "Supprimer l'espace" (forgetRequested); on the map
//   "Enregistrer un espace ici" (saveRequested: the lowest free place number, the canvas point
//   under the press; disabled with a hint when the nine are taken, or when the toile loaded cannot
//   save: canSave; forget likewise with canForget), "Agrandir / Réduire la carte"
//   (largeToggleRequested) and "Épingler / Détacher la carte" (pinToggleRequested). Texts in the
//   OS's language (`lang`, minimap.js text). A press elsewhere on the map closes it and does
//   nothing else;
// - keyboard, while the map has it (the host gives it a held map or an open menu): Escape closes
//   the menu, else asks to dismiss the map (dismissRequested); F enlarges or reduces it; the Menu
//   key or Shift + F10 opens the map's menu at the camera;
// - the corner button (top left, shown while hovered): largeToggleRequested.
//
// Look: the host draws the frame's colour under the whole map; the map draws its panel (softer,
// `panelColor`) `frameInset` pixels inside its top and left edges (the frame's bands run along
// the other two), so the frame's band goes on around it. In the panel, a discreet grid in canvas
// units: lines every power of two of canvas units, 24 to 48 map pixels apart, every other one
// fading in or out as the fit changes scale (Mini.gridLevel), so it follows the map's zoom and
// pan and no line pops. The content is clipped to the panel.
//
// Pointer feedback: an open hand over the map, a closed one while pressed; the window a click
// would glide to is lit; a pin grows under the pointer (pointing hand), a dragged one too, and
// shows what its workspace is called beside it ("3 · Mails", « Espace 3 »).
Item {
    id: root

    // ---- inputs
    property var scene: null                // ToileService.scene: {windows, places, target, ...}
    property var view: ({ x: 0, y: 0, zoom: 1, w: 0, h: 0 })
    property int currentPlace: 0
    property bool moving: false             // the camera moves (a `view` came, no rest yet)
    property int animMs: 220                // the fit's animation at rest; 0 = none (also no smoothing)
    // Hover feedback: as long as the fit's (one duration, Constants.motionMs), so 0 with the
    // animations off; a host may set it.
    property int fastMs: root.animMs
    property int dragThreshold: 4
    property color windowColor: "#1affffff"
    property color borderColor: "#33ffffff"
    property color accentColor: "#5c9cf5"
    property color fgColor: "#ffffff"
    property color mutedColor: "#66ffffff"
    property color pinTextColor: "#000000"
    property string fontFamily: ""
    property real frameInset: 0             // the frame's band inside the top and left edges
    property real panelRadius: 0
    property color panelColor: "transparent"
    property color gridColor: "#0dffffff"
    property color menuColor: "#202020"
    property bool large: false              // enlarged (the menu's and the button's wording)
    property bool pinned: false             // pinned by MOD + X (the menu's wording)
    property bool resizing: false           // the host animates the map's size: the fit follows it
    // The saved places' mask (bit n-1: place n), fresher than the scene's list; -1: read the scene.
    property int placesMask: -1
    // retours-5 patch: the toile loaded can save a place here / forget one (its hello names `save` /
    // `forget`). Without, the menu's entry stays, disabled, and says why.
    property bool canSave: true
    property bool canForget: true
    // retours-7: the workspaces' names (ToileService.placeNames, index n - 1; [] reads the scene's)
    // and whether the toile loaded can rename one (its hello names `names`); the OS's language.
    property var placeNames: []
    property bool canRename: true
    property string lang: "fr"

    // ---- outputs
    readonly property bool hovered: hover.hovered
    readonly property bool dragging: area.dragging || root._pinDrag > 0
    readonly property bool menuOpen: root._menu !== null
    // The open menu's kind: "place" (a pin's), "map", "" when none.
    readonly property string menuKind: root._menu !== null ? root._menu.kind : ""
    // The open menu is the field that renames a workspace.
    readonly property bool renaming: root._menu !== null && root._menu.editing === true
    // The fit drawn now (and used to read the pointer): map = canvas * s + o.
    readonly property var shown: root._shown

    // ---- private
    property var _world: Mini.worldBounds(null, null, null, false)
    readonly property var _fit: Mini.shiftFit(Mini.fit(root._world, root.width - root.frameInset, root.height - root.frameInset, Mini.MAP_PAD), root.frameInset, root.frameInset)
    readonly property bool _frozen: area.pressed || root._pinDrag > 0
    // The fit drawn now, written once per frame of its animation (one object: whatever reads it
    // updates once per frame, not once per number; perf audit 8). Set to _fit on completion.
    property var _shown: ({ s: 1, ox: 0, oy: 0 })
    readonly property real _s: root._shown.s
    readonly property real _ox: root._shown.ox
    readonly property real _oy: root._shown.oy
    property var _fitFrom: null
    property bool _completed: false
    property var _fitTo: null
    property real _fitT: 1
    readonly property bool _animateFit: root.animMs > 0 && !root._frozen && !root.resizing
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
    property var _cam: ({ x: 0, y: 0, w: 0, h: 0 })
    readonly property real _camX: root._cam.x
    readonly property real _camY: root._cam.y
    readonly property real _camW: root._cam.w
    readonly property real _camH: root._cam.h
    property var _camFrom: null
    property var _camTo: null
    property real _camT: 1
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
    property var _menu: null                // the open menu: {kind: "place" | "map", n, x, y (map pixels)}
    property bool _menuConfirm: false       // "Supprimer le lieu" asked once: the next asks toile
    property var _longAt: null              // a press that may become a long press: {kind, n, x, y}
    property int _pinSpent: 0               // a pin whose press opened or closed the menu: no goto, no drag
    // The grid: its level from the fit drawn now, its lines over the panel.
    readonly property var _gridLevel: Mini.gridLevel(root._shown.s, Mini.GRID_PX)
    readonly property var _gridX: Mini.gridRange(root._shown.ox, root._shown.s, root._gridLevel.step, root.frameInset, root.width)
    readonly property var _gridY: Mini.gridRange(root._shown.oy, root._shown.s, root._gridLevel.step, root.frameInset, root.height)
    readonly property int _gridXCount: root._gridX.count
    readonly property int _gridYCount: root._gridY.count
    readonly property var _menuEntries: {
        const m = root._menu;
        if (m === null)
            return [];
        const L = root.lang;
        if (m.kind === "place") {
            const rename = root.canRename ? { key: "rename", text: Mini.text("rename", L) } : { key: "rename", text: Mini.text("rename", L), disabled: true, hint: root.outdatedHint };
            const forget = root.canForget ? { key: "forget", text: Mini.text(root._menuConfirm ? "forgetConfirm" : "forget", L) } : { key: "forget", text: Mini.text("forget", L), disabled: true, hint: root.outdatedHint };
            return [{ key: "goto", text: Mini.text("goto", L) }, rename, forget];
        }
        const free = root._freePlace;
        const save = !root.canSave ? { key: "save", text: Mini.text("save", L), disabled: true, hint: root.outdatedHint } : free > 0 ? { key: "save", text: Mini.text("save", L) } : { key: "save", text: Mini.text("save", L), disabled: true, hint: Mini.text("full", L) };
        return [save, { key: "large", text: Mini.text(root.large ? "shrink" : "enlarge", L) }, { key: "pin", text: Mini.text(root.pinned ? "unpin" : "pin", L) }];
    }
    // A disabled entry's hint when the toile loaded is too old for it.
    readonly property string outdatedHint: Mini.text("outdated", root.lang)
    // The lowest free place number, 0 when the nine are taken.
    readonly property int _freePlace: Mini.freePlace(root.placesMask >= 0 ? root.placesMask : Mini.placesMask(root.scene && Array.isArray(root.scene.places) ? root.scene.places : []))
    // The window a click would glide to, lit while the pointer is over the map (not over a pin:
    // a pin takes the hover).
    readonly property int _hoverWin: area.containsMouse && !area.pressed && root.scene && Array.isArray(root.scene.windows) ? Mini.hitWindow(root.scene.windows, root.shown, { x: area.mouseX, y: area.mouseY }) : -1
    readonly property var _cameraMini: {
        return root._camValid ? Mini.minRect(Mini.miniRect(root._cam, root.shown), Mini.CAMERA_MIN_W, Mini.CAMERA_MIN_H) : null;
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
    signal forgetRequested(int n)
    signal renameRequested(int n, string text)
    signal saveRequested(int n, real cx, real cy)
    signal largeToggleRequested()
    signal pinToggleRequested()
    signal dismissRequested()               // Escape with no menu open
    signal menuOpened()

    // The context menu at (x, y), map pixels: kind "place" (place n) or "map".
    function openMenu(kind, n, x, y) {
        root._flush();
        root._longAt = null;
        longPress.stop();
        root._pinDrag = 0;
        root._menuConfirm = false;
        // The canvas point under the menu, read now: the fit may move while it is open.
        const c = root._canvasAt(x, y);
        root._menu = { kind: kind, n: n, x: x, y: y, cx: c.x, cy: c.y };
        menu.current = -1;
        menu.forceActiveFocus();
        root.menuOpened();
    }

    // Workspace n's name ("" unnamed): ToileService's (fresher after a rename), else the scene's.
    function nameOf(n) {
        if (Array.isArray(root.placeNames) && root.placeNames.length >= n && n >= 1)
            return String(root.placeNames[n - 1] || "");
        const places = root.scene && Array.isArray(root.scene.places) ? root.scene.places : [];
        for (let i = 0; i < places.length; i++) {
            if (places[i].n === n)
                return typeof places[i].name === "string" ? places[i].name : "";
        }
        return "";
    }

    // What workspace n is called on the map: "3 · Mails", « Espace 3 ».
    function labelOf(n) {
        return Proto.placeLabel(n, root.nameOf(n), root.lang);
    }

    function closeMenu() {
        if (root._menu === null)
            return;
        const hadFocus = menu.activeFocus;
        root._menuConfirm = false;
        root._menu = null;
        if (hadFocus)
            root.forceActiveFocus();
    }

    function _menuRun(key) {
        const m = root._menu;
        // Forgetting a place is not undone: the first choice only asks to confirm (the menu stays,
        // the row says so, the keyboard's light stays on it).
        if (key === "forget" && m !== null && !root._menuConfirm) {
            const lit = menu.current;
            root._menuConfirm = true;
            menu.current = lit;
            return;
        }
        // Renaming: the menu becomes a short field (MinimapMenu `editing`), still the map's menu
        // (its keyboard and its grab stay); Enter sends, Escape closes it.
        if (key === "rename" && m !== null && root.canRename) {
            root._menu = { kind: m.kind, n: m.n, x: m.x, y: m.y, cx: m.cx, cy: m.cy, editing: true };
            menu.startEditing(root.nameOf(m.n));
            return;
        }
        root.closeMenu();
        if (m === null)
            return;
        if (key === "goto")
            root._gotoPlace(m.n);
        else if (key === "forget" && root.canForget)
            root.forgetRequested(m.n);
        else if (key === "save" && root.canSave && root._freePlace > 0)
            root.saveRequested(root._freePlace, m.cx, m.cy);
        else if (key === "large")
            root.largeToggleRequested();
        else if (key === "pin")
            root.pinToggleRequested();
    }

    // The keyboard's menu: at the camera's centre, else the panel's.
    function _keyMenu() {
        const c = root._cameraMini;
        const x = c !== null ? c.x + c.w / 2 : (root.width + root.frameInset) / 2;
        const y = c !== null ? c.y + c.h / 2 : (root.height + root.frameInset) / 2;
        root.openMenu("map", 0, x, y);
    }

    // A press that may become a long press (held still LONG_PRESS_MS): the menu at the press.
    function _armLongPress(kind, n, x, y) {
        root._longAt = { kind: kind, n: n, x: x, y: y };
        longPress.restart();
    }

    function _disarmLongPress() {
        root._longAt = null;
        longPress.stop();
    }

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
        const to = { x: r.x, y: r.y, w: r.w, h: r.h };
        // The same camera: nothing to move, no frame to draw (review, Important 1).
        if (camAnim.running && Mini.sameRect(root._camTo, to))
            return;
        camAnim.stop();
        if (Mini.sameRect(root._cam, to))
            return;
        // Before completion every value lands at once, as with the Behaviors (review, Important 2).
        if (root._camGlides && root._completed) {
            root._camFrom = root._cam;
            root._camTo = to;
            root._camT = 0;
            camAnim.start();
        } else {
            root._cam = to;
        }
    }

    // The scene's windows and places in ListModels updated in place (perf audit 8): a new scene
    // changes only the rows that differ, so the delegates live on instead of being made again for
    // every scene. The windows go by their key (r9, Mini.windowKeys): toile's address, so a
    // window's row is its own whatever the order (moved, never made again; a new window gets a
    // row, a closed one loses its own), or, from a toile older than r9 (no address), by order as
    // before. The rows keep the scene's order: the largest drawn first, under the others. The
    // places go by number.
    function _syncModels() {
        const ws = root.scene && Array.isArray(root.scene.windows) ? root.scene.windows : [];
        const keys = Mini.windowKeys(ws);
        const was = [];
        for (let i = 0; i < windowModel.count; i++)
            was.push(windowModel.get(i).wk);
        const ops = Mini.syncPlan(was, keys);
        const rowOf = (i) => ({ wk: keys[i], wx: ws[i].x, wy: ws[i].y, ww: ws[i].w, wh: ws[i].h, wf: ws[i].f === true, wm: ws[i].m === true });
        for (let j = 0; j < ops.length; j++) {
            const o = ops[j];
            if (o.op === "remove")
                windowModel.remove(o.at, 1);
            else if (o.op === "move")
                windowModel.move(o.from, o.to, 1);
            else
                windowModel.insert(o.at, rowOf(o.at));
        }
        for (let i = 0; i < ws.length; i++) {
            const row = rowOf(i);
            const o = windowModel.get(i);
            for (const k in row) {
                if (o[k] !== row[k])
                    windowModel.setProperty(i, k, row[k]);
            }
        }
        const ps = root.scene && Array.isArray(root.scene.places) ? root.scene.places : [];
        let same = placeModel.count === ps.length;
        for (let i = 0; same && i < ps.length; i++)
            same = placeModel.get(i).n === ps[i].n;
        if (!same)
            placeModel.clear();
        for (let i = 0; i < ps.length; i++) {
            const row = { n: ps[i].n, px: ps[i].x, py: ps[i].y, pzoom: ps[i].zoom };
            if (!same) {
                placeModel.append(row);
                continue;
            }
            const o = placeModel.get(i);
            for (const k in row) {
                if (o[k] !== row[k])
                    placeModel.setProperty(i, k, row[k]);
            }
        }
    }

    // The fit's animation (the three numbers in one progression): toward _fit when it changes,
    // at once when the fit is frozen or animations are off.
    function _toFit() {
        const to = { s: root._fit.s, ox: root._fit.ox, oy: root._fit.oy };
        // An unchanged fit (_fit is a new object at every view and scene): no animation, no frame.
        if (fitAnim.running && Mini.sameFit(root._fitTo, to))
            return;
        fitAnim.stop();
        if (Mini.sameFit(root._shown, to))
            return;
        if (!root._animateFit || !root._completed) {
            root._shown = to;
            return;
        }
        root._fitFrom = root._shown;
        root._fitTo = to;
        fitAnim.duration = root._fitMs;
        fitAnim.easing.type = root._fitEasing;
        root._fitT = 0;
        fitAnim.start();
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
        root._syncModels();
        if (root.moving)
            root._sceneWhileMoving = true;
        // A place's menu whose place is gone (forgotten): nothing left to act on.
        if (root._menu !== null && root._menu.kind === "place" && root._placeOf(root._menu.n) === null)
            root.closeMenu();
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
            root._disarmLongPress();
            root.closeMenu();
        }
    }
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Escape) {
            if (root.menuOpen)
                root.closeMenu();
            else
                root.dismissRequested();
            event.accepted = true;
        } else if (event.key === Qt.Key_F && !(event.modifiers & (Qt.ShiftModifier | Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            root.largeToggleRequested();
            event.accepted = true;
        } else if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
            root._keyMenu();
            event.accepted = true;
        }
    }
    on_FitChanged: root._toFit()
    on_FitTChanged: {
        if (!fitAnim.running || root._fitFrom === null || root._fitTo === null)
            return;
        const a = root._fitFrom, b = root._fitTo, t = root._fitT;
        root._shown = t >= 1 ? b : { s: a.s + (b.s - a.s) * t, ox: a.ox + (b.ox - a.ox) * t, oy: a.oy + (b.oy - a.oy) * t };
    }
    on_CamTChanged: {
        if (!camAnim.running || root._camFrom === null || root._camTo === null)
            return;
        const a = root._camFrom, b = root._camTo, t = root._camT;
        root._cam = t >= 1 ? b : { x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t, w: a.w + (b.w - a.w) * t, h: a.h + (b.h - a.h) * t };
    }
    Component.onCompleted: {
        root._syncModels();
        root._syncFitAnim();
        root._updateWorld();
        // Born at its fit and its camera: nothing glides in from the defaults.
        fitAnim.stop();
        camAnim.stop();
        root._shown = { s: root._fit.s, ox: root._fit.ox, oy: root._fit.oy };
        root._syncCam();
        root._completed = true;
    }

    ListModel {
        id: windowModel
    }

    ListModel {
        id: placeModel
    }

    // One progression for the fit and one for the camera, instead of a Behavior per number.
    NumberAnimation {
        id: fitAnim

        target: root
        property: "_fitT"
        from: 0
        to: 1
    }

    NumberAnimation {
        id: camAnim

        target: root
        property: "_camT"
        from: 0
        to: 1
        duration: Mini.VIEW_MS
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

        // This press does nothing more: it opened or closed the menu, or became a long press.
        property bool spent: false

        objectName: "minimapArea"
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        preventStealing: true
        hoverEnabled: true
        cursorShape: area.pressed && !area.spent ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onPressed: (mouse) => {
            if (mouse.button !== Qt.LeftButton) {
                // A right click (a touchpad's two-finger tap): the map's menu, unless a drag is on.
                if (!(area.pressedButtons & Qt.LeftButton))
                    root.openMenu("map", 0, mouse.x, mouse.y);
                area.spent = !(area.pressedButtons & Qt.LeftButton) || area.spent;
                return;
            }
            area.start = Qt.point(mouse.x, mouse.y);
            area.moved = false;
            area.spent = root.menuOpen;
            if (root.menuOpen) {
                root.closeMenu();   // a press beside the menu closes it, and only that
                return;
            }
            root._armLongPress("map", 0, mouse.x, mouse.y);
        }
        onPositionChanged: (mouse) => {
            if (!area.pressed || area.spent || !(area.pressedButtons & Qt.LeftButton))
                return;     // a hover, or a press already spent
            if (!area.moved && Math.hypot(mouse.x - area.start.x, mouse.y - area.start.y) < root.dragThreshold)
                return;
            root._disarmLongPress();
            if (!area.moved) {
                // The camera where it is when the drag starts (a glide may have gone on since
                // the press), moved by the pointer's whole travel since the press.
                root._dragStart = root._heldCentre !== null ? root._heldCentre : Mini.viewCentre(root.view);
                area.moved = true;
            }
            root._dragCamera(mouse.x, mouse.y, false);
        }
        onReleased: (mouse) => {
            if (mouse.button !== Qt.LeftButton) {
                if (!(area.pressedButtons & Qt.LeftButton))
                    area.spent = false;     // a right click alone: nothing left of it
                return;
            }
            root._disarmLongPress();
            if (area.spent) {
                area.spent = false;
                area.moved = false;
                return;
            }
            if (area.moved)
                root._dragCamera(mouse.x, mouse.y, true);
            else
                root._click(mouse.x, mouse.y);
            area.moved = false;
            root._releaseHeld();
        }
        onCanceled: {
            root._disarmLongPress();
            root._flush();
            area.moved = false;
            area.spent = false;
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

    // A press held still: the context menu (runs only during a press).
    Timer {
        id: longPress

        objectName: "minimapLongPressTimer"
        interval: Mini.LONG_PRESS_MS
        repeat: false
        onTriggered: {
            const a = root._longAt;
            if (a === null)
                return;
            if (a.kind === "place")
                root._pinSpent = a.n;
            else
                area.spent = true;
            root.openMenu(a.kind, a.n, a.x, a.y);
        }
    }

    Timer {
        id: send

        objectName: "minimapSendTimer"
        repeat: false
        onTriggered: root._flush()
    }

    // The panel: the map's content, clipped inside the frame's band.
    Item {
        id: panel

        objectName: "minimapPanel"
        x: root.frameInset
        y: root.frameInset
        width: Math.max(0, root.width - root.frameInset)
        height: Math.max(0, root.height - root.frameInset)
        clip: true

        Rectangle {
            objectName: "minimapPanelFill"
            anchors.fill: parent
            radius: root.panelRadius
            color: root.panelColor
        }

        // In the map's own pixels again: the children below place themselves in root's coordinates.
        Item {
            id: content

            x: -root.frameInset
            y: -root.frameInset
            width: root.width
            height: root.height

            // The grid, under everything: one Rectangle per line, moved by the fit. A line 1 px
            // wide stops on the corners' arc, measured from its own side nearest the edge.
            Repeater {
                model: root._gridXCount

                delegate: Rectangle {
                    id: vline

                    required property int index
                    readonly property int m: root._gridX.first + vline.index

                    objectName: "minimapGridV" + vline.index
                    readonly property real inset: Mini.gridInset(Math.min(vline.x - root.frameInset, root.width - vline.x - 1), root.panelRadius)

                    x: Math.round(vline.m * root._gridLevel.step * root._shown.s + root._shown.ox)
                    y: root.frameInset + vline.inset
                    width: 1
                    height: Math.max(0, root.height - root.frameInset - 2 * vline.inset)
                    color: root.gridColor
                    opacity: vline.m % 2 === 0 ? 1 : root._gridLevel.fade
                }
            }

            Repeater {
                model: root._gridYCount

                delegate: Rectangle {
                    id: hline

                    required property int index
                    readonly property int m: root._gridY.first + hline.index

                    objectName: "minimapGridH" + hline.index
                    readonly property real inset: Mini.gridInset(Math.min(hline.y - root.frameInset, root.height - hline.y - 1), root.panelRadius)

                    x: root.frameInset + hline.inset
                    y: Math.round(hline.m * root._gridLevel.step * root._shown.s + root._shown.oy)
                    width: Math.max(0, root.width - root.frameInset - 2 * hline.inset)
                    height: 1
                    color: root.gridColor
                    opacity: hline.m % 2 === 0 ? 1 : root._gridLevel.fade
                }
            }

        Repeater {
            model: windowModel

            delegate: Rectangle {
                id: win

                required property int index
                required property string wk     // its key: toile's address, or "#<index>" (by order)
                required property real wx
                required property real wy
                required property real ww
                required property real wh
                required property bool wf
                required property bool wm
                // r9: the canvas box drawn. A window named by its address glides there from the box
                // it was drawn at (its own, whatever the order) over animMs, one progression per
                // window that moves, nothing at rest; by order (no address: it may be another
                // window's row), before completion or with animations off, it is there at once.
                property var _box: ({ x: win.wx, y: win.wy, w: win.ww, h: win.wh })
                property var _from: null
                property var _to: null
                property real _t: 1
                readonly property var box: Mini.minRect(Mini.miniRect(win._box, root.shown), Mini.WINDOW_MIN_W, Mini.WINDOW_MIN_H)

                function _retarget() {
                    const to = { x: win.wx, y: win.wy, w: win.ww, h: win.wh };
                    if (Mini.sameRect(win._to, to))
                        return;
                    const from = win._box;
                    win._to = to;
                    if (!root._completed || root.animMs <= 0 || !Mini.keyIsAddress(win.wk) || Mini.sameRect(from, to)) {
                        glide.stop();
                        win._from = null;   // at rest: no glide, _t at 1
                        win._t = 1;
                        win._box = to;
                        return;
                    }
                    // Several of wx, wy, ww, wh change in one scene: each restarts from the box
                    // drawn, which has not moved yet (the progression at 0).
                    glide.stop();
                    win._from = from;
                    win._t = 0;
                    glide.duration = root.animMs;
                    glide.start();
                }

                // From here _box is set, no longer bound: it is the box drawn, which _retarget
                // glides from.
                Component.onCompleted: {
                    const b = { x: win.wx, y: win.wy, w: win.ww, h: win.wh };
                    win._box = b;
                    win._to = b;
                }
                onWxChanged: win._retarget()
                onWyChanged: win._retarget()
                onWwChanged: win._retarget()
                onWhChanged: win._retarget()
                on_TChanged: {
                    if (win._from !== null && win._to !== null)
                        win._box = win._t >= 1 ? win._to : Mini.lerpRect(win._from, win._to, win._t);
                }

                NumberAnimation {
                    id: glide

                    target: win
                    property: "_t"
                    from: 0
                    to: 1
                    easing.type: Easing.OutCubic
                }
                readonly property bool lit: win.index === root._hoverWin
                readonly property color base: win.wm ? Qt.rgba(root.accentColor.r, root.accentColor.g, root.accentColor.b, 0.3) : root.windowColor

                objectName: "minimapWindow" + win.index
                x: box.x
                y: box.y
                width: box.w
                height: box.h
                radius: Math.min(2, width / 3, height / 3)
                color: win.lit ? Qt.tint(win.base, Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.14)) : win.base
                border.width: 1
                border.color: win.wf ? root.accentColor : (win.lit ? Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.6) : root.borderColor)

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
            model: placeModel

            delegate: Item {
                id: pin

                required property int n
                required property real px
                required property real py
                required property real pzoom
                readonly property bool held: root._pinDrag === pin.n
                readonly property var centre: (root._pinOverride && root._pinOverride.n === pin.n) ? root._pinOverride : Mini.placeCentre({ x: pin.px, y: pin.py, zoom: pin.pzoom }, root.view.w, root.view.h)
                readonly property var at: pin.held ? root._pinAt : (pin.centre ? Mini.toMini(pin.centre, root.shown) : null)
                // The face only (the MouseArea keeps its size: a drag reads its pointer unscaled).
                property real look: pin.held || (pinArea.containsMouse && !pinArea.pressed) ? 1.2 : (pinArea.pressed ? 0.9 : 1)

                objectName: "minimapPin" + pin.n
                visible: pin.at !== null
                x: pin.at ? pin.at.x - Mini.PIN_SIZE / 2 : 0
                y: pin.at ? pin.at.y - Mini.PIN_SIZE / 2 : 0
                z: pin.held ? 2 : (pinArea.containsMouse ? 1.5 : 1)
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

                // What its workspace is called, beside the pin while the pointer is on it (on its
                // left near the map's right edge).
                Rectangle {
                    id: pinLabel

                    readonly property bool onLeft: pin.x + Mini.PIN_SIZE + 4 + pinLabel.width > root.width - 4

                    objectName: "minimapPinLabel" + pin.n
                    visible: pinArea.containsMouse && !pin.held && !root.menuOpen
                    x: pinLabel.onLeft ? -pinLabel.width - 4 : Mini.PIN_SIZE + 4
                    y: (Mini.PIN_SIZE - pinLabel.height) / 2
                    width: Math.min(160, pinText.implicitWidth + 12)
                    height: 18
                    radius: 4  // Constants.radiusSmall
                    color: root.menuColor
                    border.width: 1
                    border.color: root.borderColor

                    Text {
                        id: pinText

                        anchors.verticalCenter: parent.verticalCenter
                        x: 6
                        width: pinLabel.width - 12
                        elide: Text.ElideRight
                        text: root.labelOf(pin.n)
                        textFormat: Text.PlainText
                        color: root.fgColor
                        font.family: root.fontFamily
                        font.pixelSize: 11
                    }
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
                        const at = pinArea.mapToItem(root, mouse.x, mouse.y);
                        if (mouse.button !== Qt.LeftButton) {
                            // A right click during a drag cancels it; alone, it opens the place's
                            // menu. (Qt 6.12: if the right button goes up first, the left release
                            // then comes as `canceled`; if the left goes up first, it is a
                            // release: this flag.)
                            if (pinArea.pressedButtons & Qt.LeftButton) {
                                pinArea.cancelled = true;
                                root._pinDrag = 0;
                                root._disarmLongPress();
                            } else {
                                root.openMenu("place", pin.n, at.x, at.y);
                            }
                            return;
                        }
                        pinArea.start = Qt.point(mouse.x, mouse.y);
                        pinArea.moved = false;
                        pinArea.cancelled = false;
                        if (root.menuOpen) {
                            root.closeMenu();   // a press beside the menu closes it, and only that
                            root._pinSpent = pin.n;
                            return;
                        }
                        root._pinSpent = 0;
                        root._armLongPress("place", pin.n, at.x, at.y);
                    }
                    onPositionChanged: (mouse) => {
                        if (pinArea.cancelled || root._pinSpent === pin.n || !(pinArea.pressedButtons & Qt.LeftButton))
                            return;
                        if (!pinArea.moved && Math.hypot(mouse.x - pinArea.start.x, mouse.y - pinArea.start.y) < root.dragThreshold)
                            return;
                        root._disarmLongPress();
                        pinArea.moved = true;
                        const p = pinArea.mapToItem(root, mouse.x - pinArea.start.x + Mini.PIN_SIZE / 2, mouse.y - pinArea.start.y + Mini.PIN_SIZE / 2);
                        root._pinAt = p;
                        root._pinDrag = pin.n;
                    }
                    onReleased: (mouse) => {
                        if (mouse.button !== Qt.LeftButton)
                            return;
                        root._disarmLongPress();
                        if (root._pinSpent === pin.n) {
                            root._pinSpent = 0;
                            pinArea.moved = false;
                            pinArea.cancelled = false;
                            return;
                        }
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
                        root._disarmLongPress();
                        if (root._pinSpent === pin.n)
                            root._pinSpent = 0;
                        pinArea.moved = false;
                        pinArea.cancelled = false;
                        root._pinDrag = 0;
                    }
                }
            }
        }
        }
    }

    // The corner button: enlarge or reduce the map. Shown while the pointer is on the map.
    Item {
        id: sizeButton

        readonly property bool shown: root.hovered && root.enabled && !root.dragging

        objectName: "minimapSizeButton"
        x: root.frameInset + 6
        y: root.frameInset + 6
        width: 22
        height: 22
        opacity: sizeButton.shown ? 1 : 0
        visible: sizeButton.opacity > 0

        Rectangle {
            anchors.fill: parent
            radius: 7
            color: root.menuColor
            border.width: 1
            border.color: sizeArea.containsMouse ? Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.5) : root.borderColor
        }

        // Two corners: outwards to enlarge, inwards to reduce.
        Shape {
            anchors.fill: parent

            ShapePath {
                strokeColor: root.fgColor
                strokeWidth: 1.5
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin

                PathSvg {
                    path: root.large ? "M 10 6 L 10 10 L 6 10 M 12 16 L 12 12 L 16 12" : "M 6 10 L 6 6 L 10 6 M 16 12 L 16 16 L 12 16"
                }
            }
        }

        MouseArea {
            id: sizeArea

            objectName: "minimapSizeArea"
            anchors.fill: parent
            enabled: sizeButton.shown
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                root.closeMenu();
                root.largeToggleRequested();
            }
        }

        Behavior on opacity {
            NumberAnimation {
                duration: root.fastMs
            }
        }
    }

    MinimapMenu {
        id: menu

        readonly property var at: root._menu === null ? Qt.point(0, 0) : Mini.menuAt(root._menu.x, root._menu.y, menu.width, menu.height, root.width, root.height, root.frameInset, 4)

        objectName: "minimapMenu"
        z: 10
        visible: root._menu !== null
        x: menu.at.x
        y: menu.at.y
        entries: root._menuEntries
        title: root._menu !== null && root._menu.kind === "place" ? root.labelOf(root._menu.n) : ""
        editing: root.renaming
        placeholder: root._menu !== null ? Proto.placeTitle(root._menu.n, root.lang) : ""
        editHint: Mini.text("nameHint", root.lang)
        maxLength: Proto.NAME_MAX
        accentColor: root.accentColor
        fastMs: root.fastMs
        bgColor: root.menuColor
        borderColor: root.borderColor
        fgColor: root.fgColor
        mutedColor: root.mutedColor
        hoverColor: Qt.rgba(root.fgColor.r, root.fgColor.g, root.fgColor.b, 0.1)
        fontFamily: root.fontFamily
        onActivated: (key) => root._menuRun(key)
        onDismissed: root.closeMenu()
        onEdited: (text) => {
            const m = root._menu;
            root.closeMenu();
            if (m !== null && m.kind === "place" && root.canRename)
                root.renameRequested(m.n, text);
        }
    }
}
