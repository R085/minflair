import QtQuick
import Quickshell
import Quickshell.Wayland
import "../Utils/HudLayer.js" as Hud

// One of the split HUD's Top layers (perf audit n° 3): a PanelWindow only as large as what it
// draws, so that Hyprland composites a few small surfaces on each frame of the camera instead of
// the whole screen. Its content (`content`, the default property) is laid out in the SCREEN's
// coordinates, as in the single full-screen layer before: the layer moves it by its own place.
// The logic is HudLayerState's (sizes, input region, keyboard); its stacking is the `order` rule
// toile's session declares for `layerName` (HudLayer.js ORDER), checked at load (HudOrderCheck).
//
// Never hidden: a hidden layer is destroyed, and Quickshell can crash tearing a window down
// (shell.qml); folded, it is 1 px across with no input and draws nothing. No exclusive zone (the
// reserved band stays the bar's and ConvexExclusions').
PanelWindow {
    id: root

    // Its namespace: one of HudLayer.js ORDER's names.
    required property string layerName
    property alias edge: layerState.edge
    property alias envelope: layerState.envelope
    property alias atRest: layerState.atRest
    property alias inputRect: layerState.inputRect
    property alias focusKey: layerState.focusKey
    // Its keyboard mode while it owns the keyboard (HudFocus).
    property int focusMode: WlrKeyboardFocus.Exclusive
    readonly property alias hasKeyboard: layerState.hasKeyboard
    // It draws (it has the size it asked for).
    readonly property alias sized: layerState.sized
    // Its top-left corner on the screen.
    readonly property alias layerOrigin: layerState.origin
    default property alias content: screenItem.data
    readonly property var _edges: Hud.EDGES[layerState.edge] || Hud.EDGES["top-left"]

    WlrLayershell.namespace: root.layerName
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: layerState.hasKeyboard ? root.focusMode : WlrKeyboardFocus.None
    focusable: layerState.hasKeyboard
    color: "transparent"
    visible: true
    implicitWidth: layerState.asked.w
    implicitHeight: layerState.asked.h

    anchors {
        left: root._edges.left === true
        right: root._edges.right === true
        top: root._edges.top === true
        bottom: root._edges.bottom === true
    }

    HudLayerState {
        id: layerState

        screenSize: ({
            "w": root.screen ? root.screen.width : 0,
            "h": root.screen ? root.screen.height : 0
        })
        width: root.width
        height: root.height
        focusRoot: screenItem
    }

    // The screen, placed so that the layer shows its own part of it; drawn only at the size asked.
    Item {
        id: screenItem

        x: -layerState.origin.x
        y: -layerState.origin.y
        width: layerState.screenSize.w
        height: layerState.screenSize.h
        visible: layerState.sized
    }

    mask: Region {
        x: layerState.region.x
        y: layerState.region.y
        width: layerState.region.w
        height: layerState.region.h
    }

}
