import QtQuick
import QtTest
import "../../../config/quickshell/Modules/Bar/Styles/Convex"

// retours-4 L4: a window maximized into the frame (its box is the hole, its corners the frame's
// radius) shows no line of the canvas between its arc and the frame's. Two edges antialiased on
// the same curve let the canvas through by c * (1 - c); the frame's corner reaches past the
// window's rim mid-arc (FrameCurve.OVERLAP) so that it does not. The canvas here is pure green,
// the window grey, the frame #202020: any green in the corner is the canvas showing through.
// The pixel test needs a GPU backend (QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl).
Item {
    id: scene

    width: 400
    height: 300

    Rectangle {
        anchors.fill: parent
        color: "#00ff00"
    }

    // The window: the hole of a frame with 8 px bands and a 48 px top, its corners rounded 32.
    Rectangle {
        x: 8
        y: 48
        width: scene.width - 16
        height: scene.height - 56
        radius: 32
        color: "#808080"
    }

    ConvexFrameBezel {
        id: frame

        hasFrame: true
        isShellReady: true
        barHeight: 48
        bezelSize: 8
        innerRadius: 32
        fsTransitionProg: 1
        frameTop: 48
    }

    TestCase {
        name: "FrameCorner"
        when: windowShown

        // The most green showing over the grey or the frame, around the bottom-left corner.
        function worstGreen() {
            const img = grabImage(scene);
            let worst = 0;
            for (let y = scene.height - 8 - 34; y < scene.height - 8; y++) {
                for (let x = 8; x < 8 + 34; x++) {
                    const c = img.pixel(x, y);
                    worst = Math.max(worst, c.g - Math.max(c.r, c.b));
                }
            }
            return worst;
        }

        function init() {
            tryCompare(frame, "opacity", 1, 2000);
        }

        function test_no_canvas_between_the_arcs() {
            if (scene.GraphicsInfo.api === GraphicsInfo.Software)
                skip("the software renderer is not what the shell draws with");
            frame.cornerOverlap = 0;
            waitForRendering(scene);
            const before = worstGreen();
            frame.cornerOverlap = 1;
            waitForRendering(scene);
            const after = worstGreen();
            verify(before > 0.08, "the line the capture showed, without the overlap: " + before);
            // What is left (about 0.04) is the stand-in's own rim at the tangent points: a Qt
            // Rectangle antialiases where its arc meets its straight edges, Hyprland's shader does
            // not (FrameCurve's pixel model of it, frame_curve.test.mjs, leaves 0.014).
            verify(after < 0.05, "no canvas with it: " + after);
        }

        function test_straight_edges_unchanged() {
            if (scene.GraphicsInfo.api === GraphicsInfo.Software)
                skip("the software renderer is not what the shell draws with");
            frame.cornerOverlap = 1;
            waitForRendering(scene);
            const img = grabImage(scene);
            const grey = (c) => Math.abs(c.r - 0.5) < 0.02 && Math.abs(c.g - 0.5) < 0.02;
            verify(grey(img.pixel(8, 150)), "the window's first column, beside the left band");
            verify(grey(img.pixel(200, scene.height - 9)), "the window's last row, above the bottom band");
            verify(!grey(img.pixel(7, 150)), "the band");
        }
    }
}
