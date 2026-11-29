import QtQuick

// A zone that says `dwelled()` once the pointer has rested in it for `dwellMs`, with no button held.
//
// - Nothing at rest: a one-shot Timer starts when the pointer enters and stops when it leaves; no
//   repeating timer, ever.
// - Once per stay: after `dwelled()`, staying does nothing; the zone re-arms only when the pointer
//   leaves. A button pressed during the stay (a click on what lies under the zone, the start of a
//   drag) cancels it, which also waits for a leave.
// - Buttons: hover events carry no button in Qt 6 (`HoverHandler.point.pressedButtons` stays
//   NoButton), so two passive PointHandlers watch presses: one on the zone (above the items under
//   it), one on the zone's parent (a press on an area of the window that nothing grabs, then
//   dragged into the zone: hover is still delivered then). A press that an item grabs never reaches
//   the parent's handler, but Qt then delivers no hover at all: the zone does not start. A drag in
//   another client holds Wayland's implicit grab: no enter reaches this surface.
// - Passive: no handler takes an exclusive grab, so what lies under the zone (bar buttons) keeps
//   its clicks. It also keeps its hover: in Qt 6 an item holding a HoverHandler takes the hover
//   from the items under it (`blocking: false` does not change that), so the HoverHandler lives on
//   the zone's PARENT (parents are hovered along with their children) and the zone is "hovered"
//   while that handler's point lies inside the zone's rectangle.
// - Placement: put the zone DIRECTLY in the window's root item or in a full-size parent with
//   nothing painted beneath it. Its parent then holds a HoverHandler and would take the hover from
//   its own siblings beneath it. The zone itself must sit above the interactive items (a MouseArea
//   above the zone would take presses first).
// - `enabled` is Item's own: a disabled zone stops its timer and never fires. Disabling and
//   re-enabling it under a still pointer does not re-arm it: that also waits for a leave.
Item {
    id: root

    property int dwellMs: 400
    readonly property bool hovered: root.enabled && root._pointerIn
    // The pointer is in the zone, enabled or not (the arming follows it, not `enabled`).
    readonly property bool _pointerIn: hover.hovered && root._inside(hover.point.position)

    signal dwelled()

    function _buttonsHeld() {
        return press.active || windowPress.active || hover.point.pressedButtons !== Qt.NoButton;
    }

    function _inside(p) {
        return p.x >= root.x && p.x < root.x + root.width && p.y >= root.y && p.y < root.y + root.height;
    }

    function _cancelStay() {
        timer.stop();
        stay.armed = false;
    }

    onEnabledChanged: {
        // Disabled or re-enabled under the pointer: this stay is over, wait for a leave.
        timer.stop();
        if (_pointerIn)
            stay.armed = false;
    }
    on_PointerInChanged: {
        if (!_pointerIn) {
            timer.stop();
            stay.armed = true;
        } else if (!root.enabled) {
            return;
        } else if (root._buttonsHeld()) {
            root._cancelStay();
        } else if (stay.armed) {
            timer.restart();
        }
    }

    QtObject {
        id: stay

        // false after a fire, a cancelled stay or a toggle of `enabled`, until the pointer leaves
        property bool armed: true
    }

    // On the parent (see above): the items under the zone keep their hover. Always enabled, so that
    // the zone knows where the pointer is while disabled (cheap: one binding per pointer motion).
    HoverHandler {
        id: hover

        parent: root.parent
    }

    PointHandler {
        id: press

        enabled: root.enabled
        acceptedButtons: Qt.AllButtons
        onActiveChanged: {
            if (active)
                root._cancelStay();
        }
    }

    // A press anywhere in the parent that no item grabs (empty bar, bezel), then a drag here.
    PointHandler {
        id: windowPress

        parent: root.parent
        enabled: root.enabled
        acceptedButtons: Qt.AllButtons
        onActiveChanged: {
            if (active && root._pointerIn)
                root._cancelStay();
        }
    }

    Timer {
        id: timer

        objectName: "dwellTimer"
        interval: Math.max(0, root.dwellMs)
        repeat: false
        onTriggered: {
            if (!root.hovered)
                return;
            stay.armed = false;
            if (!root._buttonsHeld())
                root.dwelled();
        }
    }
}
