import QtQuick
import "../Utils/Morph.js" as Morph

// A surface that morphs: it is born from a seed (an element of the HUD already on screen), changes
// shape, size and content, and folds back into the seed. A panel never just disappears while
// another appears. The pattern of ConvexBottomHost / ConvexCenter, taken out once.
//
// One morph, three overlapping times on one linear `progress` (0..1):
//   1. the outgoing content fades and shrinks to 0.96 (first 30 %);
//   2. the container goes from its current geometry to the target one (OutQuint over
//      `openDuration` when opening or switching, OutCubic over `closeDuration` when folding into
//      the seed), radius included;
//   3. the incoming content grows from 0.94 to 1 and shows (last 60 %).
//
// Geometry: the surface places itself in its parent's coordinates (x, y, width, height), from
// `seed` (same coordinates). The open rectangle has the incoming content's implicit size and keeps
// the `anchorCorner` of the seed fixed. Settled, it follows the content's implicit size and the
// seed live.
//
// Drawing: the surface draws nothing of its own. The host's children (a background using `radius`,
// a shape) are drawn under the content, which sits at z 1, anchored to `anchorCorner`.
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
    property int openDuration: 500          // host: Constants.animExpressive
    property int closeDuration: 250         // host: Constants.animNormal
    property bool animationsOn: true        // host: Constants.durationFactor > 0

    // ---- outputs
    readonly property bool busy: tl.state.busy
    readonly property string settledKey: tl.state.settledKey
    readonly property real progress: tl.progress
    // The rectangle the host puts in its window mask (parent coordinates), or null when folded at
    // rest: the target from the first frame of an opening, the open one until a closing ends.
    readonly property var maskRect: Morph.maskRect(tl.state.busy ? Morph.unionRect(tl.fromOpen ? tl.state.from : null, tl.state.key !== "" ? targetRect : null) : targetRect, tl.state.key, tl.state.busy)
    readonly property var currentItem: tl.inSlot === 0 ? slotA.item : (tl.inSlot === 1 ? slotB.item : null)
    readonly property var currentRect: tl.hold ? tl.hold : (tl.state.busy ? Morph.mixRect(tl.state.from, targetRect, Morph.ease(tl.progress, tl.state.opening)) : targetRect)
    readonly property real radius: currentRect.r

    // Where the surface goes: the seed when folded, else the incoming content's size at the corner.
    readonly property var targetRect: {
        const s = seed || ({ x: 0, y: 0, w: 0, h: 0, r: 0 });
        const item = currentItem;
        if (tl.state.key === "" || !item)
            return Morph.copyRect(s);
        return Morph.anchoredRect({ w: item.implicitWidth, h: item.implicitHeight, r: openRadius }, anchorCorner, s);
    }

    function _slot(i) {
        return i === 0 ? slotA : slotB;
    }

    function _look(i) {
        if (i < 0 || !_slot(i).active)
            return { opacity: 0, scale: Morph.IN_SCALE };
        if (!tl.state.busy)
            return { opacity: 1, scale: 1 };
        if (i === tl.inSlot)
            return Morph.incomingFrom(tl.progress, tl.start[i]);
        return Morph.outgoingFrom(tl.progress, tl.start[i]);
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
        const instant = _instant(key);
        // Snapshot before anything moves.
        const now = Morph.copyRect(currentRect);
        const looks = [_look(0), _look(1)];
        const wasOpen = tl.state.busy || tl.state.key !== "";
        // Held while the timeline and the slots change, so no binding ever sees a half-made state.
        tl.hold = now;

        // 1. The timeline first: at progress 0 the geometry stays `now` whatever the slots do next.
        timeline.stop();
        tl.progress = instant ? 1 : 0;
        tl.fromOpen = wasOpen;
        tl.state = Morph.stepState(Object.assign({}, tl.state, { rect: now }), key, !instant, now);

        // 2. The slots. The one already holding `key` comes back; else the more visible one goes out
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
        tl.outSlot = outSlot;
        tl.inSlot = inSlot;

        if (instant) {
            _settle();
            tl.hold = null;
            return;
        }
        // The open geometry is only known once the content is loaded: complete the reducer's target.
        tl.state = Object.assign({}, tl.state, { to: Morph.copyRect(targetRect) });
        timeline.duration = key === "" ? closeDuration : openDuration;
        timeline.start();
        tl.hold = null;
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
        tl.state = Morph.settle(Object.assign({}, tl.state, { to: Morph.copyRect(targetRect) }));
    }

    x: currentRect.x
    y: currentRect.y
    width: currentRect.w
    height: currentRect.h
    clip: tl.state.busy

    onContentKeyChanged: _retarget()
    onAnimationsOnChanged: {
        // Cut mid-course (game mode, power saver): the final state at once, never stuck busy.
        if (!animationsOn && tl.state.busy) {
            timeline.stop();
            _settle();
        }
    }
    Component.onCompleted: {
        tl.state = Morph.initialState(seed || { x: 0, y: 0, w: 0, h: 0, r: 0 });
        if (contentKey !== "") {
            tl.bornOpen = true;     // born open: no morph from nothing
            _retarget();
            tl.bornOpen = false;
        }
    }

    QtObject {
        id: tl

        property var state: Morph.initialState({ x: 0, y: 0, w: 0, h: 0, r: 0 })
        property real progress: 1
        property bool fromOpen: false
        property bool bornOpen: false
        property var hold: null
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

    Loader {
        id: slotA

        readonly property var look: root._look(0)

        objectName: "morphSlotA"
        active: false
        asynchronous: false
        visible: active
        z: 1
        x: (root.anchorCorner & 1) ? root.width - width : 0
        y: (root.anchorCorner & 2) ? root.height - height : 0
        opacity: look.opacity
        scale: look.scale
        transformOrigin: (root.anchorCorner & 1) ? ((root.anchorCorner & 2) ? Item.BottomRight : Item.TopRight) : ((root.anchorCorner & 2) ? Item.BottomLeft : Item.TopLeft)
        layer.enabled: root.busy && active
    }

    Loader {
        id: slotB

        readonly property var look: root._look(1)

        objectName: "morphSlotB"
        active: false
        asynchronous: false
        visible: active
        z: 1
        x: (root.anchorCorner & 1) ? root.width - width : 0
        y: (root.anchorCorner & 2) ? root.height - height : 0
        opacity: look.opacity
        scale: look.scale
        transformOrigin: (root.anchorCorner & 1) ? ((root.anchorCorner & 2) ? Item.BottomRight : Item.TopRight) : ((root.anchorCorner & 2) ? Item.BottomLeft : Item.TopLeft)
        layer.enabled: root.busy && active
    }
}
