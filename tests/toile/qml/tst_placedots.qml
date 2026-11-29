import QtQuick
import QtTest
import "../../../config/quickshell/Modules/Bar/Components"
import "../../../config/quickshell/Core/Utils/toile_proto.js" as P

// PlaceDots, the bar's place indicator: one dot per saved place plus "here", morphing (width,
// colour, position) when places come and go or the current one changes; never a one-frame jump.
Item {
    id: scene

    width: 600
    height: 60

    property var gotos: []

    PlaceDots {
        id: dots

        x: 10
        y: 10
        dots: P.placeDots(5, 1)
        accent: "#ff0000"
        fg: "#ffffff"
        onGotoRequested: (n) => scene.gotos.push(n)
    }

    TestCase {
        name: "PlaceDots"
        when: windowShown

        function dot(n) { return findChild(dots, "placeDot" + n); }
        function slot(n) { return findChild(dots, "placeSlot" + n); }
        function settle() { wait(dots.normalMs + 120); }

        function init() {
            dots.normalMs = 250;
            dots.fastMs = 150;
            dots.dots = P.placeDots(5, 1);
            settle();
            scene.gotos = [];
        }

        function test_settled_geometry() {
            compare(dot(1).width, 24, "current: the accent pill");
            compare(dot(3).width, 8);
            compare(dot(2).width, 0, "unsaved: absent");
            compare(slot(2).width, 0);
            compare(slot(0).width, 0, "on a place: no here dot");
            compare(dot(1).color, "#ff0000");
            compare(dots.implicitWidth, 24 + 8 + 6);
        }

        function test_current_change_never_jumps() {
            dots.dots = P.placeDots(5, 3);
            // The very first frame: nothing has moved by more than a pixel or two.
            verify(Math.abs(dot(1).width - 24) < 2.5, "leaving dot at once: " + dot(1).width);
            verify(Math.abs(dot(3).width - 8) < 2.5, "arriving dot at once: " + dot(3).width);
            let prev1 = dot(1).width, prev3 = dot(3).width;
            for (let i = 0; i < 12; i++) {
                wait(25);
                verify(dot(1).width <= prev1 + 0.01, "leaving dot shrinks monotonically");
                verify(dot(3).width >= prev3 - 0.01, "arriving dot grows monotonically");
                verify(prev1 - dot(1).width < 8 && dot(3).width - prev3 < 8, "no big step");
                prev1 = dot(1).width; prev3 = dot(3).width;
                // The dot always fits in its slot.
                verify(dot(1).width <= slot(1).width + 0.01 && dot(3).width <= slot(3).width + 0.01);
            }
            settle();
            compare(dot(1).width, 8);
            compare(dot(3).width, 24);
        }

        function test_here_morphs_in_and_out() {
            dots.dots = P.placeDots(5, 0);
            verify(dot(0).width < 2.5, "here starts from nothing: " + dot(0).width);
            verify(dot(1).width > 20, "the leaving accent dot has not jumped");
            wait(60);
            verify(dot(0).width > 0 && dot(0).width < 24, "growing");
            verify(slot(0).visible);
            settle();
            compare(dot(0).width, 24);
            compare(dot(1).width, 8);
            dots.dots = P.placeDots(5, 3);
            verify(dot(0).width > 20, "here leaves by shrinking, no jump: " + dot(0).width);
            settle();
            compare(dot(0).width, 0);
            verify(!slot(0).visible, "hidden once gone");
        }

        function test_adding_and_removing_a_place_morphs() {
            dots.dots = P.placeDots(7, 1);
            verify(dot(2).width < 2.5, "new place starts from nothing");
            verify(slot(2).width < 2.5);
            wait(80);
            verify(dot(2).width > 0 && dot(2).width < 8, "mid-growth");
            settle();
            compare(dot(2).width, 8);
            dots.dots = P.placeDots(5, 1);
            verify(dot(2).width > 4, "no pop on removal");
            settle();
            compare(slot(2).width, 0);
        }

        function test_neighbour_does_not_jump_when_a_slot_vanishes() {
            // The row's total width moves smoothly to its end; no sub-pixel jump at the last frame.
            dots.dots = P.placeDots(1, 1);
            let prev = dots.implicitWidth;
            for (let i = 0; i < 20; i++) {
                wait(20);
                verify(Math.abs(prev - dots.implicitWidth) < 6, "smooth: " + prev + " -> " + dots.implicitWidth);
                prev = dots.implicitWidth;
            }
            settle();
            compare(dots.implicitWidth, 24);
        }

        // toile's overview is not a place: no "here" dot, none accented; it all morphs, both ways.
        function test_overview_adds_no_here_and_accents_none() {
            dots.dots = P.placeDots(5, 0);
            settle();
            compare(dot(0).width, 24, "here, accented, before the overview");
            dots.dots = P.placeDots(5, 0, true);
            verify(dot(0).width > 20, "here leaves by shrinking, no pop: " + dot(0).width);
            settle();
            compare(slot(0).width, 0, "no here dot");
            verify(!slot(0).visible);
            compare(dot(1).width, 8, "saved places kept, neutral");
            compare(dot(3).width, 8);
            verify(!Qt.colorEqual(dot(1).color, "#ff0000") && !Qt.colorEqual(dot(3).color, "#ff0000"), "none accented");
            compare(dots.implicitWidth, 8 + 6 + 8);
            // Out of the overview onto place 3: its dot grows into the pill, from where it was.
            dots.dots = P.placeDots(5, 3, false);
            verify(dot(3).width < 10.5, "no jump at the exit: " + dot(3).width);
            wait(60);
            verify(dot(3).width > 8 && dot(3).width < 24, "growing: " + dot(3).width);
            settle();
            compare(dot(3).width, 24);
            compare(slot(0).width, 0);
            // A place-less view out of the overview: "here" morphs back in.
            dots.dots = P.placeDots(5, 0, true);
            settle();
            dots.dots = P.placeDots(5, 0, false);
            verify(dot(0).width < 2.5, "here comes back from nothing: " + dot(0).width);
            settle();
            compare(dot(0).width, 24);
        }

        function test_instant_without_animations() {
            dots.normalMs = 0;
            dots.fastMs = 0;
            dots.dots = P.placeDots(7, 2);
            compare(dot(2).width, 24);
            compare(dot(1).width, 8);
            compare(slot(2).width, 30);
            dots.dots = P.placeDots(0, 0);
            compare(dot(0).width, 24);
            compare(slot(1).width, 0);
        }

        function test_click_goes_to_a_place_but_not_here() {
            dots.dots = P.placeDots(5, 0);
            settle();
            mouseClick(slot(3), slot(3).width / 2, slot(3).height / 2);
            compare(scene.gotos.length, 1);
            compare(scene.gotos[0], 3);
            const s = slot(0);
            mouseClick(s, s.width / 2, s.height / 2);
            compare(scene.gotos.length, 1, "here does nothing");
            mouseClick(slot(2), 0, 0);
            compare(scene.gotos.length, 1, "an absent place does nothing");
        }
    }
}
