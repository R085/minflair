import QtQuick
import QtTest
import "../../../config/quickshell/Core/Components"

// MorphSurface: exact mask from the first frame, busy falls, folded = no Loader and no layer, a
// retarget mid-course never jumps, and with animations off the final state comes at once.
Item {
    id: scene

    readonly property var seedRect: ({ x: 760, y: 560, w: 20, h: 20, r: 20 })
    // Bottom-right corner of the seed kept: x = 780 - w, y = 580 - h.
    readonly property var openA: ({ x: 480, y: 380, w: 300, h: 200, r: 24 })
    readonly property var openB: ({ x: 580, y: 480, w: 200, h: 100, r: 24 })

    width: 800
    height: 600

    Component {
        id: contentA

        Rectangle {
            implicitWidth: 300
            implicitHeight: 200
            color: "steelblue"
        }
    }

    Component {
        id: contentB

        Rectangle {
            implicitWidth: 200
            implicitHeight: 100
            color: "tomato"
        }
    }

    Component {
        id: contentC

        Rectangle {
            implicitWidth: 120
            implicitHeight: 260
            color: "seagreen"
        }
    }

    MorphSurface {
        id: surface

        property real maxJump: 0
        property var lastRect: null
        property int frames: 0
        property bool tracking: false

        seed: scene.seedRect
        sources: ({ a: contentA, b: contentB, c: contentC })
        anchorCorner: Qt.BottomRightCorner
        openRadius: 24
        openDuration: 300
        closeDuration: 200
        animationsOn: true

        onCurrentRectChanged: {
            if (!tracking)
                return;
            const r = currentRect;
            if (lastRect) {
                for (const k of ["x", "y", "w", "h", "r"])
                    maxJump = Math.max(maxJump, Math.abs(r[k] - lastRect[k]));
            }
            lastRect = { x: r.x, y: r.y, w: r.w, h: r.h, r: r.r };
            frames++;
        }

        Rectangle {
            anchors.fill: parent
            radius: surface.radius
            color: "#202020"
        }
    }

    MorphSurface {
        id: still

        property var seen: []

        seed: scene.seedRect
        sources: ({ a: contentA, b: contentB })
        anchorCorner: Qt.BottomRightCorner
        openRadius: 24
        openDuration: 500
        closeDuration: 250
        animationsOn: false

        onCurrentRectChanged: {
            const r = currentRect;
            seen.push({ x: r.x, y: r.y, w: r.w, h: r.h, r: r.r });
        }
    }

    function sameRect(a, b) {
        if (!a || !b)
            return a === b;
        for (const k of ["x", "y", "w", "h", "r"])
            if (Math.abs(a[k] - b[k]) > 1e-6)
                return false;
        return true;
    }

    function activeLoaders(s) {
        let n = 0;
        for (const name of ["morphSlotA", "morphSlotB"])
            if (testCase.findChild(s, name).active)
                n++;
        return n;
    }

    function anyLayer(s) {
        return testCase.findChild(s, "morphSlotA").layer.enabled || testCase.findChild(s, "morphSlotB").layer.enabled;
    }

    TestCase {
        id: testCase

        name: "MorphSurface"
        when: windowShown

        function fold() {
            surface.tracking = false;
            surface.animationsOn = false;
            surface.contentKey = "";
            surface.animationsOn = true;
            surface.openDuration = 300;
            surface.closeDuration = 200;
            compare(surface.busy, false);
        }

        function init() {
            fold();
        }

        function test_folded_at_rest() {
            compare(surface.settledKey, "");
            compare(surface.maskRect, null);
            compare(scene.activeLoaders(surface), 0);
            verify(!scene.anyLayer(surface));
            verify(scene.sameRect(surface.currentRect, scene.seedRect));
            compare(surface.width, 20);
        }

        function test_mask_is_final_from_first_frame() {
            surface.contentKey = "a";
            verify(surface.busy);
            verify(scene.sameRect(surface.maskRect, scene.openA), JSON.stringify(surface.maskRect));
            verify(scene.sameRect(surface.currentRect, scene.seedRect), "the first frame is the seed");
            wait(16);
            verify(scene.sameRect(surface.maskRect, scene.openA));
            tryCompare(surface, "busy", false, 2000);
            compare(surface.settledKey, "a");
            verify(scene.sameRect(surface.maskRect, scene.openA));
            verify(scene.sameRect(surface.currentRect, scene.openA));
            compare(surface.progress, 1);
            compare(scene.activeLoaders(surface), 1);
            verify(!scene.anyLayer(surface), "no layer once settled");
            compare(surface.currentItem.implicitWidth, 300);
        }

        function test_fold_unloads_everything() {
            surface.contentKey = "a";
            tryCompare(surface, "busy", false, 2000);
            surface.contentKey = "";
            verify(surface.busy);
            verify(scene.sameRect(surface.maskRect, scene.openA), "the open rect until the closing ends");
            compare(surface.currentItem, null);
            tryCompare(surface, "busy", false, 2000);
            compare(surface.settledKey, "");
            compare(surface.maskRect, null);
            compare(scene.activeLoaders(surface), 0);
            verify(!scene.anyLayer(surface));
            verify(scene.sameRect(surface.currentRect, scene.seedRect));
        }

        function test_retarget_mid_course_never_jumps() {
            // Long timelines: a frame moves well under 1 px, so any jump is a discontinuity.
            surface.openDuration = 60000;
            surface.closeDuration = 60000;
            surface.maxJump = 0;
            surface.lastRect = null;
            surface.frames = 0;
            surface.tracking = true;
            surface.contentKey = "a";
            wait(300);
            surface.contentKey = "b";
            wait(300);
            surface.contentKey = "c";
            wait(300);
            surface.contentKey = "a";
            wait(300);
            surface.contentKey = "";
            wait(300);
            surface.tracking = false;
            verify(surface.frames > 20, "frames seen: " + surface.frames);
            verify(surface.maxJump <= 1, "largest step between two frames: " + surface.maxJump);
            verify(surface.busy);
            verify(scene.activeLoaders(surface) <= 2);
        }

        function test_switch_keeps_the_mask_over_both() {
            surface.contentKey = "a";
            tryCompare(surface, "busy", false, 2000);
            surface.contentKey = "b";
            verify(surface.busy);
            verify(scene.sameRect(surface.maskRect, scene.openA), "A holds B: the union is A");
            compare(scene.activeLoaders(surface), 2, "both contents during the cross-fade");
            tryCompare(surface, "busy", false, 2000);
            compare(surface.settledKey, "b");
            verify(scene.sameRect(surface.maskRect, scene.openB));
            compare(scene.activeLoaders(surface), 1);
        }

        function test_revert_mid_course_reuses_the_slot() {
            surface.contentKey = "a";
            tryCompare(surface, "busy", false, 2000);
            const first = surface.currentItem;
            surface.contentKey = "b";
            wait(50);
            surface.contentKey = "a";
            compare(surface.currentItem, first, "the outgoing A comes back, not reloaded");
            tryCompare(surface, "busy", false, 2000);
            compare(surface.settledKey, "a");
            compare(scene.activeLoaders(surface), 1);
            verify(scene.sameRect(surface.currentRect, scene.openA));
        }

        function test_settled_follows_content_size() {
            surface.contentKey = "a";
            tryCompare(surface, "busy", false, 2000);
            surface.currentItem.implicitWidth = 350;
            verify(scene.sameRect(surface.currentRect, { x: 430, y: 380, w: 350, h: 200, r: 24 }));
            verify(scene.sameRect(surface.maskRect, surface.currentRect));
        }

        function test_animations_cut_mid_course() {
            surface.openDuration = 60000;
            surface.contentKey = "a";
            wait(50);
            verify(surface.busy);
            surface.animationsOn = false;
            compare(surface.busy, false, "never stuck busy");
            compare(surface.settledKey, "a");
            verify(scene.sameRect(surface.currentRect, scene.openA));
            verify(scene.sameRect(surface.maskRect, scene.openA));
        }

        function test_unknown_key_folds() {
            surface.contentKey = "a";
            tryCompare(surface, "busy", false, 2000);
            ignoreWarning(/no source for key nope/);
            surface.contentKey = "nope";
            tryCompare(surface, "busy", false, 2000);
            compare(surface.settledKey, "");
            compare(scene.activeLoaders(surface), 0);
        }
    }

    TestCase {
        name: "tst_morph_no_anim"
        when: windowShown

        function test_morph_no_anim() {
            // Review Focus 5: Constants.durationFactor === 0 -> the final state at once.
            still.seen = [];
            still.contentKey = "a";
            compare(still.busy, false);
            compare(still.settledKey, "a");
            compare(still.progress, 1);
            verify(scene.sameRect(still.currentRect, scene.openA));
            verify(scene.sameRect(still.maskRect, scene.openA));
            compare(scene.activeLoaders(still), 1);
            for (const r of still.seen)
                verify(scene.sameRect(r, scene.seedRect) || scene.sameRect(r, scene.openA), "no frame in between: " + JSON.stringify(r));
            still.contentKey = "b";
            compare(still.busy, false);
            verify(scene.sameRect(still.maskRect, scene.openB));
            compare(scene.activeLoaders(still), 1);
            still.contentKey = "";
            compare(still.busy, false);
            compare(still.settledKey, "");
            compare(still.maskRect, null);
            compare(scene.activeLoaders(still), 0);
            verify(!scene.anyLayer(still));
            verify(scene.sameRect(still.currentRect, scene.seedRect));
            wait(100);
            compare(still.busy, false, "nothing runs afterwards");
        }

        function test_zero_durations_are_instant() {
            still.animationsOn = true;
            still.openDuration = 0;
            still.closeDuration = 0;
            still.contentKey = "a";
            compare(still.busy, false);
            verify(scene.sameRect(still.maskRect, scene.openA));
            still.contentKey = "";
            compare(still.busy, false);
            compare(still.maskRect, null);
            still.animationsOn = false;
        }
    }
}
