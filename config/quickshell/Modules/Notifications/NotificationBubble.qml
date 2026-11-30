import QtQuick
import "../../Core/Utils/Morph.js" as Morph

// A bubble born from a seed: a small blob hidden in the island's capsule, that comes out of it and
// grows until it surrounds its content (a notification's icon and text), then folds back into it.
// The morph language of MorphSurface and EdgeMorph, with a seed given by the host (the capsule)
// instead of one taken from the frame's edge.
//
// One timeline on one linear `progress` (0..1), Morph.js's reducer (stepState / rectAt / maskOf /
// settle), the same easings as the other morphs:
//   - opening: the surface goes from `seedRect` to `openRect` (OutQuint over `openDuration`),
//     radius included; the content grows from 0.94 to 1 and shows over the last 60 %;
//   - folding: the content fades and shrinks to 0.96 over the first 30 %, the surface goes back
//     to the seed (OutCubic over `closeDuration`).
// A change of mind mid-course starts from the current geometry and look: no jump, no flash. Both
// rectangles are live (the capsule changes size, the stack slides up): the morph follows them.
//
// Drawing: the surface places itself at `currentRect` and clips. Its children are its background
// (a shape filling it, using `radius`) and its input handlers; `contentData` goes into an item that
// has the open rect's size and stays where the open rect is, scaled about the middle of its top
// side (the side facing the capsule).
//
// Nothing at rest: the timeline runs only while `busy`, the content's layer only exists while
// busy. With `animationsOn` false (Constants.durationFactor === 0) or a zero duration, every
// change lands on its final state at once; a cut mid-course settles at once.
//
// Created with `open` already true, it opens from the seed once the event loop has run, so that
// the host's geometry is known.
Item {
    id: root

    // ---- inputs
    property bool open: false
    property var seedRect: ({ x: 0, y: 0, w: 0, h: 0, r: 0 })
    property var openRect: ({ x: 0, y: 0, w: 0, h: 0, r: 0 })
    property int openDuration: 500
    property int closeDuration: 250
    property bool animationsOn: true
    property alias contentData: holder.data
    readonly property Item contentItem: holder

    // ---- outputs
    readonly property bool busy: tl.state.busy
    readonly property bool shown: tl.state.busy || tl.state.key !== ""
    readonly property bool settledOpen: !tl.state.busy && tl.state.key !== ""
    readonly property real progress: tl.progress
    readonly property var targetRect: tl.state.key === "" ? root._seed : root._open
    readonly property var currentRect: tl.hold ? tl.hold : Morph.rectAt(tl.state, tl.progress, root.targetRect)
    readonly property real radius: root.currentRect.r
    readonly property var look: tl.holdLook ? tl.holdLook : Morph.edgeLook(tl.state, tl.progress, tl.start)
    readonly property var maskRect: tl.hold ? tl.holdMask : Morph.maskOf(tl.state, root.targetRect)

    readonly property var _open: Morph.copyRect(root.openRect) || Morph.rect(0, 0, 0, 0, 0)
    readonly property var _seed: Morph.copyRect(root.seedRect) || Morph.rect(0, 0, 0, 0, 0)

    signal foldDone()
    signal openDone()

    function _instant(key) {
        return !root.animationsOn || (key === "" ? root.closeDuration : root.openDuration) <= 0;
    }

    function _retarget() {
        const key = root.open ? "open" : "";
        if (key === tl.state.key) {
            // Closed before its opening even started (it was born and dismissed in the same turn
            // of the event loop): it is folded already, and its host waits for that.
            if (key === "" && !tl.state.busy && tl.pendingBirth) {
                tl.pendingBirth = false;
                root.foldDone();
            }
            return;
        }
        tl.pendingBirth = false;
        const now = Morph.copyRect(root.currentRect);
        const look = Morph.edgeLook(tl.state, tl.progress, tl.start);
        tl.holdMask = root.maskRect;
        tl.holdLook = look;
        tl.hold = now;
        timeline.stop();
        const instant = root._instant(key);
        tl.start = look;
        const from = Object.assign({}, tl.state, { seed: Morph.copyRect(root._seed), rect: now });
        tl.progress = instant ? 1 : 0;
        tl.state = Morph.stepState(from, key, !instant, Morph.copyRect(root._open));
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
        if (!root.animationsOn && tl.state.busy) {
            timeline.stop();
            root._settle();
        }
    }
    Component.onCompleted: {
        tl.state = Morph.initialState(root._seed);
        tl.ready = true;
        // A fresh closure: Qt.callLater keeps one call per function, and several bubbles may be
        // born in the same turn of the event loop.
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

    Item {
        id: holder

        objectName: "bubbleContent"
        z: 1
        x: root._open.x - root.currentRect.x
        y: root._open.y - root.currentRect.y
        width: root._open.w
        height: root._open.h
        opacity: root.look.opacity
        layer.enabled: root.busy
        transform: Scale {
            origin.x: root._open.w / 2
            origin.y: 0
            xScale: root.look.scale
            yScale: root.look.scale
        }
    }
}
