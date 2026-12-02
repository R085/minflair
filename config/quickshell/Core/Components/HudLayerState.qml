import QtQuick
import qs.Core.Services
import "../Utils/HudLayer.js" as Hud

// The logic of one of the split HUD's layers (HudLayer.qml), apart from its window so that the
// offscreen tests reach it (tests/toile/qml/tst_hudlayer.qml): the size it asks for (its envelope
// rounded up, grown at once, shrunk only at rest; 1 px across when folded), where it sits on the
// screen, whether it draws (only at the size it asked for: Hyprland stretches the previous buffer
// into the new size for one frame), its input region in its own pixels, and its keyboard
// (HudFocus: only while it is the owner; losing it drops its focused field).
//
// `live` (toile's hello names `hud_resize`, split decision 10): toile draws a layer of this HUD
// resized while it shows from its last buffer, at that buffer's size and at its anchors, until the
// new one comes. The layer then draws at every size, each buffer showing its own part of the
// screen (its place from the size it HAS, not the one it asked for), and may follow what it holds
// while it shows. Without it, it draws only at the size it asked for.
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
    // toile draws it unstretched while it resizes (ToileService.hudResize).
    property bool live: false
    readonly property var wanted: Hud.sizeFor(state.edge, state.envelope, state.screenSize)
    // Assigned by _resize only (grows at once, shrinks at rest).
    property var asked: Hud.sizeFor(state.edge, null, state.screenSize)
    // The size its buffers have now: the window's when live, the size asked otherwise (it draws only
    // at that size then).
    readonly property var size: state.live ? ({
        "w": state.width,
        "h": state.height
    }) : state.asked
    readonly property var origin: Hud.origin(state.edge, state.size, state.screenSize)
    // It has the size it asked for (a morph out of nothing may start: its layer is grown).
    readonly property bool sized: Hud.isSized(state.asked, state.width, state.height)
    // It draws: at every size when live, at the size asked for otherwise.
    readonly property bool drawn: state.live ? (state.width >= 1 && state.height >= 1) : state.sized
    readonly property var region: Hud.localRegion(state.drawn ? state.inputRect : null, state.origin, state.size)
    readonly property bool hasKeyboard: state.focusKey !== "" && HudFocus.owner === state.focusKey
    // It holds what it was asked to (an envelope, at a size that holds it, the window at that size):
    // a grab may start on it. A folded layer (1 px, `sized` too) is not; nor one whose envelope came
    // in the same pass of the bindings before its size followed (review M1).
    readonly property bool ready: state.envelope !== null && state.sized && state.asked.w >= state.wanted.w && state.asked.h >= state.wanted.h
    // The field it unfocused with the keyboard, focused again when the keyboard comes back (review M3:
    // the start menu's search after the launcher opened over it and closed).
    property Item _dropped: null

    function _resize() {
        const next = Hud.nextSize(state.asked, state.wanted, state.atRest);
        if (!state.asked || next.w !== state.asked.w || next.h !== state.asked.h)
            state.asked = next;

    }

    function _under(item) {
        for (let p = item; p; p = p.parent) {
            if (p === state.focusRoot)
                return true;

        }
        return false;
    }

    // The focused item under focusRoot, if any, loses its focus (and is remembered).
    function dropFocus() {
        const root = state.focusRoot;
        const item = root && root.Window.window ? root.Window.window.activeFocusItem : null;
        if (item && state._under(item)) {
            state._dropped = item;
            item.focus = false;
        }
    }

    // The field dropped with the keyboard gets its focus back, if it is still there and shown.
    function restoreFocus() {
        const item = state._dropped;
        state._dropped = null;
        if (item && item.visible && state._under(item))
            item.forceActiveFocus();

    }

    onWantedChanged: _resize()
    onAtRestChanged: _resize()
    onHasKeyboardChanged: {
        if (!state.hasKeyboard)
            state.dropFocus();
        else
            state.restoreFocus();
    }
}
