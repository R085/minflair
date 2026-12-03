import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import "../../../../Core/Utils/HudLayer.js" as Hud

// One of the convex frame's bands in a Top layer of its own (split T6, perf audit n° 3):
// `minflair-frame-left` / `-right` (`side` wide, from the top band's cut down to the bottom band's)
// or `minflair-frame-bottom` (the bottom band, its inner corners whole, the whole width), on the
// cut lines of HudLayer.js frameCuts, edge to edge with the top band (ConvexDesktop, the
// `quickshell` layer) and each other. Under the top band and over the panels (toile's session's
// `order`, Minflair's windowrules HUD_LAYERS), as the frame was in the single layer.
//
// It draws the frame's one path (ConvexFrameBezel, laid out on the screen) cut by its box: the
// frame repaints here only when the frame changes (a real fullscreen window, the theme, the style),
// never for the bar or a bubble, nor for a panel without Hyprland's shadows (with them, while a
// panel's shape reaches the band, see below). With Hyprland's shadows the band casts its own, from a
// source widened past its box on the sides where another band goes on (the frame's path continues
// there): near a cut the shadow is the whole frame's, as the single layer's group shadow was.
//
// The panels and the map lie under the bands (as under the single layer's frame): the band's shadow
// never falls on them (decision 3, as under the single layer's one group shadow). While one of
// their shapes (`silhouettes`) reaches this band's box, its shadow is cut out where they are and
// the frame drawn there plain (only then, and only with Hyprland's shadows: nothing more at rest).
//
// Its input: the frame's bands within its box (a click there is the HUD's), none while the outside
// catcher is up (a click on a band then closes the panel, as beside it). Never hidden (a hidden
// layer is destroyed; Quickshell can crash tearing a window down); no keyboard, no exclusive zone.
PanelWindow {
    id: root

    // "left", "right" or "bottom".
    required property string side
    // HudLayer.js frameCuts: {top, bottom, side}.
    property var cuts: ({
        "top": 0,
        "bottom": 0,
        "side": 0
    })
    // The frame's own properties (ConvexDesktop's, as its band in the top layer gets them).
    property bool isShellReady: false
    property int barHeight: 40
    property string activeBarStyle: "convex"
    property int bezelSize: 8
    property real fsTransitionProg: 1
    property real frameTop: 40
    // The frame's bands' inner edges from the screen's edges (ConvexDesktop.bandInset), and where they
    // take input: the bands, unless the outside catcher is up.
    property real bandInset: 0
    property bool inputOn: false
    // A rect of the screen ({x, y, w, h}) that takes input here too (the minimap's active corner).
    property var extraInput: null
    // The convex style is gone (island, game mode), its fade over: 1 px across, nothing to composite
    // (review M7).
    property bool folded: false
    // The convex style's fade, Hyprland's shadows (as ConvexDesktop's group).
    property real contentOpacity: 1
    property bool shadowOn: false
    property color shadowColor: "black"
    property real shadowBlurMax: 0
    // The room a shadow takes past what casts it: the source is widened by it.
    property real shadowRoom: 0
    // The shapes of the panels and the map that show ({x, y, w, h, path}, ConvexPanels.silhouettes).
    property var silhouettes: []
    // Those that reach this band's box (and its shadow's room), while its shadow is on.
    readonly property var _cuts: {
        if (!root.shadowOn || !root.silhouettes)
            return [];

        const m = root.shadowRoom, x0 = root.originX - m, y0 = root.originY - m;
        const x1 = root.originX + root.width + m, y1 = root.originY + root.height + m;
        return root.silhouettes.filter((c) => {
            return c && c.x < x1 && c.x + c.w > x0 && c.y < y1 && c.y + c.h > y0;
        });
    }
    readonly property bool _cutting: root._cuts.length > 0
    // The frame's inner radius (ConvexFrameBezel's), for its owner.
    readonly property int frameRadius: bezel.innerRadius
    // A full-size item of the screen in this layer, for a zone that lives on this band (the minimap's
    // active corner: DwellZone's placement rule, nothing hoverable under it).
    readonly property Item screenItem: zoneScreen
    readonly property real screenW: root.screen ? root.screen.width : 0
    readonly property real screenH: root.screen ? root.screen.height : 0
    readonly property bool bottomBand: root.side === "bottom"
    // Its place on the screen (anchored left or right from the top cut down to the bottom one, or to
    // the bottom edge across).
    readonly property real originX: root.side === "right" ? root.screenW - root.width : 0
    readonly property real originY: root.bottomBand ? root.screenH - root.height : root.cuts.top
    // The source's widening: towards the bands it meets (up for all, down for the sides).
    readonly property real _up: root.shadowOn ? root.shadowRoom : 0
    readonly property real _down: (root.shadowOn && !root.bottomBand) ? root.shadowRoom : 0

    function _region(r) {
        return Hud.localRegion(root.inputOn ? r : null, ({
            "x": root.originX,
            "y": root.originY
        }), ({
            "w": root.width,
            "h": root.height
        }));
    }

    WlrLayershell.namespace: root.bottomBand ? "minflair-frame-bottom" : (root.side === "right" ? "minflair-frame-right" : "minflair-frame-left")
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    focusable: false
    color: "transparent"
    visible: true
    implicitWidth: root.bottomBand ? root.screenW : (root.folded ? 1 : Math.max(1, root.cuts.side))
    implicitHeight: root.bottomBand ? (root.folded ? 1 : Math.max(1, root.cuts.bottom)) : Math.max(1, root.screenH - root.cuts.top - root.cuts.bottom)

    anchors {
        left: root.side !== "right"
        right: root.side !== "left"
        top: !root.bottomBand
        bottom: true
    }

    margins {
        top: root.bottomBand ? 0 : root.cuts.top
        bottom: root.bottomBand ? 0 : root.cuts.bottom
    }

    // The band's pixels and its shadow: the frame laid out on the screen, in an item widened past the
    // layer's box where the frame goes on (the window cuts what is past it).
    Item {
        id: shadowCut

        x: 0
        y: -root._up
        width: root.width
        height: root.height + root._up + root._down
        layer.enabled: root._cutting
        layer.effect: MultiEffect {
            maskEnabled: true
            maskInverted: true
            maskSource: silhouetteMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 0
        }

    Item {
        id: group

        width: parent.width
        height: parent.height
        opacity: root.contentOpacity
        visible: opacity > 0.001
        layer.enabled: root.shadowOn

        Item {
            x: -root.originX
            y: -root.originY + root._up
            width: root.screenW
            height: root.screenH

            ConvexFrameBezel {
                id: bezel

                hasFrame: true
                isShellReady: root.isShellReady
                barHeight: root.barHeight
                activeBarStyle: root.activeBarStyle
                bezelSize: root.bezelSize
                fsTransitionProg: root.fsTransitionProg
                frameTop: root.frameTop
            }

        }

        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: root.shadowColor
            blurMax: root.shadowBlurMax
            shadowBlur: 1
            shadowVerticalOffset: 0
            shadowHorizontalOffset: 0
        }

    }

    }

    // Where a panel's shape is, the frame plain (its shadow cut out above).
    Item {
        x: 0
        y: -root._up
        width: root.width
        height: root.height + root._up + root._down
        opacity: root.contentOpacity
        visible: root._cutting && opacity > 0.001
        layer.enabled: root._cutting
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: silhouetteMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 0
        }

        Item {
            x: -root.originX
            y: -root.originY + root._up
            width: root.screenW
            height: root.screenH

            ConvexFrameBezel {
                hasFrame: true
                isShellReady: root.isShellReady
                barHeight: root.barHeight
                activeBarStyle: root.activeBarStyle
                bezelSize: root.bezelSize
                fsTransitionProg: root.fsTransitionProg
                frameTop: root.frameTop
            }

        }

    }

    // The panels' shapes, in the widened box's coordinates (the masks' source).
    Item {
        id: silhouetteMask

        width: root.width
        height: root.height + root._up + root._down
        visible: false
        layer.enabled: root._cutting

        Repeater {
            // A fixed set of delegates, each bound to its entry (a new array on every frame of a morph
            // would destroy and rebuild them: review I1); at most the four hosts' shapes.
            model: 4

            Shape {
                required property int index
                readonly property var modelData: root._cuts[index] || null

                x: modelData ? modelData.x - root.originX : 0
                y: modelData ? modelData.y - root.originY + root._up : 0
                visible: modelData !== null
                width: modelData ? Math.max(1, modelData.w) : 1
                height: modelData ? Math.max(1, modelData.h) : 1
                // Mask-only, changed on every frame of a morph: the cheap tessellation.
                preferredRendererType: Shape.GeometryRenderer

                ShapePath {
                    strokeWidth: -1
                    strokeColor: "transparent"
                    fillColor: "white"

                    PathSvg {
                        path: modelData ? modelData.path : ""
                    }

                }

            }

        }

    }

    // The screen in this layer's place, for the zones that live on the band.
    Item {
        id: zoneScreen

        x: -root.originX
        y: -root.originY
        width: root.screenW
        height: root.screenH
    }

    mask: Region {
        Region {
            readonly property var r: root._region({
                "x": 0,
                "y": root.frameTop,
                "w": root.bandInset,
                "h": root.screenH - root.frameTop
            })

            x: r.x
            y: r.y
            width: r.w
            height: r.h
        }

        Region {
            readonly property var r: root._region({
                "x": root.screenW - root.bandInset,
                "y": root.frameTop,
                "w": root.bandInset,
                "h": root.screenH - root.frameTop
            })

            x: r.x
            y: r.y
            width: r.w
            height: r.h
        }

        Region {
            readonly property var r: root._region({
                "x": root.bandInset,
                "y": root.screenH - root.bandInset,
                "w": root.screenW - 2 * root.bandInset,
                "h": root.bandInset
            })

            x: r.x
            y: r.y
            width: r.w
            height: r.h
        }

        Region {
            readonly property var r: Hud.localRegion(root.extraInput, ({
                "x": root.originX,
                "y": root.originY
            }), ({
                "w": root.width,
                "h": root.height
            }))

            x: r.x
            y: r.y
            width: r.w
            height: r.h
        }

    }

}
