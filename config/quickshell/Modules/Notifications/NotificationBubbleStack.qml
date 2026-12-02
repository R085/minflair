pragma ComponentBehavior: Bound

import QtQuick
import "../../Core/Utils/NotifBubbles.js" as Bubbles

// The notifications of a burst, as bubbles under the island's capsule. The capsule keeps the first
// one (NotificationService routes it there, as before); each next one that comes while the capsule
// or the stack still shows one is born from the capsule as a bubble (NotificationBubble) that grows
// until it surrounds its icon and text, under the capsule and under the bubbles already there.
// They leave in the order they appeared, one at a time, each folding back into the capsule while
// the others slide up.
//
// Buffer: at most `maxShown` bubbles, each at most `maxBubbleHeight` high; the rest is counted in a
// "+N" pill under the last bubble (a click opens the notification centre). Nothing covers more than
// the band `maxBandHeight` under the capsule. A critical notification never times out and always
// gets a bubble: when the stack is full, the oldest normal bubble folds back into the counter to
// make room (only when every bubble is critical does it wait there; the counter then takes
// `alertColor`). The queue's rules are
// NotifBubbles.js's (tested by node); this file feeds it the notifications' times and draws it.
//
// Interactions, as on the capsule: hovering a bubble, the counter (or the capsule: `externalHover`)
// pauses every bubble's time; a click (left or right) or a horizontal drag past a quarter of its
// width or an upward flick dismisses a bubble (it stays in the history, `dismissed` tells the host).
//
// Nothing at rest: a notification is watched only while queued; the departure timer runs only
// while a bubble waits its turn to leave; the slide of the stack is a Behavior (it runs only when
// a place changes). With `animationsOn` false, every change is immediate and the departures are
// not spaced.
//
// A notification is an object with `notificationId`, `popup` (false when its time is up or it was
// closed), `progress` (time left, 1..0), `urgency` (2: critical) and `lock(scope)` /
// `unlock(scope)` (NotificationData).
Item {
    id: stack

    // ---- inputs
    // The capsule, in the parent's coordinates: the bubbles are born from it and hang under it.
    property var capsuleRect: ({ x: 0, y: 0, w: 0, h: 0 })
    property int maxShown: Bubbles.MAX_SHOWN
    property real minRemaining: Bubbles.MIN_REMAINING
    property int gap: 8
    property int minBubbleWidth: 160
    property int maxBubbleWidth: 380
    property int minBubbleHeight: 36
    property int maxBubbleHeight: 96
    property int bubbleRadius: 20
    property int seedSize: 36
    property int counterHeight: 28
    property bool suspended: false          // a panel of the island is open: the stack hides
    // Only the critical ones show (one of the HUD's own windows has the keyboard): the normal
    // bubbles fold back into the capsule, keeping their place in the queue, and come back after;
    // the counter shows only when it holds a critical one. A critical one is never hidden here.
    property bool suspendNormal: false
    property bool externalHover: false      // the capsule is hovered
    property bool animationsOn: true
    property int openDuration: 220
    property int closeDuration: 220
    property int slideDuration: 220
    property int departureGap: 220
    property string lockScope: "bubbles"
    // The content of a bubble: its item gets `notifData`; its implicit size is the bubble's.
    property Component contentComponent: null
    // The shape under the content: its item gets `radius` and `critical` (urgency 2).
    property Component backgroundComponent: defaultBackground
    property color counterColor: "#ffffff"
    property color alertColor: "#ff6b6b"
    property string fontFamily: ""
    property int counterFontSize: 12

    // ---- outputs
    readonly property int count: _view.count
    readonly property int shownCount: _view.shown.length
    readonly property int hiddenCount: _view.hidden
    readonly property bool hiddenCritical: _view.hiddenCritical
    readonly property bool hovered: _hovered
    // The bubbles' band at rest (parent coordinates), or null when the stack is empty or hidden:
    // the host puts it in its window's input mask.
    readonly property var maskRect: suspended ? null : _band
    // Something of the stack is on screen (a bubble shown or leaving, the counter): a host that sizes
    // its window to the bubbles keeps them whole until this is false.
    readonly property bool present: rendered.count > 0 || _band !== null
    // The highest the band can be: maxShown bubbles, the counter and the gaps.
    readonly property real maxBandHeight: gap + maxShown * (maxBubbleHeight + gap) + counterHeight

    readonly property real centerX: capsuleRect.x + capsuleRect.w / 2
    readonly property real bandTop: capsuleRect.y + capsuleRect.h + gap
    readonly property var seedRect: ({
        x: centerX - seedSize / 2,
        y: capsuleRect.y + capsuleRect.h - seedSize,
        w: seedSize,
        h: seedSize,
        r: seedSize / 2
    })

    signal dismissed(var notifData)
    signal overflowActivated()
    // A bubble's turn came: it leaves (its time was up).
    signal departed(string id)
    // A notification left the stack on its own (its time was up, or its app closed it), shown or
    // hidden: the host cleans it up as the capsule would (a closed or transient one leaves the
    // history). Never for remove / clear / a dismissal by the user.
    signal gone(var notifData)

    // ---- state (changes only on events)
    property var _q: Bubbles.initialState()
    property var _view: Bubbles.summary(_q)
    property var _nds: ({})             // id -> notification
    property var _watch: ({})           // id -> popupChanged handler
    property var _uidOf: ({})           // id -> uid of its bubble on screen
    property var _heights: ({})         // uid -> height
    property var _widths: ({})          // uid -> width
    property var _slots: ({})           // uid -> y under bandTop
    property real _counterY: 0
    property var _band: null
    property int _uidSeq: 0
    property int _hoverCount: 0
    property bool _hovered: false
    property double _lastDeparture: 0
    property var _folded: []
    property bool _removing: false
    property int _lastHidden: 1

    function keyOf(nd) {
        return nd ? String(nd.notificationId) : "";
    }

    function has(id) {
        return Bubbles.has(_q, String(id));
    }

    // A notification for the stack. One already queued is refreshed instead.
    function push(nd) {
        const id = keyOf(nd);
        if (id === "")
            return;
        if (has(id)) {
            refresh(nd);
            return;
        }
        const nds = Object.assign({}, _nds);
        nds[id] = nd;
        _nds = nds;
        _watchItem(id, nd);
        if (_hovered)
            nd.lock(lockScope);
        _apply(Bubbles.arrive(_q, id, nd.urgency === 2));
        _fill();
    }

    // A queued notification came again (its content changed, its time restarted).
    function refresh(nd) {
        const id = keyOf(nd);
        if (!has(id))
            return;
        if (nd.popup)
            _apply(Bubbles.refresh(_q, id, nd.urgency === 2));
        else
            _expire(id);
    }

    // Out now (removed from the history, closed): a shown bubble folds back into the capsule.
    function remove(id) {
        const key = String(id);
        if (!has(key))
            return;
        _removing = true;
        _apply(Bubbles.remove(_q, key));
        _removing = false;
        _fill();
    }

    // Everything out now (the history was cleared).
    function clear() {
        let s = _q;
        _q.items.forEach((it) => {
            s = Bubbles.remove(s, it.id);
        });
        _removing = true;
        _apply(s);
        _removing = false;
    }

    // The user dismissed a bubble (click, drag): out now, the notification stays in the history.
    function dismiss(id) {
        const nd = _nds[id];
        remove(id);
        if (nd)
            stack.dismissed(nd);
    }

    function _watchItem(id, nd) {
        const fn = () => {
            if (!Bubbles.has(stack._q, id))
                return;
            if (nd.popup)
                stack._apply(Bubbles.refresh(stack._q, id, nd.urgency === 2));
            else
                stack._expire(id);
        };
        nd.popupChanged.connect(fn);
        const w = Object.assign({}, _watch);
        w[id] = fn;
        _watch = w;
    }

    function _unwatch(id) {
        const nd = _nds[id];
        const fn = _watch[id];
        if (nd && fn) {
            try {
                nd.popupChanged.disconnect(fn);
            } catch (e) {
                // The notification is already gone.
            }
        }
        const w = Object.assign({}, _watch);
        delete w[id];
        _watch = w;
    }

    function _expire(id) {
        _apply(Bubbles.expire(_q, id));
        _scheduleDeparture();
    }

    // The single place where the queue changes: what left is unwatched, unlocked and folded; what
    // shows now gets a bubble.
    function _apply(next) {
        if (next === _q)
            return;
        const removed = Bubbles.removedIds(_q, next);
        const unshown = Bubbles.unshownIds(_q, next);
        const fresh = Bubbles.newlyShown(_q, next);
        _q = next;
        if (removed.length > 0) {
            const nds = Object.assign({}, _nds);
            for (const id of removed) {
                if (!_removing && nds[id])
                    stack.gone(nds[id]);
                _unwatch(id);
                if (nds[id])
                    nds[id].unlock(lockScope);
                delete nds[id];
            }
            _nds = nds;
        }
        // Left, or back in the counter (a critical one took its place): its bubble folds.
        if (unshown.length > 0) {
            const uids = Object.assign({}, _uidOf);
            for (const id of unshown) {
                const row = _rowOf(uids[id]);
                delete uids[id];
                if (row >= 0)
                    rendered.setProperty(row, "leaving", true);
            }
            _uidOf = uids;
        }
        if (fresh.length > 0) {
            const uids = Object.assign({}, _uidOf);
            for (const id of fresh) {
                _uidSeq += 1;
                const uid = id + "#" + _uidSeq;
                uids[id] = uid;
                rendered.append({ uid: uid, key: id, notifData: _nds[id], leaving: false });
            }
            _uidOf = uids;
        }
        _view = Bubbles.summary(_q);
        _relayout();
    }

    function _fill() {
        const remaining = {};
        for (const it of _q.items) {
            const nd = _nds[it.id];
            if (!it.shown && nd && nd.progress !== undefined)
                remaining[it.id] = typeof nd.timeLeft === "function" ? nd.timeLeft() : nd.progress;
        }
        _apply(Bubbles.fill(_q, { maxShown: maxShown, minRemaining: minRemaining, remaining: remaining }));
    }

    function _scheduleDeparture() {
        if (Bubbles.nextDeparture(_q) === "" || departureTimer.running)
            return;
        const wait = animationsOn ? Math.max(0, _lastDeparture + departureGap - Date.now()) : 0;
        if (wait <= 0) {
            // After the current turn of the event loop: items of a burst that time out together
            // are all expired by then, and the first to leave is the first that appeared.
            Qt.callLater(_departOne);
        } else {
            departureTimer.interval = wait;
            departureTimer.start();
        }
    }

    function _departOne() {
        if (Bubbles.nextDeparture(_q) === "")
            return;
        const id = Bubbles.nextDeparture(_q);
        _apply(Bubbles.depart(_q));
        _lastDeparture = Date.now();
        stack.departed(id);
        _fill();
        if (Bubbles.nextDeparture(_q) !== "") {
            if (animationsOn && departureGap > 0) {
                departureTimer.interval = departureGap;
                departureTimer.start();
            } else {
                Qt.callLater(_departOne);
            }
        }
    }

    function _rowOf(uid) {
        if (uid === undefined)
            return -1;
        for (let i = 0; i < rendered.count; i++) {
            if (rendered.get(i).uid === uid)
                return i;
        }
        return -1;
    }

    function _setSize(uid, w, h) {
        if (_heights[uid] === h && _widths[uid] === w)
            return;
        const hs = Object.assign({}, _heights);
        const ws = Object.assign({}, _widths);
        hs[uid] = h;
        ws[uid] = w;
        _heights = hs;
        _widths = ws;
        _relayout();
    }

    // The places at rest: each bubble on screen (not leaving) under the previous one, then the
    // counter; the band they cover.
    function _isCritical(nd) {
        return !!nd && nd.urgency === 2;
    }

    // A bubble on screen at rest: not leaving, and not a normal one while only criticals show.
    function _showsRow(row) {
        return !row.leaving && (!suspendNormal || _isCritical(row.notifData));
    }

    function _relayout() {
        const slots = {};
        let y = 0;
        let widest = 0;
        let any = false;
        for (let i = 0; i < rendered.count; i++) {
            const row = rendered.get(i);
            if (!_showsRow(row))
                continue;
            any = true;
            slots[row.uid] = y;
            y += (_heights[row.uid] || minBubbleHeight) + gap;
            widest = Math.max(widest, _widths[row.uid] || minBubbleWidth);
        }
        _slots = slots;
        _counterY = y;
        if (_view.hidden > 0 && (!suspendNormal || _view.hiddenCritical)) {
            any = true;
            widest = Math.max(widest, counter ? counter.naturalW : 0);
            y += counterHeight + gap;
        }
        _band = any ? { x: centerX - widest / 2, y: bandTop, w: widest, h: Math.max(0, y - gap) } : null;
    }

    // The bubbles folded back into the capsule go (after the signal that told it: never from
    // inside a delegate's own handler).
    function _reapFolded() {
        const uids = _folded;
        _folded = [];
        const hs = Object.assign({}, _heights);
        const ws = Object.assign({}, _widths);
        for (const uid of uids) {
            const row = _rowOf(uid);
            if (row >= 0 && rendered.get(row).leaving)
                rendered.remove(row);
            delete hs[uid];
            delete ws[uid];
        }
        _heights = hs;
        _widths = ws;
    }

    function _hoverDelta(d) {
        _hoverCount = Math.max(0, _hoverCount + d);
    }

    function _setHovered(h) {
        if (_hovered === h)
            return;
        _hovered = h;
        for (const it of _q.items) {
            const nd = _nds[it.id];
            if (!nd)
                continue;
            if (h)
                nd.lock(lockScope);
            else
                nd.unlock(lockScope);
        }
    }

    readonly property bool pointerInside: (_hoverCount > 0 && !suspended) || externalHover

    onHiddenCountChanged: {
        if (hiddenCount > 0)
            _lastHidden = hiddenCount;
    }
    onPointerInsideChanged: {
        if (pointerInside) {
            unhoverTimer.stop();
            _setHovered(true);
        } else {
            unhoverTimer.restart();
        }
    }
    // The capsule moves or changes size (only while it animates); an empty stack has nothing to
    // place.
    onCenterXChanged: {
        if (rendered.count > 0 || _band !== null)
            _relayout();
    }
    onBandTopChanged: {
        if (rendered.count > 0 || _band !== null)
            _relayout();
    }
    Component.onDestruction: {
        for (const it of _q.items) {
            _unwatch(it.id);
            const nd = _nds[it.id];
            if (nd)
                nd.unlock(lockScope);
        }
    }

    onSuspendNormalChanged: _relayout()

    opacity: suspended ? 0 : 1
    visible: opacity > 0.001 && (rendered.count > 0 || counter.shown)
    enabled: !suspended

    Behavior on opacity {
        enabled: stack.animationsOn

        NumberAnimation {
            duration: stack.closeDuration
        }
    }

    Timer {
        id: departureTimer

        repeat: false
        onTriggered: stack._departOne()
    }

    // Bridges the gaps between bubbles, as the capsule does.
    Timer {
        id: unhoverTimer

        interval: 350
        repeat: false
        onTriggered: {
            if (!stack.pointerInside)
                stack._setHovered(false);
        }
    }

    Component {
        id: defaultBackground

        Rectangle {
            property bool critical: false

            color: "#202020"
        }
    }

    ListModel {
        id: rendered
    }

    Repeater {
        model: rendered

        delegate: NotificationBubble {
            id: bubble

            required property string uid
            required property string key
            required property var notifData
            required property bool leaving

            readonly property var contentObj: contentLoader.item
            readonly property real naturalW: contentObj ? Math.max(stack.minBubbleWidth, Math.min(stack.maxBubbleWidth, Math.ceil(contentObj.implicitWidth))) : stack.minBubbleWidth
            readonly property real naturalH: contentObj ? Math.max(stack.minBubbleHeight, Math.min(stack.maxBubbleHeight, Math.ceil(contentObj.implicitHeight))) : stack.minBubbleHeight
            readonly property var slot: stack._slots[uid]
            property bool placed: false
            property real slotY: 0
            property real bubbleW: naturalW
            property real bubbleH: naturalH
            property real dragX: 0
            readonly property bool hoveredNow: hover.hovered

            objectName: "bubble_" + key
            open: !leaving && (!stack.suspendNormal || stack._isCritical(notifData))
            seedRect: stack.seedRect
            openRect: ({
                x: stack.centerX - bubbleW / 2,
                y: stack.bandTop + slotY,
                w: bubbleW,
                h: bubbleH,
                r: Math.min(stack.bubbleRadius, bubbleH / 2)
            })
            openDuration: stack.openDuration
            closeDuration: stack.closeDuration
            animationsOn: stack.animationsOn
            z: leaving ? -1 : 0
            onSlotChanged: {
                if (slot !== undefined)
                    slotY = slot;
            }
            onNaturalWChanged: stack._setSize(uid, naturalW, naturalH)
            onNaturalHChanged: stack._setSize(uid, naturalW, naturalH)
            onFoldDone: {
                if (!leaving)
                    return;
                stack._folded = stack._folded.concat([uid]);
                Qt.callLater(stack._reapFolded);
            }
            // Its time came while it was folded already (only criticals showing): no fold will
            // tell it, it goes now.
            onLeavingChanged: {
                if (!leaving || shown)
                    return;
                stack._folded = stack._folded.concat([uid]);
                Qt.callLater(stack._reapFolded);
            }
            onHoveredNowChanged: stack._hoverDelta(hoveredNow ? 1 : -1)
            Component.onCompleted: {
                stack._setSize(uid, naturalW, naturalH);
                if (slot !== undefined)
                    slotY = slot;
                placed = true;
            }
            Component.onDestruction: {
                if (hoveredNow)
                    stack._hoverDelta(-1);
            }

            Behavior on slotY {
                enabled: bubble.placed && stack.animationsOn

                NumberAnimation {
                    duration: stack.slideDuration
                    easing.type: Easing.OutQuint
                }
            }

            Behavior on bubbleW {
                enabled: bubble.placed && stack.animationsOn

                NumberAnimation {
                    duration: stack.slideDuration
                    easing.type: Easing.OutQuint
                }
            }

            Behavior on bubbleH {
                enabled: bubble.placed && stack.animationsOn

                NumberAnimation {
                    duration: stack.slideDuration
                    easing.type: Easing.OutQuint
                }
            }

            Loader {
                id: backgroundLoader

                anchors.fill: parent
                sourceComponent: stack.backgroundComponent
            }

            Binding {
                target: backgroundLoader.item
                property: "radius"
                value: bubble.radius
                when: backgroundLoader.item !== null
            }

            // A critical notification has a look of its own (the background's `critical`).
            Binding {
                target: backgroundLoader.item
                property: "critical"
                value: !!bubble.notifData && bubble.notifData.urgency === 2
                when: backgroundLoader.item !== null
            }

            contentData: [
                Loader {
                    id: contentLoader

                    anchors.fill: parent
                    sourceComponent: stack.contentComponent
                },
                Binding {
                    target: contentLoader.item
                    property: "notifData"
                    value: bubble.notifData
                    when: contentLoader.item !== null
                }
            ]

            HoverHandler {
                id: hover

                enabled: !bubble.leaving
            }

            MouseArea {
                z: 2
                anchors.fill: parent
                enabled: !bubble.leaving
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: stack.dismiss(bubble.key)
            }

            DragHandler {
                target: null
                enabled: !bubble.leaving
                onTranslationChanged: {
                    if (Math.abs(translation.x) > Math.abs(translation.y))
                        bubble.dragX = translation.x;
                    else if (translation.y < -15)
                        stack.dismiss(bubble.key);
                }
                onActiveChanged: {
                    if (active)
                        return;
                    if (Math.abs(bubble.dragX) > bubble.width / 4)
                        stack.dismiss(bubble.key);
                    else
                        snapBack.restart();
                }
            }

            NumberAnimation {
                id: snapBack

                target: bubble
                property: "dragX"
                to: 0
                duration: stack.closeDuration
                // No overshoot for what moves in space (the HUD's motion language).
                easing.type: Easing.OutCubic
            }

            transform: Translate {
                x: bubble.dragX
            }
        }
    }

    // "+N": the notifications of the burst that have no place. A click opens the notification
    // centre (where they all are).
    NotificationBubble {
        id: counter

        readonly property real naturalW: counterLabel.implicitWidth + 2 * stack.gap + stack.counterHeight / 2
        readonly property bool hoveredNow: counterHover.hovered

        objectName: "bubbleCounter"
        z: -2
        open: stack.hiddenCount > 0 && (!stack.suspendNormal || stack.hiddenCritical)
        seedRect: stack.seedRect
        openRect: ({
            x: stack.centerX - naturalW / 2,
            y: stack.bandTop + counterY,
            w: naturalW,
            h: stack.counterHeight,
            r: stack.counterHeight / 2
        })
        property real counterY: stack._counterY
        openDuration: stack.openDuration
        closeDuration: stack.closeDuration
        animationsOn: stack.animationsOn
        onNaturalWChanged: stack._relayout()
        onHoveredNowChanged: stack._hoverDelta(hoveredNow ? 1 : -1)

        Behavior on counterY {
            enabled: counter.settledOpen && stack.animationsOn

            NumberAnimation {
                duration: stack.slideDuration
                easing.type: Easing.OutQuint
            }
        }

        Loader {
            id: counterBackground

            anchors.fill: parent
            sourceComponent: stack.backgroundComponent
        }

        Binding {
            target: counterBackground.item
            property: "radius"
            value: counter.radius
            when: counterBackground.item !== null
        }

        contentData: Text {
            id: counterLabel

            anchors.centerIn: parent
            text: "+" + stack._lastHidden
            color: stack.hiddenCritical ? stack.alertColor : stack.counterColor
            font.family: stack.fontFamily
            font.pixelSize: stack.counterFontSize
            font.weight: Font.DemiBold
        }

        HoverHandler {
            id: counterHover

            enabled: counter.open
        }

        MouseArea {
            z: 2
            anchors.fill: parent
            enabled: counter.open
            cursorShape: Qt.PointingHandCursor
            onClicked: stack.overflowActivated()
        }
    }
}
