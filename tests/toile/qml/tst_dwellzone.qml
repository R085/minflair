import QtQuick
import QtTest
import "../../../config/quickshell/Core/Components"

// DwellZone: one dwelled() per stay, after 400 ms, never with a button held, re-armed by a leave.
Item {
    id: scene

    width: 400
    height: 300

    // A bar button under the zone: it must keep its clicks.
    MouseArea {
        id: under

        property int clicks: 0

        x: 100
        y: 100
        width: 200
        height: 50
        onClicked: clicks++
    }

    // Something elsewhere that grabs a press, as a drag's origin.
    MouseArea {
        id: grabber

        x: 0
        y: 200
        width: 100
        height: 100
    }

    DwellZone {
        id: zone

        x: 100
        y: 100
        width: 200
        height: 50
        dwellMs: 400
    }

    SignalSpy {
        id: spy

        target: zone
        signalName: "dwelled"
    }

    TestCase {
        name: "DwellZone"
        when: windowShown

        function enter() {
            mouseMove(scene, 200, 125);
            tryCompare(zone, "hovered", true, 1000);
        }

        function leave() {
            mouseMove(scene, 20, 20);
            tryCompare(zone, "hovered", false, 1000);
        }

        function init() {
            mouseMove(scene, 20, 20);
            tryCompare(zone, "hovered", false, 1000);
            zone.enabled = true;
            spy.clear();
        }

        function cleanup() {
            under.hoverEnabled = false;
            leave();
        }

        function test_no_timer_at_rest() {
            const timer = findChild(zone, "dwellTimer");
            verify(!timer.running, "outside: no timer");
            verify(!timer.repeat, "one-shot");
            enter();
            verify(timer.running, "started on entry");
            spy.wait(1000);
            verify(!timer.running, "spent after the fire");
            leave();
            verify(!timer.running);
            enter();
            wait(100);
            leave();
            verify(!timer.running, "stopped on exit");
        }

        function test_leave_before_400ms_fires_nothing() {
            enter();
            wait(200);
            leave();
            wait(400);
            compare(spy.count, 0);
        }

        function test_400ms_fires_once() {
            enter();
            spy.wait(1000);
            compare(spy.count, 1);
        }

        function test_staying_2s_still_once() {
            enter();
            wait(2000);
            mouseMove(scene, 210, 130);
            wait(500);
            compare(spy.count, 1);
        }

        function test_leave_and_reenter_fires_again() {
            enter();
            spy.wait(1000);
            leave();
            enter();
            tryCompare(spy, "count", 2, 1000);
            wait(600);
            compare(spy.count, 2);
        }

        function test_button_held_on_entry_fires_nothing() {
            // A drag from elsewhere into the zone: the grab keeps hover away, nothing starts.
            mouseMove(scene, 50, 250);
            mousePress(scene, 50, 250, Qt.LeftButton);
            verify(grabber.pressed);
            mouseMove(scene, 120, 200, -1, Qt.LeftButton);
            mouseMove(scene, 200, 125, -1, Qt.LeftButton);
            wait(700);
            compare(spy.count, 0);
            mouseRelease(scene, 200, 125, Qt.LeftButton);
        }

        function test_button_pressed_inside_fires_nothing() {
            enter();
            wait(100);
            mousePress(scene, 200, 125, Qt.LeftButton);
            mouseMove(scene, 202, 126, -1, Qt.LeftButton);
            wait(600);
            compare(spy.count, 0);
            mouseRelease(scene, 202, 126, Qt.LeftButton);
        }

        function test_button_pressed_then_released_waits_for_a_leave() {
            enter();
            mouseClick(scene, 200, 125, Qt.LeftButton);
            wait(700);
            compare(spy.count, 0);
            leave();
            enter();
            spy.wait(1000);
            compare(spy.count, 1);
        }

        function test_clicks_reach_what_lies_under() {
            const before = under.clicks;
            enter();
            mouseClick(scene, 200, 125, Qt.LeftButton);
            compare(under.clicks, before + 1);
        }

        function test_what_lies_under_keeps_its_hover() {
            // Qt 6: an item holding a HoverHandler takes the hover from the items under it; the
            // zone's handler lives on its parent so that the bar under it still lights up.
            under.hoverEnabled = true;
            enter();
            verify(under.containsMouse, "the item under the zone is hovered too");
            spy.wait(1000);
            compare(spy.count, 1);
            leave();
            verify(!under.containsMouse);
        }

        function test_drag_from_an_ungrabbed_area_fires_nothing() {
            // A press where no item grabs (hover is still delivered while the button is held).
            mouseMove(scene, 350, 20);
            mousePress(scene, 350, 20, Qt.LeftButton);
            mouseMove(scene, 300, 80, -1, Qt.LeftButton);
            mouseMove(scene, 200, 125, -1, Qt.LeftButton);
            wait(700);
            compare(spy.count, 0);
            mouseRelease(scene, 200, 125, Qt.LeftButton);
            wait(600);
            compare(spy.count, 0, "released inside: still waits for a leave");
            leave();
            enter();
            spy.wait(1000);
            compare(spy.count, 1);
        }

        function test_reenabled_under_a_still_pointer_waits_for_a_leave() {
            enter();
            spy.wait(1000);
            compare(spy.count, 1);
            zone.enabled = false;
            wait(50);
            zone.enabled = true;
            wait(700);
            compare(spy.count, 1, "no fire after a toggle under a still pointer");
            enter();
            wait(50);
            zone.enabled = false;
            zone.enabled = true;
            leave();
            enter();
            spy.wait(1000);
            compare(spy.count, 2, "a leave re-arms");
        }

        function test_enabled_while_already_inside_waits_for_a_leave() {
            zone.enabled = false;
            mouseMove(scene, 200, 125);
            wait(50);
            zone.enabled = true;
            wait(700);
            compare(spy.count, 0);
            leave();
            enter();
            spy.wait(1000);
            compare(spy.count, 1);
        }

        function test_disabled_fires_nothing() {
            zone.enabled = false;
            mouseMove(scene, 200, 125);
            wait(600);
            compare(spy.count, 0);
        }

        function test_disabled_mid_stay_stops() {
            enter();
            wait(200);
            zone.enabled = false;
            wait(400);
            compare(spy.count, 0);
        }
    }
}
