pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../Utils/Morph.js" as Morph

// A panel born from the frame's edge, in the minimap's language (MorphSurface): it swells out of a
// sliver of the frame, on the edge nearest to it, and folds back into it. MorphSurface morphs
// between keyed contents that it loads; EdgeMorph is the same timeline for a panel whose content
// its host already holds (a sidebar, the drawer), so that every panel of the frame opens the same
// way without being rewritten.
//
// One timeline on one linear `progress` (0..1), Morph.js's reducer (stepState / rectAt / maskOf /
// settle), the same easings and durations as the minimap. The content's look and the surface's
// geometry read the same value, the container's course (Morph.courseAt: `progress` on the curve),
// in the same binding pass: neither trails the other by a frame nor by a curve.
//   - opening: the surface goes from the seed to `openRect` (OutQuint over `openDuration`), radius
//     included; the content grows from 0.94 to 1 and shows over the last 60 % of that way;
//   - folding: the content fades and shrinks to 0.96 over the first 30 % of the way back to the
//     seed (OutCubic over `closeDuration`).
// A change of mind mid-course starts from the current geometry and look: no jump, no flash.
//
// Geometry (the parent's coordinates): `openRect` is the panel open, live (a host's content may
// resize it at any time). `edge` is the frame's edge it is born from: by default the edge of
// `bounds` nearest to `openRect` (Morph.nearestEdge). The seed is a sliver on the side of
// `openRect` facing that edge, `seedDepth` across (the frame's band the panel's shape starts from)
// and `seedLength` along, centred at fraction `along` of that side (0.5 the middle, 0 the left or
// top end): that point stays fixed through the whole morph, and the content scales about it.
// A host whose panel is born from something other than the frame's band (a notification bubble,
// from the notch's body) gives its own `seedRect` instead; `edge` and `along` then only place the
// fixed point the content scales about.
//
// Drawing: the surface places itself at `currentRect` and clips. Its children are its background
// (a shape filling it, using `radius`); `contentData` goes into an item that has the open rect's
// size and stays where the open rect is, under the clip, faded and scaled by the timeline.
// Sharp on every frame: while busy the content is drawn into a layer of the open rect's size, at
// whole pixels and never resampled (the scale applies inside the layer, so text and shapes are
// drawn at their scaled size, not stretched from a texture); with `shape` (the host's background,
// filling the surface) the layer is cut along that shape, antialiased, so that the content never
// shows past a rounded corner or a flare while the surface is smaller than the open panel.
//
// Nothing at rest: the timeline runs only while `busy`, the content's layer only exists while
// busy, and folded the surface is not visible. With `animationsOn` false (Constants.durationFactor
// === 0: power saver, Hyprland's animations off, game mode) or a zero duration, every change lands
// on its final state at once, never busy; a cut mid-course settles at once.
//
// Created with `open` already true (a panel loaded to be shown), it opens from the seed once the
// event loop has run, so that the host's geometry is known. Closed again before that (born and
// dismissed in the same turn), it is folded already: foldDone tells the host, which may wait for it.
Item {
    id: root

    // ---- inputs
    property bool open: false
    property var openRect: ({ x: 0, y: 0, w: 0, h: 0, r: 0 })
    property var bounds: null
    property int edge: Morph.nearestEdge(root.openRect, root.bounds)
    property real along: 0.5
    property real seedDepth: 0
    property real seedLength: 2 * root._radiusOf(root.openRect)
    property real seedRadius: root._radiusOf(root.openRect)
    // An explicit seed ({x, y, w, h, r}, live), or null for the sliver of the frame's edge.
    property var seedRect: null
    property int openDuration: 220          // host: Constants.animExpressive
    property int closeDuration: 220         // host: Constants.animNormal
    property bool animationsOn: true        // host: Constants.durationFactor > 0
    // The background the content is cut along while busy (an item filling the surface), or null
    // for the surface's rectangle.
    property Item shape: null
    property alias contentData: scaler.data
    readonly property Item contentItem: holder

    // ---- outputs
    readonly property bool busy: tl.state.busy
    // The surface draws: opening, open, or folding. False only folded at rest.
    readonly property bool shown: tl.state.busy || tl.state.key !== ""
    readonly property bool settledOpen: !tl.state.busy && tl.state.key !== ""
    readonly property real progress: tl.progress
    readonly property var seed: root.seedRect ? (Morph.copyRect(root.seedRect) || Morph.rect(0, 0, 0, 0, 0)) : Morph.edgeSeed(root._open, root.edge, root.seedDepth, root.seedLength, root.along, root.seedRadius)
    readonly property var targetRect: tl.state.key === "" ? Morph.copyRect(root.seed) : root._open
    readonly property var currentRect: tl.hold ? tl.hold : Morph.rectAt(tl.state, tl.progress, root.targetRect)
    readonly property real radius: root.currentRect.r
    readonly property var look: tl.holdLook ? tl.holdLook : Morph.edgeLook(tl.state, tl.progress, tl.start)
    // The container's course (0..1) the geometry and the look are both at.
    readonly property real course: Morph.courseAt(tl.state, tl.progress)
    // The fixed point, in the open rect's (and contentItem's) coordinates.
    readonly property var anchorPoint: Morph.edgeAnchor(root._open, root.edge, root.along)
    // While busy, the union of where the morph started and where it goes; settled open, the open
    // rect; folded at rest, null. For a host that keeps an exact input mask.
    readonly property var maskRect: tl.hold ? tl.holdMask : Morph.maskOf(tl.state, root.targetRect)

    readonly property var _open: Morph.copyRect(root.openRect) || Morph.rect(0, 0, 0, 0, 0)

    // A fold, or an opening, came to its end (never for the state the surface was created in, but
    // for a birth undone in the same turn).
    signal foldDone()
    signal openDone()

    function _radiusOf(r) {
        return r ? (r.r || 0) : 0;
    }

    function _instant(key) {
        return !root.animationsOn || (key === "" ? root.closeDuration : root.openDuration) <= 0;
    }

    // The single entry point: `open` changed. Starts from the current geometry and look.
    function _retarget() {
        const key = root.open ? "open" : "";
        if (key === tl.state.key) {
            // Closed before its opening even started: folded already, and its host may wait.
            if (key === "" && !tl.state.busy && tl.pendingBirth) {
                tl.pendingBirth = false;
                root.foldDone();
            }
            return;
        }
        tl.pendingBirth = false;
        // Snapshot before anything moves, held while the timeline changes, so that no binding
        // ever sees a half-made state.
        const now = Morph.copyRect(root.currentRect);
        const look = Morph.edgeLook(tl.state, tl.progress, tl.start);
        tl.holdMask = root.maskRect;
        tl.holdLook = look;
        tl.hold = now;
        timeline.stop();
        const instant = root._instant(key);
        tl.start = look;
        const from = Object.assign({}, tl.state, { seed: Morph.copyRect(root.seed), rect: now });
        tl.progress = instant ? 1 : 0;
        tl.state = Morph.stepState(from, key, !instant, Morph.copyRect(root._open));
        // Release: the new mask first, so that the geometry never meets a stale mask.
        tl.holdMask = Morph.maskOf(tl.state, root.targetRect);
        tl.hold = null;
        tl.holdLook = null;
        tl.holdMask = null;
        if (instant) {
            root._settle();
        } else {
            timeline.duration = key === "" ? root.closeDuration : root.openDuration;
            timeline.start();
        }
    }

    function _settle() {
        tl.progress = 1;
        tl.state = Morph.settle(tl.state, root.targetRect);
        if (tl.state.key === "")
            root.foldDone();
        else
            root.openDone();
    }

    x: root.currentRect.x
    y: root.currentRect.y
    width: root.currentRect.w
    height: root.currentRect.h
    visible: root.shown
    clip: true

    onOpenChanged: {
        if (tl.ready)
            root._retarget();
    }
    onAnimationsOnChanged: {
        // Cut mid-course: the final state at once, never stuck busy.
        if (!root.animationsOn && tl.state.busy) {
            timeline.stop();
            root._settle();
        }
    }
    Component.onCompleted: {
        tl.state = Morph.initialState(root.seed);
        tl.ready = true;
        // A fresh closure: several surfaces (bubbles) may be born in the same turn.
        if (root.open) {
            tl.pendingBirth = true;
            Qt.callLater(() => root._retarget());
        }
    }

    QtObject {
        id: tl

        property var state: Morph.initialState({ x: 0, y: 0, w: 0, h: 0, r: 0 })
        property real progress: 1
        property bool ready: false
        property bool pendingBirth: false
        property var hold: null
        property var holdLook: null
        property var holdMask: null
        property var start: ({ opacity: 0, scale: Morph.IN_SCALE })
    }

    NumberAnimation {
        id: timeline

        target: tl
        property: "progress"
        from: 0
        to: 1
        easing.type: Easing.Linear
        onFinished: root._settle()
    }

    // The content, where the open rect is, under the clip. The layer (busy only) is the open rect's
    // size, so it is allocated once per morph, not on every frame as the surface grows.
    Item {
        id: holder

        objectName: "edgeMorphContent"
        z: 1
        x: root._open.x - root.currentRect.x
        y: root._open.y - root.currentRect.y
        width: root._open.w
        height: root._open.h
        // Never hidden by its opacity: an invisible item cannot keep the keyboard focus.
        opacity: root.look.opacity
        layer.enabled: root.busy
        layer.smooth: true
        layer.effect: root.shape ? shapeMask : null

        // The scale, inside the layer: the content is drawn at its scaled size.
        Item {
            id: scaler

            objectName: "edgeMorphScaler"
            width: holder.width
            height: holder.height
            transform: Scale {
                origin.x: root.anchorPoint.x
                origin.y: root.anchorPoint.y
                xScale: root.look.scale
                yScale: root.look.scale
            }
        }
    }

    // The host's background over the open rect's area (transparent where it does not reach), the
    // mask of the content's layer. Only while busy: nothing is rendered at rest.
    ShaderEffectSource {
        id: shapeSource

        objectName: "edgeMorphShapeSource"
        sourceItem: root.busy ? root.shape : null
        sourceRect: Qt.rect(holder.x, holder.y, holder.width, holder.height)
        width: holder.width
        height: holder.height
        live: true
        hideSource: false
        visible: false
    }

    Component {
        id: shapeMask

        MultiEffect {
            maskEnabled: true
            maskSource: shapeSource
            // The mask's alpha as it is (smoothstep over 0..1): the shape's antialiased edge.
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }
    }
}
