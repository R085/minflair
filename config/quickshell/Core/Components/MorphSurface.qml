pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import "../Utils/Morph.js" as Morph

// A surface that morphs: it is born from a seed (an element of the HUD already on screen), changes
// shape, size and content, and folds back into the seed. A panel never just disappears while
// another appears. The pattern of ConvexCenter, taken out once. Its sibling EdgeMorph runs the
// same timeline for a panel whose content its host already holds (the sidebars, the drawer).
//
// One morph on one linear `progress` (0..1). The container goes from its current geometry to the
// target one (OutQuint over `openDuration` when opening or switching, OutCubic over
// `closeDuration` when folding into the seed), radius included; the contents' looks are points of
// that same course (Morph.courseAt), read in the same binding pass, never a frame or a curve
// behind it:
//   1. the outgoing content fades and shrinks to 0.96 over the first 30 % of the container's way;
//   2. the incoming content grows from 0.94 to 1 and shows over its last 60 %.
//
// Geometry: the surface places itself in its parent's coordinates (x, y, width, height), from
// `seed` (same coordinates). The open rectangle has the incoming content's implicit size and keeps
// the `anchorCorner` of the seed fixed. Settled, it follows the content's implicit size and the
// seed live.
//
// Drawing: the surface draws nothing of its own. The host's children (a background using `radius`,
// a shape) are drawn under the content, which sits at z 1, anchored to `anchorCorner`. Sharp on
// every frame: while busy each content is drawn into a layer of its own size, at whole pixels and
// never resampled (the scale applies inside the layer); with `shape` (the host's background,
// filling the surface) that layer is cut along it, antialiased, instead of the surface's
// rectangle.
//
// One implementation: the timeline is Morph.js's reducer (stepState / rectAt / maskOf / settle),
// tested by node; this file only feeds it the live target and drives `progress`.
//
// Nothing at rest: folded, no Loader is active and no layer exists; the timeline runs only while
// `busy`. With `animationsOn` false (Constants.durationFactor === 0) or a zero duration, every
// change lands on its final state at once, never busy.
Item {
    id: root

    // ---- inputs
    property var seed: ({ x: 0, y: 0, w: 0, h: 0, r: 0 })
    property string contentKey: ""          // "" = folded into the seed
    property var sources: ({})              // key -> Component
    property int anchorCorner: Qt.TopLeftCorner
    property real openRadius: seed ? (seed.r || 0) : 0
    property int openDuration: 220          // host: Constants.animExpressive
    property int closeDuration: 220         // host: Constants.animNormal
    property bool animationsOn: true        // host: Constants.durationFactor > 0
    // The background the contents are cut along while busy (an item filling the surface), or null
    // for the surface's rectangle.
    property Item shape: null

    // ---- outputs
    readonly property bool busy: tl.state.busy
    readonly property string settledKey: tl.state.settledKey
    readonly property real progress: tl.progress
    // The rectangle the host puts in its window mask (parent coordinates), or null when folded at
    // rest. While busy: the union of where the morph started and where it goes, so every frame lies
    // inside it (with a corner seed inside the open rect: the final rect from the first frame, the
    // open one until a closing ends).
    readonly property var maskRect: tl.hold ? tl.holdMask : Morph.maskOf(tl.state, targetRect)
    readonly property var currentItem: tl.inSlot === 0 ? slotA.item : (tl.inSlot === 1 ? slotB.item : null)
    readonly property var currentRect: tl.hold ? tl.hold : Morph.rectAt(tl.state, tl.progress, targetRect)
    readonly property real radius: currentRect.r
    // The container's course (0..1) the geometry and the looks are all at.
    readonly property real course: Morph.courseAt(tl.state, tl.progress)

    // Where the surface goes: the seed when folded, else the incoming content's size at the corner.
    readonly property var targetRect: tl.state.key === "" || !currentItem ? Morph.copyRect(_seed()) : _openRect(currentItem)

    function _seed() {
        return seed || ({ x: 0, y: 0, w: 0, h: 0, r: 0 });
    }

    function _openRect(item) {
        if (!item)
            return Morph.copyRect(_seed());     // a source that failed to load: never throw
        return Morph.anchoredRect({ w: item.implicitWidth, h: item.implicitHeight, r: openRadius }, anchorCorner, _seed());
    }

    function _slot(i) {
        return i === 0 ? slotA : slotB;
    }

    function _look(i) {
        if (i < 0 || !_slot(i).active)
            return { opacity: 0, scale: Morph.IN_SCALE };
        if (!tl.state.busy)
            return { opacity: 1, scale: 1 };
        const c = Morph.courseAt(tl.state, tl.progress);
        if (i === tl.inSlot)
            return Morph.incomingFrom(c, tl.start[i]);
        return Morph.outgoingFrom(c, tl.start[i]);
    }

    function _unload(i) {
        const s = _slot(i);
        s.active = false;
        s.sourceComponent = null;
        tl.keys[i] = "";
    }

    function _instant(key) {
        return !animationsOn || tl.bornOpen || (key === "" ? closeDuration : openDuration) <= 0;
    }

    // The single entry point: a new target. Starts from the current geometry and looks.
    function _retarget() {
        let key = contentKey;
        if (key !== "" && !(sources && sources[key])) {
            console.warn("MorphSurface: no source for key", key);
            key = "";
        }
        if (key === tl.state.key)
            return;
        // Snapshot before anything moves, and hold it while the slots and the timeline change, so
        // no binding ever sees a half-made state.
        const now = Morph.copyRect(currentRect);
        const looks = [_look(0), _look(1)];
        tl.holdMask = maskRect;
        tl.hold = now;
        timeline.stop();

        // 1. The slots. The one already holding `key` comes back; else the more visible one goes out
        //    and the other is (re)loaded with `key`.
        let inSlot = -1;
        let outSlot = -1;
        if (key !== "" && tl.keys[0] === key)
            inSlot = 0;
        else if (key !== "" && tl.keys[1] === key)
            inSlot = 1;
        if (inSlot >= 0) {
            outSlot = _slot(1 - inSlot).active ? 1 - inSlot : -1;
        } else {
            const vis0 = slotA.active ? looks[0].opacity : -1;
            const vis1 = slotB.active ? looks[1].opacity : -1;
            outSlot = vis0 < 0 && vis1 < 0 ? -1 : (vis0 >= vis1 ? 0 : 1);
            const free = outSlot === 0 ? 1 : 0;
            if (_slot(free).active)
                _unload(free);
            if (key !== "") {
                inSlot = free;
                looks[free] = { opacity: 0, scale: Morph.IN_SCALE };
            }
        }
        tl.start = [looks[0], looks[1]];
        if (inSlot >= 0 && !_slot(inSlot).active) {
            tl.keys[inSlot] = key;
            _slot(inSlot).sourceComponent = sources[key];
            _slot(inSlot).active = true;    // synchronous: implicit size known now
        }
        // A source whose component fails to load leaves a null item: fold instead (as an unknown key).
        if (inSlot >= 0 && !_slot(inSlot).item) {
            console.warn("MorphSurface: the source of key", key, "did not load");
            _unload(inSlot);
            inSlot = -1;
            key = "";
        }
        tl.outSlot = outSlot;
        tl.inSlot = inSlot;

        // 2. The timeline, from `now` to the real open rect (the content is loaded).
        let instant = _instant(key);
        const from = Object.assign({}, tl.state, { seed: Morph.copyRect(_seed()), rect: now });
        if (key === tl.state.key) {
            // Only after a failed load, back on the key already in place: a fold under way starts
            // again from here (no jump); at rest nothing moves.
            if (tl.state.busy)
                from.key = null;
            else
                instant = true;
        }
        const openRect = inSlot >= 0 ? _openRect(_slot(inSlot).item) : null;
        tl.progress = instant ? 1 : 0;
        tl.state = Morph.stepState(from, key, !instant, openRect);
        if (instant) {
            _settle();
        } else {
            timeline.duration = key === "" ? closeDuration : openDuration;
            timeline.start();
        }
        // Release: the new mask first, so that the geometry never meets a stale mask.
        tl.holdMask = Morph.maskOf(tl.state, targetRect);
        tl.hold = null;
        tl.holdMask = null;
    }

    function _settle() {
        if (tl.outSlot >= 0)
            _unload(tl.outSlot);
        tl.outSlot = -1;
        if (tl.state.key === "" && tl.inSlot >= 0)
            _unload(tl.inSlot);
        if (tl.state.key === "")
            tl.inSlot = -1;
        tl.progress = 1;
        tl.state = Morph.settle(tl.state, targetRect);
    }

    x: currentRect.x
    y: currentRect.y
    width: currentRect.w
    height: currentRect.h
    clip: tl.state.busy

    onContentKeyChanged: {
        // Before completion the inputs may come in any order: Component.onCompleted handles it.
        if (tl.ready)
            _retarget();
    }
    onAnimationsOnChanged: {
        // Cut mid-course (game mode, power saver): the final state at once, never stuck busy.
        if (!animationsOn && tl.state.busy) {
            timeline.stop();
            _settle();
        }
    }
    Component.onCompleted: {
        tl.state = Morph.initialState(_seed());
        tl.ready = true;
        if (contentKey !== "") {
            tl.bornOpen = true;     // born open: no morph from nothing
            _retarget();
            tl.bornOpen = false;
        }
    }

    // One content slot, at `corner` of the surface, scaled about that corner. The layer (busy only)
    // is the content's own size at whole pixels; the scale applies inside it.
    component Slot: Item {
        id: slot

        property var look: ({ opacity: 1, scale: 1 })
        property int corner: Qt.TopLeftCorner
        property bool morphing: false
        property Item shape: null
        property alias active: loader.active
        property alias sourceComponent: loader.sourceComponent
        readonly property alias item: loader.item

        visible: loader.active
        z: 1
        width: loader.width
        height: loader.height
        x: (corner & 1) && parent ? parent.width - width : 0
        y: (corner & 2) && parent ? parent.height - height : 0
        opacity: look.opacity
        layer.enabled: morphing && loader.active
        layer.smooth: true
        layer.effect: slot.shape ? slotMask : null

        Loader {
            id: loader

            active: false
            asynchronous: false
            transformOrigin: (slot.corner & 1) ? ((slot.corner & 2) ? Item.BottomRight : Item.TopRight) : ((slot.corner & 2) ? Item.BottomLeft : Item.TopLeft)
            scale: slot.look.scale
        }

        // The surface's background over this slot's area: the mask of its layer, while busy only.
        ShaderEffectSource {
            id: slotShape

            sourceItem: slot.layer.enabled ? slot.shape : null
            sourceRect: Qt.rect(slot.x, slot.y, slot.width, slot.height)
            width: slot.width
            height: slot.height
            live: true
            hideSource: false
            visible: false
        }

        Component {
            id: slotMask

            MultiEffect {
                maskEnabled: true
                maskSource: slotShape
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
        }
    }

    QtObject {
        id: tl

        property var state: Morph.initialState({ x: 0, y: 0, w: 0, h: 0, r: 0 })
        property real progress: 1
        property bool ready: false
        property bool bornOpen: false
        property var hold: null
        property var holdMask: null
        property int inSlot: -1
        property int outSlot: -1
        property var keys: ["", ""]
        property var start: [{ opacity: 1, scale: 1 }, { opacity: 1, scale: 1 }]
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

    Slot {
        id: slotA

        objectName: "morphSlotA"
        look: root._look(0)
        corner: root.anchorCorner
        morphing: root.busy
        shape: root.shape
    }

    Slot {
        id: slotB

        objectName: "morphSlotB"
        look: root._look(1)
        corner: root.anchorCorner
        morphing: root.busy
        shape: root.shape
    }
}
