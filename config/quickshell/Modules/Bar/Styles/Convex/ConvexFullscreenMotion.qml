import QtQuick
import "../../../../Core/Utils/FrameMotion.js" as FrameMotion

// When the convex frame leaves for a real fullscreen window and comes back, and its one progress
// (ConvexDesktop: the bar, its capsules, the frame and the input mask all follow `progress`).
//
// For a canvas window, toile's `toile>>fullscreen,<1|0>,<ms>` (ToileService.fullscreen and
// fullscreenMs) is posted in the same dispatch as Hyprland's own event, with the window's own
// transition time: the frame starts then and lasts that long, on the window's curve (an ease-out,
// 1 - (1 - t)^3: OutCubic). Any other window, and a session without toile, go through Hyprland's
// event and the mode query (`hyprFullscreen`), for `fallbackMs`. 0 ms, or the animations off: at
// once. A change of mind mid-course starts from where the frame is.
//
// The duration is read when the change happens (onHiddenChanged), from the inputs as they are
// then, never from a binding that may not have caught up yet. Nothing runs at rest.
Item {
    id: root

    // ---- inputs
    property bool toileHere: false
    property bool toileFullscreen: false
    property int toileMs: 0
    property bool hyprFullscreen: false
    property bool animationsOn: true
    property int fallbackMs: 400

    // ---- outputs
    readonly property bool hidden: FrameMotion.fullscreenOf(root.toileHere, root.toileFullscreen, root.hyprFullscreen)
    // 1 shown, 0 gone.
    readonly property real progress: root._progress
    readonly property bool running: anim.running
    // The duration of the last movement started, and its curve (tests).
    readonly property int lastMs: root._lastMs
    readonly property int easingType: anim.easing.type

    property real _progress: 1
    property int _lastMs: 0

    function _go() {
        const to = root.hidden ? 0 : 1;
        const ms = FrameMotion.transitionMs(root.toileHere, root.toileFullscreen, root.toileMs, root.hyprFullscreen, root.fallbackMs, root.animationsOn);
        anim.stop();
        root._lastMs = ms;
        if (ms <= 0 || root._progress === to) {
            root._progress = to;
            return ;
        }
        anim.from = root._progress;
        anim.to = to;
        anim.duration = ms;
        anim.start();
    }

    onHiddenChanged: root._go()
    onAnimationsOnChanged: {
        // Cut mid-course (power saver, game mode): the final state at once.
        if (!root.animationsOn && anim.running) {
            anim.stop();
            root._progress = root.hidden ? 0 : 1;
        }
    }
    Component.onCompleted: root._progress = root.hidden ? 0 : 1

    NumberAnimation {
        id: anim

        target: root
        property: "_progress"
        easing.type: Easing.OutCubic
    }
}
