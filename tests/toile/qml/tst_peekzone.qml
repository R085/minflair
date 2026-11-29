import QtQuick
import QtTest
import "../../../config/quickshell/Modules/Bar/Styles/Convex"

// ConvexPeekZone: the top 2 px, max(480, capsule + 240) wide, centred; resting there 400 ms says
// dwelled() once; the bar under it keeps its clicks and its hover; a held button never fires it.
Item {
    id: scene

    width: 1920
    height: 200

    // A bar button at the top centre, under the zone (as the clock in the capsule).
    MouseArea {
        id: barButton

        property int clicks: 0

        x: 860
        y: 0
        width: 200
        height: 40
        hoverEnabled: true
        onClicked: clicks++
    }

    ConvexPeekZone {
        id: zone

        z: 100
        capsuleWidth: 200
        dwellMs: 400
    }

    SignalSpy {
        id: spy

        target: zone
        signalName: "dwelled"
    }

    TestCase {
        name: "ConvexPeekZone"
        when: windowShown

        function away() {
            mouseMove(scene, 100, 150);
            tryCompare(zone, "hovered", false, 1000);
        }

        function init() {
            zone.capsuleWidth = 200;
            zone.enabled = true;
            away();
            spy.clear();
        }

        function cleanup() {
            away();
        }

        function test_width_rule_and_centring() {
            compare(zone.width, 480, "capsule 200 -> 480");
            compare(zone.x, 720);
            compare(zone.y, 0);
            compare(zone.height, 2);
            zone.capsuleWidth = 400;
            compare(zone.width, 640, "capsule 400 -> 640");
            compare(zone.x, 640);
            compare(zone.x + zone.width / 2, scene.width / 2, "centred");
        }

        function test_width_never_exceeds_the_screen() {
            zone.capsuleWidth = 4000;
            compare(zone.width, scene.width);
            compare(zone.x, 0);
        }

        function test_no_timer_while_away() {
            const timer = findChild(zone, "dwellTimer");
            verify(!timer.running, "pointer away: no timer");
            mouseMove(scene, 960, 60);
            wait(50);
            verify(!timer.running, "pointer on the bar below the zone: no timer");
            mouseMove(scene, 960, 1);
            verify(timer.running, "started at the top edge");
            away();
            verify(!timer.running, "stopped on leaving");
        }

        function test_resting_at_the_top_dwells_once() {
            mouseMove(scene, 960, 1);
            tryCompare(zone, "hovered", true, 1000);
            spy.wait(1000);
            compare(spy.count, 1);
            wait(500);
            compare(spy.count, 1, "once per stay");
        }

        function test_edges_of_the_zone() {
            mouseMove(scene, 722, 0);
            tryCompare(zone, "hovered", true, 1000);
            away();
            mouseMove(scene, 700, 0);
            wait(50);
            verify(!zone.hovered, "left of the zone");
            mouseMove(scene, 1199, 1);
            tryCompare(zone, "hovered", true, 1000);
            mouseMove(scene, 1200, 1);
            wait(50);
            verify(!zone.hovered, "right of the zone");
            mouseMove(scene, 960, 3);
            wait(50);
            verify(!zone.hovered, "below the 2 px");
            wait(500);
            compare(spy.count, 0);
        }

        function test_bar_under_keeps_clicks_and_hover() {
            const before = barButton.clicks;
            mouseMove(scene, 960, 1);
            tryCompare(zone, "hovered", true, 1000);
            verify(barButton.containsMouse, "the bar button keeps the hover");
            mouseClick(scene, 960, 1, Qt.LeftButton);
            compare(barButton.clicks, before + 1, "the click reaches the bar");
            wait(600);
            compare(spy.count, 0, "a click cancels the stay");
        }

        function test_button_held_never_dwells() {
            mouseMove(scene, 960, 1);
            tryCompare(zone, "hovered", true, 1000);
            mousePress(scene, 960, 1, Qt.LeftButton);
            mouseMove(scene, 961, 1, -1, Qt.LeftButton);
            wait(700);
            compare(spy.count, 0);
            mouseRelease(scene, 961, 1, Qt.LeftButton);
        }

        function test_drag_from_outside_the_bar_button_never_dwells() {
            // A press on an area nothing grabs (empty bar), dragged to the top edge and held there.
            mouseMove(scene, 750, 30);
            mousePress(scene, 750, 30, Qt.LeftButton);
            mouseMove(scene, 750, 10, -1, Qt.LeftButton);
            mouseMove(scene, 750, 1, -1, Qt.LeftButton);
            wait(700);
            compare(spy.count, 0);
            mouseRelease(scene, 750, 1, Qt.LeftButton);
        }

        function test_disabled_never_dwells() {
            zone.enabled = false;
            mouseMove(scene, 960, 1);
            wait(600);
            compare(spy.count, 0);
        }
    }
}
