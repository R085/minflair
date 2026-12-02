import QtQuick
import qs.Core.Services
import "../Utils/HudLayer.js" as Hud

// The logic of one of the split HUD's layers (HudLayer.qml), apart from its window so that the
// offscreen tests reach it (tests/toile/qml/tst_hudlayer.qml): the size it asks for (its envelope
// rounded up, grown at once, shrunk only at rest; 1 px across when folded), where it sits on the
// screen, whether it draws (only at the size it asked for: Hyprland stretches the previous buffer
// into the new size for one frame), its input region in its own pixels, and its keyboard
// (HudFocus: only while it is the owner; losing it drops its focused field).
QtObject {
    id: state

    // Its anchors (HudLayer.js EDGES): "left", "right", "bottom", "top", "bottom-right", "top-left".
    property string edge: "top-left"
    // The screen's size ({w, h}, logical pixels).
    property var screenSize: ({
        "w": 0,
        "h": 0
    })
    // What it must hold ({x, y, w, h} of the screen), or null: folded.
    property var envelope: null
    // Its content is folded or still: it may shrink now.
    property bool atRest: true
    // Where it takes input ({x, y, w, h} of the screen), or null: nowhere.
    property var inputRect: null
    // The window's size now (the compositor's answer to the size asked).
    property real width: 0
    property real height: 0
    // Its key for HudFocus ("" : it never takes the keyboard).
    property string focusKey: ""
    // The item its content lives in: its focused field is dropped with the keyboard.
    property Item focusRoot: null
    readonly property var wanted: Hud.sizeFor(state.edge, state.envelope, state.screenSize)
    // Assigned by _resize only (grows at once, shrinks at rest).
    property var asked: Hud.sizeFor(state.edge, null, state.screenSize)
    readonly property var origin: Hud.origin(state.edge, state.asked, state.screenSize)
    readonly property bool sized: Hud.isSized(state.asked, state.width, state.height)
    readonly property var region: Hud.localRegion(state.sized ? state.inputRect : null, state.origin, state.asked)
    readonly property bool hasKeyboard: state.focusKey !== "" && HudFocus.owner === state.focusKey

    function _resize() {
        const next = Hud.nextSize(state.asked, state.wanted, state.atRest);
        if (!state.asked || next.w !== state.asked.w || next.h !== state.asked.h)
            state.asked = next;

    }

    // The focused item under focusRoot, if any, loses its focus.
    function dropFocus() {
        const root = state.focusRoot;
        const item = root && root.Window.window ? root.Window.window.activeFocusItem : null;
        for (let p = item; p; p = p.parent) {
            if (p === root) {
                item.focus = false;
                return ;
            }
        }
    }

    onWantedChanged: _resize()
    onAtRestChanged: _resize()
    onHasKeyboardChanged: {
        if (!state.hasKeyboard)
            state.dropFocus();

    }
}
