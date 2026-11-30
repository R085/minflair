import QtQuick
import QtTest
import qs.Core
import qs.Core.Services
import "../../../config/quickshell/Modules/Bar/Styles/Convex"

// ConvexBottomHost, the drawer, on EdgeMorph (qs.* are the stand-ins of tests/toile/qml_stubs):
// born from the bottom band at the middle of its side, folded back into it, one hand-back
// (`fullyClosed`) per real fold, its content unloaded at the end of the fold, Escape still closes
// it, and everything at once with animations off.
Item {
    id: scene

    width: 1920
    height: 1080

    Component {
        id: factory

        ConvexBottomHost {
            property int fullCloses: 0

            anchors.fill: parent
            bezelSize: 8
            onFullyClosed: fullCloses++
        }
    }

    Component {
        id: shapeFactory

        ConvexDrawerShape {
            edge: Qt.BottomEdge
            cornerRadius: 32
            height: 100
        }
    }

    function morphOf(d) {
        return testCase.findChild(d, "drawerMorph");
    }

    TestCase {
        id: testCase

        name: "BottomDrawer"
        when: windowShown

        function init() {
            Constants.durationFactor = 1;
            AppState.openWidgets = [];
            AppState.closed = [];
        }

        function cleanup() {
            AppState.openWidgets = [];
            Constants.durationFactor = 1;
        }

        function test_folded_at_rest() {
            const d = createTemporaryObject(factory, scene);
            verify(d);
            compare(d.visible, false);
            compare(scene.morphOf(d).shown, false);
            compare(findChild(d, "LauncherContent"), null, "nothing loaded");
        }

        function test_born_from_the_bottom_band() {
            const d = createTemporaryObject(factory, scene);
            const m = scene.morphOf(d);
            AppState.openWidget("launcher");
            compare(d.visible, true);
            verify(m.busy);
            compare(m.edge, Qt.BottomEdge);
            // 600 x 400 content, + 2 x (16 flare + 16 padding) across, + 2 x 16 high: standing on
            // the band.
            compare(d.openRect.w, 664);
            compare(d.openRect.h, 432);
            compare(d.openRect.x, 628);
            compare(d.openRect.y, 1080 - 8 - 432);
            compare(m.seed.y, 1072, "on the band's inner side");
            compare(m.seed.h, 0);
            compare(m.seed.x + m.seed.w / 2, 960, "at the middle of the drawer's side");
            compare(m.currentRect.y, 1072, "the first frame is the seed");
            compare(m.currentRect.h, 0);
            tryCompare(m, "busy", false, 2000);
            compare(m.currentRect.y, d.openRect.y);
            compare(m.currentRect.w, 664);
            const c = findChild(d, "LauncherContent");
            verify(c);
            verify(c.resets >= 1, "the launcher is reset when it opens");
            compare(c.widget.isOpen, true);
        }

        function test_fold_unloads_and_hands_back_once() {
            const d = createTemporaryObject(factory, scene);
            const m = scene.morphOf(d);
            AppState.openWidget("launcher");
            tryCompare(m, "busy", false, 2000);
            AppState.closeWidget("launcher");
            verify(m.busy);
            compare(d.visible, true, "shown while it folds");
            verify(findChild(d, "LauncherContent"), "the content folds with it");
            tryCompare(d, "fullCloses", 1, 2000);
            compare(d.visible, false);
            compare(d.displayedWidgetId, "");
            compare(findChild(d, "LauncherContent"), null, "unloaded at the end of the fold");
            compare(m.currentRect.h, 0);
        }

        function test_fast_round_trips() {
            const d = createTemporaryObject(factory, scene);
            const m = scene.morphOf(d);
            for (let i = 0; i < 9; i++) {
                if (AppState.isWidgetOpen("launcher"))
                    AppState.closeWidget("launcher");
                else
                    AppState.openWidget("launcher");
                wait(30);
            }
            verify(d.isOpen);
            compare(d.fullCloses, 0, "no fold reached its end: no ghost");
            AppState.closeWidget("launcher");
            tryCompare(d, "fullCloses", 1, 2000);
            compare(d.visible, false);
            compare(m.shown, false);
            wait(300);
            compare(d.fullCloses, 1, "exactly one hand-back");
        }

        function test_switch_glides_without_folding() {
            const d = createTemporaryObject(factory, scene);
            const m = scene.morphOf(d);
            AppState.openWidget("launcher");
            tryCompare(m, "busy", false, 2000);
            AppState.openWidgets = ["powerMenu"];
            compare(d.isOpen, true);
            compare(m.busy, false, "a switch is not a fold");
            verify(d.smoothWidth > 332, "glides: " + d.smoothWidth);
            // 300 x 120, compact: + 2 x 16 (the flares) across, nothing high.
            tryCompare(d, "smoothWidth", 332, 2000);
            compare(m.currentRect.w, 332);
            compare(m.currentRect.h, 120);
            compare(m.currentRect.y, 1080 - 8 - 120);
            compare(d.fullCloses, 0);
        }

        function test_escape_closes() {
            const d = createTemporaryObject(factory, scene);
            const m = scene.morphOf(d);
            AppState.openWidget("launcher");
            tryCompare(m, "busy", false, 2000);
            const c = findChild(d, "LauncherContent");
            c.initialFocusItem.forceActiveFocus();
            tryCompare(c.initialFocusItem, "activeFocus", true, 1000);
            keyClick(Qt.Key_Escape);
            compare(AppState.isWidgetOpen("launcher"), false);
            verify(AppState.closed.indexOf("launcher") !== -1);
        }

        function test_no_anim_lands_at_once() {
            Constants.durationFactor = 0;
            const d = createTemporaryObject(factory, scene);
            const m = scene.morphOf(d);
            AppState.openWidget("launcher");
            compare(m.busy, false);
            compare(m.currentRect.h, d.openRect.h);
            AppState.closeWidget("launcher");
            compare(m.busy, false);
            compare(d.fullCloses, 1, "the fold ends in the same call");
            compare(d.visible, false);
            compare(d.displayedWidgetId, "");
        }

        function test_shape_stays_whole_when_narrow() {
            const narrow = createTemporaryObject(shapeFactory, scene, { width: 40 });
            compare(narrow.rx, 10, "a quarter of the width");
            const wide = createTemporaryObject(shapeFactory, scene, { width: 696 });
            compare(wide.rx, 32, "the radius asked for");
            compare(narrow.fx, 10, "the flare too: a quarter of the width");
        }

        function test_flare_is_the_frame_s() {
            // G3: the drawer's concave join to the band is the frame's flare, its convex corners
            // the windows' radius.
            const d = createTemporaryObject(factory, scene);
            AppState.openWidget("launcher");
            compare(d.cornerRadius, Constants.frameRadius);
            compare(d.flareRadius, Constants.frameFlare);
            const shape = createTemporaryObject(shapeFactory, scene, { width: 696, flareRadius: 16 });
            compare(shape.fx, 16);
            compare(shape.rx, 32);
        }
    }
}
