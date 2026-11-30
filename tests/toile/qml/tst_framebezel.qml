import QtQuick
import QtTest
import "../../../config/quickshell/Modules/Bar/Styles/Convex"
import "../../../config/quickshell/Core/Utils/FrameMotion.js" as FrameMotion

// G2 (third real-test feedback): for a real fullscreen window the frame leaves with the bar, by
// one movement on one progress: its inner edges slide out past the screen's edges with their
// rounded corners, its top edge follows the bar's base up; no fade, nothing drawn once gone.
// The pixel test needs a GPU backend (QT_QUICK_BACKEND=rhi QSG_RHI_BACKEND=opengl).
Item {
    id: scene

    width: 800
    height: 600

    Rectangle {
        anchors.fill: parent
        color: "#ffffff"
    }

    ConvexFrameBezel {
        id: frame

        hasFrame: true
        isShellReady: true
        barHeight: 48
        bezelSize: 8
        innerRadius: 32
        fsTransitionProg: 1
        frameTop: 48 + FrameMotion.barShift(48, 32, fsTransitionProg)
    }

    TestCase {
        name: "FrameBezel"
        when: windowShown

        function init() {
            frame.fsTransitionProg = 1;
            tryCompare(frame, "opacity", 1, 2000);
        }

        function test_shown_at_rest() {
            compare(frame.visible, true);
            compare(frame.frameTop, 48);
            compare(frame.expandOffset, 0);
        }

        function test_no_fade_on_the_way_out() {
            for (const p of [0.75, 0.5, 0.25, 0.01]) {
                frame.fsTransitionProg = p;
                compare(frame.opacity, 1, "the movement is the animation, not a fade, at " + p);
                compare(frame.visible, true);
            }
        }

        function test_nothing_drawn_once_gone() {
            frame.fsTransitionProg = 0;
            compare(frame.visible, false);
            verify(frame.frameTop <= -32, "the top corners left the screen: " + frame.frameTop);
        }

        function test_bands_slide_out() {
            if (scene.GraphicsInfo.api === GraphicsInfo.Software)
                skip("the software renderer is not what the shell draws with");
            const isFrame = (c) => c.r < 0.5 && c.g < 0.5 && c.b < 0.5;     // Theme.bg #202020
            let img = grabImage(scene);
            verify(isFrame(img.pixel(3, 300)), "left band at rest");
            verify(isFrame(img.pixel(400, 596)), "bottom band at rest");
            verify(isFrame(img.pixel(10, 52)), "top-left inner corner at rest");
            verify(!isFrame(img.pixel(400, 300)), "the hole at rest");
            frame.fsTransitionProg = 0.5;
            img = grabImage(scene);
            // inset(8, 32, 0.5) = -12: the left band is past the screen's edge.
            verify(!isFrame(img.pixel(3, 300)), "left band gone past the edge midway");
            verify(!isFrame(img.pixel(400, 596)), "bottom band gone past the edge midway");
            frame.fsTransitionProg = 0.9;
            img = grabImage(scene);
            // inset(8, 32, 0.9) = 4: thinner, still there.
            verify(isFrame(img.pixel(1, 300)), "a thinner band at 0.9");
            verify(!isFrame(img.pixel(6, 300)), "thinner than at rest");
        }
    }
}
