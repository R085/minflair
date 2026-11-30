import QtQuick
import QtTest
import "../../../config/quickshell/Core/Components"

// EdgeMorph: the edge a panel is born from, its seed on that edge, a fixed anchor point through
// the morph, fast repeated open / close without a jump or a ghost, and the final state at once
// with animations off.
Item {
    id: scene

    readonly property var screen: ({ x: 0, y: 0, w: 1920, h: 1080 })
    // A right sidebar, vertically centred, like SidebarWindow's.
    readonly property var rightOpen: ({ x: 1420, y: 240, w: 500, h: 600, r: 32 })
    // A left one, and the drawer standing on the bottom band (8 px).
    readonly property var leftOpen: ({ x: 0, y: 200, w: 420, h: 680, r: 32 })
    readonly property var drawerOpen: ({ x: 610, y: 572, w: 700, h: 500, r: 32 })
    // A tray menu at the top right, under the bar.
    readonly property var trayOpen: ({ x: 1612, y: 80, w: 308, h: 340, r: 32 })

    width: 1920
    height: 1080

    EdgeMorph {
        id: panel

        property real maxJump: 0
        property real maxDrift: 0
        property real maxLookJump: 0
        property var lastRect: null
        property var lastLook: null
        property int frames: 0
        property bool tracking: false
        property int folds: 0
        property int opens: 0

        openRect: scene.rightOpen
        bounds: scene.screen
        seedDepth: 8
        seedLength: 64
        seedRadius: 0
        openDuration: 300
        closeDuration: 200
        animationsOn: true

        onFoldDone: folds++
        onOpenDone: opens++
        onCurrentRectChanged: {
            if (!tracking)
                return;
            const r = currentRect;
            if (lastRect) {
                for (const k of ["x", "y", "w", "h", "r"])
                    maxJump = Math.max(maxJump, Math.abs(r[k] - lastRect[k]));
            }
            // The anchor (right side, middle) never moves: x + w and y + h / 2.
            maxDrift = Math.max(maxDrift, Math.abs(r.x + r.w - 1920), Math.abs(r.y + r.h / 2 - 540));
            lastRect = { x: r.x, y: r.y, w: r.w, h: r.h, r: r.r };
            frames++;
        }
        onLookChanged: {
            if (!tracking)
                return;
            if (lastLook)
                maxLookJump = Math.max(maxLookJump, Math.abs(look.opacity - lastLook.opacity), Math.abs(look.scale - lastLook.scale));
            lastLook = { opacity: look.opacity, scale: look.scale };
        }

        Rectangle {
            anchors.fill: parent
            radius: panel.radius
            color: "#202020"
        }

        contentData: Rectangle {
            id: panelContent

            anchors.fill: parent
            color: "steelblue"
        }
    }

    Component {
        id: factory

        EdgeMorph {
            property int folds: 0
            property int opens: 0

            bounds: scene.screen
            seedDepth: 8
            seedLength: 64
            seedRadius: 0
            openDuration: 300
            closeDuration: 200
            onFoldDone: folds++
            onOpenDone: opens++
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

    TestCase {
        id: testCase

        name: "EdgeMorph"
        when: windowShown

        function reset() {
            panel.tracking = false;
            panel.animationsOn = false;
            panel.open = false;
            panel.animationsOn = true;
            panel.openDuration = 300;
            panel.closeDuration = 200;
            panel.openRect = scene.rightOpen;
            panel.folds = 0;
            panel.opens = 0;
            compare(panel.busy, false);
        }

        function init() {
            reset();
        }

        // A host's own seed (a notification bubble, from the notch): born from it, folded into it,
        // the content still scaled about the edge's anchor.
        function test_an_explicit_seed() {
            const seed = { x: 900, y: 0, w: 120, h: 40, r: 16 };
            const open = { x: 800, y: 60, w: 320, h: 80, r: 16 };
            const b = createTemporaryObject(factory, scene, { seedRect: seed, openRect: open, edge: Qt.TopEdge });
            verify(scene.sameRect(b.seed, seed), JSON.stringify(b.seed));
            verify(scene.sameRect(b.currentRect, seed));
            b.open = true;
            tryVerify(() => b.settledOpen, 2000);
            verify(scene.sameRect(b.currentRect, open));
            compare(JSON.stringify(b.anchorPoint), JSON.stringify({ x: 160, y: 0 }), "the middle of its top side");
            b.open = false;
            tryVerify(() => !b.shown, 2000);
            verify(scene.sameRect(b.currentRect, seed));
            compare(b.folds, 1);
            // Live: the seed follows its host.
            b.seedRect = { x: 880, y: 0, w: 160, h: 40, r: 16 };
            compare(b.currentRect.w, 160);
        }

        // Created open, then closed in the same turn: folded already, and foldDone says so once.
        function test_born_and_dismissed_in_one_turn() {
            const b = createTemporaryObject(factory, scene, { openRect: scene.rightOpen, open: true });
            b.open = false;
            compare(b.folds, 1);
            wait(0);
            compare(b.folds, 1, "once");
            compare(b.opens, 0);
            compare(b.shown, false);
            // Created open and left open: no foldDone, it opens.
            const c = createTemporaryObject(factory, scene, { openRect: scene.rightOpen, open: true });
            tryVerify(() => c.settledOpen, 2000);
            compare(c.folds, 0);
        }

        function test_folded_at_rest() {
            compare(panel.shown, false);
            compare(panel.visible, false, "nothing drawn folded");
            compare(panel.maskRect, null);
            compare(panel.edge, Qt.RightEdge);
            verify(scene.sameRect(panel.seed, { x: 1912, y: 508, w: 8, h: 64, r: 0 }), JSON.stringify(panel.seed));
            verify(scene.sameRect(panel.currentRect, panel.seed));
            compare(panel.look.opacity, 0);
            verify(!panel.contentItem.layer.enabled);
        }

        // ---- the origin of the morph: the edge chosen and the seed on it

        function test_origin_right_sidebar() {
            const p = createTemporaryObject(factory, scene, { openRect: scene.rightOpen });
            compare(p.edge, Qt.RightEdge);
            verify(scene.sameRect(p.seed, { x: 1912, y: 508, w: 8, h: 64, r: 0 }), JSON.stringify(p.seed));
            compare(p.anchorPoint.x, 500);
            compare(p.anchorPoint.y, 300);
        }

        function test_origin_left_sidebar() {
            const p = createTemporaryObject(factory, scene, { openRect: scene.leftOpen });
            compare(p.edge, Qt.LeftEdge);
            verify(scene.sameRect(p.seed, { x: 0, y: 508, w: 8, h: 64, r: 0 }), JSON.stringify(p.seed));
            compare(p.anchorPoint.x, 0);
        }

        function test_origin_drawer_bottom() {
            const p = createTemporaryObject(factory, scene, { openRect: scene.drawerOpen, seedDepth: 0, seedRadius: 32 });
            compare(p.edge, Qt.BottomEdge);
            verify(scene.sameRect(p.seed, { x: 928, y: 1072, w: 64, h: 0, r: 32 }), JSON.stringify(p.seed));
            compare(p.anchorPoint.x, 350);
            compare(p.anchorPoint.y, 500);
        }

        function test_origin_tray_menu_top_end() {
            const p = createTemporaryObject(factory, scene, { openRect: scene.trayOpen, along: 0 });
            compare(p.edge, Qt.RightEdge, "80 px under the top, flush with the right side");
            verify(scene.sameRect(p.seed, { x: 1912, y: 80, w: 8, h: 64, r: 0 }), JSON.stringify(p.seed));
            compare(p.anchorPoint.x, 308);
            compare(p.anchorPoint.y, 0);
        }

        function test_origin_follows_the_panel() {
            const p = createTemporaryObject(factory, scene, { openRect: scene.rightOpen });
            compare(p.edge, Qt.RightEdge);
            p.openRect = scene.leftOpen;
            compare(p.edge, Qt.LeftEdge, "the edge is live");
            verify(scene.sameRect(p.currentRect, p.seed), "folded: on the new seed");
            p.edge = Qt.TopEdge;
            verify(scene.sameRect(p.seed, { x: 178, y: 200, w: 64, h: 8, r: 0 }), "an explicit edge wins: " + JSON.stringify(p.seed));
        }

        // ---- opening and folding

        function test_open_from_the_seed_and_fold_back() {
            panel.tracking = true;
            panel.maxDrift = 0;
            panel.lastRect = null;
            panel.frames = 0;
            panel.open = true;
            verify(panel.busy);
            verify(panel.shown);
            verify(scene.sameRect(panel.currentRect, panel.seed), "the first frame is the seed");
            verify(scene.sameRect(panel.maskRect, scene.rightOpen), "the seed lies inside: the open rect from the first frame");
            verify(panel.contentItem.layer.enabled, "a layer while busy only");
            tryCompare(panel, "busy", false, 2000);
            verify(scene.sameRect(panel.currentRect, scene.rightOpen));
            compare(panel.opens, 1);
            compare(panel.look.opacity, 1);
            compare(panel.look.scale, 1);
            verify(!panel.contentItem.layer.enabled, "no layer at rest");
            compare(panelContent.width, 500);
            compare(panel.contentItem.x, 0);
            panel.open = false;
            verify(panel.busy);
            tryCompare(panel, "busy", false, 2000);
            panel.tracking = false;
            compare(panel.folds, 1);
            compare(panel.shown, false);
            verify(scene.sameRect(panel.currentRect, panel.seed));
            compare(panel.maskRect, null);
            verify(panel.frames > 5, "frames seen: " + panel.frames);
            verify(panel.maxDrift < 1e-6, "the anchor point moved by " + panel.maxDrift);
        }

        function test_content_stays_where_the_open_rect_is() {
            panel.openDuration = 60000;
            panel.open = true;
            wait(300);
            verify(panel.busy);
            const r = panel.currentRect;
            verify(r.w > 8 && r.w < 500, "mid-course: " + JSON.stringify(r));
            // Unscaled, the content is where the open rect is; scaled, about the fixed anchor.
            compare(Math.round(panel.x + panel.contentItem.x), 1420);
            compare(Math.round(panel.y + panel.contentItem.y), 240);
            const a = panel.contentItem.mapToItem(scene, panel.anchorPoint.x, panel.anchorPoint.y);
            compare(Math.round(a.x), 1920);
            compare(Math.round(a.y), 540);
            verify(panel.look.scale < 1, "scaled mid-course: " + panel.look.scale);
        }

        function test_fast_toggles_never_jump() {
            // Long timelines: a frame moves well under 1 px, so any jump is a discontinuity.
            panel.openDuration = 60000;
            panel.closeDuration = 60000;
            panel.maxJump = 0;
            panel.maxDrift = 0;
            panel.maxLookJump = 0;
            panel.lastRect = null;
            panel.lastLook = null;
            panel.frames = 0;
            panel.tracking = true;
            for (let i = 0; i < 6; i++) {
                panel.open = !panel.open;
                wait(120);
            }
            panel.tracking = false;
            verify(panel.frames > 20, "frames seen: " + panel.frames);
            verify(panel.maxJump <= 1, "largest step between two frames: " + panel.maxJump);
            verify(panel.maxLookJump <= 0.05, "largest step of the content's look: " + panel.maxLookJump);
            verify(panel.maxDrift < 1e-6, "the anchor point moved by " + panel.maxDrift);
            compare(panel.folds, 0, "no fold ended: no ghost hand-back to the host");
            compare(panel.opens, 0);
        }

        function test_fast_toggles_end_once() {
            // Real durations: open / close faster than a morph, then let it end.
            for (let i = 0; i < 9; i++) {
                panel.open = !panel.open;
                wait(30);
            }
            verify(panel.open);
            panel.open = false;
            tryCompare(panel, "busy", false, 2000);
            compare(panel.folds, 1, "one fold reaches its end");
            compare(panel.shown, false, "no ghost panel");
            verify(scene.sameRect(panel.currentRect, panel.seed));
            compare(panel.look.opacity, 0);
        }

        function test_reopen_mid_fold_keeps_the_look() {
            panel.open = true;
            tryCompare(panel, "busy", false, 2000);
            panel.closeDuration = 60000;
            panel.open = false;
            wait(100);
            const before = panel.look;
            panel.open = true;
            compare(panel.look.opacity, before.opacity, "no flash at the turn");
            compare(panel.look.scale, before.scale);
            tryCompare(panel, "busy", false, 2000);
            compare(panel.look.opacity, 1);
            compare(panel.folds, 0);
        }

        function test_live_target() {
            panel.open = true;
            tryCompare(panel, "busy", false, 2000);
            const wider = { x: 1320, y: 240, w: 600, h: 600, r: 32 };
            panel.openRect = wider;
            verify(scene.sameRect(panel.currentRect, wider), "settled: follows the host's geometry");
            compare(panelContent.width, 600);
            panel.open = false;
            tryCompare(panel, "busy", false, 2000);
            verify(scene.sameRect(panel.currentRect, { x: 1912, y: 508, w: 8, h: 64, r: 0 }));
        }

        function test_animations_cut_mid_course() {
            panel.openDuration = 60000;
            panel.open = true;
            wait(50);
            verify(panel.busy);
            panel.animationsOn = false;
            compare(panel.busy, false, "never stuck busy");
            verify(scene.sameRect(panel.currentRect, scene.rightOpen));
            compare(panel.opens, 1);
            panel.closeDuration = 60000;
            panel.animationsOn = true;
            panel.open = false;
            wait(50);
            panel.animationsOn = false;
            compare(panel.busy, false);
            compare(panel.folds, 1, "the cut fold hands back to the host");
            compare(panel.shown, false);
        }

        function test_born_open_morphs_from_the_seed() {
            const p = createTemporaryObject(factory, scene, { openRect: scene.rightOpen, open: true });
            verify(p);
            compare(p.busy, false, "nothing before the event loop ran");
            tryCompare(p, "busy", true, 500);
            tryCompare(p, "busy", false, 2000);
            verify(scene.sameRect(p.currentRect, scene.rightOpen));
            compare(p.opens, 1);
        }
    }

    TestCase {
        name: "tst_edge_morph_no_anim"
        when: windowShown

        function test_no_anim_lands_at_once() {
            // Constants.durationFactor === 0 (power saver, Hyprland's animations off): at once.
            const p = createTemporaryObject(factory, scene, { openRect: scene.drawerOpen, seedDepth: 0, animationsOn: false });
            verify(p);
            p.open = true;
            compare(p.busy, false);
            verify(scene.sameRect(p.currentRect, scene.drawerOpen));
            compare(p.look.opacity, 1);
            compare(p.opens, 1);
            p.open = false;
            compare(p.busy, false);
            compare(p.folds, 1, "the fold ends at once, in the same call");
            compare(p.shown, false);
            compare(p.maskRect, null);
        }

        function test_zero_duration_is_instant() {
            const p = createTemporaryObject(factory, scene, { openRect: scene.rightOpen, openDuration: 0, closeDuration: 0 });
            p.open = true;
            compare(p.busy, false);
            compare(p.opens, 1);
            p.open = false;
            compare(p.busy, false);
            compare(p.folds, 1);
        }
    }
}
