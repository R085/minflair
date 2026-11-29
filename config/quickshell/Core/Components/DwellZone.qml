import QtQuick

// A zone that says `dwelled()` once the pointer has rested in it for `dwellMs`, with no button held.
//
// - Nothing at rest: a one-shot Timer starts when the pointer enters and stops when it leaves; no
//   repeating timer, ever.
// - Once per stay: after `dwelled()`, staying does nothing; the zone re-arms only when the pointer
//   leaves. A button pressed during the stay (a click on what lies under the zone, the start of a
//   drag) cancels it, which also waits for a leave.
// - Buttons: hover events carry no button in Qt 6 (`HoverHandler.point.pressedButtons` stays
//   NoButton), so a passive PointHandler watches presses inside the zone. A drag begun on an item
//   elsewhere in the window holds a grab, and Qt then delivers no hover at all: the zone does not
//   start. A drag in another client holds Wayland's implicit grab: no enter reaches this surface.
// - Passive: both handlers take no exclusive grab, so what lies under the zone (bar buttons) keeps
//   its clicks. It also keeps its hover: in Qt 6 an item holding a HoverHandler takes the hover
//   from the items under it (`blocking: false` does not change that), so the HoverHandler lives on
//   the zone's PARENT (parents are hovered along with their children) and the zone is "hovered"
//   while that handler's point lies inside the zone's rectangle. Only the passive PointHandler
//   stays on the zone itself, which must sit above the interactive items (a MouseArea above the
//   zone would take presses first).
// - `enabled` is Item's own: a disabled zone stops its timer and never fires.
Item {
    id: root

    property int dwellMs: 400
    readonly property bool hovered: root.enabled && hover.hovered && root._inside(hover.point.position)

    signal dwelled()

    function _buttonsHeld() {
        return press.active || hover.point.pressedButtons !== Qt.NoButton;
    }

    function _inside(p) {
        return p.x >= root.x && p.x < root.x + root.width && p.y >= root.y && p.y < root.y + root.height;
    }

    function _cancelStay() {
        timer.stop();
        stay.armed = false;
    }

    onEnabledChanged: {
        if (!enabled)
            timer.stop();
    }
    onHoveredChanged: {
        if (!hovered) {
            timer.stop();
            stay.armed = true;
        } else if (root._buttonsHeld()) {
            root._cancelStay();
        } else if (stay.armed) {
            timer.restart();
        }
    }

    QtObject {
        id: stay

        // false after a fire or a cancelled stay, until the pointer leaves
        property bool armed: true
    }

    // On the parent (see above): the items under the zone keep their hover.
    HoverHandler {
        id: hover

        parent: root.parent
        enabled: root.enabled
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
