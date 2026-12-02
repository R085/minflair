import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.Core.Services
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
//
// Its input region is `inputRect`, and any popup open in it (a select's list, HudPopups) that may
// spill past it. Its content fades with `contentOpacity` (the convex style's switch) and casts
// its own shadow (`shadowOn`: Hyprland's shadows, as the single layer's group shadow did), drawn
// within the layer: its envelope's margin leaves the room.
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
    // It has the size it asked for (a morph out of nothing may start).
    readonly property alias sized: layerState.sized
    // It draws: at every size in toile's session (ToileService.hudResize), only at the size asked
    // for otherwise.
    readonly property alias drawn: layerState.drawn
    // It holds what it was asked to (HudLayerState.ready): a grab may start on it.
    readonly property alias ready: layerState.ready
    // Its open popups' rect on the screen ({x, y, w, h}), or null: the single layer's fallback region
    // leaves it to this layer (review M5).
    readonly property var popupRect: {
        const r = layerState.drawn ? HudPopups.unionIn(screenItem.Window.window) : null;
        return r ? {
            "x": r.x + layerState.origin.x,
            "y": r.y + layerState.origin.y,
            "w": r.w,
            "h": r.h
        } : null;
    }
    // The compositor gave it the keyboard (its window is active).
    readonly property bool windowActive: screenItem.Window.active
    // Its top-left corner on the screen.
    readonly property alias layerOrigin: layerState.origin
    default property alias content: screenItem.data
    property real contentOpacity: 1
    property bool shadowOn: false
    property color shadowColor: "black"
    property real shadowBlurMax: 0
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
        live: ToileService.hudResize
    }

    // The layer's own pixels: its content faded, and its shadow (an effect the layer's size, not
    // the screen's). Drawn only at the size asked (but in toile's session, which draws a resized
    // layer unstretched): hidden by its opacity, never by `visible` (an invisible item loses the
    // keyboard's focus: the start menu's search field, focused as the menu opens, while its layer is
    // still growing).
    Item {
        id: drawn

        width: root.width
        height: root.height
        opacity: layerState.drawn ? root.contentOpacity : 0
        layer.enabled: root.shadowOn
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: root.shadowColor
            blurMax: root.shadowBlurMax
            shadowBlur: 1
            shadowVerticalOffset: 0
            shadowHorizontalOffset: 0
        }

        // The screen, placed so that the layer shows its own part of it.
        Item {
            id: screenItem

            x: -layerState.origin.x
            y: -layerState.origin.y
            width: layerState.screenSize.w
            height: layerState.screenSize.h
        }

    }

    mask: Region {
        x: layerState.region.x
        y: layerState.region.y
        width: layerState.region.w
        height: layerState.region.h

        // A popup open in this layer (its rect in the layer's own pixels).
        Region {
            readonly property var r: Hud.localRegion(layerState.drawn ? HudPopups.unionIn(screenItem.Window.window) : null, ({
                "x": 0,
                "y": 0
            }), layerState.size)

            x: r.x
            y: r.y
            width: r.w
            height: r.h
        }

    }

}
