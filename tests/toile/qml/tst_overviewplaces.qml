import QtQuick
import QtTest
import qs.Core
import "../../../config/quickshell/Modules/Toile"

// retours-4 L2: during toile's overview each place is drawn where it is on the canvas (its view's
// outline and its number), following the camera, morphing in one after the other and back out,
// instant with the animations off; it takes no click (toile handles the overview's).
Item {
    id: scene

    width: 1920
    height: 1080

    property int clicks: 0

    // What lies under it: a click must reach it.
    MouseArea {
        anchors.fill: parent
        onClicked: scene.clicks++
    }

    OverviewPlacesView {
        id: view

        anchors.fill: parent
        view: ({ x: -1000, y: -500, zoom: 0.25, w: 1920, h: 1080 })
        scene: ({
            current: 2,
            places: [
                { n: 1, x: 0, y: 0, zoom: 1 },
                { n: 2, x: 2000, y: 0, zoom: 0.5 },
                { n: 7, x: -1000, y: 1500, zoom: 1 }
            ]
        })
    }

    TestCase {
        name: "OverviewPlaces"
        when: windowShown

        function init() {
            Constants.durationFactor = 0;
            view.view = { x: -1000, y: -500, zoom: 0.25, w: 1920, h: 1080 };
            view.shown = false;
            compare(view.appear, 0);
        }

        function cleanupTestCase() {
            Constants.durationFactor = 1;
        }

        function test_places_drawn_where_they_are() {
            view.shown = true;
            const p1 = findChild(view, "overviewPlace1");
            const p2 = findChild(view, "overviewPlace2");
            const p7 = findChild(view, "overviewPlace7");
            verify(p1 && p2 && p7);
            verify(p1.visible && p2.visible && p7.visible);
            compare(p1.x, 250);
            compare(p1.y, 125);
            compare(p1.width, 480);
            compare(p1.height, 270);
            compare(p2.x, 750, "(2000 + 1000) * 0.25");
            compare(p2.width, 960, "a place at zoom 0.5 shows twice the canvas");
            compare(p7.y, 500);
            verify(p2.isCurrent);
            verify(!p1.isCurrent);
        }

        function test_follows_the_camera() {
            view.shown = true;
            view.view = { x: 0, y: 0, zoom: 0.5, w: 1920, h: 1080 };
            const p1 = findChild(view, "overviewPlace1");
            compare(p1.x, 0);
            compare(p1.width, 960);
        }

        function test_gone_when_the_overview_ends() {
            view.shown = true;
            view.shown = false;
            verify(!findChild(view, "overviewPlace1").visible);
        }

        function test_morphs_in_one_after_the_other() {
            Constants.durationFactor = 10;      // a slow morph, to look at it midway
            view.shown = true;
            const p1 = findChild(view, "overviewPlace1");
            const p7 = findChild(view, "overviewPlace7");
            tryVerify(() => view.appear > 0.05 && view.appear < 0.6, 2000);
            verify(p1.t >= p7.t, "the first place ahead of the last: " + p1.t + " " + p7.t);
            verify(p1.scale < 1, "grows from its centre");
            tryCompare(view, "appear", 1, 10000);
            compare(p7.t, 1);
            compare(p7.scale, 1);
            Constants.durationFactor = 1;
            view.shown = false;
            tryCompare(view, "appear", 0, 3000);
        }

        // retours-7: a named workspace shows its name after its number, in the same pill, cut
        // short; an unnamed one its number alone.
        function test_names_after_the_numbers() {
            view.shown = true;
            const b1 = findChild(view, "overviewBadge1");
            const w1 = b1.width;
            verify(!findChild(view, "overviewBadgeName1").visible, "unnamed: the number alone");
            view.names = ["Mails", "", "", "", "", "", "Une très longue étiquette de travail", "", ""];
            const n1 = findChild(view, "overviewBadgeName1");
            verify(n1.visible);
            compare(n1.text, "Mails");
            compare(n1.textFormat, Text.PlainText);
            verify(b1.width > w1 + 30, "the pill grows with the name: " + w1 + " -> " + b1.width);
            const n7 = findChild(view, "overviewBadgeName7");
            compare(n7.width, view.nameMax, "a long name is cut short");
            compare(n7.elide, Text.ElideRight);
            verify(!findChild(view, "overviewBadgeName2").visible);
            view.names = [];
        }

        function test_takes_no_click() {
            view.shown = true;
            scene.clicks = 0;
            mouseClick(scene, 260, 135);        // on place 1's badge
            compare(scene.clicks, 1);
        }
    }
}
