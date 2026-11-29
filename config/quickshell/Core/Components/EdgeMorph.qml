import QtQuick
import "../Utils/Morph.js" as Morph

// A panel born from the frame's edge, in the minimap's language (MorphSurface): it swells out of a
// sliver of the frame, on the edge nearest to it, and folds back into it. MorphSurface morphs
// between keyed contents that it loads; EdgeMorph is the same timeline for a panel whose content
// its host already holds (a sidebar, the drawer), so that every panel of the frame opens the same
// way without being rewritten.
//
// One timeline on one linear `progress` (0..1), Morph.js's reducer (stepState / rectAt / maskOf /
// settle), the same easings and durations as the minimap:
//   - opening: the surface goes from the seed to `openRect` (OutQuint over `openDuration`), radius
//     included; the content grows from 0.94 to 1 and shows over the last 60 %;
//   - folding: the content fades and shrinks to 0.96 over the first 30 %, the surface goes back
//     to the seed (OutCubic over `closeDuration`).
// A change of mind mid-course starts from the current geometry and look: no jump, no flash.
//
// Geometry (the parent's coordinates): `openRect` is the panel open, live (a host's content may
// resize it at any time). `edge` is the frame's edge it is born from: by default the edge of
// `bounds` nearest to `openRect` (Morph.nearestEdge). The seed is a sliver on the side of
// `openRect` facing that edge, `seedDepth` across (the frame's band the panel's shape starts from)
// and `seedLength` along, centred at fraction `along` of that side (0.5 the middle, 0 the left or
// top end): that point stays fixed through the whole morph, and the content scales about it.
//
// Drawing: the surface places itself at `currentRect` and clips. Its children are its background
// (a shape filling it, using `radius`); `contentData` goes into an item that has the open rect's
// size and stays where the open rect is, under the clip, faded and scaled by the timeline.
//
// Nothing at rest: the timeline runs only while `busy`, the content's layer only exists while
// busy, and folded the surface is not visible. With `animationsOn` false (Constants.durationFactor
// === 0: power saver, Hyprland's animations off, game mode) or a zero duration, every change lands
// on its final state at once, never busy; a cut mid-course settles at once.
//
// Created with `open` already true (a panel loaded to be shown), it opens from the seed once the
// event loop has run, so that the host's geometry is known.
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
    property int openDuration: 500          // host: Constants.animExpressive
    property int closeDuration: 250         // host: Constants.animNormal
    property bool animationsOn: true        // host: Constants.durationFactor > 0
    property alias contentData: holder.data
    readonly property Item contentItem: holder

    // ---- outputs
    readonly property bool busy: tl.state.busy
    // The surface draws: opening, open, or folding. False only folded at rest.
    readonly property bool shown: tl.state.busy || tl.state.key !== ""
    readonly property bool settledOpen: !tl.state.busy && tl.state.key !== ""
    readonly property real progress: tl.progress
    readonly property var seed: Morph.edgeSeed(root._open, root.edge, root.seedDepth, root.seedLength, root.along, root.seedRadius)
    readonly property var targetRect: tl.state.key === "" ? Morph.copyRect(root.seed) : root._open
    readonly property var currentRect: tl.hold ? tl.hold : Morph.rectAt(tl.state, tl.progress, root.targetRect)
    readonly property real radius: root.currentRect.r
    readonly property var look: tl.holdLook ? tl.holdLook : Morph.edgeLook(tl.state, tl.progress, tl.start)
    // The fixed point, in the open rect's (and contentItem's) coordinates.
    readonly property var anchorPoint: Morph.edgeAnchor(root._open, root.edge, root.along)
    // While busy, the union of where the morph started and where it goes; settled open, the open
    // rect; folded at rest, null. For a host that keeps an exact input mask.
    readonly property var maskRect: tl.hold ? tl.holdMask : Morph.maskOf(tl.state, root.targetRect)

    readonly property var _open: Morph.copyRect(root.openRect) || Morph.rect(0, 0, 0, 0, 0)

    // A fold, or an opening, came to its end (never for the state the surface was created in).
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
        if (key === tl.state.key)
            return;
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
        if (root.open)
            Qt.callLater(root._retarget);
    }

    QtObject {
        id: tl

        property var state: Morph.initialState({ x: 0, y: 0, w: 0, h: 0, r: 0 })
        property real progress: 1
        property bool ready: false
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

    // The content, where the open rect is, under the clip.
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
        transform: Scale {
            origin.x: root.anchorPoint.x
            origin.y: root.anchorPoint.y
            xScale: root.look.scale
            yScale: root.look.scale
        }
    }
}
