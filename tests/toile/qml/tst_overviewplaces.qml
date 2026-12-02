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
            interactiveView.shown = false;
            compare(view.appear, 0);
        }

        // The pills' input once they stay put (settleMs after their last move).
        function settledRect(n) {
            tryVerify(() => interactiveView.inputRects[n - 1] !== null, 1000, "pill " + n + " takes input");
            return interactiveView.inputRects[n - 1];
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
            for (let i = 0; i < 9; i++)
                compare(view.badgeRects[i], null, "no input for the outlines' copy");
        }

        // retours-7 parked: the numbers' copy takes a click on a pill: once goes there (after the
        // double-click interval), twice renames it in the pill.
        function test_pill_click_goes_there_after_the_double_click_interval() {
            interactiveView.shown = true;
            gotoSpy.clear();
            renameSpy.clear();
            const r = settledRect(1);
            verify(r.w > 0 && r.h > 0, "place 1's pill takes input: " + JSON.stringify(r));
            compare(interactiveView.inputRects[1], null, "place 2 has no pill shown (out of the safe rect)");
            mouseClick(interactiveScene, r.x + r.w / 2, r.y + r.h / 2);
            compare(gotoSpy.count, 0, "not at once: a double-click may follow");
            gotoSpy.wait(Qt.styleHints.mouseDoubleClickInterval + 500);
            compare(gotoSpy.signalArguments[0][0], 1);
            compare(interactiveView.editing, 0);
        }

        function test_pill_double_click_renames_enter_saves() {
            interactiveView.shown = true;
            interactiveView.names = ["Mails", "", "", "", "", "", "", "", ""];
            gotoSpy.clear();
            renameSpy.clear();
            const r = settledRect(1);
            mouseDoubleClickSequence(interactiveScene, r.x + r.w / 2, r.y + r.h / 2);
            compare(interactiveView.editing, 1);
            const field = findChild(interactiveView, "overviewBadgeField1");
            verify(field.visible && field.activeFocus);
            compare(field.text, "Mails");
            compare(field.selectedText, "Mails", "all selected: typing replaces it");
            verify(!findChild(interactiveView, "overviewBadgeName1").visible);
            tryVerify(() => interactiveView.inputRects[0].w >= interactiveView.nameMax, 1000, "the pill makes room for the field, at once");
            keyClick(Qt.Key_T);
            keyClick(Qt.Key_O);
            keyClick(Qt.Key_I);
            keyClick(Qt.Key_L);
            keyClick(Qt.Key_E);
            keyClick(Qt.Key_Return);
            compare(renameSpy.count, 1);
            compare(renameSpy.signalArguments[0][0], 1);
            compare(renameSpy.signalArguments[0][1], "toile");
            compare(interactiveView.editing, 0);
            wait(Qt.styleHints.mouseDoubleClickInterval + 200);
            compare(gotoSpy.count, 0, "a double-click never goes there");
            interactiveView.names = [];
        }

        function test_escape_cancels_and_an_empty_name_clears() {
            interactiveView.shown = true;
            renameSpy.clear();
            interactiveView.startEditing(1);
            const field = findChild(interactiveView, "overviewBadgeField1");
            keyClick(Qt.Key_A);
            compare(interactiveView.editText, "a");
            keyClick(Qt.Key_Escape);
            compare(interactiveView.editing, 0);
            compare(renameSpy.count, 0, "Escape sends nothing");
            interactiveView.startEditing(1);
            compare(field.text, "");
            keyClick(Qt.Key_Return);
            compare(renameSpy.count, 1);
            compare(renameSpy.signalArguments[0][1], "", "an empty name: cleared");
        }

        function test_name_cut_to_32_characters_and_the_overview_ending_cancels() {
            interactiveView.shown = true;
            renameSpy.clear();
            interactiveView.startEditing(7);
            const field = findChild(interactiveView, "overviewBadgeField7");
            for (let i = 0; i < 40; i++)
                keyClick(Qt.Key_X);
            compare(field.text.length, 32, "32 characters at most");
            interactiveView.shown = false;
            compare(interactiveView.editing, 0);
            compare(renameSpy.count, 0, "the overview ending sends nothing");
        }

        function test_the_edited_workspace_forgotten_cancels() {
            interactiveView.shown = true;
            renameSpy.clear();
            const scene0 = interactiveView.scene;
            interactiveView.startEditing(7);
            interactiveView.scene = { current: 2, places: [{ n: 1, x: 0, y: 0, zoom: 1 }] };
            compare(interactiveView.editing, 0);
            tryCompare(interactiveView.badgeRects, "6", null, 1000, "its pill no longer takes input");
            interactiveView.scene = scene0;
            interactiveView.startEditing(1);
            interactiveView.badges = false;
            compare(interactiveView.editing, 0, "the numbers hidden (a panel open): cancelled");
            interactiveView.badges = true;
            compare(renameSpy.count, 0);
        }

        // Review r9-parked: what takes the click is the drawn capsule, on whole pixels.
        function test_the_pill_is_its_capsule_on_whole_pixels() {
            interactiveView.shown = true;
            gotoSpy.clear();
            const r = settledRect(1);
            const badge = findChild(interactiveView, "overviewBadge1");
            const at = badge.mapToItem(interactiveScene, 0, 0);
            compare(at.x, r.x);
            compare(at.y, r.y);
            compare(badge.width, r.w);
            compare(badge.height, r.h);
            verify(Number.isInteger(r.x) && Number.isInteger(r.y) && Number.isInteger(r.w) && Number.isInteger(r.h), JSON.stringify(r));
            mouseClick(interactiveScene, r.x + 1, r.y + 1);            // a corner, outside the capsule
            mouseClick(interactiveScene, r.x + r.w + 1, r.y + r.h / 2); // right of it
            wait(Qt.styleHints.mouseDoubleClickInterval + 200);
            compare(gotoSpy.count, 0, "the corners and beyond are the canvas");
            mouseClick(interactiveScene, r.x + r.w - 2, r.y + r.h / 2); // its right end, inside
            gotoSpy.wait(Qt.styleHints.mouseDoubleClickInterval + 500);
        }

        // While a name is edited, a click or a double-click on another pill is a click beside
        // the field: cancelled, nothing else (no navigation, no other field).
        function test_another_pill_while_editing_cancels_only() {
            interactiveView.shown = true;
            gotoSpy.clear();
            renameSpy.clear();
            const r7 = settledRect(7);
            interactiveView.startEditing(1);
            keyClick(Qt.Key_A);
            mouseDoubleClickSequence(interactiveScene, r7.x + r7.w / 2, r7.y + r7.h / 2);
            compare(interactiveView.editing, 0, "no field");
            wait(Qt.styleHints.mouseDoubleClickInterval + 200);
            compare(gotoSpy.count, 0, "no navigation");
            compare(renameSpy.count, 0, "nothing saved");
            interactiveView.startEditing(1);
            mouseClick(interactiveScene, r7.x + r7.w / 2, r7.y + r7.h / 2);
            compare(interactiveView.editing, 0);
            wait(Qt.styleHints.mouseDoubleClickInterval + 200);
            compare(gotoSpy.count, 0);
            mouseClick(interactiveScene, r7.x + r7.w / 2, r7.y + r7.h / 2);
            gotoSpy.wait(Qt.styleHints.mouseDoubleClickInterval + 500);
            compare(gotoSpy.signalArguments[0][0], 7, "afterwards, a click goes there again");
        }

        // Review r9-parked M2: while the camera moves, the pills' boxes change once per frame at
        // most, and the layer's input twice per movement (none while it moves, the boxes once
        // they stay put). Before: 87 box changes over these 30 frames (each pill on its own).
        function test_input_region_changes_twice_per_movement() {
            interactiveView.shown = true;
            settledRect(1);
            rectsSpy.clear();
            inputSpy.clear();
            for (let i = 1; i <= 30; i++) {
                interactiveView.view = { x: -1000 + i * 4, y: -500, zoom: 0.25, w: 1920, h: 1080 };
                wait(16);
            }
            verify(rectsSpy.count <= 30, "boxes: " + rectsSpy.count);
            compare(inputSpy.count, 1, "none while it moves");
            for (let i = 0; i < 9; i++)
                compare(interactiveView.inputRects[i], null);
            tryCompare(inputSpy, "count", 2, 1000);
            verify(interactiveView.inputRects[0] !== null, "the pills once they stay put");
            interactiveView.view = { x: -1000, y: -500, zoom: 0.25, w: 1920, h: 1080 };
        }

        // Review r9-parked R1: a change that is no camera movement (a new name, the field
        // closing) moves the pill's input at once, never through an empty region.
        function test_a_new_name_moves_the_input_at_once() {
            interactiveView.shown = true;
            const r = settledRect(1);
            wait(100);
            inputSpy.clear();
            interactiveView.names = ["Mails", "", "", "", "", "", "", "", ""];
            tryVerify(() => interactiveView.inputRects[0] && interactiveView.inputRects[0].w > r.w, 200, "wider at once");
            compare(inputSpy.count, 1, "one change, no empty region between");
            interactiveView.names = [];
            wait(100);
        }

        function test_without_names_a_click_goes_at_once() {
            interactiveView.shown = true;
            interactiveView.canRename = false;
            gotoSpy.clear();
            const r = settledRect(1);
            mouseDoubleClickSequence(interactiveScene, r.x + r.w / 2, r.y + r.h / 2);
            compare(gotoSpy.count, 1, "goes there at once, once");
            compare(interactiveView.editing, 0, "no field");
            interactiveView.canRename = true;
        }
    }

    Item {
        id: interactiveScene

        width: 1920
        height: 1080

        OverviewPlacesView {
            id: interactiveView

            anchors.fill: parent
            interactive: true
            canRename: true
            lang: "fr"
            safeRect: ({ x: 0, y: 40, w: 1920, h: 1040 })
            view: ({ x: -1000, y: -500, zoom: 0.25, w: 1920, h: 1080 })
            scene: ({
                current: 2,
                places: [
                    { n: 1, x: 0, y: 0, zoom: 1 },
                    { n: 2, x: 20000, y: 0, zoom: 0.5 },
                    { n: 7, x: -1000, y: 1500, zoom: 1 }
                ]
            })
        }

        SignalSpy {
            id: gotoSpy

            target: interactiveView
            signalName: "gotoRequested"
        }

        SignalSpy {
            id: rectsSpy

            target: interactiveView
            signalName: "badgeRectsChanged"
        }

        SignalSpy {
            id: inputSpy

            target: interactiveView
            signalName: "inputRectsChanged"
        }

        SignalSpy {
            id: renameSpy

            target: interactiveView
            signalName: "renameRequested"
        }
    }
}
