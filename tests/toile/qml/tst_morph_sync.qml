import QtQuick
import QtTest
import "../../../config/quickshell/Core/Components"
import "../../../config/quickshell/Core/Utils/Morph.js" as Morph

// G1 (third real-test feedback): a morph's content and its container follow one progression (the
// same clock, the same curve, no frame behind), and the content is sharp on every frame: drawn
// at its scaled size inside an unscaled layer at whole pixels, cut along the host's shape.
// The pixel test needs a GPU backend (QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl): the software
// renderer draws no layer effect, so it is skipped there.
Item {
    id: scene

    readonly property var screen: ({ x: 0, y: 0, w: 1920, h: 1080 })
    readonly property var rightOpen: ({ x: 1420, y: 240, w: 500, h: 600, r: 120 })

    width: 1920
    height: 1080

    EdgeMorph {
        id: panel

        property bool tracking: false
        property int frames: 0
        property real maxScaleGap: 0
        property real maxOpacityGap: 0

        openRect: scene.rightOpen
        bounds: scene.screen
        seedDepth: 8
        seedLength: 64
        seedRadius: 120
        openDuration: 300
        closeDuration: 200
        shape: panelShape

        // Every frame, once the animations have advanced and before the scene is synchronised for
        // rendering (what the frame shows): the look drawn is the one of the container's course at
        // the geometry drawn. (A handler of currentRectChanged would run in the middle of the
        // binding pass and see the look of the pass before.)
        function sample() {
            if (!tracking || !busy)
                return;
            const s = fromRect;
            const to = targetRect;
            if (Math.abs(to.w - s.w) < 1)
                return;
            const done = (currentRect.w - s.w) / (to.w - s.w);
            const want = opening ? Morph.incomingFrom(done, startLook) : Morph.outgoingFrom(done, startLook);
            maxScaleGap = Math.max(maxScaleGap, Math.abs(look.scale - want.scale));
            maxOpacityGap = Math.max(maxOpacityGap, Math.abs(look.opacity - want.opacity));
            // What the items carry is that look too.
            maxScaleGap = Math.max(maxScaleGap, Math.abs(scalerOf().transform[0].xScale - want.scale));
            maxOpacityGap = Math.max(maxOpacityGap, Math.abs(contentItem.opacity - want.opacity));
            frames++;
        }

        function scalerOf() {
            return contentItem.children[0];
        }

        property var fromRect: null
        property var startLook: null
        property bool opening: true

        Rectangle {
            id: panelShape

            anchors.fill: parent
            radius: panel.radius
            color: "#000080"
        }

        contentData: Rectangle {
            id: panelContent

            anchors.fill: parent
            color: "#ff0000"
        }
    }

    Connections {
        function onAfterAnimating() {
            panel.sample();
        }

        target: scene.Window.window
    }

    MorphSurface {
        id: surface

        seed: ({ x: 1904, y: 1064, w: 16, h: 16, r: 16 })
        sources: ({ "a": compA })
        anchorCorner: Qt.BottomRightCorner
        openRadius: 16
        openDuration: 300
        closeDuration: 200
        shape: surfaceShape

        Rectangle {
            id: surfaceShape

            anchors.fill: parent
            topLeftRadius: surface.radius
            color: "#202020"
        }
    }

    Component {
        id: compA

        Rectangle {
            implicitWidth: 288
            implicitHeight: 180
            color: "steelblue"
        }
    }

    TestCase {
        id: testCase

        name: "MorphSync"
        when: windowShown

        function init() {
            panel.tracking = false;
            panel.animationsOn = false;
            panel.open = false;
            panel.animationsOn = true;
            panel.openDuration = 300;
            panel.closeDuration = 200;
            surface.animationsOn = false;
            surface.contentKey = "";
            surface.animationsOn = true;
        }

        function test_edge_content_follows_the_container_frame_by_frame() {
            for (const opening of [true, false]) {
                panel.fromRect = Morph.copyRect(panel.currentRect);
                panel.startLook = { opacity: panel.look.opacity, scale: panel.look.scale };
                panel.opening = opening;
                panel.maxScaleGap = 0;
                panel.maxOpacityGap = 0;
                panel.frames = 0;
                panel.tracking = true;
                panel.open = opening;
                verify(panel.busy);
                tryCompare(panel, "busy", false, 2000);
                panel.tracking = false;
                verify(panel.frames > 3, "frames seen: " + panel.frames);
                verify(panel.maxScaleGap < 1e-6, "scale behind the container by " + panel.maxScaleGap);
                verify(panel.maxOpacityGap < 1e-6, "opacity behind the container by " + panel.maxOpacityGap);
            }
        }

        function test_edge_course_is_the_geometry_s() {
            panel.openDuration = 4000;
            panel.open = true;
            wait(400);
            verify(panel.busy);
            const from = panel.seed;
            const done = (panel.currentRect.w - from.w) / (scene.rightOpen.w - from.w);
            verify(Math.abs(panel.course - done) < 1e-6, "course " + panel.course + " vs geometry " + done);
        }

        function test_edge_scale_is_inside_an_unscaled_layer() {
            panel.openDuration = 4000;
            panel.open = true;
            wait(400);
            verify(panel.busy);
            const holder = panel.contentItem;
            verify(holder.layer.enabled);
            verify(holder.layer.smooth);
            compare(holder.scale, 1, "the layer is never resampled by a scale");
            compare(holder.transform.length, 0);
            const scaler = findChild(panel, "edgeMorphScaler");
            verify(scaler);
            compare(scaler.transform[0].xScale, panel.look.scale);
            verify(panel.look.scale < 1);
            // The layer lies on whole pixels.
            const p = holder.mapToItem(scene, 0, 0);
            compare(p.x, Math.round(p.x));
            compare(p.y, Math.round(p.y));
            // Its size is the open rect's for the whole morph (never reallocated per frame).
            compare(holder.width, scene.rightOpen.w);
            compare(holder.height, scene.rightOpen.h);
        }

        function test_edge_mask_source_only_while_busy() {
            const src = findChild(panel, "edgeMorphShapeSource");
            verify(src);
            compare(src.sourceItem, null, "nothing rendered at rest");
            panel.openDuration = 4000;
            panel.open = true;
            compare(src.sourceItem, panelShape);
            panel.animationsOn = false;
            compare(panel.busy, false);
            compare(src.sourceItem, null);
        }

        function test_surface_scale_is_inside_an_unscaled_layer() {
            surface.openDuration = 4000;
            surface.contentKey = "a";
            wait(400);
            verify(surface.busy);
            const slot = findChild(surface, "morphSlotA");
            verify(slot.layer.enabled);
            verify(slot.layer.smooth);
            compare(slot.scale, 1);
            verify(slot.item.parent.scale < 1, "the Loader inside the layer carries the scale");
            const p = slot.mapToItem(scene, 0, 0);
            compare(p.x, Math.round(p.x));
            compare(p.y, Math.round(p.y));
            const c = Morph.courseAt({ busy: true, opening: true }, 0);
            compare(c, 0);
            verify(Math.abs(surface.course - Morph.ease(surface.progress, true)) < 1e-9);
        }

        function test_edge_content_is_cut_along_the_shape() {
            if (scene.GraphicsInfo.api === GraphicsInfo.Software)
                skip("the software renderer draws no layer effect");
            panel.openDuration = 4000;
            panel.open = true;
            wait(800);
            verify(panel.busy);
            verify(panel.look.opacity > 0.2, "the content shows: " + panel.look.opacity);
            const img = grabImage(scene);
            const r = panel.currentRect;
            // Inside the surface's rectangle but outside its rounded corner: nothing of the content.
            const corner = img.pixel(Math.ceil(r.x) + 2, Math.ceil(r.y) + 2);
            verify(!(corner.r > 0.5 && corner.g < 0.5 && corner.b < 0.5), "the content past the corner: " + corner);
            // In the middle: the content over the background.
            const mid = img.pixel(Math.round(r.x + r.w / 2), Math.round(r.y + r.h / 2));
            verify(mid.r > 0.2, "the content shows inside the shape: " + mid);
        }
    }
}
