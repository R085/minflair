import QtQuick
import QtTest
import "../../../config/quickshell/Core/Components"
import "../../../config/quickshell/Modules/Toile"
import "../../../config/quickshell/Modules/Toile/minimap.js" as Mini

// A denied map (convex mode left, a fullscreen window, toile gone) folds AT ONCE and its mask goes
// in the same instant, mid-opening or open: the mask never outlives the visible map. The surface
// is wired as in MinimapHost (contentKey, animationsOn and maskRegion from `allowed`, through the
// same minimap.js helpers); MinimapHost itself imports qs.* and cannot load here.
Item {
    id: bench

    property bool allowed: true
    property bool wanted: false
    readonly property var maskRegion: Mini.liveRegion(surface.maskRect, bench.allowed)

    width: 1920
    height: 1080

    MorphSurface {
        id: surface

        seed: Mini.seedRect(bench.width, bench.height, 8, 8, 24)
        contentKey: bench.wanted && bench.allowed ? "minimap" : ""
        sources: ({
            "minimap": mapComponent
        })
        anchorCorner: Qt.BottomRightCorner
        openRadius: 24
        openDuration: 500
        closeDuration: 250
        animationsOn: Mini.morphAnimates(1, bench.allowed)
    }

    Component {
        id: mapComponent

        Minimap {
            animMs: 0
        }
    }

    TestCase {
        name: "MinimapDeny"
        when: windowShown

        function init() {
            bench.allowed = true;
            bench.wanted = false;
            tryCompare(surface, "busy", false, 2000);
        }

        function test_open_map_denied_folds_at_once() {
            bench.wanted = true;
            tryCompare(surface, "busy", false, 2000);
            compare(surface.settledKey, "minimap");
            compare(JSON.stringify(bench.maskRegion), JSON.stringify({ x: 1624, y: 892, w: 288, h: 180 }));
            bench.allowed = false;
            compare(bench.maskRegion, null, "mask off in the same instant");
            verify(!surface.busy, "no fold animation");
            compare(surface.settledKey, "");
            compare(surface.maskRect, null);
            compare(surface.currentItem, null, "content unloaded");
        }

        function test_opening_map_denied_folds_at_once() {
            bench.wanted = true;
            wait(50);
            verify(surface.busy, "mid-opening");
            verify(bench.maskRegion !== null);
            bench.allowed = false;
            compare(bench.maskRegion, null);
            verify(!surface.busy);
            compare(surface.maskRect, null);
        }

        function test_allowed_again_morphs_again() {
            bench.wanted = true;
            tryCompare(surface, "busy", false, 2000);
            bench.allowed = false;
            bench.allowed = true;
            verify(surface.busy, "a real opening morph again");
            tryCompare(surface, "busy", false, 2000);
            compare(surface.settledKey, "minimap");
        }
    }
}
