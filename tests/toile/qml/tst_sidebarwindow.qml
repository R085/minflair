import QtQuick
import QtQuick.Shapes
import QtTest
import qs.Core
import "../../../config/quickshell/Core/Windows"

// SidebarWindow on EdgeMorph (qs.Core and qs.Core.Services are the stand-ins of
// tests/toile/qml_stubs): born from the frame's band nearest to it, folded back into it, one
// hand-back (`fullyClosed`) per real fold however fast it is toggled, and at once with animations
// off.
Item {
    id: scene

    width: 1920
    height: 1080

    Component {
        id: factory

        SidebarWindow {
            id: sidebar

            property int closes: 0
            property int fullCloses: 0
            property var order: []

            anchors.fill: parent
            onWidgetClosed: {
                closes++;
                order = order.concat(["closed"]);
            }
            onFullyClosed: {
                fullCloses++;
                order = order.concat(["fully"]);
            }

            Rectangle {
                objectName: "sidebarContent"
                implicitWidth: 400
                implicitHeight: 500
                color: "steelblue"
            }
        }
    }

    function morphOf(s) {
        return testCase.findChild(s, "sidebarMorph");
    }

    TestCase {
        id: testCase

        name: "SidebarWindow"
        when: windowShown

        function init() {
            Constants.durationFactor = 1;
        }

        function cleanup() {
            Constants.durationFactor = 1;
        }

        function test_folded_at_rest() {
            const s = createTemporaryObject(factory, scene);
            verify(s);
            compare(s.visible, false);
            const m = scene.morphOf(s);
            verify(m);
            compare(m.shown, false);
            compare(m.busy, false);
        }

        function test_content_is_cut_along_the_panel_s_shape() {
            // G1: the morph cuts the content along the panel's background, which is drawn by the
            // curve renderer alone (no multisampled layer reallocated on every frame of a morph).
            const s = createTemporaryObject(factory, scene);
            const m = scene.morphOf(s);
            verify(m.shape, "a shape to cut the content along");
            compare(m.shape.parent, m);
            compare(m.shape.layer.enabled, false);
            compare(m.shape.preferredRendererType, Shape.CurveRenderer);
        }

        function test_right_sidebar_is_born_from_the_right_band() {
            const s = createTemporaryObject(factory, scene);
            const m = scene.morphOf(s);
            // 400 + 2 x 16 wide; 500 + 2 x (16 + 16) high (flare and padding), centred.
            compare(s.openRect.w, 432);
            compare(s.openRect.x, 1920 - 432);
            compare(s.openRect.h, 564);
            compare(s.openRect.r, Constants.frameRadius, "the windows' radius");
            compare(s.flareHeight, Constants.frameFlare);
            compare(m.edge, Qt.RightEdge);
            compare(m.seed.x, 1912, "on the band (8 px)");
            compare(m.seed.w, 8);
            compare(m.seed.y + m.seed.h / 2, s.openRect.y + s.openRect.h / 2, "at the middle of its side");
            s.isOpen = true;
            compare(s.visible, true);
            verify(m.busy);
            compare(m.currentRect.x, m.seed.x, "the first frame is the seed");
            compare(m.currentRect.w, 8);
            tryCompare(m, "busy", false, 2000);
            compare(m.currentRect.x, s.openRect.x);
            compare(m.currentRect.w, s.openRect.w);
            compare(m.look.opacity, 1);
            compare(s.fullCloses, 0);
        }

        function test_left_sidebar_is_born_from_the_left_band() {
            const s = createTemporaryObject(factory, scene, { positionAtLeft: true });
            const m = scene.morphOf(s);
            compare(m.edge, Qt.LeftEdge);
            compare(m.seed.x, 0);
            compare(m.seed.w, 8);
        }

        function test_top_aligned_menu_is_born_at_its_top() {
            const s = createTemporaryObject(factory, scene, { alignTop: true, topOffset: 80 });
            const m = scene.morphOf(s);
            compare(m.edge, Qt.RightEdge);
            compare(m.seed.y, 80, "the top end of its side, under the bar");
        }

        function test_fold_hands_back_once() {
            const s = createTemporaryObject(factory, scene);
            const m = scene.morphOf(s);
            s.isOpen = true;
            tryCompare(m, "busy", false, 2000);
            s.isOpen = false;
            compare(s.visible, true, "shown while it folds");
            compare(s.fullCloses, 0);
            tryCompare(s, "fullCloses", 1, 2000);
            compare(s.visible, false);
            compare(m.shown, false);
            compare(m.currentRect.x, m.seed.x);
            compare(s.order.join(","), "closed,fully");
        }

        function test_open_gate_holds_the_morph_until_its_layer_is_sized() {
            // Split T4: a host that draws the panel in its own layer holds the morph until the layer
            // has its size; the surface is shown (it asked for it) but the morph waits at the seed.
            // Closing never waits; a gate that drops while it shows changes nothing.
            const s = createTemporaryObject(factory, scene, { "openGate": false });
            const m = scene.morphOf(s);
            s.isOpen = true;
            compare(s.visible, true, "shown: its host sizes its layer for it");
            compare(m.open, false, "the morph waits for the gate");
            wait(50);
            compare(m.shown, false);
            s.openGate = true;
            compare(m.open, true, "the morph starts once the layer is sized");
            tryCompare(m, "settledOpen", true, 2000);
            s.openGate = false;
            compare(m.open, true, "a gate that drops while it shows changes nothing");
            s.isOpen = false;
            compare(m.open, false, "closing never waits");
            tryCompare(s, "fullCloses", 1, 2000);
            // Closed while still held: nothing opened, folded at once, handed back once.
            s.isOpen = true;
            compare(s.visible, true);
            s.isOpen = false;
            compare(m.open, false);
            compare(s.visible, false, "folded at once");
            compare(s.fullCloses, 2);
            wait(300);
            compare(s.fullCloses, 2, "exactly one hand-back");
        }

        function test_fast_round_trips() {
            const s = createTemporaryObject(factory, scene);
            const m = scene.morphOf(s);
            for (let i = 0; i < 9; i++) {
                s.isOpen = !s.isOpen;
                wait(30);
            }
            verify(s.isOpen);
            compare(s.fullCloses, 0, "no fold reached its end: no ghost");
            compare(s.visible, true);
            s.isOpen = false;
            tryCompare(s, "fullCloses", 1, 2000);
            compare(s.visible, false);
            compare(m.shown, false);
            wait(300);
            compare(s.fullCloses, 1, "exactly one hand-back");
        }

        function test_reopen_mid_fold_keeps_it_shown() {
            const s = createTemporaryObject(factory, scene);
            const m = scene.morphOf(s);
            s.isOpen = true;
            tryCompare(m, "busy", false, 2000);
            s.isOpen = false;
            wait(60);
            s.isOpen = true;
            wait(600);
            compare(s.fullCloses, 0);
            compare(s.visible, true);
            compare(m.settledOpen, true);
        }

        function test_content_change_glides_while_shown() {
            const s = createTemporaryObject(factory, scene);
            const m = scene.morphOf(s);
            s.isOpen = true;
            tryCompare(m, "busy", false, 2000);
            const content = findChild(s, "sidebarContent");
            content.implicitWidth = 600;
            verify(s.smoothWidth < 632, "glides: " + s.smoothWidth);
            tryCompare(s, "smoothWidth", 632, 2000);
            compare(m.currentRect.w, 632);
            compare(m.currentRect.x, 1920 - 632);
        }

        function test_no_anim_lands_at_once() {
            Constants.durationFactor = 0;
            const s = createTemporaryObject(factory, scene);
            const m = scene.morphOf(s);
            s.isOpen = true;
            compare(m.busy, false);
            compare(m.currentRect.w, s.openRect.w);
            s.isOpen = false;
            compare(m.busy, false);
            compare(s.fullCloses, 1, "the fold ends in the same call");
            compare(s.visible, false);
            compare(s.order.join(","), "closed,fully");
        }

        function test_power_saver_mid_course_settles() {
            const s = createTemporaryObject(factory, scene);
            const m = scene.morphOf(s);
            s.isOpen = true;
            tryCompare(m, "busy", false, 2000);
            s.isOpen = false;
            wait(30);
            verify(m.busy);
            Constants.durationFactor = 0;
            compare(m.busy, false, "never stuck busy");
            compare(s.fullCloses, 1);
            compare(s.visible, false);
        }

        function test_born_open_morphs_from_the_band() {
            const s = createTemporaryObject(factory, scene, { isOpen: true });
            const m = scene.morphOf(s);
            compare(s.visible, true);
            tryCompare(m, "busy", true, 500);
            tryCompare(m, "busy", false, 2000);
            compare(m.currentRect.w, s.openRect.w);
        }
    }
}
